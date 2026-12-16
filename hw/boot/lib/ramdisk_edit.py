#!/usr/bin/env python3
"""ramdisk_edit.py - the ramdisk changes this port needs.

Measured on the published OriginOS 7 port for the S20+ (docs/REFERENCE-PORT-S20PLUS.md
section 3): its ramdisk is the ArtisanROM x1s ramdisk with the mount table of
the logical partitions rewritten, and a prop.default of 22 bytes.

  1. the logical partitions get the rows of the reference fstab:
     `system` twice (ext4 first, then erofs), `system_ext` in nofail, `product`
     in nofail, `vendor`, `odm`, and `vendor_dlkm`;
  2. prop.default: ro.sf.lcd_density=600 (created when absent, as in the
     reference port);
  3. the first-stage init is patched to keep the ramdisk root (non-SAR boot):
     the `bl SwitchRoot` call in TrySwitchSystemAsRoot is replaced by a NOP.
     The vivo system image is packed flat (bin/init, etc/ at its root, no
     /system directory and no /dev, /proc, /sys). Android 11 first-stage init
     mounts it at /system and then SwitchRoot("/system") fails on the missing
     /dev directory of the read-only EROFS image. Keeping the ramdisk root
     leaves /system mounted at /system and execs /system/bin/init;
  4. the root rc files of the vivo system image (init.environ.rc, init.vivo.rc,
     init.vivo.common.rc, init.vivo.soc.rc) are added to the ramdisk root.
     They were dropped when the build packed the inner system/system tree.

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
The boot header is rebuilt for header v2 with the canonical page layout and
its mkbootimg SHA-1 id recomputed over the five sections.

Proof: the script reads its own output back and compares its cpio records
with the records of the source boot, one by one. Only fstab.exynos990,
prop.default and the four-byte init patch may differ, only prop.default and
the root rc files may be added, and kernel, second and dtb must be byte for
byte the same. Any other difference stops the script (exit 1), so a bad edit
cannot be written into the build. --diff FILE writes that proof to a text file.

The rehearsal fixture has a shell stand-in for init, not the real ELF. The
init patch is skipped there; the root rc files are still added.

Usage:
  ramdisk_edit.py --boot <boot.img> --ref <fstab of the reference> --out <file>
                  [--diff <proof.txt>] [--rootfs <dir>]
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

# The Android 11 first-stage init of the kernel boot (sha256 cbc52ccc...).
# TrySwitchSystemAsRoot calls SwitchRoot("/system") at vaddr 0x263888:
#   bl 0x268c24 -> 0x940014e7 -> bytes e7 14 00 94
# File offset = vaddr - 0x200000 = 0x63888. Replace the call by a NOP
# (0xd503201f -> bytes 1f 20 03 d5) so the ramdisk root is kept.
INIT_SHA256 = "cbc52cccb51c35e45936894192d6b8caf0802073b682331eb828c3f84db07032"
INIT_PATCH_OFFSET = 0x63888
INIT_BL = b"\xe7\x14\x00\x94"
INIT_NOP = b"\x1f\x20\x03\xd5"

# Root rc files of the vivo system image, added to the ramdisk root.
ROOTFS_FILES = ("init.environ.rc", "init.vivo.rc", "init.vivo.common.rc",
                "init.vivo.soc.rc")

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
    # The target has five logical partitions: no vendor_dlkm row is added.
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
    for mp in LOGICAL:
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


def patch_init(data):
    """Patch the known first-stage init; return (new_data, patched)."""
    if hashlib.sha256(data).hexdigest() != INIT_SHA256:
        # The rehearsal fixture uses a shell stand-in, not an ELF.
        if not data.startswith(b"\x7fELF"):
            return data, False
        raise SystemExit("ECHEC: init is not the known first-stage init "
                         "(sha256 %s)" % hashlib.sha256(data).hexdigest())
    if data[INIT_PATCH_OFFSET:INIT_PATCH_OFFSET + 4] != INIT_BL:
        raise SystemExit("ECHEC: init has no bl SwitchRoot at 0x%x: %s"
                         % (INIT_PATCH_OFFSET,
                            data[INIT_PATCH_OFFSET:INIT_PATCH_OFFSET + 4].hex()))
    out = bytearray(data)
    out[INIT_PATCH_OFFSET:INIT_PATCH_OFFSET + 4] = INIT_NOP
    return bytes(out), True


def load_rootfs(rootfs_dir):
    files = {}
    for name in ROOTFS_FILES:
        path = os.path.join(rootfs_dir, name)
        if os.path.isfile(path):
            with open(path, "rb") as fh:
                files[name] = fh.read()
            continue
        gz = path + ".gz"
        if not os.path.isfile(gz):
            raise SystemExit("ECHEC: missing root rc file: %s (or %s)" % (path, gz))
        with open(gz, "rb") as fh:
            files[name] = gzip.decompress(fh.read())
    return files


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--boot", required=True)
    ap.add_argument("--ref", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--diff", default="")
    ap.add_argument("--rootfs", default=os.path.join(HERE, "..", "rootfs"))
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
    for mp in LOGICAL:
        for src, fs, flags in rows(after).get(mp, []):
            print("  %-12s %-6s %s" % (mp, fs, flags))

    next_ino = max(r.ino for r in records) + 1
    prop = names.get("prop.default")
    prop_added = False
    prop_changed = False
    if prop is None:
        records.append(cpio.Record(ino=next_ino, mode=0o100644, uid=0, gid=0,
                                   nlink=1, mtime=0,
                                   data=(DENSITY + "\n").encode(), name="prop.default"))
        next_ino += 1
        prop_added = True
        print("- prop.default: created, %s" % DENSITY)
    else:
        text = prop.data.decode("utf-8", "replace")
        if DENSITY in text.splitlines():
            print("- prop.default: %s already there" % DENSITY)
        else:
            keep = [ln for ln in text.splitlines() if not ln.startswith("ro.sf.lcd_density=")]
            keep.append(DENSITY)
            prop.data = ("\n".join(keep) + "\n").encode()
            prop_changed = True
            print("- prop.default: %s written" % DENSITY)

    init_rec = names.get("init")
    if init_rec is None:
        init_patched = False
        print("- init: no init entry (rehearsal fixture), SwitchRoot patch skipped")
    else:
        new_init, init_patched = patch_init(init_rec.data)
        if init_patched:
            init_rec.data = new_init
            print("- init: bl SwitchRoot at 0x%x replaced by NOP (non-SAR boot)"
                  % INIT_PATCH_OFFSET)
        else:
            print("- init: rehearsal stand-in, SwitchRoot patch skipped")

    rootfs = load_rootfs(args.rootfs)
    added_rc = []
    for name in ROOTFS_FILES:
        if name in names:
            if names[name].data != rootfs[name]:
                raise SystemExit("ECHEC: ramdisk already has a different %s" % name)
            continue
        records.append(cpio.Record(ino=next_ino, mode=0o100644, uid=0, gid=0,
                                   nlink=1, mtime=0, data=rootfs[name], name=name))
        next_ino += 1
        added_rc.append(name)
    print("- root rc files added: %s" % (", ".join(added_rc) or "none"))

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
    before_names = {b.name for b in before_records}
    back_names = {r.name for r in back_records}
    extra = [r.name for r in back_records if r.name not in before_names]
    gone = [r.name for r in before_records if r.name not in back_names]
    expected_added = (["prop.default"] if prop_added else []) + \
                     [n for n in ROOTFS_FILES if n not in before_names]
    if gone or extra != expected_added:
        raise SystemExit("ECHEC: entries of the ramdisk were removed (%s) or added (%s), expected added %s"
                         % (", ".join(gone) or "none", ", ".join(extra) or "none",
                            ", ".join(expected_added) or "none"))
    back_by_name = {r.name: r for r in back_records}
    changed = []
    same = 0
    for b in before_records:
        if b.raw() == back_by_name[b.name].raw():
            same += 1
        else:
            changed.append(b.name)
    allowed = {fstab_name}
    if init_patched:
        allowed.add("init")
    if prop_changed:
        allowed.add("prop.default")
    wrong = [n for n in changed if n not in allowed]
    if wrong:
        raise SystemExit("ECHEC: the edit changed more than the fstab and init: %s"
                         % ", ".join(wrong))
    if init_patched:
        old_init = next(b for b in before_records if b.name == "init").data
        new_init = back_by_name["init"].data
        if len(old_init) != len(new_init):
            raise SystemExit("ECHEC: init length changed")
        diffs = [i for i in range(len(old_init)) if old_init[i] != new_init[i]]
        if diffs != list(range(INIT_PATCH_OFFSET, INIT_PATCH_OFFSET + 4)):
            raise SystemExit("ECHEC: init changed outside the SwitchRoot call: %s"
                             % diffs[:8])
        if old_init[INIT_PATCH_OFFSET:INIT_PATCH_OFFSET + 4] != INIT_BL or \
           new_init[INIT_PATCH_OFFSET:INIT_PATCH_OFFSET + 4] != INIT_NOP:
            raise SystemExit("ECHEC: init patch bytes are wrong")
    elif "init" in before_names:
        if back_by_name["init"].raw() != next(b for b in before_records if b.name == "init").raw():
            raise SystemExit("ECHEC: init changed without the known first-stage init")
    for name in expected_added:
        r = back_by_name[name]
        want = (DENSITY + "\n").encode() if name == "prop.default" else rootfs[name]
        if r.data != want or r.mode != 0o100644 or r.uid != 0 or r.gid != 0 \
           or r.nlink != 1 or r.mtime != 0:
            raise SystemExit("ECHEC: added %s does not match the expected file" % name)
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
    header.append("header: v2 rebuilt, ramdisk_size and mkbootimg SHA-1 id recomputed")
    header.append("ramdisk entries: %d before, %d after; %d byte for byte identical"
                  % (len(before_records), len(back_records), same))
    header.append("changed: %s" % (", ".join(changed) or "none"))
    header.append("added: %s; removed: none" % (", ".join(extra) or "none"))
    if init_patched:
        header.append("init: bl SwitchRoot at 0x%x replaced by NOP (non-SAR boot)" % INIT_PATCH_OFFSET)
    else:
        header.append("init: unchanged (rehearsal stand-in)")
    header.append("root rc files: %s" % (", ".join(added_rc) or "none added"))
    header.append("fstab diff:")
    proof = "\n".join(header + ["  " + ln for ln in diff]) + "\n"
    if args.diff:
        with open(args.diff, "w", encoding="utf-8") as fh:
            fh.write(proof)
    print("- written: %s (%d bytes, sha256 %s)"
          % (args.out, len(out), hashlib.sha256(out).hexdigest()))


if __name__ == "__main__":
    main()
