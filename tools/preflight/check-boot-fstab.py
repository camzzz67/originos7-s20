#!/usr/bin/env python3
"""check-boot-fstab.py - C16: the packed boot.img mounts system_ext and product.

The only hwservicemanager of the vivo system is in the system_ext image.
/system/bin/hwservicemanager is a link into it, so a boot fstab without a
/system_ext row leaves every HIDL service without its manager. The ArtisanROM
and pinned ramdisks mount neither system_ext nor, on some builds, product in
nofail; hw/boot/05-ramdisk-fstab.sh writes both rows.

This control reads the boot.img inside the zip, so a build that patches one
boot image and packs another one fails here.

Exit: 0 PASS, 1 FAIL, 2 the boot could not be read (WARN, not blocking).
"""

import gzip
import os
import sys
import tempfile
import zipfile

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "hw", "boot", "lib"))

import bootimg_ramdisk
import ramdisk_cpio


def table(text):
    out = {}
    for line in text.splitlines():
        if not line.strip() or line.lstrip().startswith("#"):
            continue
        cols = line.split()
        if len(cols) >= 5 and cols[1].startswith("/"):
            out[cols[1]] = (cols[2], cols[4])
    return out


def main():
    if len(sys.argv) != 2:
        print("usage: check-boot-fstab.py <rom.zip>", file=sys.stderr)
        return 2
    zip_path = sys.argv[1]
    try:
        with zipfile.ZipFile(zip_path) as zf:
            data = zf.read("boot.img")
        with tempfile.NamedTemporaryFile(suffix=".img") as fh:
            fh.write(data)
            fh.flush()
            image = bootimg_ramdisk.read(fh.name)
        records = ramdisk_cpio.read(gzip.decompress(image["ramdisk"]))
        rec = next((r for r in records
                    if r.name in ("fstab.exynos990", "first_stage_ramdisk/fstab.exynos990")), None)
        if rec is None:
            print("WARN  C16  boot.img has no fstab.exynos990: not proven")
            return 2
    except Exception as exc:
        print("WARN  C16  boot.img ramdisk not read (%s): not proven" % exc)
        return 2

    rows = table(rec.data.decode("utf-8", "replace"))
    bad = []
    se = rows.get("/system_ext")
    if not se:
        bad.append("/system_ext is absent")
    else:
        flags = se[1].split(",")
        if se[0] != "erofs" or "nofail" not in flags or "first_stage_mount" not in flags:
            bad.append("/system_ext is %s %s" % se)
    pr = rows.get("/product")
    if not pr:
        bad.append("/product is absent")
    elif "nofail" not in pr[1].split(","):
        bad.append("/product is %s %s" % pr)

    if bad:
        print("FAIL  C16  %s" % "; ".join(bad))
        print("            -> run hw/boot/05-ramdisk-fstab.sh on the boot.img that "
              "ci/build12.sh packs, then rebuild the zip")
        return 1
    print("PASS  C16  boot fstab mounts /system_ext and /product in nofail, first stage")
    return 0


if __name__ == "__main__":
    sys.exit(main())
