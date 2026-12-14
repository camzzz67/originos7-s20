#!/usr/bin/env python3
"""bootimg.py - read and check an Android boot image header.

This tool answers one question before any patch runs: is this file the kind of
boot image the S20 ROM produces? It reads the header only, plus a bounded
kernel scan for the Linux version string. It never writes.

Usage:
  bootimg.py info FILE [--json]
  bootimg.py verify FILE [--expect-kernel 4.19] [--allow-header 0,1,2] [--json]
  bootimg.py ksu FILE [--json]

`verify` prints key=value lines and exits 0 when the image is usable for the
port, 5 when it is not. `ksu` prints the KernelSU verdict: exit 0 only when the
image is a GKI 5.10+ layout that a KernelSU LKM build could target.

Header reference: AOSP system/tools/mkbootimg/bootimg.h, versions 0 to 4.
"""

import argparse
import gzip
import hashlib
import json
import lzma
import os
import struct
import sys

MAGIC = b"ANDROID!"
VENDOR_MAGIC = b"VNDRBOOT"
GKI_MIN_KERNEL = (5, 10)
PAGE_SIZES = (2048, 4096)


class BootError(Exception):
    pass


def u32(buf, off):
    return struct.unpack_from("<I", buf, off)[0]


def u64(buf, off):
    return struct.unpack_from("<Q", buf, off)[0]


def cstr(raw):
    return raw.split(b"\x00", 1)[0].decode("latin-1", "replace").strip()


def sha256_file(path):
    h = hashlib.sha256()
    with open(path, "rb") as fh:
        for chunk in iter(lambda: fh.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def kernel_version_from_osver(value):
    """Decode the a.b.c field of the boot header. 0 means not set."""
    if value == 0:
        return None
    major = (value >> 14) & 0x7F
    minor = (value >> 7) & 0x7F
    patch = value & 0x7F
    if major == 0:
        return None
    return (major, minor, patch)


def scan_kernel_version(path, offset, size, limit=64 << 20):
    """Find 'Linux version x.y.z' in the kernel image, if it is readable.

    Samsung kernels are often lz4-compressed, which Python cannot decode
    without an extra module. An unreadable kernel is not an error: the input
    SHA256 is the real identity check.
    """
    with open(path, "rb") as fh:
        fh.seek(offset)
        blob = fh.read(min(size, limit))
    marker = b"Linux version "
    data = None
    try:
        if blob[:2] == b"\x1f\x8b":
            data = gzip.decompress(blob)
        elif blob[:6] == b"\xfd7zXZ\x00":
            data = lzma.decompress(blob)
    except Exception:
        data = None
    if data is None:
        # The ArtisanROM x1s kernel is an uncompressed ARM64 Image (magic
        # "ARM\x64" at offset 0x38). The version string is plain text in it, so
        # scan the raw blob before giving up. lz4 kernels stay unreadable.
        if marker in blob:
            data = blob
        else:
            return None, "unreadable"
    if len(data) > limit:
        data = data[:limit]
    pos = data.find(marker)
    if pos < 0:
        return None, "not-found"
    text = data[pos + len(marker):pos + len(marker) + 32].split(b"\x00", 1)[0]
    text = text.decode("latin-1", "replace").split()[0]
    parts = []
    for piece in text.split(".")[:3]:
        digits = ""
        for ch in piece:
            if ch.isdigit():
                digits += ch
            else:
                break
        if not digits:
            break
        parts.append(int(digits))
    if not parts:
        return None, "not-found"
    while len(parts) < 3:
        parts.append(0)
    return tuple(parts), "ok"


def parse(path):
    if not os.path.isfile(path):
        raise BootError("not a regular file: %s" % path)
    size = os.path.getsize(path)
    info = {"path": path, "size": size}
    if size < 4096:
        raise BootError("file is too small to hold a boot header (%d bytes)" % size)
    with open(path, "rb") as fh:
        head = fh.read(4096)

    info["magic"] = head[:8].decode("latin-1")
    info["id"] = head[576:608].hex() if head[:8] == MAGIC else ""

    if head[:8] == VENDOR_MAGIC:
        info["layout"] = "vendor_boot"
        info["header_version"] = u32(head, 8)
        info["page_size"] = u32(head, 12)
        info["kernel_size"] = 0
        info["ramdisk_size"] = u32(head, 24)
        info["header_size"] = u32(head, 2096)
        info["os_version_raw"] = 0
        info["name"] = cstr(head[2080:2096])
        info["cmdline"] = cstr(head[28:2076])
        info["board"] = ""
        info["gki"] = True
        info["parts_end"] = size
        return info

    if head[:8] != MAGIC:
        info["layout"] = "unknown"
        info["header_version"] = None
        return info

    version = u32(head, 40)
    info["layout"] = "boot"
    info["header_version"] = version

    if version >= 3:
        info["page_size"] = 4096
        info["kernel_size"] = u32(head, 8)
        info["ramdisk_size"] = u32(head, 12)
        info["os_version_raw"] = u32(head, 16)
        info["header_size"] = u32(head, 20)
        info["cmdline"] = cstr(head[44:1580])
        info["name"] = ""
        info["board"] = ""
        info["gki"] = True
        kernel_off = 4096
        ramdisk_off = kernel_off + ((info["kernel_size"] + 4095) // 4096) * 4096
        info["kernel_offset"] = kernel_off
        info["ramdisk_offset"] = ramdisk_off
        info["second_size"] = 0
        info["recovery_dtbo_size"] = 0
        info["dtb_size"] = 0
        info["parts_end"] = ramdisk_off + ((info["ramdisk_size"] + 4095) // 4096) * 4096
        return info

    page = u32(head, 36)
    info["page_size"] = page
    info["kernel_size"] = u32(head, 8)
    info["ramdisk_size"] = u32(head, 16)
    info["second_size"] = u32(head, 24)
    info["os_version_raw"] = u32(head, 44)
    info["name"] = cstr(head[48:64])
    info["cmdline"] = cstr(head[64:576])
    info["extra_cmdline"] = cstr(head[608:1632])
    info["board"] = ""
    info["gki"] = False

    recovery_dtbo_size = 0
    dtb_size = 0
    header_size = 0
    if version >= 1 and len(head) >= 1648:
        recovery_dtbo_size = u32(head, 1632)
        header_size = u32(head, 1644)
    if version >= 2 and len(head) >= 1660:
        dtb_size = u32(head, 1648)
    info["recovery_dtbo_size"] = recovery_dtbo_size
    info["header_size"] = header_size
    info["dtb_size"] = dtb_size

    if page:
        pages = lambda n: (n + page - 1) // page
        kernel_off = page
        ramdisk_off = kernel_off + pages(info["kernel_size"]) * page
        second_off = ramdisk_off + pages(info["ramdisk_size"]) * page
        dtb_off = second_off + pages(info["second_size"]) * page
        info["kernel_offset"] = kernel_off
        info["ramdisk_offset"] = ramdisk_off
        info["second_offset"] = second_off
        info["parts_end"] = dtb_off + pages(dtb_size) * page
    else:
        info["kernel_offset"] = 0
        info["ramdisk_offset"] = 0
        info["second_offset"] = 0
        info["parts_end"] = 0
    return info


def finish(info, path, want_hash=True):
    raw = info.get("os_version_raw") or 0
    # os_version is 0 on a real Samsung boot image and on many AOSP images:
    # kernel_version_from_osver() then returns None, not an empty tuple.
    kv = kernel_version_from_osver(raw)
    info["os_version"] = ".".join(str(x) for x in kv) if kv else ""
    info["kernel_version"] = ""
    info["kernel_version_source"] = "none"
    if kv:
        info["kernel_version"] = ".".join(str(x) for x in kv)
        info["kernel_version_source"] = "header"
    elif info.get("kernel_size") and info.get("kernel_offset") is not None:
        kv, how = scan_kernel_version(path, info["kernel_offset"], info["kernel_size"])
        if kv:
            info["kernel_version"] = ".".join(str(x) for x in kv)
            info["kernel_version_source"] = "kernel:" + how
    info["kernel_major_minor"] = ""
    if info["kernel_version"]:
        parts = info["kernel_version"].split(".")
        if len(parts) >= 2:
            info["kernel_major_minor"] = parts[0] + "." + parts[1]
    if want_hash:
        info["sha256"] = sha256_file(path)
    return info


def validate(info, expect_kernel="4.19", allow_header=(0, 1, 2)):
    errors = []
    warns = []

    if info.get("layout") == "unknown":
        errors.append("not an Android boot image: first 8 bytes are %r, expected 'ANDROID!'" % info.get("magic"))
        return errors, warns

    if info.get("layout") == "vendor_boot":
        errors.append("this is a vendor_boot image; the x1s boot partition holds a boot image (ANDROID!)")
        return errors, warns

    version = info.get("header_version")
    if version not in allow_header:
        errors.append("boot header version %s is not one of %s; this tool targets the x1s boot layout"
                       % (version, ",".join(str(v) for v in allow_header)))

    page = info.get("page_size") or 0
    if page not in PAGE_SIZES:
        errors.append("page size %s is not 2048 or 4096" % page)

    if not info.get("kernel_size"):
        errors.append("kernel size is 0: the image has no kernel")

    if not info.get("ramdisk_size"):
        errors.append("ramdisk size is 0: Magisk needs a ramdisk to patch")

    if info.get("parts_end") and info["parts_end"] > info["size"]:
        errors.append("header declares %d bytes of components but the file is %d bytes: truncated image"
                       % (info["parts_end"], info["size"]))

    if version in (1, 2):
        hs = info.get("header_size") or 0
        if hs and (hs < 1604 or hs > 4096):
            errors.append("header size %d is out of range for boot v%d" % (hs, version))

    if expect_kernel:
        got = info.get("kernel_major_minor") or ""
        if got:
            if got != expect_kernel:
                errors.append("kernel %s does not match the expected %s for this ROM"
                               % (got, expect_kernel))
        else:
            warns.append("kernel version not readable in the header or the kernel blob; "
                         "the input SHA256 is the identity check")

    if not info.get("cmdline"):
        warns.append("cmdline is empty (some Samsung images do this)")

    if info.get("size") % (page or 2048):
        warns.append("file size is not a multiple of the page size (partition padding?)")

    return errors, warns


def kv_print(fields):
    for key in fields:
        value = fields[key]
        if isinstance(value, bool):
            value = "yes" if value else "no"
        text = str(value).replace("\n", " ")
        print("%s=%s" % (key, text))


def emit(info, errors, warns, as_json):
    out = dict(info)
    out["errors"] = " | ".join(errors)
    out["warnings"] = " | ".join(warns)
    out["status"] = "error" if errors else "ok"
    if as_json:
        print(json.dumps(out, indent=2, sort_keys=True))
        return
    kv_print(out)


def main(argv=None):
    ap = argparse.ArgumentParser(description="Read and check an Android boot image header.")
    sub = ap.add_subparsers(dest="cmd", required=True)

    p_info = sub.add_parser("info")
    p_info.add_argument("file")
    p_info.add_argument("--json", action="store_true")

    p_ver = sub.add_parser("verify")
    p_ver.add_argument("file")
    p_ver.add_argument("--expect-kernel", default="4.19")
    p_ver.add_argument("--allow-header", default="0,1,2")
    p_ver.add_argument("--json", action="store_true")

    p_ksu = sub.add_parser("ksu")
    p_ksu.add_argument("file")
    p_ksu.add_argument("--json", action="store_true")

    args = ap.parse_args(argv)

    try:
        info = parse(args.file)
    except BootError as exc:
        print("bootimg: %s" % exc, file=sys.stderr)
        return 2

    if args.cmd == "info":
        info = finish(info, args.file)
        emit(info, [], [], args.json)
        return 0

    if args.cmd == "verify":
        info = finish(info, args.file)
        allow = tuple(int(x) for x in args.allow_header.split(",") if x.strip())
        errors, warns = validate(info, args.expect_kernel, allow)
        emit(info, errors, warns, args.json)
        return 5 if errors else 0

    # ksu
    info = finish(info, args.file)
    reasons = []
    if info.get("layout") != "boot":
        reasons.append("image is not a boot image")
    if not info.get("gki"):
        reasons.append("boot v%s is not a GKI layout (GKI uses boot v3/v4 with init_boot/vendor_boot)" % info.get("header_version"))
    got = info.get("kernel_version")
    if got:
        parts = [int(x) for x in got.split(".")[:2]]
        if tuple(parts) < GKI_MIN_KERNEL:
            reasons.append("kernel %s is older than the GKI minimum 5.10" % got)
    else:
        reasons.append("kernel version is not readable; GKI 5.10+ cannot be confirmed")
    if info.get("kernel_size") and not info.get("gki"):
        reasons.append("a non-GKI kernel needs the KernelSU patch compiled into the kernel; an image patch cannot add it")
    can = not reasons
    out = {
        "path": info["path"],
        "size": info["size"],
        "sha256": info.get("sha256", ""),
        "layout": info.get("layout"),
        "header_version": info.get("header_version"),
        "page_size": info.get("page_size"),
        "gki": bool(info.get("gki")),
        "kernel_version": got or "unknown",
        "can_patch": can,
        "reasons": " | ".join(reasons),
    }
    if args.json:
        print(json.dumps(out, indent=2, sort_keys=True))
    else:
        kv_print(out)
    return 0 if can else 5


if __name__ == "__main__":
    sys.exit(main())
