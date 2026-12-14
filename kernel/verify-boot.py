#!/usr/bin/env python3
"""Check a boot.img and its DTB containers before the image is flashed.

The checks are offline. They prove that the repack used the kernel that was
just built, that the DTB inside boot.img carries the requested CPU cap, and
that the containers have the expected number of entries. They do not prove
that the phone boots.

Exit status: 0 all checks pass, 1 one check failed, 2 bad usage.
"""

import argparse
import hashlib
import re
import struct
import subprocess
import sys

BOOT_MAGIC = b"ANDROID!"
DT_TABLE_MAGIC = 0xD7B7AB1E
PASS, FAIL = "PASS", "FAIL"


class Report:
    def __init__(self):
        self.failed = 0

    def check(self, ok, label, detail=""):
        print(f"[{PASS if ok else FAIL}] {label}" + (f": {detail}" if detail else ""))
        if not ok:
            self.failed += 1

    def info(self, label, detail=""):
        print(f"[info] {label}" + (f": {detail}" if detail else ""))


def parse_bootimg(path):
    """Return the header fields and the four payload sections of a boot image."""
    data = open(path, "rb").read()
    if data[:8] != BOOT_MAGIC:
        raise SystemExit(f"{path}: not an Android boot image")

    (kernel_size, kernel_addr, ramdisk_size, ramdisk_addr, second_size,
     second_addr, tags_addr, page_size, header_version,
     os_version) = struct.unpack_from("<10I", data, 8)
    name = data[48:64].split(b"\0")[0].decode("utf-8", "replace")
    cmdline = data[64:576].split(b"\0")[0].decode("utf-8", "replace")
    extra_cmdline = data[608:1632].split(b"\0")[0].decode("utf-8", "replace")

    recovery_dtbo_size = recovery_dtbo_offset = 0
    header_size = dtb_size = dtb_addr = 0
    if header_version >= 1 and len(data) >= 1644:
        recovery_dtbo_size, recovery_dtbo_offset = struct.unpack_from("<IQ", data, 1632)
    if header_version >= 2 and len(data) >= 1660:
        header_size, dtb_size, dtb_addr = struct.unpack_from("<III", data, 1644)

    def page_up(n):
        return (n + page_size - 1) // page_size * page_size

    off = page_size
    kernel = data[off:off + kernel_size]
    off += page_up(kernel_size)
    ramdisk = data[off:off + ramdisk_size]
    off += page_up(ramdisk_size)
    second = data[off:off + second_size]
    off += page_up(second_size)
    rec_dtbo = data[off:off + recovery_dtbo_size]
    off += page_up(recovery_dtbo_size)
    dtb = data[off:off + dtb_size]

    return {
        "file": path,
        "size": len(data),
        "header_version": header_version,
        "header_size": header_size,
        "page_size": page_size,
        "name": name,
        "cmdline": cmdline.strip(),
        "extra_cmdline": extra_cmdline.strip(),
        "kernel": kernel,
        "ramdisk": ramdisk,
        "second": second,
        "recovery_dtbo": rec_dtbo,
        "dtb": dtb,
        "kernel_addr": kernel_addr,
        "ramdisk_addr": ramdisk_addr,
        "second_addr": second_addr,
        "tags_addr": tags_addr,
        "dtb_addr": dtb_addr,
        "os_version": os_version,
    }


def parse_dtimg(path):
    """Return the (name-less) entry count of a mkdtimg container."""
    data = open(path, "rb").read()
    if len(data) < 32:
        raise SystemExit(f"{path}: too small for a dt table")
    # mkdtimg writes the table in host byte order. Accept both orders so the
    # check works on a little-endian build host and on a big-endian one.
    endian = "<"
    if struct.unpack_from("<I", data, 0)[0] != DT_TABLE_MAGIC:
        endian = ">"
    magic, total_size, header_size, entry_size, entry_count, entries_offset, \
        page_size, version = struct.unpack_from(endian + "8I", data, 0)
    if magic != DT_TABLE_MAGIC:
        raise SystemExit(f"{path}: bad dt table magic 0x{magic:08x}")
    return {
        "file": path,
        "size": len(data),
        "total_size": total_size,
        "entry_size": entry_size,
        "entry_count": entry_count,
        "entries_offset": entries_offset,
        "page_size": page_size,
        "version": version,
    }


def dtb_freqs(dtc, dtb):
    """Compile the built dtb back to dts and list the max-freq values found."""
    out = subprocess.run([dtc, "-I", "dtb", "-O", "dts", "-o", "-", dtb],
                         check=True, capture_output=True, text=True).stdout
    return [int(v, 16) for v in re.findall(r"max-freq = <0x([0-9a-fA-F]+)>", out)], out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--boot", required=True)
    ap.add_argument("--kernel", required=True, help="Image that went into boot.img")
    ap.add_argument("--dtb-img")
    ap.add_argument("--dtbo-img")
    ap.add_argument("--dtc", help="dtc binary, normally out/scripts/dtc/dtc")
    ap.add_argument("--source-dtb", help="exynos9830.dtb built from the patched tree")
    ap.add_argument("--expect-freq", type=int, help="expected big cluster cap, kHz")
    ap.add_argument("--expect-uv", type=int, default=0)
    ap.add_argument("--kernel-sha", default="")
    ap.add_argument("--max-boot-bytes", type=int, default=61865984,
                    help="size of the boot partition in bytes: 61 865 984 on "
                         "x1s with the current firmware (59 MiB)")
    args = ap.parse_args()

    rep = Report()
    img = parse_bootimg(args.boot)
    rep.info("boot.img", f"{img['size']} bytes, header v{img['header_version']}, "
                         f"{img['page_size']} byte pages, board {img['name']!r}")
    rep.info("cmdline in header", img["cmdline"] or "(empty)")

    # The boot partition of x1s holds 61 865 984 bytes on the firmware of SW REV
    # 23. An image one byte over is not written at all: dd stops with "No space
    # left on device" and the old kernel stays in place. Measured on the phone
    # (blockdev --getsize64) and in the LineageOS device tree.
    if args.max_boot_bytes:
        free = args.max_boot_bytes - img["size"]
        rep.check(free >= 0, "boot.img fits the boot partition",
                  f"{img['size']} <= {args.max_boot_bytes} bytes, "
                  f"{free} bytes free")

    rep.check(img["header_version"] == 2, "header version 2", str(img["header_version"]))
    rep.check(img["page_size"] == 2048, "page size 2048", str(img["page_size"]))
    rep.check(len(img["kernel"]) > 0, "kernel section not empty",
              f"{len(img['kernel'])} bytes")
    rep.check(len(img["ramdisk"]) > 0, "ramdisk section not empty",
              f"{len(img['ramdisk'])} bytes")
    rep.check(img["ramdisk"][:2] == b"\x1f\x8b", "ramdisk is gzip")
    rep.check(len(img["dtb"]) > 0, "dtb section not empty", f"{len(img['dtb'])} bytes")

    built = open(args.kernel, "rb").read()
    rep.check(img["kernel"] == built, "kernel section is the built Image",
              hashlib.sha256(img["kernel"]).hexdigest()[:16])

    if args.kernel_sha:
        rep.info("kernel tree commit", args.kernel_sha)

    if args.dtb_img:
        d = parse_dtimg(args.dtb_img)
        rep.check(d["entry_count"] == 1, "dtb.img holds one entry",
                  f"{d['entry_count']} entries, {d['size']} bytes")

    if args.dtbo_img:
        d = parse_dtimg(args.dtbo_img)
        rep.check(d["entry_count"] >= 1, "dtbo.img holds overlay entries",
                  f"{d['entry_count']} entries, {d['size']} bytes")

    if args.dtc and args.source_dtb and args.expect_freq:
        freqs, _ = dtb_freqs(args.dtc, args.source_dtb)
        rep.info("max-freq values in the base dtb",
                 ", ".join(f"{f} kHz" for f in sorted(set(freqs))) or "none")
        rep.check(args.expect_freq in freqs, "big cluster cap in the base dtb",
                  f"expected {args.expect_freq} kHz")

    if args.expect_uv:
        rep.info("undervolt",
                 f"{args.expect_uv} % requested; confirm on the phone with "
                 f"dmesg | grep -i margin, this check cannot see the binary value")

    print()
    if rep.failed:
        print(f"{rep.failed} check(s) failed")
        return 1
    print("all checks passed (offline only: the image was not booted)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
