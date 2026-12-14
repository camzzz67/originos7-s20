#!/usr/bin/env python3
"""Read the liblp table of a super image and print it.

Why this exists: the sandbox has no lpdump, and the build must still prove that
the table it just wrote lists the five partitions at the sizes it asked for.
This reader follows system/core/fs_mgr/liblp/include/liblp/metadata_format.h:

    offset 4096   geometry (52 bytes, zero-padded to 4096)
    offset 8192   the same geometry, second copy
    offset 12288  metadata slot 0, primary   (slot n = 12288 + n * max_size)
    after that    metadata slots 1.., then the backup copies of every slot

It checks the geometry checksum, the header checksum and the tables checksum,
so a file with the right magic bytes and nothing else is refused.

    tools/super/lp-read.py out/super.img system=7313661952 ... odm=540672

Exit: 0 the image is a valid table and every expected size matches;
      2 the file cannot be read or is not a liblp image;
      3 a partition is missing, or a size differs.
"""
import hashlib
import os
import struct
import sys

GEOM_MAGIC = 0x616C4467
HDR_MAGIC = 0x414C5030
RESERVED = 4096
GEOM_SIZE = 4096
GEOM_AT = (4096, 8192)
METADATA_AT = 12288
SECTOR = 512


def fail(code, msg):
    print("lp-read: " + msg, file=sys.stderr)
    sys.exit(code)


def sha(data):
    return hashlib.sha256(data).digest()


def parse_geometry(blob):
    if len(blob) < 52:
        fail(2, "geometry is shorter than 52 bytes")
    magic, struct_size = struct.unpack_from("<II", blob, 0)
    if magic != GEOM_MAGIC:
        fail(2, "no geometry magic at offset %d" % GEOM_AT[0])
    if struct_size != 52:
        fail(2, "geometry struct_size is %d, want 52" % struct_size)
    body = bytearray(blob[:52])
    body[8:40] = b"\0" * 32
    if blob[8:40] != sha(bytes(body)):
        fail(2, "geometry checksum does not match")
    max_size, slots, block = struct.unpack_from("<III", blob, 40)
    return max_size, slots, block


def parse_header(blob, off):
    if len(blob) < off + 128:
        fail(2, "metadata header is cut")
    magic, major, minor, header_size = struct.unpack_from("<IHHI", blob, off)
    if magic != HDR_MAGIC:
        fail(2, "no metadata header magic at offset %d" % off)
    if major != 10:
        fail(2, "metadata major version is %d, want 10" % major)
    if header_size < 128:
        fail(2, "header_size is %d, want at least 128" % header_size)
    head = bytearray(blob[off:off + header_size])
    head[12:44] = b"\0" * 32
    if blob[off + 12:off + 44] != sha(bytes(head)):
        fail(2, "header checksum does not match")
    tables_size = struct.unpack_from("<I", blob, off + 44)[0]
    tables = blob[off + header_size:off + header_size + tables_size]
    if len(tables) != tables_size:
        fail(2, "tables are cut")
    if tables != b"" and blob[off + 48:off + 80] != sha(tables):
        fail(2, "tables checksum does not match")
    desc = []
    for i in range(4):
        desc.append(struct.unpack_from("<III", blob, off + 80 + 12 * i))
    return (major, minor, header_size, tables_size, tables, desc)


def parse_tables(tables, desc):
    part_d, ext_d, grp_d, bdev_d = desc
    out = {"groups": [], "partitions": [], "block_devices": []}
    for name, d in (("partition", part_d), ("extent", ext_d),
                    ("group", grp_d), ("block device", bdev_d)):
        off, num, size = d
        if num and off + num * size > len(tables):
            fail(2, "the %s table runs past the tables block" % name)
    off, num, size = grp_d
    for i in range(num):
        e = tables[off + i * size:off + (i + 1) * size]
        gname, flags, max_size = struct.unpack_from("<36sIQ", e, 0)
        out["groups"].append((gname.split(b"\0")[0].decode("ascii", "replace"),
                              flags, max_size))
    off, num, size = ext_d
    extents = []
    for i in range(num):
        e = tables[off + i * size:off + (i + 1) * size]
        sectors, ttype, tdata, tsource = struct.unpack_from("<QIQI", e, 0)
        extents.append((sectors, ttype, tdata, tsource))
    off, num, size = bdev_d
    for i in range(num):
        e = tables[off + i * size:off + (i + 1) * size]
        first, align, aoff, dsize, pname, flags = struct.unpack_from("<QIIQ36sI", e, 0)
        out["block_devices"].append({
            "first_logical_sector": first, "alignment": align,
            "alignment_offset": aoff, "size": dsize,
            "name": pname.split(b"\0")[0].decode("ascii", "replace"),
            "flags": flags})
    off, num, size = part_d
    for i in range(num):
        e = tables[off + i * size:off + (i + 1) * size]
        pname, attrs, first, n, group = struct.unpack_from("<36sIIII", e, 0)
        mine = extents[first:first + n]
        size_bytes = sum(x[0] for x in mine) * SECTOR
        out["partitions"].append({
            "name": pname.split(b"\0")[0].decode("ascii", "replace"),
            "attributes": attrs, "first_extent": first, "num_extents": n,
            "group": group, "size": size_bytes, "extents": mine})
    return out


def main(argv):
    if len(argv) < 2:
        fail(2, "usage: lp-read.py IMAGE [name=bytes ...]")
    path = argv[1]
    # A super image is the whole super partition (9.4 GiB on this phone). The
    # table is in its first KiB, so only that part is read: reading the file
    # whole needs more RAM than the build has, and the check must still run.
    try:
        size = os.path.getsize(path)
        with open(path, "rb") as f:
            head = f.read(METADATA_AT)
            if len(head) < METADATA_AT:
                fail(2, "%s is shorter than the metadata area" % path)
            if head[:4] == b"\x3a\xff\x26\xed":
                fail(2, "this is a sparse image, not a raw one")
            max_size, slots, block = parse_geometry(head[GEOM_AT[0]:GEOM_AT[0] + 52])
            if head[GEOM_AT[1]:GEOM_AT[1] + 52] != head[GEOM_AT[0]:GEOM_AT[0] + 52]:
                fail(2, "the second geometry copy differs from the first")
            # Every slot of the primary copy, and their backups, live after the
            # two geometry copies. The tables of one slot are at most max_size.
            room = max(max_size, 65536) * (1 + 2 * max(slots, 1))
            f.seek(METADATA_AT)
            slot0 = f.read(room)
    except OSError as e:
        fail(2, "cannot read %s: %s" % (path, e.strerror))
    major, minor, header_size, tables_size, tables, desc = parse_header(slot0, 0)
    meta = parse_tables(tables, desc)
    print("image %s: %d bytes" % (path, size))
    print("metadata %d.%d, header %d bytes, tables %d bytes, max size %d, slots %d"
          % (major, minor, header_size, tables_size, max_size, slots))
    print("logical block size %d, alignment %d"
          % (block, meta["block_devices"][0]["alignment"] if meta["block_devices"] else 0))
    for b in meta["block_devices"]:
        print("block device %s: %d bytes, first logical sector %d"
              % (b["name"], b["size"], b["first_logical_sector"]))
    for g in meta["groups"]:
        print("group %s: flags %d, maximum %d" % g)
    for p in meta["partitions"]:
        gname = ""
        if p["group"] < len(meta["groups"]):
            gname = meta["groups"][p["group"]][0]
        print("partition %-10s %12d bytes  group %-10s attributes 0x%x  extents %d  at sector %d"
              % (p["name"], p["size"], gname, p["attributes"],
                 p["num_extents"], p["extents"][0][2] if p["extents"] else 0))
    want = {}
    for arg in argv[2:]:
        if "=" not in arg:
            fail(2, "expected name=bytes, got %r" % arg)
        n, v = arg.split("=", 1)
        want[n] = int(v)
    have = {p["name"]: p["size"] for p in meta["partitions"]}
    bad = 0
    for n, size in want.items():
        if n not in have:
            print("ECHEC: %s is not in the table" % n)
            bad += 1
        elif have[n] != size:
            print("ECHEC: %s is %d bytes in the table, expected %d" % (n, have[n], size))
            bad += 1
    if bad:
        return 3
    if want:
        print("TABLE OK: %d partition(s) at the expected sizes" % len(want))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
