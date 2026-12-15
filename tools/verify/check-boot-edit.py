#!/usr/bin/env python3
"""check-boot-edit.py - control 5b: the ramdisk edit of the packed boot.img.

Usage:
  python3 tools/verify/check-boot-edit.py ROM.zip --source SOURCE_BOOT.IMG
          [--pin FILE] [--source-pin FILE] [--ref FILE]

Control 5 of tools/verify/check-zip.sh proves that the boot.img inside the zip
is exactly the build pin, kernel/boot-pinned.txt. This control proves the rest
of the chain, separately:

  1. the source boot (the kernel.yml boot.img the build started from) is the
     one pinned in kernel/boot-source-pinned.txt;
  2. kernel, second, recovery_dtbo and dtb of the source and of the boot.img
     in the zip are byte for byte the same;
  3. the ramdisk entries are the same, in the same order, except prop.default
     which the edit may add or rewrite (one line, ro.sf.lcd_density=600). Every
     other entry, fstab.exynos990 aside, is byte for byte the same, cpio
     header included;
  4. the only entry whose rows change is fstab.exynos990; the diff of its rows
     is printed;
  5. the edit applied again to the source gives the same bytes and the same
     sha256 as the boot.img in the zip (same input, same boot).

Exit: 0 every point holds, 1 a point fails, 2 bad usage or a missing input.
Environment: BOOT_PIN_FILE, BOOT_SOURCE_PIN_FILE replace the two default pins.
"""

import gzip
import hashlib
import os
import subprocess
import sys
import tempfile
import zipfile

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
sys.path.insert(0, os.path.join(ROOT, "hw", "boot", "lib"))

import bootimg_ramdisk
import ramdisk_cpio


def pin(path):
    """Return (bytes, sha256) of the first data line of a pin file."""
    with open(path, encoding="utf-8", errors="replace") as fh:
        for line in fh:
            s = line.strip()
            if not s or s.startswith("#"):
                continue
            cols = s.split()
            if len(cols) >= 2 and cols[0].isdigit() and len(cols[1]) == 64:
                return int(cols[0]), cols[1].lower()
            raise SystemExit("check-boot-edit.py: %s: no '<bytes> <sha256>' line" % path)
    raise SystemExit("check-boot-edit.py: %s: empty pin file" % path)


def digest(path):
    h = hashlib.sha256()
    with open(path, "rb") as fh:
        for block in iter(lambda: fh.read(1 << 20), b""):
            h.update(block)
    return os.path.getsize(path), h.hexdigest()


def run(cmd):
    p = subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    return p.returncode, p.stdout.decode("utf-8", "replace")


def main(argv):
    args = {"zip": "", "source": "", "pin": "", "source-pin": "", "ref": ""}
    i = 1
    while i < len(argv):
        a = argv[i]
        if a in ("--source", "--pin", "--source-pin", "--ref"):
            if i + 1 >= len(argv):
                print("check-boot-edit.py: %s needs a value" % a, file=sys.stderr)
                return 2
            args[a[2:]] = argv[i + 1]
            i += 2
            continue
        if a.startswith("-") or args["zip"]:
            print(__doc__.split("\n")[2].strip(), file=sys.stderr)
            return 2
        args["zip"] = a
        i += 1
    if not args["zip"] or not args["source"]:
        print("check-boot-edit.py: needs ROM.zip and --source SOURCE_BOOT.IMG",
              file=sys.stderr)
        return 2
    zpath = args["zip"]
    spath = args["source"]
    bpin = args["pin"] or os.environ.get("BOOT_PIN_FILE") or os.path.join(ROOT, "kernel", "boot-pinned.txt")
    spin = args["source-pin"] or os.environ.get("BOOT_SOURCE_PIN_FILE") or os.path.join(ROOT, "kernel", "boot-source-pinned.txt")
    ref = args["ref"] or os.path.join(ROOT, "hw", "ref", "fstab.exynos990.s20plus")
    for f in (zpath, spath, bpin, spin, ref):
        if not os.path.isfile(f):
            print("check-boot-edit.py: no such file: %s" % f, file=sys.stderr)
            return 2

    print("5b. The ramdisk edit of the boot.img")
    tmp = tempfile.mkdtemp(prefix="boot-edit.")
    try:
        with zipfile.ZipFile(zpath) as zf:
            names = zf.namelist()
            entry = next((n for n in names if n == "boot.img" or n.endswith("/boot.img")), None)
            if entry is None:
                print("  [FAIL]  no boot.img in the zip")
                return 1
            zboot = os.path.join(tmp, "boot.img")
            with open(zboot, "wb") as fh:
                fh.write(zf.read(entry))

        bad = []
        sb, ss = digest(spath)
        pb, ps = pin(spin)
        if (sb, ss) != (pb, ps):
            bad.append("the source boot is %d bytes, sha256 %s; kernel/boot-source-pinned.txt says %d bytes, %s"
                       % (sb, ss, pb, ps))
        else:
            print("  [ OK ]  source boot is the pinned kernel boot: %d bytes, sha256 %s"
                  % (sb, ss))

        zb, zs = digest(zboot)
        bb, bs = pin(bpin)
        if (zb, zs) != (bb, bs):
            bad.append("the boot.img of the zip is %d bytes, sha256 %s; the build pin says %d bytes, %s"
                       % (zb, zs, bb, bs))
        else:
            print("  [ OK ]  boot.img of the zip is the build pin: %d bytes, sha256 %s"
                  % (zb, zs))

        src = bootimg_ramdisk.read(spath)
        out = bootimg_ramdisk.read(zboot)
        same_sections = [n for n in ("kernel", "second", "recovery_dtbo", "dtb")
                         if src[n] == out[n]]
        if len(same_sections) != 4:
            diff_sections = [n for n in ("kernel", "second", "recovery_dtbo", "dtb")
                             if src[n] != out[n]]
            bad.append("sections changed by the edit: %s" % ", ".join(diff_sections))
        else:
            print("  [ OK ]  kernel, second, recovery_dtbo, dtb: byte for byte the source boot")

        recs_in = ramdisk_cpio.read(gzip.decompress(src["ramdisk"]))
        recs_out = ramdisk_cpio.read(gzip.decompress(out["ramdisk"]))
        names_in = [r.name for r in recs_in]
        names_out = [r.name for r in recs_out]
        added = [n for n in names_out if n not in names_in]
        removed = [n for n in names_in if n not in names_out]
        if removed or added not in ([], ["prop.default"]):
            bad.append("ramdisk entries removed (%s) or added (%s)"
                       % (", ".join(removed) or "none", ", ".join(added) or "none"))
        common_in = [n for n in names_in if n in names_out]
        common_out = [n for n in names_out if n in names_in]
        if common_in != common_out:
            bad.append("the ramdisk entries are not in the same order")
        by_name_in = {r.name: r for r in recs_in}
        by_name_out = {r.name: r for r in recs_out}
        allowed = set()
        if "fstab.exynos990" in by_name_in and "fstab.exynos990" in by_name_out:
            allowed.add("fstab.exynos990")
        elif "first_stage_ramdisk/fstab.exynos990" in by_name_in:
            allowed.add("first_stage_ramdisk/fstab.exynos990")
        allowed.add("prop.default")
        changed = [n for n in common_in if by_name_in[n].raw() != by_name_out[n].raw()]
        unexpected = [n for n in changed if n not in allowed]
        if unexpected:
            bad.append("ramdisk entries changed besides the fstab and prop.default: %s"
                       % ", ".join(unexpected))
        if "prop.default" in by_name_out:
            old = by_name_in.get("prop.default")
            old_text = "" if old is None else old.data.decode("utf-8", "replace")
            new_text = by_name_out["prop.default"].data.decode("utf-8", "replace")
            kept = [ln for ln in old_text.splitlines() if ln.strip()
                    and not ln.startswith("ro.sf.lcd_density=")]
            got = [ln for ln in new_text.splitlines() if ln.strip()
                   and not ln.startswith("ro.sf.lcd_density=")]
            if kept != got or "ro.sf.lcd_density=600" not in new_text.splitlines():
                bad.append("prop.default changed by more than the density line")
        if "fstab.exynos990" not in by_name_out and "first_stage_ramdisk/fstab.exynos990" not in by_name_out:
            bad.append("the ramdisk of the zip has no fstab.exynos990")
        if not bad:
            same = len(common_in) - len(changed)
            print("  [ OK ]  ramdisk entries: %d, same order; %d byte for byte identical"
                  % (len(recs_out), same))
            if changed or added:
                print("  [ OK ]  the edit changed only: %s" % ", ".join(sorted(set(changed + added))))
            else:
                print("  [ OK ]  the edit changed nothing in the ramdisk")

        # The row diff of the fstab: the proof of what changed.
        fname = "fstab.exynos990" if "fstab.exynos990" in by_name_in else "first_stage_ramdisk/fstab.exynos990"
        if fname in by_name_in and fname in by_name_out:
            before_rows = [ln for ln in by_name_in[fname].data.decode("utf-8", "replace").splitlines()]
            after_rows = [ln for ln in by_name_out[fname].data.decode("utf-8", "replace").splitlines()]
            print("  fstab diff (%s):" % fname)
            for ln in after_rows:
                if ln not in before_rows:
                    print("    + " + ln)
            for ln in before_rows:
                if ln not in after_rows:
                    print("    - " + ln)

        # Same input, same edit, same boot: rebuild in a scratch folder.
        rebuilt = os.path.join(tmp, "boot.again")
        rc, log = run([sys.executable, os.path.join(ROOT, "hw", "boot", "lib", "ramdisk_edit.py"),
                       "--boot", spath, "--ref", ref, "--out", rebuilt])
        if rc != 0:
            bad.append("the edit ran again on the source and failed: %s"
                       % (log.strip().splitlines()[-1][:160] if log.strip() else "no message"))
        else:
            rb, rs = digest(rebuilt)
            if (rb, rs) != (zb, zs):
                bad.append("the edit run again on the source gives %d bytes, sha256 %s, not the boot.img of the zip (%d bytes, %s)"
                           % (rb, rs, zb, zs))
            else:
                print("  [ OK ]  same input, same edit, same boot: rebuilt sha256 %s" % rs)

        if bad:
            for b in bad:
                print("  [FAIL]  " + b)
            print("REFUSED: the boot.img of the zip is not the proven ramdisk edit")
            return 1
        print("BOOT EDIT: OK - the ramdisk edit changes the fstab and prop.default only")
        return 0
    finally:
        try:
            for n in os.listdir(tmp):
                os.unlink(os.path.join(tmp, n))
            os.rmdir(tmp)
        except OSError:
            pass


if __name__ == "__main__":
    sys.exit(main(sys.argv))
