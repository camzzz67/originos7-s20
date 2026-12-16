#!/usr/bin/env python3
"""Build a tiny, real boot.img for the rehearsal and the negative tests.

The image is a header version 2 boot image with a gzipped newc ramdisk that
holds the two files hw/boot/05-ramdisk-fstab.sh and ci/images-check.sh read:
fstab.exynos990 and prop.default.  The kernel and the dtb are filler bytes:
nothing here boots, but every parser in this repository reads the file for
real.

Usage:
  mkboot.py --out boot.img [--fstab FILE] [--prop FILE] [--fstab-kind KIND]

--fstab-kind writes a deliberately broken fstab:
  no-system-erofs  /system has no erofs row (ext4 only)
  system-ext4      /system has an extra ext4 row beside the erofs one
  product-wait     /product has no nofail
  (default)        the rows of hw/ref/fstab.exynos990.s20plus
"""

import argparse
import gzip
import hashlib
import os
import struct
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
sys.path.insert(0, os.path.join(REPO, "hw", "boot", "lib"))
import ramdisk_cpio  # noqa: E402

MAGIC = b"ANDROID!"
PAGE = 2048
HEADER_V2 = 1660

REF_ROWS = """\
system\t/system\terofs\tro\twait,logical,first_stage_mount
product\t/product\terofs\tro\tnofail,logical,first_stage_mount
system_ext\t/system_ext\terofs\tro\twait,logical,first_stage_mount
vendor\t/vendor\terofs\tro\twait,logical,first_stage_mount
odm\t/odm\terofs\tro\twait,logical,first_stage_mount
"""

KINDS = {
    "ok": REF_ROWS,
    "no-system-erofs": """\
system\t/system\text4\tro\twait,logical,first_stage_mount
product\t/product\terofs\tro\tnofail,logical,first_stage_mount
system_ext\t/system_ext\terofs\tro\twait,logical,first_stage_mount
vendor\t/vendor\terofs\tro\twait,logical,first_stage_mount
odm\t/odm\terofs\tro\twait,logical,first_stage_mount
""",
    "system-ext4": """\
system\t/system\terofs\tro\twait,logical,first_stage_mount
system\t/system\text4\tro\twait,logical,first_stage_mount
product\t/product\terofs\tro\tnofail,logical,first_stage_mount
system_ext\t/system_ext\terofs\tro\twait,logical,first_stage_mount
vendor\t/vendor\terofs\tro\twait,logical,first_stage_mount
odm\t/odm\terofs\tro\twait,logical,first_stage_mount
""",
    "product-wait": """\
system\t/system\terofs\tro\twait,logical,first_stage_mount
product\t/product\terofs\tro\twait,logical,first_stage_mount
system_ext\t/system_ext\terofs\tro\twait,logical,first_stage_mount
vendor\t/vendor\terofs\tro\twait,logical,first_stage_mount
odm\t/odm\terofs\tro\twait,logical,first_stage_mount
""",
}


def rec(name, data=b"", mode=0o100644, ino=1, nlink=1):
    return ramdisk_cpio.Record(ino=ino, mode=mode, uid=0, gid=0, nlink=nlink,
                               mtime=0, data=data, name=name)


def ramdisk(fstab, prop, extra=()):
    records = [rec(".", mode=0o040755, nlink=2)]
    records.append(rec("fstab.exynos990", fstab.encode(), ino=2))
    records.append(rec("prop.default", prop.encode(), ino=3))
    for i, (name, data) in enumerate(extra, start=4):
        records.append(rec(name, data, ino=i))
    raw = ramdisk_cpio.write(records)
    return gzip.compress(raw, 6)


def header(kernel, ram, second, dtb):
    h = bytearray(HEADER_V2)
    h[0:8] = MAGIC
    struct.pack_into("<I", h, 8, len(kernel))
    struct.pack_into("<I", h, 12, 0x10008000)
    struct.pack_into("<I", h, 16, len(ram))
    struct.pack_into("<I", h, 20, 0x11000000)
    struct.pack_into("<I", h, 24, len(second))
    struct.pack_into("<I", h, 28, 0x10f00000)
    struct.pack_into("<I", h, 32, 0x10000100)
    struct.pack_into("<I", h, 36, PAGE)
    struct.pack_into("<I", h, 40, 2)
    struct.pack_into("<I", h, 44, 0x1e0d0a06)
    h[48:48 + 8] = b"SRPS20\0\0"
    struct.pack_into("<I", h, 1632, 0)          # recovery_dtbo_size
    struct.pack_into("<Q", h, 1636, 0)          # recovery_dtbo_offset
    struct.pack_into("<I", h, 1644, HEADER_V2)  # header_size
    struct.pack_into("<I", h, 1648, len(dtb))
    struct.pack_into("<Q", h, 1652, 0x10000000)
    sha = hashlib.sha1()
    for blob in (kernel, ram, second, b"", dtb):
        sha.update(blob)
        sha.update(struct.pack("<I", len(blob)))
    h[576:608] = sha.digest() + b"\0" * 12
    return bytes(h)


def pad(blob):
    rest = len(blob) % PAGE
    return blob if rest == 0 else blob + b"\0" * (PAGE - rest)


def build(fstab, prop, extra=()):
    kernel = b"\xaa" * 700
    second = b"\xbb" * 100
    dtb = b"\xcc" * 300
    ram = ramdisk(fstab, prop, extra)
    out = pad(header(kernel, ram, second, dtb)) + pad(kernel) + pad(ram) + \
        pad(second) + pad(dtb)
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", required=True)
    ap.add_argument("--fstab", help="file to use as fstab.exynos990")
    ap.add_argument("--prop", help="file to use as prop.default")
    ap.add_argument("--fstab-kind", default="ok", choices=sorted(KINDS))
    args = ap.parse_args()

    fstab = open(args.fstab).read() if args.fstab else KINDS[args.fstab_kind]
    prop = open(args.prop).read() if args.prop else "ro.sf.lcd_density=600\n"
    with open(args.out, "wb") as fh:
        fh.write(build(fstab, prop))
    print("%s: %d bytes, fstab-kind %s" % (args.out, os.path.getsize(args.out),
                                           args.fstab_kind))


if __name__ == "__main__":
    main()
