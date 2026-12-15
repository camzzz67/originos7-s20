#!/usr/bin/env python3
"""preflight.py - decide if a flash zip has a chance to boot, before the flash.

It reads the zip, the liblp table inside super.img, the text of the vendor and
system partitions, and (when asked) an extracted tree. Every control prints
PASS, FAIL or WARN with one reason and the exact correction. It never writes to
a device and never modifies the zip.

Exit code: 0 no blocking FAIL (ready to flash), 1 at least one blocking FAIL,
           2 bad usage.

Call it through preflight.sh. The checklist itself is in checks.tsv.
"""

import argparse
import hashlib
import io
import os
import re
import shutil
import struct
import subprocess
import sys
import tempfile
import time
import zipfile

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
CHECKS = os.path.join(HERE, "checks.tsv")
DEFAULT_CONF = os.path.join(ROOT, "tools", "audit", "devices.conf")

MIB = 1024 * 1024
GIB = 1024 * MIB
SCAN_CHUNK = 8 * MIB
OVERLAP = 4096          # text may straddle two chunks
LP_MAGIC = b"gDla"      # geometry, offset 4096
LP_HEADER = b"0PLA"     # metadata header
SPARSE_MAGIC = b"\x3a\xff\x26\xed"
BOOT_MAGIC = b"ANDROID!"
DTBO_MAGIC = b"\xd7\xb7\xab\x1e"     # 0xd7b7ab1e, stored big-endian
REQUIRED_PARTS = ("system", "system_ext", "product", "vendor", "odm")


# --------------------------------------------------------------- checklist
def load_checks():
    table = {}
    order = []
    with open(CHECKS, encoding="utf-8") as fh:
        for line in fh:
            line = line.strip()
            if not line or line.startswith("#"):
                continue
            cols = line.split("\t")
            if len(cols) < 4:
                raise SystemExit("checks.tsv: malformed line: %s" % line)
            cid, blocking, what, source = cols[0], cols[1], cols[2], cols[3]
            table[cid] = {"blocking": blocking == "yes", "what": what, "source": source}
            order.append(cid)
    return table, order


# ------------------------------------------------------------------ source
class RemoteParts(io.RawIOBase):
    """The bytes of one split zip, read from several URLs by HTTP ranges.

    The published release is four files. This class makes them look like one
    seekable file, so zipfile can open the concatenation. Nothing is stored on
    disk: one readahead buffer of SCAN_CHUNK bytes is kept in memory.
    """

    CHUNK = 32 * MIB

    def __init__(self, urls):
        super().__init__()
        self.parts = []
        for url in urls:
            final, size = _probe(url)
            self.parts.append((final, size))
        self.total = sum(size for _, size in self.parts)
        self.pos = 0
        self.buf = b""
        self.buf_at = -1

    def readable(self):
        return True

    def seekable(self):
        return True

    def tell(self):
        return self.pos

    def seek(self, off, whence=0):
        if whence == 0:
            self.pos = off
        elif whence == 1:
            self.pos += off
        elif whence == 2:
            self.pos = self.total + off
        else:
            raise ValueError("bad whence")
        return self.pos

    def _fetch(self, off, n):
        out = bytearray()
        base = 0
        for url, size in self.parts:
            if off + n <= base or off >= base + size:
                base += size
                continue
            a = max(off, base) - base
            b = min(off + n, base + size) - base
            out += _range(url, a, b - 1)
            base += size
        return bytes(out)

    def read(self, n=-1):
        if n is None or n < 0:
            n = self.total - self.pos
        n = min(n, self.total - self.pos)
        if n <= 0:
            return b""
        if self.buf_at <= self.pos and self.pos + n <= self.buf_at + len(self.buf):
            a = self.pos - self.buf_at
            self.pos += n
            return self.buf[a:a + n]
        want = max(n, self.CHUNK)
        want = min(want, self.total - self.pos)
        self.buf = self._fetch(self.pos, want)
        self.buf_at = self.pos
        a = 0
        self.pos += n
        return self.buf[a:a + n]

    def readinto(self, b):
        data = self.read(len(b))
        b[:len(data)] = data
        return len(data)


def _probe(url):
    request = _request(url, "bytes=0-0")
    with _open(request) as resp:
        final = resp.geturl()
        rng = resp.headers.get("Content-Range", "")
        size = None
        if "/" in rng:
            try:
                size = int(rng.rsplit("/", 1)[1])
            except ValueError:
                size = None
        if size is None:
            size = int(resp.headers.get("Content-Length", "0"))
        if not size:
            raise SystemExit("cannot read the size of %s" % url)
    return final, size


def _request(url, rng=None):
    import urllib.request

    req = urllib.request.Request(url, headers={"User-Agent": "originos7-preflight"})
    if rng:
        req.add_header("Range", rng)
    return req


def _open(request):
    import urllib.request

    return urllib.request.urlopen(request, timeout=120)


def _range(url, start, end):
    last = None
    for _try in range(3):
        try:
            with _open(_request(url, "bytes=%d-%d" % (start, end))) as resp:
                data = resp.read()
            if len(data) == end - start + 1:
                return data
            last = "short read %d of %d" % (len(data), end - start + 1)
        except Exception as exc:                     # network, 5xx, timeout
            last = str(exc)
    raise SystemExit("HTTP range failed on %s: %s" % (url, last))


# ------------------------------------------------------------------- liblp
class LpInfo:
    def __init__(self):
        self.geometry = None
        self.header = None
        self.parts = {}      # name -> {"size": bytes, "start": bytes}
        self.error = ""


def parse_geometry(head):
    """Return (dict, error). head is the first bytes of super.img."""
    if len(head) < 4096 + 52:
        return None, "super.img is shorter than 4 KiB: no liblp geometry"
    if head[4096:4100] != LP_MAGIC:
        return None, "no liblp geometry magic at offset 4096 (found %s)" % head[4096:4100].hex()
    magic, struct_size, checksum = struct.unpack_from("<II32s", head, 4096)
    if struct_size < 52 or struct_size > 4096:
        return None, "liblp geometry struct_size is %d, expected 52" % struct_size
    if 4096 + struct_size > len(head):
        return None, "liblp geometry is cut at the end of the first window"
    max_size, slots, block = struct.unpack_from("<III", head, 4096 + 40)
    # liblp hashes the geometry with the checksum field zeroed. The image built
    # by lpmake 10.x hashes the whole struct; older writers start after
    # struct_size. Both are the same bytes, so both are accepted.
    bare = bytearray(head[4096:4096 + struct_size])
    bare[8:40] = b"\0" * 32
    if hashlib.sha256(bytes(bare)).digest() != checksum and \
       hashlib.sha256(bytes(bare[8:])).digest() != checksum:
        return None, "liblp geometry checksum does not match its bytes"
    if max_size < 512 or max_size > 4 * MIB:
        return None, "liblp metadata_max_size is %d, outside 512..4 MiB" % max_size
    if slots < 1 or slots > 4:
        return None, "liblp metadata_slot_count is %d, outside 1..4" % slots
    if block not in (512, 4096):
        return None, "liblp logical_block_size is %d, expected 512 or 4096" % block
    return {"struct_size": struct_size, "metadata_max_size": max_size,
            "slots": slots, "block": block}, ""


def parse_metadata(head, geom):
    """Find and check the first valid metadata header in the reserved area."""
    limit = min(len(head), 4096 + geom["metadata_max_size"] * geom["slots"] + 4096)
    errors = []
    for off in range(4096 + 4, limit - 256, 4):
        if head[off:off + 4] != LP_HEADER:
            continue
        major, minor, hsize = struct.unpack_from("<HHI", head, off + 4)
        if hsize < 128 or hsize > geom["metadata_max_size"]:
            errors.append("header at %d has size %d" % (off, hsize))
            continue
        if off + hsize > len(head):
            errors.append("header at %d is cut by the first read window" % off)
            continue
        hsum = head[off + 12:off + 44]
        if hashlib.sha256(head[off:off + 12] + b"\0" * 32 + head[off + 44:off + hsize]).digest() != hsum:
            errors.append("header at %d has a bad checksum" % off)
            continue
        tsize = struct.unpack_from("<I", head, off + 44)[0]
        tsum = head[off + 48:off + 80]
        if off + hsize + tsize > len(head):
            errors.append("metadata table at %d is beyond the first read window" % off)
            continue
        tables = head[off + hsize:off + hsize + tsize]
        if hashlib.sha256(tables).digest() != tsum:
            errors.append("metadata table at %d has a bad checksum" % off)
            continue
        parts = {}
        try:
            poff, pnum, psz = struct.unpack_from("<III", head, off + 80)
            eoff, enum, esz = struct.unpack_from("<III", head, off + 92)
            boff, bnum, bsz = struct.unpack_from("<III", head, off + 116)
            for i in range(pnum):
                p = tables[poff + i * psz: poff + (i + 1) * psz]
                name = p[:36].split(b"\0")[0].decode("ascii", "replace")
                first, count = struct.unpack_from("<II", p, 40)
                total = 0
                start = None
                zero_only = True
                for k in range(count):
                    e = tables[eoff + (first + k) * esz: eoff + (first + k + 1) * esz]
                    if len(e) < 24:
                        raise ValueError("extent entry is %d bytes, expected 24" % len(e))
                    # LpMetadataExtent is packed, so there is no padding
                    # before target_data (metadata_format.h):
                    #   0: u64 num_sectors, 8: u32 target_type,
                    #   12: u64 target_data, 20: u32 target_source. 24 bytes.
                    # Reading target_data at 16 reads target_source and the next
                    # entry instead: every start became 0, so every partition
                    # hash was taken at offset 0 and Z08 failed on a good image.
                    # target_data is a sector number on the physical partition,
                    # so the byte offset is target_data * 512. The selftest case
                    # "extent layout" proves this on a fixture super.img.
                    sectors = struct.unpack_from("<Q", e, 0)[0]
                    target_type = struct.unpack_from("<I", e, 8)[0]
                    target_data = struct.unpack_from("<Q", e, 12)[0]
                    # 0 = linear, 1 = zero (liblp/metadata_format.h). A zero
                    # extent declares the size and points at no byte of the
                    # image: the restore table uses them, and the official
                    # lpdump reads them as "zero".
                    if target_type not in (0, 1):
                        raise ValueError("partition %s uses target type %d" % (name, target_type))
                    total += sectors * 512
                    if target_type == 0:
                        zero_only = False
                        if start is None or target_data * 512 < start:
                            start = target_data * 512
                parts[name] = {"size": total, "start": start or 0,
                               "extents": count, "zero": zero_only}
        except (struct.error, ValueError) as exc:
            errors.append("partition table at %d is unreadable: %s" % (off, exc))
            continue
        return {"offset": off, "major": major, "minor": minor,
                "header_size": hsize, "tables_size": tsize,
                "partitions": parts}, ""
    return None, "; ".join(errors) if errors else "no liblp metadata header in the reserved area"


# ------------------------------------------------------------------- report
class Report:
    """Result rows, one per control. A later result replaces an earlier one."""

    def __init__(self, table):
        self.table = table
        self.rows = {}
        self.order = []

    def add(self, cid, status, reason, fix=""):
        if cid not in self.table:
            raise SystemExit("preflight: control %s is not in checks.tsv" % cid)
        blocking = self.table[cid]["blocking"]
        if status == "FAIL" and not blocking:
            status = "WARN"
            reason += " (non bloquant)"
        if cid not in self.rows:
            self.order.append(cid)
        self.rows[cid] = {"id": cid, "status": status, "reason": reason, "fix": fix}

    def items(self):
        return [self.rows[cid] for cid in self.order]

    def count(self, status):
        return sum(1 for r in self.items() if r["status"] == status)

    def failures(self):
        return [r for r in self.items() if r["status"] == "FAIL"]

    def print(self, stream=sys.stdout):
        marks = {"PASS": "PASS", "FAIL": "FAIL", "WARN": "WARN"}
        for row in self.items():
            stream.write("%-4s  %-3s  %s\n" % (marks[row["status"]], row["id"], row["reason"]))
            if row["fix"]:
                stream.write("            -> %s\n" % row["fix"])


def human(n):
    if n >= GIB:
        return "%.2f Gio" % (n / GIB)
    if n >= MIB:
        return "%.1f Mio" % (n / MIB)
    return "%d octets" % n


# ------------------------------------------------------------------ context
class Context:
    def __init__(self):
        self.zip = ""
        self.source = None
        self.zf = None
        self.entries = {}
        self.conf = {}
        self.device = "S20"
        self.lp = LpInfo()
        self.scan = None
        self.tree = ""
        self.min_fcm = 7
        self.min_sdk = 33
        self.notes = []


def parse_device_conf(path, device):
    if not os.path.isfile(path):
        raise SystemExit("no device file: %s" % path)
    with open(path, encoding="utf-8") as fh:
        for line in fh:
            line = line.split("#", 1)[0].strip()
            if not line or line.split()[0] != device:
                continue
            out = {}
            for token in line.split()[1:]:
                if "=" not in token:
                    continue
                k, v = token.split("=", 1)
                try:
                    out[k] = int(v)
                except ValueError:
                    pass
            if not out:
                continue
            for need in ("super", "boot", "dtbo"):
                if need not in out:
                    raise SystemExit("device %s has no %s size in %s" % (device, need, path))
            return out
    raise SystemExit("device %s is not in %s" % (device, path))


# --------------------------------------------------------------- zip checks
def open_zip(ctx):
    try:
        ctx.zf = zipfile.ZipFile(ctx.source)
    except (zipfile.BadZipFile, OSError, EOFError) as exc:
        return "the zip does not open: %s" % exc
    for info in ctx.zf.infolist():
        if info.filename in ctx.entries:
            return "entry %s appears more than once" % info.filename
        ctx.entries[info.filename] = info
    return ""


def entry_head(ctx, name, n):
    info = ctx.entries.get(name)
    if info is None:
        return b""
    with ctx.zf.open(info) as fh:
        return fh.read(n)


def check_zip_header(ctx, rep):
    problem = open_zip(ctx)
    if problem:
        rep.add("Z01", "FAIL", problem,
                "download the zip again; if it is published in parts, give every part with --part, in order")
        return False
    total = sum(i.file_size for i in ctx.entries.values())
    rep.add("Z01", "PASS", "%d entries, %s decompressed" % (len(ctx.entries), human(total)))
    return True


def check_entries(ctx, rep):
    script = entry_head(ctx, "META-INF/com/google/android/updater-script",
                        256 * 1024).decode("utf-8", "replace")
    # super.img decides the layout: with it, the installer replaces the table and
    # writes one file; without it, the five images go into the table in place.
    logical = "install-logical.sh" in script and "super.img" not in ctx.entries
    if logical:
        need = ["system.img", "system_ext.img", "product.img", "vendor.img", "odm.img",
                "boot.img", "dtbo.img", "install-logical.sh", "images.sha256",
                "FLASH-INFO.txt", "META-INF/com/google/android/updater-script",
                "META-INF/com/google/android/update-binary"]
    else:
        # A package whose installer writes only super (the restore package) is
        # not refused for a boot or a dtbo it never writes.
        ub = entry_head(ctx, "META-INF/com/google/android/update-binary",
                        256 * 1024).decode("utf-8", "replace")
        need = ["super.img", "check-super.sh", "images.sha256",
                "FLASH-INFO.txt", "META-INF/com/google/android/updater-script",
                "META-INF/com/google/android/update-binary"]
        # A shell installer says what it writes; an edify one (not a script)
        # says it in updater-script.
        shell = ub.lstrip().startswith("#!")
        for part, name in (("boot", "boot.img"), ("dtbo", "dtbo.img")):
            wrote = (("of=/dev/block/by-name/" + part) in ub if shell
                     else ("by-name/" + part) in script)
            if wrote:
                need.append(name)
    missing = [n for n in need if n not in ctx.entries]
    empty = [n for n in need if n in ctx.entries and ctx.entries[n].file_size == 0]
    if missing or empty:
        rep.add("Z02", "FAIL", "missing: %s" % ", ".join(missing + empty),
                "build the zip again with ci/build12.sh: it writes these entries")
        return
    if logical:
        rep.add("Z02", "PASS", "the five partition images, boot, dtbo, install-logical.sh "
                "and the installer are in the zip")
    else:
        rep.add("Z02", "PASS", "super, boot, dtbo, check-super.sh and the installer are in the zip")
    if logical and "super.img" in ctx.entries:
        rep.add("Z02", "FAIL", "the zip carries super.img",
                "ci/build12.sh must leave super.img out: this installer never writes super")


def check_super_size(ctx, rep):
    info = ctx.entries.get("super.img")
    if info is None:
        # No super image: the installer writes the five partitions in place, so
        # what must fit is their sum, with the same margin.
        parts = ["system", "system_ext", "product", "vendor", "odm"]
        have = [p + ".img" for p in parts if p + ".img" in ctx.entries]
        if len(have) != 5:
            rep.add("Z03", "FAIL", "only %d of the five partition images are in the zip" % len(have),
                    "ci/build12.sh must put all five in: system, system_ext, product, vendor, odm")
            return
        size = sum((ctx.entries[n].file_size + 4095) // 4096 * 4096 for n in have)
        part, margin = ctx.conf["super"], ctx.conf.get("min_free", 0)
        if size > part:
            rep.add("Z03", "FAIL", "the five images need %s, the super partition is %s"
                    % (human(size), human(part)),
                    "cut one partition: the sum must stay under the super budget")
            return
        free = part - size
        if free < margin:
            rep.add("Z03", "WARN", "the five images leave %s free, the build policy keeps %s"
                    % (human(free), human(margin)), "keep at least the margin free inside super")
        else:
            rep.add("Z03", "PASS", "the five images need %s, %s free in the super partition"
                    % (human(size), human(free)))
        return
    size, part, margin = info.file_size, ctx.conf["super"], ctx.conf.get("min_free", 0)
    if size > part:
        rep.add("Z03", "FAIL",
                "super.img is %s, the super partition is %s: the write goes past the end"
                % (human(size), human(part)),
                "rebuild super with --device super:%d and cut the group to at most %d bytes"
                % (part, part))
        return
    free = part - size
    if free < margin:
        rep.add("Z03", "WARN",
                "super.img leaves %s free, the build policy keeps %s" % (human(free), human(margin)),
                "keep at least one lpmake block free after the last partition")
    else:
        rep.add("Z03", "PASS", "super.img is %s, %s free in the super partition"
                % (human(size), human(free)))


def check_super_shape(ctx, rep):
    if "super.img" not in ctx.entries:
        rep.add("Z04", "PASS", "no super.img in the zip: there is no raw super write to check")
        rep.add("Z05", "PASS", "no super.img in the zip: the liblp table of the phone is not rewritten")
        return
    head = entry_head(ctx, "super.img", 4096 + 64)
    if not head:
        rep.add("Z04", "FAIL", "cannot read the first bytes of super.img",
                "the entry is unreadable: rebuild the zip")
        rep.add("Z05", "FAIL", "super.img cannot be read", "rebuild the zip")
        return
    if head[:4] == SPARSE_MAGIC:
        rep.add("Z04", "FAIL", "super.img is a sparse image: TWRP writes it raw",
                "unsparse it first (simg2img super.img super.raw.img) and put the raw file in the zip")
    else:
        rep.add("Z04", "PASS", "super.img is raw (first bytes %s)" % head[:4].hex())
    geom, err = parse_geometry(head)
    if not geom:
        rep.add("Z05", "FAIL", err, "read the audit: docs/AUDIT.md 2 (super offsets); rebuild with lpmake")
        return
    rep.add("Z05", "PASS", "liblp geometry valid: metadata_max_size %d, %d slot(s), block %d"
            % (geom["metadata_max_size"], geom["slots"], geom["block"]))
    ctx.lp.geometry = geom


def check_super_metadata(ctx, rep):
    if "super.img" not in ctx.entries:
        rep.add("Z06", "PASS", "no super.img in the zip: no metadata to read, and none is written")
        parts = ["system", "system_ext", "product", "vendor", "odm"]
        shown, over = [], []
        for p in parts:
            entry = ctx.entries.get(p + ".img")
            cap = ctx.conf.get(p)
            if entry is None:
                continue
            if cap and entry.file_size > cap:
                over.append("%s is %s, the partition is %s" % (p, human(entry.file_size), human(cap)))
            shown.append("%s %s" % (p, human(entry.file_size)))
        if over:
            rep.add("Z07", "FAIL", "; ".join(over),
                    "the write would go past the end of the partition")
        else:
            rep.add("Z07", "PASS", "five images, each within its partition: " + ", ".join(shown))
        return
    geom = ctx.lp.geometry
    if not geom:
        rep.add("Z06", "FAIL", "no valid geometry, so no metadata to read",
                "fix Z05 first")
        rep.add("Z07", "FAIL", "no valid geometry, so no partition table",
                "fix Z05 first")
        return
    window = entry_head(ctx, "super.img", 4096 + geom["metadata_max_size"] * geom["slots"] + 4096)
    meta, err = parse_metadata(window, geom)
    if not meta:
        rep.add("Z06", "FAIL", "liblp metadata invalid: %s" % err,
                "rebuild super with lpmake; a half-written metadata slot means the image is cut")
        rep.add("Z07", "FAIL", "no valid partition table", "fix Z06 first")
        return
    rep.add("Z06", "PASS", "liblp metadata valid at offset %d (version %d.%d), table checksum matches"
            % (meta["offset"], meta["major"], meta["minor"]))
    ctx.lp.header = meta
    ctx.lp.parts = meta["partitions"]
    missing = [n for n in REQUIRED_PARTS if n not in meta["partitions"]]
    if missing:
        rep.add("Z07", "FAIL", "the super table has no %s partition" % ", ".join(missing),
                "the port needs system, system_ext, product, vendor and odm; a zip without vendor cannot boot")
        return
    size = ctx.entries["super.img"].file_size
    over = []
    for name in REQUIRED_PARTS:
        part = meta["partitions"][name]
        if part["size"] <= 0:
            over.append("%s is empty" % name)
        # A zero extent sits nowhere in the image: only its declared size counts.
        if not part.get("zero") and part["start"] + part["size"] > size:
            over.append("%s ends at %s, past the end of the image (%s)"
                        % (name, human(part["start"] + part["size"]), human(size)))
    if over:
        rep.add("Z07", "FAIL", "; ".join(over), "rebuild super with lpmake; the table and the image disagree")
        return
    rep.add("Z07", "PASS", "5 partitions: " + ", ".join(
        "%s %s%s" % (n, human(meta["partitions"][n]["size"]),
                      " (zero extent)" if meta["partitions"][n].get("zero") else "")
        for n in REQUIRED_PARTS))


def check_super_hashes(ctx, rep):
    info = ctx.entries.get("images.sha256")
    if info is None:
        return
    sums = entry_head(ctx, "images.sha256", 64 * 1024).decode("utf-8", "replace")
    wanted = {}
    for line in sums.splitlines():
        cols = line.split()
        if len(cols) >= 3 and re.match(r"^[0-9a-f]{64}$", cols[0]):
            wanted[cols[2]] = (cols[0], int(cols[1]) if cols[1].isdigit() else -1)
    if not wanted:
        rep.add("Z08", "FAIL", "images.sha256 has no usable line",
                "rebuild it: <sha256> <size> <name>, one line per partition image")
        return
    done = (ctx.scan or {}).get("hashes", {})
    checked, bad, unknown = 0, [], []
    for name, (sha, size) in sorted(wanted.items()):
        part = name[:-4] if name.endswith(".img") else name
        if name in ctx.entries:                       # file inside the zip
            if name.endswith(".img"):
                got = hashlib.sha256()
                with ctx.zf.open(ctx.entries[name]) as fh:
                    for block in iter(lambda: fh.read(4 * MIB), b""):
                        got.update(block)
                checked += 1
                if got.hexdigest() != sha:
                    bad.append("%s: %s" % (name, got.hexdigest()[:16]))
                continue
        table_size = (ctx.lp.parts.get(part) or {}).get("size")
        if part in done and table_size is not None:
            checked += 1
            if size >= 0 and size != table_size:
                bad.append("%s: images.sha256 says %d bytes, the table says %d"
                           % (name, size, table_size))
            elif done[part] != sha:
                bad.append("%s: sha256 %s, images.sha256 says %s"
                           % (name, done[part][:16], sha[:16]))
            continue
        unknown.append(name)
    if bad:
        rep.add("Z08", "FAIL", "; ".join(bad[:4]),
                "the bytes in the image are not the bytes that were hashed: rebuild and re-publish")
        return
    if checked == 0:
        rep.add("Z08", "WARN", "no partition hash could be compared (%s)" % ", ".join(unknown[:4]),
                "run without --no-scan so the partitions are read, or check with tools/release/verify-zip.sh")
        return
    rep.add("Z08", "PASS", "%d hash(es) match images.sha256" % checked
            + ("" if not unknown else "; not read: %s" % ", ".join(unknown)))


def check_boot(ctx, rep):
    info = ctx.entries.get("boot.img")
    if info is None:
        return
    head = entry_head(ctx, "boot.img", 4096)
    if len(head) < 16:
        rep.add("Z09", "FAIL", "boot.img cannot be read", "rebuild the zip")
        return
    size, part = info.file_size, ctx.conf["boot"]
    if head[:8] != BOOT_MAGIC:
        rep.add("Z09", "FAIL", "boot.img has no Android boot magic (found %s)" % head[:8].hex(),
                "put the real boot.img from the base package in the zip; a wrong boot image does not boot")
        return
    if size > part:
        rep.add("Z09", "FAIL", "boot.img is %s, the boot partition is %s" % (human(size), human(part)),
                "use a boot.img no larger than the boot partition")
        return
    rep.add("Z09", "PASS", "boot.img is an Android boot image, %s, raw write at offset 0" % human(size))


def check_dtbo(ctx, rep):
    info = ctx.entries.get("dtbo.img")
    if info is None:
        return
    head = entry_head(ctx, "dtbo.img", 64)
    if len(head) < 16:
        rep.add("Z10", "FAIL", "dtbo.img cannot be read", "rebuild the zip")
        return
    size, part = info.file_size, ctx.conf["dtbo"]
    if head[:4] != DTBO_MAGIC:
        rep.add("Z10", "FAIL", "dtbo.img has no DTBO magic (found %s)" % head[:4].hex(),
                "put the dtbo.img of the base package in the zip")
        return
    if size > part:
        rep.add("Z10", "FAIL", "dtbo.img is %s, the dtbo partition is %s" % (human(size), human(part)),
                "use a dtbo.img no larger than the dtbo partition")
        return
    rep.add("Z10", "PASS", "dtbo.img is a DTBO image, %s, raw write at offset 0" % human(size))


SHELL_FORBIDDEN = ("update_dynamic_partitions(", "block_image_update(", "map_partition(",
                   "write_raw_image(", "package_extract_dir(", "format(", "erase(",
                   "sideload(")
ALLOWED_DD = ("/dev/block/by-name/super", "/dev/block/by-name/boot",
              "/dev/block/by-name/dtbo")


def check_installer_shell(ctx, rep):
    """Z11 for a shell zip: update-binary is a /sbin/sh script and installs alone.

    A shell zip has no edify interpreter: the updater-script beside it is a stub,
    and every rule has to be read in the script that runs. The rules are the
    same as for an edify zip: model gate, only super, boot and dtbo written,
    each write checked, the size check before the first write, the logical
    installer run, and a read-back after the write.
    """
    body = entry_head(ctx, "META-INF/com/google/android/update-binary",
                      256 * 1024).decode("utf-8", "replace")
    code = "\n".join(line.split("#", 1)[0] for line in body.splitlines())
    problems = []
    for need in ("ro.boot.em.model", "ro.product.device", "abort"):
        if need not in code:
            problems.append("the script has no model gate (%s is missing)" % need)
    for call in SHELL_FORBIDDEN:
        if call in code:
            problems.append("the script calls %s" % call[:-1])
    first_write = None
    first_check = None
    for num, line in enumerate(code.splitlines(), 1):
        for m in re.finditer(r"of=(/[^ \t\"']*)", line):
            target = m.group(1)
            if not target.startswith("/dev/block"):
                continue          # a backup file, not a device
            first_write = first_write or num
            if target not in ALLOWED_DD:
                problems.append("line %d writes to %s" % (num, target))
            elif not re.search(r"\|\|\s*(abort|exit)", line):
                problems.append("line %d writes %s without checking the result" % (num, target))
        if "check-super.sh" in line and first_check is None:
            first_check = num
    if first_write is None:
        problems.append("the script writes no partition")
    elif first_check is None:
        problems.append("check-super.sh is never called")
    elif first_check > first_write:
        problems.append("check-super.sh runs after the first write (line %d)" % first_write)
    if "E1002" not in code:
        problems.append("a failed size check does not abort the install")
    # Two installers exist: one writes the five partitions through
    # install-logical.sh, the other writes super.img itself (the restore
    # package). The rules follow the one in the zip.
    if "of=/dev/block/by-name/super" not in code:
        if "install-logical.sh" not in code:
            problems.append("the script writes no super and never runs install-logical.sh")
        elif ctx.entries.get("install-logical.sh") is None:
            problems.append("install-logical.sh is not in the zip")
        if "E1100" not in code:
            problems.append("the script does not abort when install-logical.sh refuses")
    if first_write is not None:
        after = [n for n, l in enumerate(code.splitlines(), 1)
                 if n > first_write and "sha256sum" in l]
        if not after:
            problems.append("no read-back after the write")
    for n in ("super.img", "check-super.sh", "images.sha256"):
        if ctx.entries.get(n) is None:
            problems.append("%s is not in the zip" % n)
    for n, part in (("boot.img", "/dev/block/by-name/boot"),
                    ("dtbo.img", "/dev/block/by-name/dtbo")):
        # Only a write target counts: the same path is also read for the backup.
        if ("of=" + part) in code and ctx.entries.get(n) is None:
            problems.append("%s is written by the script but missing from the zip" % n)
    if problems:
        rep.add("Z11", "FAIL", "; ".join(problems[:4]),
                "edit assets/update-binary: only super, boot and dtbo may be written, "
                "each write checked, and the size check before the first write")
        return
    wrote = "super" if "of=/dev/block/by-name/super" in code else "install-logical.sh"
    rep.add("Z11", "PASS", "shell installer: model gate, check-super.sh before the first write, "
            "%s writes the partitions, only super/boot/dtbo written, "
            "every write checked, read-back after the write" % wrote)
    if "boot" not in code or "dtbo" not in code:
        rep.add("Z11", "WARN", "the installer names no boot or dtbo write",
                "add the two writes, or explain why the package leaves them alone")


def check_installer(ctx, rep):
    info = ctx.entries.get("META-INF/com/google/android/updater-script")
    ub = ctx.entries.get("META-INF/com/google/android/update-binary")
    if info is None:
        return
    script = entry_head(ctx, "META-INF/com/google/android/updater-script", 256 * 1024).decode("utf-8", "replace")
    if ub is not None:
        head = entry_head(ctx, "META-INF/com/google/android/update-binary", 64)
        if head[:2] == b"#!" and "package_extract_file" not in script:
            check_installer_shell(ctx, rep)
            return
    clean = "\n".join(line.split("#", 1)[0] for line in script.splitlines())
    problems = []
    first_write = None
    for num, line in enumerate(clean.splitlines(), 1):
        for call in ("update_dynamic_partitions", "block_image_update", "map_partition",
                     "write_raw_image", "package_extract_dir", "format(", "erase", "sideload"):
            if call in line:
                problems.append("line %d calls %s" % (num, call))
        dest = re.search(r'package_extract_file\("([^"]*)"\s*,\s*"([^"]*)"', line)
        if dest:
            target = dest.group(2)
            # A file in /tmp is not a device: the first write is the first one
            # that names /dev/block.
            if target.startswith("/dev/block"):
                first_write = first_write or num
            if target.startswith("/tmp/") or target.startswith("/sdcard/") \
                    or target.startswith("/external_sd/") or target.startswith("/usb-otg/"):
                pass
            elif target == "/dev/block/by-name/super":
                if "install-logical.sh" in clean:
                    problems.append("line %d writes %s to super: this installer never writes the table"
                                    % (num, dest.group(1)))
            elif target not in ("/dev/block/by-name/boot", "/dev/block/by-name/dtbo"):
                problems.append("line %d writes %s to %s" % (num, dest.group(1), target))
            elif not (re.search(r"assert\s*\(", line) or "|| abort" in line):
                problems.append("line %d writes %s without checking the result" % (num, dest.group(1)))
        dd = re.search(r'of=(/dev/block/[^ "\')]*)', line)
        if dd and dd.group(1) not in ("/dev/block/by-name/super", "/dev/block/by-name/boot",
                                      "/dev/block/by-name/dtbo"):
            problems.append("line %d runs dd to %s" % (num, dd.group(1)))
    if problems:
        rep.add("Z11", "FAIL", "; ".join(problems[:4]),
                "edit assets/updater-script: only super, boot and dtbo may be written, each write checked")
        return
    if not all(k in clean for k in ("ro.boot.em.model", "ro.product.device", "abort")):
        problems.append("no model gate")
    if "install-logical.sh" not in clean:
        # The old installer: it writes super.img in one piece, after its own
        # size check. Kept so an old zip can still be audited.
        if "check-super.sh" not in clean:
            problems.append("check-super.sh is never called")
        elif first_write:
            call_line = next((n for n, l in enumerate(clean.splitlines(), 1)
                              if "check-super.sh" in l), 0)
            if call_line > first_write:
                problems.append("check-super.sh runs after the first write (line %d)" % first_write)
        if problems:
            rep.add("Z11", "FAIL", "; ".join(problems[:4]),
                    "edit assets/updater-script: the size check must run before the first write")
            return
        rep.add("Z11", "PASS", "old installer: model gate, super size check before the first write, "
                "only super/boot/dtbo written, every write checked")
        return
    il = ctx.entries.get("install-logical.sh")
    call_line = next((n for n, l in enumerate(clean.splitlines(), 1)
                      if "install-logical.sh" in l and "run_program" in l), 0)
    if il is None:
        problems.append("install-logical.sh is not in the zip")
    elif not call_line:
        problems.append("install-logical.sh is never run")
    else:
        if first_write and call_line > first_write:
            problems.append("the logical install runs after a direct write (line %d)" % first_write)
        body = entry_head(ctx, "install-logical.sh", 256 * 1024).decode("utf-8", "replace")
        # The comments say what the script refuses; only the code counts.
        code = "\n".join(line.split("#", 1)[0] for line in body.splitlines())
        if "/dev/block/mapper/" not in code:
            problems.append("install-logical.sh never writes through /dev/block/mapper")
        # The installer has two branches: super.img written to by-name/super
        # (code 42 to 46) and the five images written through the mapper (code
        # 30 to 41). It must still never run lpmake and never touch vbmeta.
        for pat in ("lpmake", "vbmeta"):
            if pat in code:
                problems.append("install-logical.sh names %s" % pat)
        for code in ("die 37", "die 40", "die 41", "die 44", "die 45", "die 46"):
            if code not in body:
                problems.append("install-logical.sh has no %s" % code)
        for part in ("system", "system_ext", "product", "vendor", "odm"):
            if part not in body:
                problems.append("install-logical.sh does not name %s" % part)
    if problems:
        rep.add("Z11", "FAIL", "; ".join(problems),
                "the size check must run before the first write, and the model must be checked first")
        return
    backup = "if=/dev/block/by-name/boot" in clean
    rep.add("Z11", "PASS", "model gate, super.img and the five-image fallback both checked "
            "before the first write, every write read back"
            + ("" if backup else "; no boot backup"))
    if not backup:
        rep.add("Z11", "WARN", "the installer does not back up boot before the first write",
                "keep the dd of /dev/block/by-name/boot before package_extract_file")


def check_manifests(ctx, rep):
    flash = ctx.entries.get("FLASH-INFO.txt")
    sums = ctx.entries.get("images.sha256")
    if flash is None and sums is None:
        rep.add("Z12", "WARN", "no FLASH-INFO.txt and no images.sha256", "the build must write both")
        return
    problems = []
    if flash is not None:
        text = entry_head(ctx, "FLASH-INFO.txt", 64 * 1024).decode("utf-8", "replace")
        has_super = "super.img" in ctx.entries
        for name, size in re.findall(
                r"\b(system_ext|system|product|vendor|odm|super|boot|dtbo)\b.*?(\d+)\s+bytes",
                text):
            info = ctx.entries.get(name + ".img")
            if info is None and has_super and name in (
                    "system", "system_ext", "product", "vendor", "odm"):
                # These five are partitions inside super.img, not files of the
                # zip. FLASH-INFO.txt lists their sizes as information.
                continue
            if info is None or int(size) != info.file_size:
                problems.append("FLASH-INFO.txt says %s is %s bytes, the zip holds %s"
                                % (name, size, info.file_size if info else "no such file"))
    if sums is not None:
        text = entry_head(ctx, "images.sha256", 64 * 1024).decode("utf-8", "replace")
        for line in text.splitlines():
            cols = line.split()
            if len(cols) < 3:
                continue
            info = ctx.entries.get(cols[2])
            if info is not None and cols[1].isdigit() and int(cols[1]) != info.file_size:
                problems.append("images.sha256 says %s is %s bytes, the zip holds %d"
                                % (cols[2], cols[1], info.file_size))
            if info is None and cols[2] in ("boot.img", "dtbo.img", "super.img"):
                problems.append("images.sha256 lists %s, the zip does not hold it" % cols[2])
    if problems:
        rep.add("Z12", "FAIL", "; ".join(problems[:3]),
                "regenerate images.sha256 and FLASH-INFO.txt from the images that go into the zip")
        return
    rep.add("Z12", "PASS", "the two manifests agree with the files in the zip")


# ------------------------------------------------------------------- scan
PROBES = [
    # name, region, regex, max values
    ("vendor_sdk", "vendor", rb"ro\.vendor\.build\.version\.sdk=(\d+)", 4),
    ("vendor_release", "vendor", rb"ro\.vendor\.build\.version\.release=([0-9][0-9.]*)", 4),
    ("vendor_fingerprint", "vendor", rb"ro\.vendor\.build\.fingerprint=([^\x00\s]+)", 2),
    ("vendor_api_level", "vendor", rb"ro\.vendor\.api_level=(\d+)", 4),
    ("vintf_level", "vendor", rb"target-level=\"(\d+)\"", 8),
    ("system_sdk", "system", rb"ro\.build\.version\.sdk=(\d+)", 4),
    ("system_model", "system", rb"ro\.product\.model=([^\x00\s]+)", 4),
    ("vivo_algo", "system", rb"Vivo3rdAlgoService", 1),
    ("fsmgr_lib", "system", rb"libfs_mgr\.so", 1),
    ("fsmgr_binder", "system", rb"libfs_mgr_binder\.so", 1),
    ("dsp_jar", "system", rb"services\.jar", 1),
    ("apn_fr", "product", rb"mcc=\"208\"", 1),
    ("apn_file", "product", rb"apns-conf\.xml", 1),
    ("gcam", "product", rb"gcam-first-boot\.rc", 1),
    ("fod", "product", rb"originos-fod\.rc", 1),
    ("display_svc", "product", rb"originos-display\.rc", 1),
    ("radio_hal", "vendor", rb"vendor\.samsung\.hardware\.radio", 1),
    ("ril_bin", "vendor", rb"libsec-ril\.so", 1),
]


def scan_super(ctx, hashes_wanted, prefixes=None):
    """One pass over super.img: partition hashes and text probes.

    prefixes maps a partition name to the size of the image it holds. A
    partition of the table is rounded up to 1 MiB, so a factory image of
    1 072 431 104 bytes sits in 1 072 693 248 bytes of partition, then zeros.
    The hash of the image part, and the fact that the rest is zeros, are taken
    here, in the same pass.
    """
    if not ctx.lp.parts:
        return {}
    # A partition made only of zero extents points at no byte of the image:
    # hashing it would read the wrong bytes, so it is left out of the scan.
    regions = {name: (p["start"], p["size"]) for name, p in ctx.lp.parts.items()
               if not p.get("zero")}
    if not regions:
        # Every partition is a zero extent (the restore package): the image holds
        # no partition data, so there is nothing to scan.
        return {"probes": {}, "hashes": {}, "prefix_hashes": {}, "prefix_zero": {},
                "regions": set()}
    prefixes = {n: s for n, s in (prefixes or {}).items()
                if n in regions and 0 < s <= regions[n][1]}
    pre_hashers = {n: hashlib.sha256() for n in prefixes}
    pre_zero = {n: True for n in prefixes}
    end = max(s + n for s, n in regions.values())
    probes = [(name, regions[reg], re.compile(rx), cap) for name, reg, rx, cap in PROBES
              if reg in regions]
    found = {}
    hashers = {}
    for part in hashes_wanted:
        if part in regions:
            hashers[part] = hashlib.sha256()
    tail = b""
    pos = 0
    info = ctx.entries["super.img"]
    total = info.file_size
    if end > total:
        end = total
    with ctx.zf.open(info) as fh:
        while pos < end:
            chunk_start = pos
            chunk = fh.read(SCAN_CHUNK)
            if not chunk:
                break
            block = tail + chunk
            base = chunk_start - len(tail)
            for name, (start, size), rx, cap in probes:
                if base + len(block) <= start or base >= start + size:
                    continue
                entry = found.setdefault(name, {"values": set(), "hits": 0})
                for match in rx.finditer(block):
                    if entry["hits"] >= 2000:
                        break
                    entry["hits"] += 1
                    if match.groups():
                        if len(entry["values"]) < cap:
                            entry["values"].add(match.group(1).decode("ascii", "replace"))
            for part, hasher in hashers.items():
                start, size = regions[part]
                # hash the bytes of this chunk only: no overlap, no double count
                a = max(start, chunk_start)
                b = min(start + size, chunk_start + len(chunk))
                if a < b:
                    hasher.update(chunk[a - chunk_start:b - chunk_start])
            for part, ph in pre_hashers.items():
                start, size = regions[part]
                lim = start + prefixes[part]
                a = max(start, chunk_start)
                b = min(lim, chunk_start + len(chunk))
                if a < b:
                    ph.update(chunk[a - chunk_start:b - chunk_start])
                za = max(lim, chunk_start)
                zb = min(start + size, chunk_start + len(chunk))
                if za < zb and pre_zero[part]:
                    if chunk[za - chunk_start:zb - chunk_start].strip(b"\0"):
                        pre_zero[part] = False
            tail = block[-OVERLAP:]
            pos += len(chunk)
            if pos % (1024 * MIB) < SCAN_CHUNK:
                sys.stderr.write("  scan %s / %s\r" % (human(pos), human(end)))
                sys.stderr.flush()
    sys.stderr.write("  scan %s / %s\n" % (human(min(pos, end)), human(end)))
    result = {"probes": found, "hashes": {p: h.hexdigest() for p, h in hashers.items()},
              "prefix_hashes": {p: h.hexdigest() for p, h in pre_hashers.items()},
              "prefix_zero": dict(pre_zero),
              "regions": set(regions) if pos >= end else {p for p, (s, n) in regions.items() if s + n <= pos}}
    return result


STOCK_CONF = os.path.join(HERE, "stock-images.conf")


def load_stock(path=STOCK_CONF):
    """[(name, bytes, sha256)] from stock-images.conf, empty when absent."""
    want = []
    try:
        with open(path, encoding="utf-8") as fh:
            for line in fh:
                line = line.split("#", 1)[0].strip()
                if not line:
                    continue
                cols = line.split()
                if len(cols) != 3 or not cols[1].isdigit():
                    continue
                want.append((cols[0], int(cols[1]), cols[2]))
    except OSError:
        return []
    return want


def check_stock_images(ctx, rep):
    """C13: vendor and odm are the factory images of the x1s, unchanged.

    The port that boots (the S20+ reference) keeps the factory Samsung Android
    11 vendor and odm. docs/STOCK-VENDOR-X1S.md 2 measures ours: same profile,
    and these two sha256 are the identity of the images. A vendor from another
    ROM is the failure this control names.
    """
    want = load_stock(getattr(ctx, "stock", STOCK_CONF) or STOCK_CONF)
    if not want:
        rep.add("C13", "WARN", "no stock-images.conf: the factory images are not named",
                "restore tools/preflight/stock-images.conf")
        return
    # A restore package holds no vendor or odm content: their extents are
    # zeros. There is nothing to compare with the factory image, and saying so
    # is the honest answer.
    zero_parts = [n for n, _, _ in want if ctx.lp and ctx.lp.parts.get(n, {}).get("zero")]
    if zero_parts and len(zero_parts) == len(want):
        rep.add("C13", "WARN",
                "vendor and odm hold no data in this package: their extents are zeros",
                "this control compares a ROM package; a restore package carries no "
                "vendor or odm content")
        return
    done = (ctx.scan or {}).get("hashes", {})
    covered = (ctx.scan or {}).get("regions", set())
    if [n for n, _, _ in want if n not in covered]:
        rep.add("C13", "WARN", "non prouvé: the scan did not read every partition",
                "run without --no-scan")
        return
    # A partition of the table is rounded up to 1 MiB: the factory image sits at
    # its start, then zeros. The scan took the hash of the image part alone and
    # checked that the rest is zeros, so the padded partition is accepted when
    # those two measurements agree. Nothing is skipped: a different byte in the
    # image part, or one non-zero byte after it, still fails here.
    pre = (ctx.scan or {}).get("prefix_hashes", {})
    zeros = (ctx.scan or {}).get("prefix_zero", {})
    bad = []
    padded = []
    for name, size, sha in want:
        got = done.get(name)
        if got is None:
            bad.append("%s.img is not in images.sha256" % name)
        elif got == sha:
            continue
        elif pre.get(name) == sha and zeros.get(name):
            padded.append("%s: the factory image is the first %d bytes, the rest of the partition is zeros"
                          % (name, size))
        else:
            why = ""
            if name in pre and pre.get(name) != sha:
                why = ", and its first %d bytes are not the factory image either" % size
            elif name in zeros and not zeros.get(name):
                why = ", and the partition holds non-zero bytes after the factory image"
            bad.append("%s.img is not the factory image (sha256 %s..., factory %s...%s)"
                       % (name, got[:16], sha[:16], why))
    if bad:
        rep.add("C13", "FAIL", "; ".join(bad),
                "take vendor.img and odm.img from the base-v1.0.0 zip, unchanged: "
                "ci/build15.sh checks both sha256 before packing (docs/STOCK-VENDOR-X1S.md 2)")
        return
    msg = ("vendor and odm are the factory x1s images: " +
           ", ".join("%s %d bytes %s..." % (n, z, h[:12]) for n, z, h in want))
    if padded:
        msg += "; " + "; ".join(padded)
    rep.add("C13", "PASS", msg)


MAPPING = (("30.0.cil", "006abf977df336c7f53cce48d1a9fa076f8b73bb2e29334828132cc7732b58fd"),
           ("30.0.compat.cil", "b4801a3a99cfa52c22f557eb4ee5814d49eb1a1e0a568933ca9e6910f0960b77"))
MAPPING_REL = "etc/selinux/mapping"
APEX_NAME = "com.android.vndk.v30.apex"
APEX_SHA = "af0c5575e50d067e46bf40a732dc27abbed87c57728d761d08e0c8e9bc6eb97b"
APEX_BYTES = 114761728
APEX_REL = "apex/" + APEX_NAME


def file_sha(path):
    h = hashlib.sha256()
    with open(path, "rb") as fh:
        for chunk in iter(lambda: fh.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def image_sha(img, rel, size=0):
    """(sha256 or "", notes) of one file inside a packed EROFS image.

    The readers, in order: a read-only loop mount, then erofsfuse, then a
    fsck.erofs whole-image extraction. fsck.erofs 1.8.1 has no --path option
    (it exits with an error before writing anything), so it is not called that
    way. The notes say what happened, for the control message.
    """
    notes = []
    name = os.path.basename(rel)

    def resolve(root, path):
        for _ in range(8):
            if not os.path.islink(path):
                return path
            tgt = os.readlink(path)
            if tgt.startswith("/"):
                path = os.path.join(root, tgt.lstrip("/"))
            else:
                path = os.path.normpath(os.path.join(os.path.dirname(path), tgt))
        return ""

    def take_tree(root):
        for pre in ("", "system"):
            cand = resolve(root, os.path.join(root, pre, rel))
            if cand and os.path.isfile(cand):
                return file_sha(cand)
        return ""

    def take_walk(root):
        for base, _, files in os.walk(root):
            if name in files:
                cand = resolve(root, os.path.join(base, name))
                if cand and os.path.isfile(cand):
                    return file_sha(cand)
        return ""

    # 1. read-only loop mount
    mnt = tempfile.mkdtemp(prefix="preflight-mnt-")
    mounted = False
    try:
        r = subprocess.run(["sudo", "mount", "-o", "loop,ro", img, mnt],
                           capture_output=True, text=True, timeout=600)
        mounted = r.returncode == 0
        if mounted:
            sha = take_tree(mnt)
            if sha:
                notes.append("read after a loop mount")
                return sha, notes
            notes.append("loop mount of %s: %s is absent" % (name, rel))
        else:
            notes.append("mount: %s" % (r.stderr or r.stdout).strip()[:160])
    except (OSError, subprocess.SubprocessError) as exc:
        notes.append("mount: %s" % exc)
    finally:
        if mounted:
            subprocess.run(["sudo", "umount", mnt], capture_output=True, timeout=600)
        shutil.rmtree(mnt, ignore_errors=True)

    # 2. erofsfuse, no root and no kernel EROFS driver
    tool = shutil.which("erofsfuse")
    if tool:
        mnt = tempfile.mkdtemp(prefix="preflight-fuse-")
        proc = None
        try:
            proc = subprocess.Popen([tool, img, mnt], stdout=subprocess.DEVNULL,
                                    stderr=subprocess.PIPE, text=True)
            for _ in range(120):
                if proc.poll() is not None:
                    break
                if os.path.isdir(os.path.join(mnt, "etc")) or os.path.isdir(os.path.join(mnt, "system")):
                    break
                time.sleep(0.5)
            sha = take_tree(mnt) if proc.poll() is None else ""
            if sha:
                notes.append("read with erofsfuse")
                return sha, notes
            err = ""
            if proc.poll() is not None and proc.stderr:
                err = proc.stderr.read().strip().replace("\n", " ")[:120]
            notes.append("erofsfuse: %s" % (err or "%s not found" % rel))
        except (OSError, subprocess.SubprocessError) as exc:
            notes.append("erofsfuse: %s" % exc)
        finally:
            if proc and proc.poll() is None:
                proc.terminate()
                try:
                    proc.wait(timeout=10)
                except subprocess.SubprocessError:
                    proc.kill()
            for fu in ("fusermount3", "fusermount"):
                if shutil.which(fu):
                    subprocess.run([fu, "-u", mnt], capture_output=True, timeout=60)
                    break
            subprocess.run(["sudo", "umount", mnt], capture_output=True, timeout=60)
            shutil.rmtree(mnt, ignore_errors=True)

    # 3. fsck.erofs whole-image extraction (1.8.1 has no single-path option)
    tool = shutil.which("fsck.erofs")
    if tool:
        tmp = tempfile.mkdtemp(prefix="preflight-img-")
        try:
            p = subprocess.run(
                [tool, "-d", "2", "--force", "--extract=%s" % tmp, img],
                capture_output=True, text=True, timeout=1800)
            sha = take_walk(tmp)
            if sha:
                notes.append("read after fsck.erofs extraction")
                return sha, notes
            said = (p.stderr or p.stdout).strip().replace("\n", " ")[:160]
            notes.append("fsck.erofs --extract: exit %d %s" % (p.returncode, said))
        except (OSError, subprocess.SubprocessError) as exc:
            notes.append("fsck.erofs: %s" % exc)
        finally:
            shutil.rmtree(tmp, ignore_errors=True)
    else:
        notes.append("fsck.erofs is not installed")
    return "", notes


def _system_image(ctx):
    if ctx.zip and os.path.isfile(ctx.zip):
        cand = os.path.join(os.path.dirname(os.path.abspath(ctx.zip)), "system.img")
        if os.path.isfile(cand):
            return cand
    return ""


def check_mapping(ctx, rep):
    """C14: the two 30.0 mapping files are in the packed system, sha for sha.

    The init of the vivo system opens /system/etc/selinux/mapping/30.0.cil
    because the factory vendor declares 30.0, and the vivo system has none
    (hw/sepolicy/mapping/README.md). The tree is not the proof: mkfs.erofs
    reads the tree, the zip carries the image. So this control reads the image.
    """
    img = _system_image(ctx)
    why = ""
    got = {}
    if img:
        notes_all = []
        for name, _ in MAPPING:
            got[name], notes = image_sha(img, MAPPING_REL + "/" + name)
            notes_all += notes
        why = "; ".join(notes_all)
        readable = any(got.values()) or any("absent" in n for n in notes_all)
        wrong = ["%s in the image has sha256 %s..., want %s..."
                 % (name, got[name][:12], sha[:12])
                 for name, sha in MAPPING if got.get(name) and got[name] != sha]
        missing = [name for name, _ in MAPPING if not got.get(name)]
        if not missing and not wrong:
            rep.add("C14", "PASS", "system/etc/selinux/mapping/30.0.cil and "
                    "30.0.compat.cil are in the packed system image, sha256 for sha256")
            return
        if wrong:
            rep.add("C14", "FAIL", "; ".join(wrong),
                    "bash ci/mapping.sh, then repack the system image")
            return
        if readable:
            rep.add("C14", "FAIL", "%s is not in %s (%s)" % (", ".join(missing),
                    os.path.basename(img), why[:300]),
                    "bash ci/mapping.sh must run before the images are packed: it installs "
                    "hw/sepolicy/mapping/ into the system tree (docs/PREFLIGHT.md)")
            return

    base = ""
    if ctx.tree:
        for cand in (os.path.join(ctx.tree, "system", MAPPING_REL),
                     os.path.join(ctx.tree, "system", "system", MAPPING_REL),
                     os.path.join(ctx.tree, MAPPING_REL)):
            if os.path.isdir(cand):
                base = cand
                break
    if not base:
        rep.add("C14", "WARN", "non prouvé: " + (why or "no packed system image beside the zip")
                + ", and no " + MAPPING_REL + " in the tree",
                "run the build, or pass --tree <extracted ROM>")
        return
    bad = []
    for name, sha in MAPPING:
        p = os.path.join(base, name)
        if not os.path.isfile(p):
            bad.append("%s is not in %s" % (name, base))
        elif file_sha(p) != sha:
            bad.append("%s in the tree has sha256 %s..., want %s..."
                       % (name, file_sha(p)[:12], sha[:12]))
    if bad:
        rep.add("C14", "FAIL", "; ".join(bad),
                "bash ci/mapping.sh, then repack the system image")
    else:
        rep.add("C14", "WARN", "non prouvé: " + (why or "no packed system image was read")
                + "; the tree carries both mapping files",
                "the image is the proof: keep system.img beside the zip")


def check_vndk(ctx, rep):
    """C15: the VNDK 30 apex is in the packed system, sha for sha.

    The factory vendor is an Android 11 vendor: its HALs link against VNDK 30.
    The vivo system has no com.android.vndk.* apex, so those HALs do not load
    and the screen stays black (docs/VNDK-APEX.md). The reference port carries
    the apex in its system image; this control proves ours does too, from the
    image itself, not from the tree.
    """
    img = _system_image(ctx)
    if img:
        got, notes = image_sha(img, APEX_REL, APEX_BYTES)
        why = "; ".join(notes)
        if got:
            if got == APEX_SHA:
                rep.add("C15", "PASS", "system/apex/%s is in the packed system image, "
                        "sha256 %s" % (APEX_NAME, got[:16] + "..."))
            else:
                rep.add("C15", "FAIL", "%s in the image has sha256 %s..., want %s..."
                        % (APEX_NAME, got[:12], APEX_SHA[:12]),
                        "bash ci/vndk.sh, then repack the system image")
            return
        if "absent" in (why or ""):
            rep.add("C15", "FAIL", "system/apex/%s is not in %s (%s)" % (APEX_NAME,
                    os.path.basename(img), why[:300]),
                    "bash ci/vndk.sh must run before ci/build9.sh: without the apex "
                    "the vendor HALs do not load and the screen stays black")
            return

    base = ""
    if ctx.tree:
        for cand in (os.path.join(ctx.tree, "system", "apex"),
                     os.path.join(ctx.tree, "system", "system", "apex"),
                     os.path.join(ctx.tree, "apex")):
            if os.path.isdir(cand):
                base = cand
                break
    p = os.path.join(base, APEX_NAME) if base else ""
    if p and os.path.isfile(p):
        sha = file_sha(p)
        if sha == APEX_SHA:
            rep.add("C15", "WARN", "non prouvé: the packed image was not read; the tree carries "
                    "%s, sha256 %s..." % (APEX_NAME, sha[:12]),
                    "the image is the proof: keep system.img beside the zip")
        else:
            rep.add("C15", "FAIL", "%s in the tree has sha256 %s..., want %s..."
                    % (APEX_NAME, sha[:12], APEX_SHA[:12]), "bash ci/vndk.sh")
    else:
        rep.add("C15", "WARN", "non prouvé: the packed image was not read and the tree has no "
                "%s" % APEX_NAME, "run the build")


def check_content_from_scan(ctx, rep):
    """Decide the content controls from the one-pass scan or from a vendor.img."""
    scan = ctx.scan or {}
    probes = scan.get("probes", {})
    covered = scan.get("regions", set())

    def values(name):
        return sorted(probes.get(name, {}).get("values", []))

    def hits(name):
        return probes.get(name, {}).get("hits", 0)

    def unread(*cids):
        where = ", ".join(sorted(covered)) if covered else "none"
        for cid in cids:
            rep.add(cid, "WARN", "non prouvé: partitions read: %s" % where,
                    "run without --no-scan, or pass --tree <extracted ROM>")

    if "vendor" not in covered:
        unread("C13")
    else:
        check_stock_images(ctx, rep)

    if "system" not in covered:
        unread("C04", "C06")
    else:
        if hits("fsmgr_binder") and hits("fsmgr_lib"):
            rep.add("C04", "WARN",
                    "libfs_mgr.so and libfs_mgr_binder.so are in the system, but the image cannot say "
                    "which build they are",
                    "run with --tree <extracted ROM>: the files are then compared as ELF")
        else:
            rep.add("C04", "FAIL", "libfs_mgr.so or libfs_mgr_binder.so is not in the system image",
                    "apply hw/boot/01-boot-triplet.sh to the tree before packing the image")
        if hits("vivo_algo"):
            rep.add("C06", "FAIL", "Vivo3rdAlgoService is still in the system image",
                    "bash hw/boot/02-vivo-services.sh --tree <tree> --apply, then repack the image")
        else:
            rep.add("C06", "PASS", "Vivo3rdAlgoService is not in the system image")

    for cid, jar, what in (("C07", "services.jar", "LogicalDisplayMapper.updateLogicalDisplaysLocked"),
                           ("C08", "framework.jar", "PrebakedSegment.getEffectId")):
        rep.add(cid, "WARN",
                "non prouvé: %s is in the image but the image cannot show whether %s is patched"
                % (jar, what),
                "run with --tree <extracted ROM>: hw/boot/verify-boot-kit.sh reads the DEX there")

    feature = [("C09", "fod", "originos-fod.rc", "product/bin/originos-fod.sh"),
               ("C10", "display_svc", "originos-display.rc", "product/bin/originos-display.sh"),
               ("C11", "gcam", "gcam-first-boot.rc", "product/app/GCam"),
               ("C12", "apn_file", "apns-conf.xml", "product/etc/apns-conf.xml")]
    if "product" not in covered:
        unread(*[cid for cid, _, _, _ in feature])
    else:
        for cid, key, what, path in feature:
            if hits(key):
                rep.add(cid, "PASS", "%s is in the product image" % what)
            else:
                rep.add(cid, "WARN", "%s not found in the product image" % what,
                        "install the files of the feature, then repack: %s" % path)


# --------------------------------------------------------------- tree mode
def read_text(path):
    with open(path, "rb") as fh:
        return fh.read().decode("utf-8", "replace")


def check_tree(ctx, rep):
    tree = ctx.tree
    system = os.path.join(tree, "system")
    vendor = os.path.join(tree, "vendor")
    product = os.path.join(tree, "product")
    found = {"C04": 0, "C06": 0, "C07": 0, "C08": 0,
             "C09": 0, "C10": 0, "C11": 0, "C12": 0}

    # C04 / C05 - the boot trio
    trio = ["system/bin/init", "system/lib64/libfs_mgr.so", "system/lib64/libfs_mgr_binder.so"]
    absent = [p for p in trio if not os.path.isfile(os.path.join(tree, p))]
    if absent:
        rep.add("C04", "FAIL", "missing from the tree: %s" % ", ".join(absent),
                "bash hw/boot/01-boot-triplet.sh --tree %s --apply" % tree)
    else:
        rep.add("C04", "PASS", "init, libfs_mgr.so and libfs_mgr_binder.so are in the tree")
        found["C04"] = 1
        check_trio(ctx, rep, tree)

    # C06 - vivo services
    left = [p for p in ("system/system/app/Vivo3rdAlgoService", "system/app/Vivo3rdAlgoService")
            if os.path.exists(os.path.join(tree, p))]
    if left:
        rep.add("C06", "FAIL", "%s is still in the tree" % left[0],
                "bash hw/boot/02-vivo-services.sh --tree %s --apply" % tree)
    else:
        rep.add("C06", "PASS", "Vivo3rdAlgoService is absent from the tree")
        found["C06"] = 1

    # C07 / C08 - the patched jars, through the existing verifier
    check_jars(ctx, rep, tree, found)

    # C09..C12 - the feature files
    features = [
        ("C09", ["product/bin/originos-fod.sh", "product/etc/init/originos-fod.rc"],
         "hw/fingerprint/coloros-fod/install-product.sh <tree> --apply"),
        ("C10", ["product/bin/originos-display.sh", "product/etc/init/originos-display.rc"],
         "sh hw/display/force/install.sh <tree> --apply"),
        ("C11", ["product/bin/gcam-first-boot.sh", "product/etc/init/gcam-first-boot.rc",
                 "product/etc/gcam/LMC8.4_R15_S20.xml"],
         "bash hw/camera/gcam/install.sh --product <tree>/product"),
        ("C12", ["product/etc/apns-conf.xml"],
         "bash hw/network/apns/build-apns-conf.sh --base <tree>/product/etc/apns-conf.xml --apply"),
    ]
    for cid, paths, fix in features:
        gone = [p for p in paths if not os.path.exists(os.path.join(tree, p))]
        if gone:
            rep.add(cid, "WARN", "missing: %s" % ", ".join(gone), fix)
        else:
            rep.add(cid, "PASS", "%s in place" % ", ".join(os.path.basename(p) for p in paths))
            found[cid] = 1

    # C12 also needs the vendor radio HAL files
    if os.path.isdir(vendor):
        if os.path.isfile(os.path.join(vendor, "bin", "hw", "rild")) or \
           os.path.isfile(os.path.join(vendor, "bin", "rild")):
            pass
        else:
            rep.add("C12", "WARN", "no rild in the vendor image: the radio cannot start",
                    "use a vendor image that holds the Samsung radio binaries (docs/NETWORK.md)")
    return found


def check_trio(ctx, rep, tree):
    try:
        def rd(args):
            out = subprocess.run(["readelf"] + args, capture_output=True, text=True, timeout=120)
            return out.stdout
        init = os.path.join(tree, "system", "bin", "init")
        lib = os.path.join(tree, "system", "lib64", "libfs_mgr.so")
        for path in (init, lib):
            with open(path, "rb") as fh:
                if fh.read(4) != b"\x7fELF":
                    rep.add("C05", "FAIL", "%s is not an ELF file" % os.path.basename(path),
                            "the trio must come from a tree that builds for x1s")
                    return
        with open(init, "rb") as fh:
            head = fh.read(20)
        if head[4] != 2:
            rep.add("C05", "FAIL", "init is not 64-bit", "use the 64-bit trio of the x1s base")
            return
        needed = re.findall(r"\(NEEDED\)\s+Shared library: \[([^\]]+)\]", rd(["-d", lib]))
        soname = re.findall(r"\(SONAME\)\s+Library soname: \[([^\]]+)\]", rd(["-d", lib]))
        if soname and soname[0] != "libfs_mgr.so":
            rep.add("C05", "FAIL", "libfs_mgr.so has SONAME %s" % soname[0],
                    "use the libfs_mgr.so that goes with this init")
            return
        und = set()
        for line in rd(["--dyn-syms", "-W", init]).splitlines():
            cols = line.split()
            if len(cols) >= 8 and cols[6] == "UND":
                und.add(cols[7].split("@")[0])
        exported = set()
        for line in rd(["--dyn-syms", "-W", lib]).splitlines():
            cols = line.split()
            if len(cols) >= 8 and cols[6] != "UND":
                exported.add(cols[7].split("@")[0])
        missing = sorted(s for s in und - exported if re.search(r"fs_mgr|Fstab|Fbe", s))
        if missing:
            rep.add("C05", "FAIL",
                    "init asks libfs_mgr.so for %d symbol(s) it does not export, e.g. %s"
                    % (len(missing), ", ".join(missing[:3])),
                    "use the init/libfs_mgr pair of one build; docs/BOOT-PATCHES.md 4.3 gives the comm command")
            return
        libdirs = [os.path.join(tree, "system", "lib64"), os.path.join(tree, "vendor", "lib64")]
        absent = [n for n in needed if not any(os.path.isfile(os.path.join(d, n)) for d in libdirs)]
        if absent:
            rep.add("C05", "WARN", "libfs_mgr.so needs %s, not found in system/lib64 or vendor/lib64"
                    % ", ".join(absent[:3]), "check that the library is in the image")
            return
        rep.add("C05", "PASS", "init and libfs_mgr.so fit: ELF64, SONAME, %d symbols, %d libraries"
                % (len(exported & und), len(needed)))
    except FileNotFoundError:
        rep.add("C05", "WARN", "readelf is not installed: the trio was not compared",
                "install binutils (apt install binutils) to check the symbols")
    except subprocess.TimeoutExpired:
        rep.add("C05", "WARN", "readelf timed out", "run the command of docs/BOOT-PATCHES.md 4.3 by hand")


def check_jars(ctx, rep, tree, found):
    state = os.path.join(tree, ".boot-kit", "applied.tsv")
    verifier = os.path.join(ROOT, "hw", "boot", "verify-boot-kit.sh")
    if not os.path.isfile(state):
        for cid, jar in (("C07", "services.jar"), ("C08", "framework.jar")):
            present = os.path.isfile(os.path.join(tree, "system", "framework", jar))
            rep.add(cid, "WARN",
                    "%s %s, but %s/.boot-kit/applied.tsv does not exist, so the patch is not recorded"
                    % (jar, "is in the tree" if present else "is missing", tree),
                    "apply hw/boot/03-framework-smali.sh --tree %s --apply (it writes the state)" % tree)
        return
    if not os.path.isfile(verifier):
        rep.add("C07", "WARN", "hw/boot/verify-boot-kit.sh is missing", "restore it from git")
        rep.add("C08", "WARN", "hw/boot/verify-boot-kit.sh is missing", "restore it from git")
        return
    out = subprocess.run(["bash", verifier, "--tree", tree], capture_output=True, text=True, timeout=900)
    lines = out.stdout.splitlines()
    for cid, target, jar in (("C07", "display:", "services.jar"), ("C08", "vibration:", "framework.jar")):
        rows = [l for l in lines if target in l]
        if any(l.startswith("PASS") for l in rows):
            rep.add(cid, "PASS", "%s: %s" % (jar, rows[0].split("PASS", 1)[1].strip()))
            found[cid] = 1
        elif any(l.startswith("FAIL") for l in rows):
            rep.add(cid, "FAIL", "%s: %s" % (jar, rows[0].split("FAIL", 1)[1].strip()),
                    "bash hw/boot/03-framework-smali.sh --tree %s --target %s --apply"
                    % (tree, "display" if cid == "C07" else "vibration"))
        else:
            rep.add(cid, "WARN", "%s: verify-boot-kit.sh could not read the DEX" % jar,
                    "install baksmali and java, then run: bash hw/boot/verify-boot-kit.sh --tree %s" % tree)


# ------------------------------------------------------------------- main
def main():
    parser = argparse.ArgumentParser(add_help=False)
    parser.add_argument("zip", nargs="?")
    parser.add_argument("--part", action="append", default=[])
    parser.add_argument("--tree", default="")
    parser.add_argument("--device", default="S20")
    parser.add_argument("--conf", default=DEFAULT_CONF)
    parser.add_argument("--no-scan", action="store_true")
    parser.add_argument("--stock", default=STOCK_CONF,
                        help="the factory sha256 of vendor and odm (C13)")
    parser.add_argument("--min-fcm", type=int, default=7)
    parser.add_argument("--min-vendor-sdk", type=int, default=33)
    parser.add_argument("--list", action="store_true")
    parser.add_argument("-h", "--help", action="store_true")
    args = parser.parse_args()

    table, order = load_checks()
    if args.list:
        print("PREFLIGHT CONTROLS (%s)" % os.path.relpath(CHECKS, ROOT))
        for cid in order:
            c = table[cid]
            print("%-4s %-4s %-68s %s" % (cid, "oui" if c["blocking"] else "non", c["what"], c["source"]))
        return 0
    if args.help:
        print(__doc__.strip())
        return 0
    if not args.zip and not args.part:
        sys.stderr.write("preflight: give a zip, or --part URL for each part of a split zip\n")
        return 2
    if args.zip and args.part:
        sys.stderr.write("preflight: give either a zip or --part URLs, not both\n")
        return 2

    ctx = Context()
    ctx.device = args.device
    ctx.conf = parse_device_conf(args.conf, args.device)
    ctx.tree = args.tree
    ctx.stock = args.stock
    ctx.min_fcm = args.min_fcm
    ctx.min_sdk = args.min_vendor_sdk
    rep = Report(table)

    if args.part:
        ctx.zip = " ".join(args.part)
        ctx.source = RemoteParts(args.part)
    else:
        ctx.zip = args.zip
        if not os.path.isfile(ctx.zip):
            sys.stderr.write("preflight: no such file: %s\n" % ctx.zip)
            return 2
        ctx.source = open(ctx.zip, "rb")

    print("PREFLIGHT  %s" % ctx.zip)
    print("device %s: super %s, boot %s, dtbo %s, minimum vendor SDK %d, minimum FCM %d"
          % (ctx.device, human(ctx.conf["super"]), human(ctx.conf["boot"]),
             human(ctx.conf["dtbo"]), ctx.min_sdk, ctx.min_fcm))
    if args.part:
        print("source: %d part(s) read by HTTP ranges, %s; nothing is written to disk"
              % (len(args.part), human(ctx.source.total)))
    print("")

    if not check_zip_header(ctx, rep):
        rep.print()
        return finish(rep)
    check_entries(ctx, rep)
    check_super_size(ctx, rep)
    check_super_shape(ctx, rep)
    check_super_metadata(ctx, rep)
    check_boot(ctx, rep)
    check_dtbo(ctx, rep)
    check_installer(ctx, rep)
    check_manifests(ctx, rep)
    check_mapping(ctx, rep)
    check_vndk(ctx, rep)

    if not args.no_scan and ctx.lp.parts:
        wanted = []
        sums = entry_head(ctx, "images.sha256", 64 * 1024).decode("utf-8", "replace")
        for line in sums.splitlines():
            cols = line.split()
            if len(cols) >= 3 and cols[2].endswith(".img"):
                part = cols[2][:-4]
                if part in REQUIRED_PARTS:
                    wanted.append(part)
        if not wanted:
            wanted = list(REQUIRED_PARTS)
        print("scan of super.img: one pass, %s" % human(min(
            max(p["start"] + p["size"] for p in ctx.lp.parts.values()),
            ctx.entries["super.img"].file_size)))
        ctx.scan = scan_super(ctx, wanted, {n: s for n, s, _ in load_stock(
            getattr(ctx, "stock", STOCK_CONF) or STOCK_CONF)})
        check_super_hashes(ctx, rep)
        check_content_from_scan(ctx, rep)
    else:
        if ctx.lp.parts and args.no_scan:
            rep.add("Z08", "WARN", "the scan is off, so the partition bytes were not hashed",
                    "run without --no-scan")
            for cid in ("C13", "C04", "C06", "C07", "C08", "C09", "C10", "C11", "C12"):
                rep.add(cid, "WARN", "not checked: the scan is off", "run without --no-scan")

    if ctx.tree:
        print("")
        check_tree(ctx, rep)

    rep.print()
    return finish(rep)


def finish(rep):
    fails = rep.count("FAIL")
    warns = rep.count("WARN")
    passed = rep.count("PASS")
    print("")
    print("%d PASS, %d FAIL, %d WARN" % (passed, fails, warns))
    if fails:
        print("NE PAS FLASHER - %d contrôle(s) bloquant(s) : %s"
              % (fails, ", ".join(r["id"] for r in rep.failures())))
        return 1
    if warns:
        print("PRÊT À FLASHER - %d contenu(s) non prouvé(s) : %s"
              % (warns, ", ".join(r["id"] for r in rep.items() if r["status"] == "WARN")))
    else:
        print("PRÊT À FLASHER - les %d contrôles sont verts" % passed)
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except KeyboardInterrupt:
        sys.exit(130)
