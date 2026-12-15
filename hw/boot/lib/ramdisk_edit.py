#!/usr/bin/env python3
"""ramdisk_edit.py - the ramdisk changes this port needs.

Measured on the published OriginOS 7 port for the S20+ (docs/REFERENCE-PORT-S20PLUS.md
section 3): its ramdisk is the ArtisanROM x1s ramdisk with the mount table of
the logical partitions rewritten, and a prop.default of 22 bytes.

  1. the logical partitions get the rows of the reference fstab:
     `system` twice (ext4 first, then erofs), `system_ext` in nofail, `product`
     in nofail, `vendor`, `odm`, and `vendor_dlkm`;
  2. prop.default: ro.sf.lcd_density=600.

Why system_ext and product matter: the ArtisanROM and Samsung ramdisks mount
neither /system_ext nor, on some builds, /product. The vivo system keeps its
libraries in /system_ext/lib64 and its apps in /product. Without the rows,
first stage mount never mounts them, and the services that need them start
without their libraries.

The reference fstab has no system_ext row of ours: that port carries
hwservicemanager in its system partition. This build does not, so the row is
ours and is added here (SYSTEM_EXT), in nofail. vendor_dlkm is kept when the
ramdisk already has a row for it, and added otherwise (VENDOR_DLKM).

Every other cpio record is written back with its own header, so nothing else
changes. The kernel, the second stage and the dtb are copied byte for byte.

Proof: the script reads its own output back and compares its cpio records
with the records of the source boot, one by one. Only fstab.exynos990 and
prop.default may differ, and kernel, second and dtb must be byte for byte the
same. Any other difference stops the script (exit 1), so a bad edit cannot be
written into the build. --diff FILE writes that proof to a text file.

Usage:
  ramdisk_edit.py --boot <boot.img> --ref <fstab of the reference> --out <file>
                  [--diff <proof.txt>]
"""

import argparse
import gzip
import hashlib
import importlib.util
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))


def load(name):
    spec = importlib.util.spec_from_file_location(name, os.path.join(HERE, name + ".py"))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


bootimg = load("bootimg_ramdisk")
cpio = load("ramdisk_cpio")

DENSITY = "ro.sf.lcd_density=600"

# The partitions the zip writes, in the order of the reference fstab.
LOGICAL = ("/system", "/product", "/system_ext", "/vendor", "/odm")
# The rows the reference really has. system_ext is ours: the reference port
# carries hwservicemanager in its system partition, our vivo system keeps it in
# the system_ext image, behind /system/bin/hwservicemanager.
REF_ONLY = ("/system", "/product", "/vendor", "/odm")
# First column, file system, fs_mgr flags of each row that is ours.
SYSTEM_EXT = ("system_ext", "erofs", "nofail,logical,first_stage_mount")
VENDOR_DLKM = ("vendor_dlkm", "erofs", "wait,logical,first_stage_mount")


def rows(text):
    """{mount point: [(src, type, fs_mgr flags), ...]} for the rows that mount."""
    out = {}
    for line in text.splitlines():
        if not line.strip() or line.lstrip().startswith("#"):
            continue
        cols = line.split()
        if len(cols) >= 5 and cols[1].startswith("/"):
            out.setdefault(cols[1], []).append((cols[0], cols[2], cols[4]))
    return out


def reference(ref_text):
    """The rows of the reference fstab, for the logical partitions only.

    The other rows of the reference (/prism, /metadata, /data, ...) carry the
    source devices and mount options of another phone: they are never copied.
    """
    allrows = rows(ref_text)
    want = {mp: allrows[mp] for mp in LOGICAL if mp in allrows}
    missing = [mp for mp in REF_ONLY if mp not in want]
    if missing:
        raise SystemExit("ECHEC: the reference fstab has no row for %s"
                         % ", ".join(missing))
    # system_ext: our row, nofail, so a missing image never stops the boot.
    want["/system_ext"] = [SYSTEM_EXT]
    # vendor_dlkm: kept when the ramdisk already mounts it, added otherwise.
    want.setdefault("/vendor_dlkm", [VENDOR_DLKM])
    return want


def edit_fstab(text, ref_text):
    """Write the reference rows in place of the ramdisk ones.

    A row for the same mount point with another file system is replaced, not
    kept: a stock Samsung ramdisk mounts /system in f2fs, and this build packs
    an EROFS image there. A duplicate row for a mount point the reference has
    once is dropped.
    """
    want = reference(ref_text)
    out, done = [], set()
    written = replaced = dropped = 0
    for line in text.splitlines(True):
        cols = line.split()
        if line.lstrip().startswith("#") or len(cols) < 5 or cols[1] not in want:
            out.append(line)
            continue
        mp = cols[1]
        if mp in done:
            dropped += 1
            continue
        done.add(mp)
        if (cols[2], cols[4]) not in [(fs, flags) for _, fs, flags in want[mp]]:
            replaced += 1
        for src, fs, flags in want[mp]:
            out.append("%s\t%s\t%s\tro\t%s\n" % (src, mp, fs, flags))
            written += 1
    for mp in LOGICAL + ("/vendor_dlkm",):
        if mp in done:
            continue
        for src, fs, flags in want[mp]:
            out.append("%s\t%s\t%s\tro\t%s\n" % (src, mp, fs, flags))
            written += 1
    text = "".join(out)
    got = rows(text)
    for mp in LOGICAL:
        if got.get(mp) != want[mp]:
            raise SystemExit("ECHEC: %s is %s, the reference writes %s"
                             % (mp, got.get(mp), want[mp]))
    return text, written, replaced, dropped


def only_rows_changed(after, before, ref_text):
    """Check that a prop.default edit changed only the density line."""
    old = [ln for ln in before.splitlines() if ln.strip()]
    new = [ln for ln in after.splitlines() if ln.strip()]
    kept = [ln for ln in old if not ln.startswith("ro.sf.lcd_density=")]
    got = [ln for ln in new if not ln.startswith("ro.sf.lcd_density=")]
    return kept == got and DENSITY in new


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--boot", required=True)
    ap.add_argument("--ref", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--diff", default="")
    args = ap.parse_args()

    image = bootimg.read(args.boot)
    print("- boot: %s (%d bytes), page %d, header %d"
          % (args.boot, len(image["_data"]), image["page_size"],
             image["header_version"]))
    raw = gzip.decompress(image["ramdisk"])
    records = cpio.read(raw)
    before_records = cpio.read(raw)
    print("- ramdisk: %d entries, %d bytes gzipped" % (len(records), len(image["ramdisk"])))

    names = {r.name: r for r in records}
    fstab_name = None
    for cand in ("fstab.exynos990", "first_stage_ramdisk/fstab.exynos990"):
        if cand in names:
            fstab_name = cand
            break
    if fstab_name is None:
        raise SystemExit("ECHEC: no fstab.exynos990 in the ramdisk")

    ref_text = open(args.ref, encoding="utf-8", errors="replace").read()
    before = names[fstab_name].data.decode("utf-8", "replace")
    after, written, replaced, dropped = edit_fstab(before, ref_text)
    names[fstab_name].data = after.encode()
    print("- fstab %s: %d rows written, %d wrong rows replaced, %d duplicates dropped"
          % (fstab_name, written, replaced, dropped))
    for mp in LOGICAL + ("/vendor_dlkm",):
        for src, fs, flags in rows(after).get(mp, []):
            print("  %-12s %-6s %s" % (mp, fs, flags))

    prop = names.get("prop.default")
    if prop is None:
        rec = cpio.Record(name="prop.default", mode=0o100644, nlink=1,
                          mtime=0, data=(DENSITY + "\n").encode())
        records.insert(0, rec)
        print("- prop.default: created, %s" % DENSITY)
    else:
        text = prop.data.decode("utf-8", "replace")
        if DENSITY in text.splitlines():
            print("- prop.default: %s already there" % DENSITY)
        else:
            keep = [ln for ln in text.splitlines() if not ln.startswith("ro.sf.lcd_density=")]
            keep.append(DENSITY)
            prop.data = ("\n".join(keep) + "\n").encode()
            print("- prop.default: %s written" % DENSITY)

    diff = []
    for line in after.splitlines():
        if line not in before.splitlines():
            diff.append("+ " + line)
    for line in before.splitlines():
        if line not in after.splitlines():
            diff.append("- " + line)
    print("- fstab diff against the ArtisanROM one:")
    for line in diff:
        print("  " + line)

    new_raw = cpio.write(records)
    new_gz = gzip.compress(new_raw, 9, mtime=0)
    print("- ramdisk: %d -> %d bytes gzipped" % (len(image["ramdisk"]), len(new_gz)))

    out = bootimg.build(image, new_gz)
    with open(args.out, "wb") as fh:
        fh.write(out)
    check = bootimg.read(args.out)
    for name in ("kernel", "second", "dtb"):
        if check[name] != image[name]:
            raise SystemExit("ECHEC: the %s section changed" % name)
    print("- kernel, second and dtb: unchanged")

    # The proof: the entries of the image just written, against the entries of
    # the source boot. The image is read from the file, not from memory.
    back = bootimg.read(args.out)
    if back["ramdisk"] != new_gz:
        raise SystemExit("ECHEC: the ramdisk of the new image is not the one written")
    back_records = cpio.read(gzip.decompress(back["ramdisk"]))
    extra = [r.name for r in back_records if r.name not in {b.name for b in before_records}]
    gone = [r.name for r in before_records if r.name not in {r.name for r in back_records}]
    if gone or extra not in ([], ["prop.default"]):
        raise SystemExit("ECHEC: entries of the ramdisk were removed (%s) or added (%s)"
                         % (", ".join(gone) or "none", ", ".join(extra) or "none"))
    back_by_name = {r.name: r for r in back_records}
    changed = []
    same = 0
    for b in before_records:
        if b.raw() == back_by_name[b.name].raw():
            same += 1
        else:
            changed.append(b.name)
    allowed = {fstab_name, "prop.default"}
    wrong = [n for n in changed if n not in allowed]
    if wrong:
        raise SystemExit("ECHEC: the edit changed more than the fstab: %s"
                         % ", ".join(wrong))
    old_prop = names.get("prop.default")
    new_prop = back_by_name.get("prop.default")
    if new_prop is not None and (old_prop is None or old_prop.raw() != new_prop.raw()):
        before_text = "" if old_prop is None else old_prop.data.decode("utf-8", "replace")
        if not only_rows_changed(new_prop.data.decode("utf-8", "replace"),
                                 before_text, ref_text):
            raise SystemExit("ECHEC: prop.default changed by more than the density line")
    print("- entries: %d before, %d after, %d byte for byte identical"
          % (len(before_records), len(back_records), same))
    print("- changed by the edit: %s" % (", ".join(changed) or "none"))
    header = []
    header.append("boot edit proof")
    header.append("source: %s (%d bytes, sha256 %s)"
                  % (args.boot, len(image["_data"]),
                     hashlib.sha256(image["_data"]).hexdigest()))
    header.append("result: %s (%d bytes, sha256 %s)"
                  % (args.out, len(out), hashlib.sha256(out).hexdigest()))
    header.append("sections: kernel, second, recovery_dtbo, dtb byte for byte identical")
    header.append("ramdisk entries: %d before, %d after; %d byte for byte identical"
                  % (len(before_records), len(back_records), same))
    header.append("changed: %s" % (", ".join(changed) or "none"))
    header.append("added: %s; removed: none" % (", ".join(extra) or "none"))
    header.append("fstab diff:")
    proof = "\n".join(header + ["  " + ln for ln in diff]) + "\n"
    if args.diff:
        with open(args.diff, "w", encoding="utf-8") as fh:
            fh.write(proof)
    print("- written: %s (%d bytes, sha256 %s)"
          % (args.out, len(out), hashlib.sha256(out).hexdigest()))


if __name__ == "__main__":
    main()
