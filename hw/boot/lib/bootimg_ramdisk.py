#!/usr/bin/env python3
"""bootimg_ramdisk.py - read and rewrite the ramdisk of an Android boot image.

The images here are header version 2 (the reference port and the ArtisanROM x1s
boot both are: page 2048, gzip ramdisk, dtb section). This tool changes the
ramdisk blob and nothing else: every other section is copied byte for byte and
every header field is kept, addresses, board name and os_version included.

Header layout for version 2 (all little endian):
   0 magic[8]         8 kernel_size   12 kernel_addr   16 ramdisk_size
  20 ramdisk_addr    24 second_size   28 second_addr   32 tags_addr
  36 page_size       40 header_version 44 os_version    48 name[16]
  64 cmdline[512]   576 id[8]        584 extra_cmdline[512]
1096 recovery_dtbo_size  1100 recovery_dtbo_offset  1108 header_size
1112 dtb_size     1116 dtb_addr

Usage:
  bootimg_ramdisk.py info <boot.img>
  bootimg_ramdisk.py extract <boot.img> <out.ramdisk>
  bootimg_ramdisk.py replace <boot.img> <new.ramdisk> <out.img>
"""

import struct
import sys

MAGIC = b"ANDROID!"
HEADER_V0 = 608
HEADER_V2 = 1124
SECTIONS_V2 = ("kernel", "ramdisk", "second", "recovery_dtbo", "dtb")


def pad(blob, page):
    rest = len(blob) % page
    return blob if rest == 0 else blob + b"\0" * (page - rest)


def read(path):
    with open(path, "rb") as fh:
        data = fh.read()
    if len(data) < HEADER_V0 or data[:8] != MAGIC:
        raise SystemExit("%s: not an Android boot image" % path)
    h = {"_data": data}
    h["kernel_size"] = struct.unpack_from("<I", data, 8)[0]
    h["kernel_addr"] = struct.unpack_from("<I", data, 12)[0]
    h["ramdisk_size"] = struct.unpack_from("<I", data, 16)[0]
    h["ramdisk_addr"] = struct.unpack_from("<I", data, 20)[0]
    h["second_size"] = struct.unpack_from("<I", data, 24)[0]
    h["second_addr"] = struct.unpack_from("<I", data, 28)[0]
    h["tags_addr"] = struct.unpack_from("<I", data, 32)[0]
    h["page_size"] = struct.unpack_from("<I", data, 36)[0]
    h["header_version"] = struct.unpack_from("<I", data, 40)[0]
    if h["header_version"] != 2:
        raise SystemExit("%s: header version %d, this tool handles 2"
                         % (path, h["header_version"]))
    h["os_version"] = struct.unpack_from("<I", data, 44)[0]
    h["recovery_dtbo_size"] = struct.unpack_from("<I", data, 1096)[0]
    h["header_size"] = struct.unpack_from("<I", data, 1108)[0]
    h["dtb_size"] = struct.unpack_from("<I", data, 1112)[0]
    if h["header_size"] > h["page_size"]:
        raise SystemExit("%s: header_size %d is larger than the page"
                         % (path, h["header_size"]))
    page = h["page_size"]
    if page not in (2048, 4096):
        raise SystemExit("%s: page size %d, expected 2048 or 4096" % (path, page))
    pos = page
    for name in SECTIONS_V2:
        size = h[name + "_size"]
        h[name] = data[pos:pos + size]
        if len(h[name]) != size:
            raise SystemExit("%s: the %s section is cut" % (path, name))
        pos += (size + page - 1) // page * page
    h["_end"] = pos
    return h


def build(h, ramdisk):
    """Return the image with `ramdisk` in place of the old one."""
    page = h["page_size"]
    head = bytearray(h["_data"][:page])
    if len(ramdisk) != h["ramdisk_size"]:
        struct.pack_into("<I", head, 16, len(ramdisk))
    out = bytearray(head)
    for name in SECTIONS_V2:
        blob = ramdisk if name == "ramdisk" else h[name]
        out += pad(blob, page)
    # Anything past the last section stays as it was (trailing padding).
    return bytes(out) + h["_data"][h["_end"]:]


def main(argv):
    if len(argv) < 3:
        sys.exit(__doc__)
    cmd, path = argv[1], argv[2]
    h = read(path)
    if cmd == "info":
        print("page %d, header %d/%d, kernel %d, ramdisk %d, second %d, "
              "recovery_dtbo %d, dtb %d"
              % (h["page_size"], h["header_version"], h["header_size"],
                 h["kernel_size"], h["ramdisk_size"], h["second_size"],
                 h["recovery_dtbo_size"], h["dtb_size"]))
        print("kernel_addr 0x%x ramdisk_addr 0x%x tags_addr 0x%x"
              % (h["kernel_addr"], h["ramdisk_addr"], h["tags_addr"]))
        print("os_version 0x%08x" % h["os_version"])
    elif cmd == "extract":
        if len(argv) < 4:
            sys.exit("extract needs an output file")
        with open(argv[3], "wb") as fh:
            fh.write(h["ramdisk"])
    elif cmd == "replace":
        if len(argv) < 5:
            sys.exit("replace needs <new.ramdisk> <out.img>")
        with open(argv[3], "rb") as fh:
            ramdisk = fh.read()
        if not ramdisk:
            sys.exit("the new ramdisk is empty")
        if len(ramdisk) > 0xFFFFFFFF:
            sys.exit("the new ramdisk does not fit a u32")
        with open(argv[4], "wb") as fh:
            fh.write(build(h, ramdisk))
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main(sys.argv)
