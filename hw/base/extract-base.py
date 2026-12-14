#!/usr/bin/env python3
"""Extract boot.img, dtbo.img, vendor.img and odm.img from the ROM zip.

The ROM zip of this project holds boot.img and dtbo.img at its root. vendor
and odm are not separate files there: they are two logical partitions inside
super.img. This script reads the liblp table of super.img, finds the LINEAR
extents of vendor and odm, and copies them out.

Two sources are possible:

  --zip release     the four parts of the v0.1.0-pre release asset. The zip is
                    read with HTTP range requests: only the bytes of super.img
                    up to the last vendor/odm sector are downloaded (about
                    7.5 GiB of compressed data), nothing is stored on disk
                    except the four images.
  --zip FILE        a local, single-file ROM zip. The whole super.img is read
                    from the local file.

Every image is checked against hw/base/base-images.sha256: size and SHA256.
The script writes nothing when a check fails.

  python3 hw/base/extract-base.py --out work/base
  python3 hw/base/extract-base.py --zip ~/OriginOS7-S20.zip --out work/base
"""

import argparse
import hashlib
import os
import struct
import subprocess
import sys
import zipfile

HERE = os.path.dirname(os.path.abspath(__file__))
MANIFEST = os.path.join(HERE, "base-images.sha256")

RELEASE = "https://github.com/florojidfj/originos7-s20/releases/download/v0.1.0-pre/"
PARTS = ["OriginOS7-S20.zip.part%02d" % i for i in range(4)]

RESERVED = 4096
GEOMETRY_SIZE = 4096
HDR_MAGIC = 0x414C5030
GEOM_MAGIC = 0x616C4467
CHUNK = 8 << 20


def read_manifest():
    want = {}
    with open(MANIFEST) as f:
        for line in f:
            line = line.strip()
            if not line or line.startswith("#"):
                continue
            sha, size, name = line.split()
            want[name] = (sha, int(size))
    return want


def sha256_file(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for b in iter(lambda: f.read(4 << 20), b""):
            h.update(b)
    return h.hexdigest()


class SplitRelease:
    """File-like reader over the four fixed-size parts of a remote zip."""

    def __init__(self):
        sizes = []
        for p in PARTS:
            # -L follows the redirect of a release asset: the first answer has
            # content-length 0, the asset itself carries the real size.
            req = subprocess.run(
                ["curl", "-fsSIL", "--retry", "3", RELEASE + p],
                capture_output=True, text=True,
            )
            n = None
            for line in req.stdout.splitlines():
                if line.lower().startswith("content-length:"):
                    v = line.split(":", 1)[1].strip()
                    if v.isdigit() and int(v) > 0:
                        n = int(v)
            if req.returncode != 0 or not n:
                raise SystemExit("cannot read the size of %s" % p)
            sizes.append(n)
        self.part_sizes = sizes
        self.offsets = [0]
        for s in sizes:
            self.offsets.append(self.offsets[-1] + s)
        self.total = self.offsets[-1]
        self.pos = 0
        print("zip: %d bytes in %d parts" % (self.total, len(PARTS)), flush=True)

    def seekable(self):
        return True

    def readable(self):
        return True

    def seek(self, pos, whence=0):
        if whence == 0:
            self.pos = pos
        elif whence == 1:
            self.pos += pos
        else:
            self.pos = self.total + pos
        return self.pos

    def tell(self):
        return self.pos

    def read(self, n=-1):
        if n < 0:
            n = self.total - self.pos
        n = max(0, min(n, self.total - self.pos))
        out = []
        while n > 0:
            i = 0
            while i + 1 < len(self.offsets) and self.pos >= self.offsets[i + 1]:
                i += 1
            start = self.pos - self.offsets[i]
            take = min(n, self.part_sizes[i] - start)
            r = subprocess.run(
                ["curl", "-fsSL", "--retry", "3",
                 "-r", "%d-%d" % (start, start + take - 1), RELEASE + PARTS[i]],
                capture_output=True,
            )
            if r.returncode != 0 or len(r.stdout) != take:
                raise IOError("range request failed on %s" % PARTS[i])
            out.append(r.stdout)
            self.pos += take
            n -= take
        return b"".join(out)


def read_whole(stream, size):
    out = bytearray()
    while len(out) < size:
        b = stream.read(min(CHUNK, size - len(out)))
        if not b:
            break
        out += b
    return bytes(out)


def parse_lp(data):
    """Return {name: [(sector_count, type, start_sector), ...]} from the header."""
    geom = struct.unpack_from("<II", data, RESERVED)
    if geom[0] != GEOM_MAGIC:
        raise SystemExit("no liblp geometry at offset %d" % RESERVED)
    head = RESERVED + 2 * GEOMETRY_SIZE
    hdr = data[head:head + 128]
    magic, major = struct.unpack_from("<IH", hdr, 0)
    if magic != HDR_MAGIC:
        raise SystemExit("no liblp metadata header at offset %d" % head)
    tables_size = struct.unpack_from("<I", hdr, 44)[0]
    p_off, p_n, p_sz = struct.unpack_from("<III", hdr, 80)
    e_off, e_n, e_sz = struct.unpack_from("<III", hdr, 92)
    tables = data[head + 128:head + 128 + tables_size]
    extents = [struct.unpack_from("<QIQI", tables, e_off + i * e_sz) for i in range(e_n)]
    parts = {}
    for i in range(p_n):
        b = p_off + i * p_sz
        name = tables[b:b + 36].split(b"\0")[0].decode()
        _, first, count, _ = struct.unpack_from("<IIII", tables, b + 36)
        parts[name] = [extents[first + j][:3] for j in range(count)]
    return parts


def extract_logical(stream, names, out_dir):
    """Stream super.img once and write the extents of the wanted partitions."""
    head_len = RESERVED + 2 * GEOMETRY_SIZE + 128 + 65536
    head = read_whole(stream, head_len)
    table = parse_lp(head)
    jobs = []
    for name in names:
        key = name[:-4]
        if key not in table:
            raise SystemExit("super.img has no %s partition" % key)
        done = 0
        count = 0
        for sectors, kind, start in table[key]:
            if kind != 0:
                raise SystemExit("%s: extent type %d is not LINEAR" % (key, kind))
            jobs.append({
                "name": name,
                "start": start * 512,
                "end": start * 512 + sectors * 512,
                "at": done,
                "got": 0,
                "f": open(os.path.join(out_dir, name), "wb"),
            })
            done += sectors * 512
            count += 1
        print("%s: %d bytes in %d extent(s)" % (name, done, count), flush=True)

    need = sum(j["end"] - j["start"] for j in jobs)

    def offer(pos, chunk):
        for j in jobs:
            a = max(j["start"], pos)
            b = min(j["end"], pos + len(chunk))
            if a < b:
                j["f"].seek(j["at"] + (a - j["start"]))
                j["f"].write(chunk[a - pos:b - pos])
                j["got"] += b - a

    pos = 0
    offer(pos, head)
    pos = len(head)
    last = 0
    while any(j["got"] < j["end"] - j["start"] for j in jobs):
        chunk = stream.read(CHUNK)
        if not chunk:
            break
        offer(pos, chunk)
        pos += len(chunk)
        if pos - last > (1 << 30):
            last = pos
            print("  read %.2f GiB of super.img" % (pos / 2 ** 30), flush=True)
    for j in jobs:
        j["f"].close()
    got = sum(j["got"] for j in jobs)
    if got != need:
        raise SystemExit("short read: %d of %d bytes" % (got, need))
    print("super.img: read %d bytes, wrote %d bytes" % (pos, need), flush=True)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default="work/base")
    ap.add_argument("--zip", default="release",
                    help="'release' for the four parts, or a local ROM zip")
    args = ap.parse_args()

    os.makedirs(args.out, exist_ok=True)
    want = read_manifest()

    if args.zip == "release":
        src = SplitRelease()
    else:
        src = open(args.zip, "rb")

    z = zipfile.ZipFile(src)
    for name in ("boot.img", "dtbo.img"):
        with z.open(name) as f, open(os.path.join(args.out, name), "wb") as o:
            while True:
                b = f.read(4 << 20)
                if not b:
                    break
                o.write(b)
        print("%s: %d bytes" % (name, os.path.getsize(os.path.join(args.out, name))), flush=True)

    with z.open("super.img") as f:
        extract_logical(f, ["vendor.img", "odm.img"], args.out)

    bad = 0
    for name, (sha, size) in want.items():
        path = os.path.join(args.out, name)
        if not os.path.exists(path):
            print("FAIL %s: missing" % name)
            bad += 1
            continue
        real_size = os.path.getsize(path)
        real_sha = sha256_file(path)
        if real_size == size and real_sha == sha:
            print("OK   %s  %d bytes  sha256 %s" % (name, real_size, real_sha))
        else:
            print("FAIL %s  %d bytes  sha256 %s (want %d / %s)"
                  % (name, real_size, real_sha, size, sha))
            bad += 1
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
