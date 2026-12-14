#!/usr/bin/env python3
"""make-test-bootimg.py - build a FAKE Android boot image for the selftest.

The header is real (AOSP boot img v0-v4 layout), the kernel and the ramdisk are
dummy bytes in a valid gzip + newc cpio container. The file proves the tools
read and write the container correctly. It does NOT prove that a phone boots:
there is no kernel code and no Android init in it.

Usage:
  make-test-bootimg.py --out FILE [--version 2] [--page 2048]
                       [--kernel 4.19.113] [--broken magic|ramdisk|truncated]
"""

import argparse
import gzip
import os
import struct
import sys


def newc(files):
    out = bytearray()
    ino = 1

    def entry(name, mode, data):
        nonlocal ino
        namez = name.encode() + b"\x00"
        fields = [
            ino, mode, 0, 0, 1, int(0), len(data),
            0, 0, 0, 0, len(namez), 0,
        ]
        ino += 1
        hdr = b"070701" + b"".join(b"%08X" % f for f in fields)
        out.extend(hdr)
        out.extend(namez)
        out.extend(b"\x00" * ((4 - len(out) % 4) % 4))
        out.extend(data)
        out.extend(b"\x00" * ((4 - len(data) % 4) % 4))

    for name, mode, data in files:
        entry(name, mode, data)
    entry("TRAILER!!!", 0, b"")
    return bytes(out)


def build(args):
    major, minor, patch = (int(x) for x in args.kernel.split("."))
    osver = (major << 14) | (minor << 7) | patch

    banner = ("Linux version %s-originos7-selftest (gcc 13.2.0) "
              "#1 SMP PREEMPT\n" % args.kernel).encode()
    kernel_raw = banner + b"\x7fELF" + bytes(range(256)) * 64
    kernel = gzip.compress(kernel_raw, 6)

    init = b"#!/system/bin/sh\necho fake init\n"
    ramdisk = gzip.compress(newc([
        ("init", 0o100750, init),
        ("fstab.x1s", 0o100644, b"/dev/block/by-name/userdata /data f2fs noatime\n"),
        ("system/etc/selftest.txt", 0o100644, b"synthetic ramdisk, not Android\n"),
    ]), 6)
    ramdisk_size = 0 if args.broken == "ramdisk" else len(ramdisk)

    page = args.page
    version = args.version

    def pages(n):
        return (n + page - 1) // page

    if version >= 3:
        page = 4096
        hdr = bytearray(4096)
        hdr[0:8] = b"ANDROID!"
        struct.pack_into("<I", hdr, 8, len(kernel))
        struct.pack_into("<I", hdr, 12, ramdisk_size)
        struct.pack_into("<I", hdr, 16, osver)
        struct.pack_into("<I", hdr, 20, 1584)
        struct.pack_into("<I", hdr, 40, version)
        hdr[44:44 + 24] = b"console=ttyMSM0 selftest"
        body = bytes(hdr)
        kernel_off = 4096
        ramdisk_off = kernel_off + pages(len(kernel)) * page
        parts = kernel + b"\x00" * (pages(len(kernel)) * page - len(kernel))
        if ramdisk_size:
            parts += ramdisk + b"\x00" * (pages(len(ramdisk)) * page - len(ramdisk))
    else:
        hdr = bytearray(page)
        hdr[0:8] = b"ANDROID!"
        struct.pack_into("<I", hdr, 8, len(kernel))
        struct.pack_into("<I", hdr, 12, 0x10008000)
        struct.pack_into("<I", hdr, 16, ramdisk_size)
        struct.pack_into("<I", hdr, 20, 0x11000000)
        struct.pack_into("<I", hdr, 24, 0)
        struct.pack_into("<I", hdr, 28, 0)
        struct.pack_into("<I", hdr, 32, 0x10000100)
        struct.pack_into("<I", hdr, 36, page)
        struct.pack_into("<I", hdr, 40, version)
        struct.pack_into("<I", hdr, 44, osver)
        hdr[48:64] = b"SRPSELFTEST\x00\x00\x00\x00\x00"
        hdr[64:64 + 24] = b"console=ttyMSM0 selftest"
        if version >= 1:
            struct.pack_into("<I", hdr, 1632, 0)
            struct.pack_into("<Q", hdr, 1636, 0)
            struct.pack_into("<I", hdr, 1644, 1648 if version == 1 else 1660)
        if args.broken == "truncated":
            struct.pack_into("<I", hdr, 8, len(kernel) + 1 << 20)
        body = bytes(hdr)
        kernel_off = page
        ramdisk_off = kernel_off + pages(len(kernel)) * page
        parts = kernel + b"\x00" * (pages(len(kernel)) * page - len(kernel))
        if ramdisk_size:
            parts += ramdisk + b"\x00" * (pages(len(ramdisk)) * page - len(ramdisk))

    blob = bytearray(body + parts)
    if args.broken == "magic":
        blob[0:8] = b"NOTBOOT!"
    return bytes(blob), len(kernel), ramdisk_size


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", required=True)
    ap.add_argument("--version", type=int, default=2, choices=[0, 1, 2, 3])
    ap.add_argument("--page", type=int, default=2048)
    ap.add_argument("--kernel", default="4.19.113")
    ap.add_argument("--broken", default="none",
                    choices=["none", "magic", "ramdisk", "truncated"])
    args = ap.parse_args()

    blob, ksize, rsize = build(args)
    with open(args.out, "wb") as fh:
        fh.write(blob)
    print("wrote %s: %d bytes, kernel %d, ramdisk %d, header v%d page %d, kernel %s"
          % (args.out, len(blob), ksize, rsize, args.version,
             4096 if args.version >= 3 else args.page, args.kernel))
    return 0


if __name__ == "__main__":
    sys.exit(main())
