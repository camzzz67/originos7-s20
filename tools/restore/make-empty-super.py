#!/usr/bin/env python3
"""Build an empty liblp super image for the S20 (x1s).

The image has the geometry (primary and backup), two metadata slots, the
"default" and "group_basic" groups, one block device ("super") and no
partition at all. lpmake refuses to write a table with no entry, so the
structure is written here, field by field, from
system/core/fs_mgr/liblp/include/liblp/metadata_format.h. The layout was
checked against an image written by lpmake android-15.0.0_r25.

The image is 64 MiB: the metadata lives in the first 140 KiB, the rest is zero
padding. Writing it to /dev/block/by-name/super resets the table and leaves the
rest of the 9 GiB partition untouched.

    python3 make-empty-super.py out/super.img [--size 67108864] [--device 9437184000]

Read it back with lpunpack: it must print no partition and exit 0.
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


def sha256(data):
    return hashlib.sha256(data).digest()


def geometry():
    # LpMetadataGeometry: magic, struct_size, checksum[32], max_size,
    # slot_count, logical_block_size. 52 bytes, padded to 4096.
    geom = struct.pack("<II", GEOM_MAGIC, 52) + b"\0" * 32
    geom += struct.pack("<III", MAX_METADATA, SLOTS, LOGICAL_BLOCK)
    if len(geom) != 52:
        raise SystemExit("geometry size is wrong")
    geom = geom[:8] + sha256(geom) + geom[40:]
    return geom + b"\0" * (GEOM_SIZE - len(geom))


def metadata(device_size):
    # Tables: no partition, no extent, two groups, one block device.
    default_group = struct.pack("<36sIQ", b"default", 0, 0)
    basic_group = struct.pack("<36sIQ", b"group_basic", 0, 0)
    groups = default_group + basic_group
    bdev = struct.pack("<QQQ36sI", FIRST_SECTOR, ALIGNMENT, device_size, b"super", 0)
    if len(default_group) != 48 or len(bdev) != 64:
        raise SystemExit("table entry size is wrong")
    tables = groups + bdev

    part_desc = struct.pack("<III", 0, 0, 52)
    ext_desc = struct.pack("<III", 0, 0, 24)
    grp_desc = struct.pack("<III", 0, 2, 48)
    bd_desc = struct.pack("<III", len(groups), 1, 64)

    header = struct.pack("<IHHI", HDR_MAGIC, MAJOR, MINOR, HEADER_SIZE)
    header += b"\0" * 32
    header += struct.pack("<I", len(tables))
    header += sha256(tables)
    header += part_desc + ext_desc + grp_desc + bd_desc
    if len(header) != HEADER_SIZE:
        raise SystemExit("header size is wrong")
    # The header checksum covers the tables checksum, so it comes last.
    header = header[:12] + sha256(header) + header[44:]
    return header + tables


def build(device_size, image_size):
    if image_size < RESERVED + 2 * GEOM_SIZE + SLOTS * MAX_METADATA:
        raise SystemExit("image size is too small for the metadata")
    geom = geometry()
    blob = metadata(device_size)
    image = bytearray(RESERVED)
    image += geom + geom
    for _ in range(SLOTS):
        image += blob + b"\0" * (MAX_METADATA - len(blob))
    if len(image) > image_size:
        raise SystemExit("metadata does not fit in the image")
    image += b"\0" * (image_size - len(image))
    return bytes(image)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("output")
    ap.add_argument("--size", type=int, default=64 * 1024 * 1024)
    ap.add_argument("--device", type=int, default=9437184000)
    args = ap.parse_args()

    data = build(args.device, args.size)
    with open(args.output, "wb") as f:
        f.write(data)
    print("wrote %s: %d bytes, device %d bytes, 0 partition"
          % (args.output, len(data), args.device))
    print("sha256 %s" % hashlib.sha256(data).hexdigest())
    return 0


if __name__ == "__main__":
    sys.exit(main())
