#!/usr/bin/env python3
"""Test double for lpmake, used by ci/rehearse.sh on a machine without it.

It answers the exact command line ci/make-super.sh uses, and writes a real
liblp table: two copies of the geometry, two metadata slots and their backups,
one named group such as group_basic (plus the empty "default" group lpmake
always writes), one
block device, one linear extent per partition, and the bytes of every image at
its extent. The layout follows system/core/fs_mgr/liblp/include/liblp/
metadata_format.h, and the result is read back by real lpdumps and by
tools/super/lp-read.py.

This is a bench double, not a packer for a release: the release image is built
by the real lpmake in ci/make-super.sh.
"""
import hashlib
import struct
import sys

GEOM_MAGIC = 0x616C4467
HDR_MAGIC = 0x414C5030
RESERVED = 4096
GEOM_SIZE = 4096
MAX_METADATA = 65536
SECTOR = 512
ALIGN = 1048576


def die(msg):
    print("lpmake (test double): " + msg, file=sys.stderr)
    sys.exit(1)


def main(argv):
    device = 0
    metadata_size = MAX_METADATA
    slots = 2
    group_max = 0
    group_name = "main"
    parts = []          # (name, size, group)
    images = {}         # name -> path
    out = ""
    i = 1
    while i < len(argv):
        a = argv[i]
        if a == "--device":
            v = argv[i + 1]
            device = int(v.split(":", 1)[1]) if ":" in v else int(v)
            i += 2
        elif a in ("--super-name", "--metadata-size", "--metadata-slots",
                   "--group"):
            v = argv[i + 1]
            if a == "--metadata-size":
                metadata_size = int(v)
            elif a == "--metadata-slots":
                slots = int(v)
            elif a == "--group":
                if ":" in v:
                    group_name, maxval = v.split(":", 1)
                    group_max = int(maxval)
                else:
                    group_name = v
                    group_max = 0
            i += 2
        elif a == "--partition":
            f = argv[i + 1].split(":")
            if len(f) != 4:
                die("bad --partition " + argv[i + 1])
            parts.append((f[0], int(f[2]), f[3]))
            i += 2
        elif a == "--image":
            n, p = argv[i + 1].split("=", 1)
            images[n] = p
            i += 2
        elif a == "--output":
            out = argv[i + 1]
            i += 2
        else:
            die("unknown option " + a)
    if not out or not device or not parts:
        die("--device, --partition and --output are required")
    if len(parts) > 1 and len(set(p[2] for p in parts)) != 1:
        die("this double writes one group")
    if parts and parts[0][2] != group_name:
        die("partition group %s differs from --group %s" % (parts[0][2], group_name))

    start = ALIGN // SECTOR
    place = []
    sector = start
    for name, size, group in parts:
        if size % SECTOR:
            die("%s size %d is not a multiple of %d" % (name, size, SECTOR))
        place.append(sector)
        sector += size // SECTOR
    if (sector - start) * SECTOR > group_max:
        die("the partitions do not fit the group")

    table = 0
    off = 0
    p_tab = b"".join(struct.pack("<36sIIII", n.encode(), 1, table + k, 1, 1)
                     for k, (n, s, g) in enumerate(parts))
    off = len(p_tab)
    e_tab = b"".join(struct.pack("<QIQI", s // SECTOR, 0, sector, 0)
                     for (n, s, g), sector in zip(parts, place))
    off += len(e_tab)
    g_tab = struct.pack("<36sIQ", b"default", 0, 0) + struct.pack("<36sIQ", group_name.encode(), 0, group_max)
    off += len(g_tab)
    b_tab = struct.pack("<QIIQ36sI", start, ALIGN, 0, device, b"super", 0)
    tables = p_tab + e_tab + g_tab + b_tab

    header = struct.pack("<IHHI", HDR_MAGIC, 10, 0, 128)
    header += b"\0" * 32
    header += struct.pack("<I", len(tables))
    header += hashlib.sha256(tables).digest()
    header += struct.pack("<III", 0, len(parts), 52)
    header += struct.pack("<III", len(p_tab), len(parts), 24)
    header += struct.pack("<III", len(p_tab) + len(e_tab), 2, 48)
    header += struct.pack("<III", len(p_tab) + len(e_tab) + len(g_tab), 1, 64)
    if len(header) != 128:
        die("header size is %d, want 128" % len(header))
    header = header[:12] + hashlib.sha256(header).digest() + header[44:]
    blob = header + tables
    if len(blob) > metadata_size:
        die("the table does not fit %d bytes" % metadata_size)

    geom = struct.pack("<II", GEOM_MAGIC, 52) + b"\0" * 32
    geom += struct.pack("<III", metadata_size, slots, 4096)
    geom = geom[:8] + hashlib.sha256(geom).digest() + geom[40:]
    geom += b"\0" * (GEOM_SIZE - len(geom))

    print("lpmake (test double): %d partitions, device %d, table %d bytes"
          % (len(parts), device, len(blob)), file=sys.stderr)
    with open(out, "wb") as f:
        f.truncate(device)
        f.seek(RESERVED)
        f.write(geom)
        f.write(geom)
        slot_at = RESERVED + 2 * GEOM_SIZE
        for s in range(slots):
            f.seek(slot_at + s * metadata_size)
            f.write(blob)
        backup = slot_at + slots * metadata_size
        for s in range(slots):
            f.seek(backup + s * metadata_size)
            f.write(blob)
        for (name, size, group), sector in zip(parts, place):
            path = images.get(name)
            if not path:
                die("no --image for " + name)
            with open(path, "rb") as src:
                data = src.read(size)
            if len(data) < size:
                data += b"\0" * (size - len(data))
            f.seek(sector * SECTOR)
            f.write(data)
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
