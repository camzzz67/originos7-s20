#!/usr/bin/env python3
"""Write the restore super image of the S20 (x1s): the device's table, no data.

The five partitions have the sizes of the table the phone had (rom-v1, read in
its liblp metadata and written in hw/partitions/device-layout.tsv):

    system     7 258 865 664
    system_ext   357 175 296
    product      391 098 368
    vendor     1 072 431 104
    odm              540 672

Each partition is one ZERO extent, so the table holds the names and the sizes
and no file content: device-mapper returns zeros for every byte of them, and a
per-image installer can write into them afterwards. The extents are not LINEAR,
so no stale byte of the previous ROM can be read through this table.

The image is 64 MiB: the table lives in the first 140 KiB and the rest is zero
padding. Writing it to /dev/block/by-name/super replaces the table and leaves
the bytes after the first 64 MiB where they are; no partition points at them.

    python3 make-stock-super.py out/super.img [--size 67108864] [--device 9432989696]
"""

import argparse
import hashlib
import struct
import sys

GEOM_MAGIC = 0x616C4467
HDR_MAGIC = 0x414C5030
MAJOR = 10
MINOR = 0
HEADER_SIZE = 128
GEOM_SIZE = 4096
RESERVED = 4096
MAX_METADATA = 65536
SLOTS = 2
LOGICAL_BLOCK = 4096
ALIGNMENT = 1048576
FIRST_SECTOR = ALIGNMENT // 512
SECTOR = 512
# LP_TARGET_TYPE_LINEAR is 0 and LP_TARGET_TYPE_ZERO is 1 in
# liblp/metadata_format.h. With LINEAR the partition would point at the first
# bytes of the super partition, which still hold the previous ROM: only ZERO is
# safe here.
ZERO = 1            # LP_TARGET_TYPE_ZERO: the partition reads as zeros
ATTR_RW = 0         # writable: a per-image installer can write it later

# The table of rom-v1, as written in hw/partitions/device-layout.tsv.
STOCK = (("system", 7258865664),
         ("system_ext", 357175296),
         ("product", 391098368),
         ("vendor", 1072431104),
         ("odm", 540672))


def sha256(data):
    return hashlib.sha256(data).digest()


def geometry():
    geom = struct.pack("<II", GEOM_MAGIC, 52) + b"\0" * 32
    geom += struct.pack("<III", MAX_METADATA, SLOTS, LOGICAL_BLOCK)
    geom = geom[:8] + sha256(geom) + geom[40:]
    return geom + b"\0" * (GEOM_SIZE - len(geom))


def metadata(device_size):
    parts = b""
    extents = b""
    first = 0
    for name, size in STOCK:
        if size % SECTOR:
            raise SystemExit("%s is not a multiple of %d bytes" % (name, SECTOR))
        sectors = size // SECTOR
        parts += struct.pack("<36sIIII", name.encode(), ATTR_RW, first, 1, 1)
        extents += struct.pack("<QIQI", sectors, ZERO, 0, 0)
        first += 1

    default_group = struct.pack("<36sIQ", b"default", 0, 0)
    main_group = struct.pack("<36sIQ", b"main", 0, device_size - 2 * ALIGNMENT)
    groups = default_group + main_group
    bdev = struct.pack("<QQQ36sI", FIRST_SECTOR, ALIGNMENT, device_size, b"super", 0)

    tables = parts + extents + groups + bdev
    part_desc = struct.pack("<III", 0, len(STOCK), 52)
    ext_desc = struct.pack("<III", len(parts), len(STOCK), 24)
    grp_desc = struct.pack("<III", len(parts) + len(extents), 2, 48)
    bd_desc = struct.pack("<III", len(parts) + len(extents) + len(groups), 1, 64)

    header = struct.pack("<IHHI", HDR_MAGIC, MAJOR, MINOR, HEADER_SIZE)
    header += b"\0" * 32
    header += struct.pack("<I", len(tables))
    header += sha256(tables)
    header += part_desc + ext_desc + grp_desc + bd_desc
    if len(header) != HEADER_SIZE:
        raise SystemExit("header size is wrong")
    header = header[:12] + sha256(header) + header[44:]
    return header + tables


def build(device_size, image_size):
    if image_size < RESERVED + 2 * GEOM_SIZE + SLOTS * MAX_METADATA:
        raise SystemExit("image size is too small for the table")
    total = sum(s for _, s in STOCK)
    if total > device_size - 2 * ALIGNMENT:
        raise SystemExit("the five partitions need %d bytes, the device has %d"
                         % (total, device_size))
    geom = geometry()
    blob = metadata(device_size)
    if len(blob) > MAX_METADATA:
        raise SystemExit("the table is bigger than one slot")
    image = bytearray(RESERVED)
    image += geom + geom
    for _ in range(SLOTS):
        image += blob + b"\0" * (MAX_METADATA - len(blob))
    image += b"\0" * (image_size - len(image))
    return bytes(image), total


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("output")
    ap.add_argument("--size", type=int, default=64 * 1024 * 1024)
    ap.add_argument("--device", type=int, default=9432989696)
    args = ap.parse_args()

    data, total = build(args.device, args.size)
    with open(args.output, "wb") as f:
        f.write(data)
    print("wrote %s: %d bytes, device %d bytes, %d partitions, %d bytes of partitions"
          % (args.output, len(data), args.device, len(STOCK), total))
    print("sha256 %s" % hashlib.sha256(data).hexdigest())
    return 0


if __name__ == "__main__":
    sys.exit(main())
