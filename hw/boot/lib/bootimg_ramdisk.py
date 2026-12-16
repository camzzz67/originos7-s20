#!/usr/bin/env python3
"""bootimg_ramdisk.py - read and rebuild an Android boot image (header v2).

The images here are header version 2 (the reference port, the ArtisanROM x1s
boot and the v9 boot are: page 2048, gzip ramdisk, dtb section). This tool
replaces the ramdisk blob, writes every section in the canonical order with
zero padding to the page, and rebuilds the header fields that describe the
sections: kernel_size, ramdisk_size, second_size, recovery_dtbo_size,
recovery_dtbo_offset, header_size, dtb_size and the SHA-1 id that mkbootimg
writes. Addresses, board name, cmdline and os_version are kept unchanged.

Header layout for version 2 (all little endian, AOSP system/tools/mkbootimg
bootimg.h):
   0 magic[8]         8 kernel_size   12 kernel_addr   16 ramdisk_size
  20 ramdisk_addr    24 second_size   28 second_addr   32 tags_addr
  36 page_size       40 header_version 44 os_version    48 name[16]
  64 cmdline[512]   576 id[32]       608 extra_cmdline[1024]
1632 recovery_dtbo_size  1636 recovery_dtbo_offset (u64)
1644 header_size     1648 dtb_size    1652 dtb_addr (u64)

The id field is the first 20 bytes of
SHA1(kernel || kernel_size || ramdisk || ramdisk_size ||
     second || second_size || recovery_dtbo || recovery_dtbo_size ||
     dtb || dtb_size),
zero padded to 32 bytes, where each size is a little-endian u32.

Usage:
  bootimg_ramdisk.py info <boot.img>
  bootimg_ramdisk.py extract <boot.img> <out.ramdisk>
  bootimg_ramdisk.py replace <boot.img> <new.ramdisk> <out.img>
"""

import hashlib
import struct
import sys

MAGIC = b"ANDROID!"
HEADER_V0 = 608
HEADER_V2 = 1660
SECTIONS_V2 = ("kernel", "ramdisk", "second", "recovery_dtbo", "dtb")
OFF_ID = 576
ID_LEN = 32


def pad(blob, page):
    rest = len(blob) % page
    return blob if rest == 0 else blob + b"\0" * (page - rest)


def boot_id(sections):
    """AOSP mkbootimg SHA-1 of the five sections, each followed by its size."""
    sha = hashlib.sha1()
    for blob in sections:
        sha.update(blob)
        sha.update(struct.pack("<I", len(blob)))
    return sha.digest()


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
    h["id"] = data[OFF_ID:OFF_ID + ID_LEN]
    h["recovery_dtbo_size"] = struct.unpack_from("<I", data, 1632)[0]
    h["recovery_dtbo_offset"] = struct.unpack_from("<Q", data, 1636)[0]
    h["header_size"] = struct.unpack_from("<I", data, 1644)[0]
    h["dtb_size"] = struct.unpack_from("<I", data, 1648)[0]
    h["dtb_addr"] = struct.unpack_from("<Q", data, 1652)[0]
    if h["header_size"] != HEADER_V2:
        raise SystemExit("%s: header_size %d, expected %d for header v2"
                         % (path, h["header_size"], HEADER_V2))
    page = h["page_size"]
    if page not in (2048, 4096):
        raise SystemExit("%s: page size %d, expected 2048 or 4096" % (path, page))
    if len(data) < page:
        raise SystemExit("%s: the header page is cut" % path)
    pos = page
    for name in SECTIONS_V2:
        size = h[name + "_size"]
        h[name] = data[pos:pos + size]
        if len(h[name]) != size:
            raise SystemExit("%s: the %s section is cut" % (path, name))
        pos += (size + page - 1) // page * page
    h["_end"] = pos
    h["_tail"] = data[pos:]
    return h


def build(h, ramdisk):
    """Return a rebuilt image with the new ramdisk, header v2, canonical page layout."""
    page = h["page_size"]
    if not ramdisk:
        raise SystemExit("the new ramdisk is empty")
    if len(ramdisk) > 0xFFFFFFFF:
        raise SystemExit("the new ramdisk does not fit a u32")
    sections = {
        "kernel": h["kernel"],
        "ramdisk": ramdisk,
        "second": h["second"],
        "recovery_dtbo": h["recovery_dtbo"],
        "dtb": h["dtb"],
    }
    head = bytearray(h["_data"][:page])
    struct.pack_into("<I", head, 8, len(sections["kernel"]))
    struct.pack_into("<I", head, 16, len(sections["ramdisk"]))
    struct.pack_into("<I", head, 24, len(sections["second"]))
    struct.pack_into("<I", head, 1632, len(sections["recovery_dtbo"]))
    if sections["recovery_dtbo"]:
        rd_off = page + len(pad(sections["kernel"], page)) \
            + len(pad(sections["ramdisk"], page)) \
            + len(pad(sections["second"], page))
        struct.pack_into("<Q", head, 1636, rd_off)
    else:
        struct.pack_into("<Q", head, 1636, 0)
    struct.pack_into("<I", head, 1644, HEADER_V2)
    struct.pack_into("<I", head, 1648, len(sections["dtb"]))
    digest = boot_id([sections[n] for n in SECTIONS_V2])
    head[OFF_ID:OFF_ID + ID_LEN] = digest + b"\0" * (ID_LEN - len(digest))
    out = bytearray(pad(bytes(head), page))
    for name in SECTIONS_V2:
        out += pad(sections[name], page)
    # Anything past the last section (Samsung marker, AVB footer, zeros) stays.
    return bytes(out) + h["_tail"]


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
        print("kernel_addr 0x%x ramdisk_addr 0x%x tags_addr 0x%x dtb_addr 0x%x"
              % (h["kernel_addr"], h["ramdisk_addr"], h["tags_addr"],
                 h["dtb_addr"]))
        print("os_version 0x%08x" % h["os_version"])
        print("id %s" % h["id"].hex())
        calc = boot_id([h[n] for n in SECTIONS_V2])
        print("id calculated %s%s" % (calc.hex(), "" if calc == h["id"][:20] else
                                      " (stale in this image)"))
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
        with open(argv[4], "wb") as fh:
            fh.write(build(h, ramdisk))
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main(sys.argv)
