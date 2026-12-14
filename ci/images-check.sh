#!/usr/bin/env bash
# Stage 19: three checks on the images the build just produced.
#
# 1. EROFS. The Artisan kernel 4.19 reads only some EROFS images. This stage
#    reads the superblock (magic, block size, feature bits), runs fsck.erofs on
#    the image, and reports the four bytes at offset 9296 the other measurements
#    name. On the images this build makes those four bytes are ordinary file
#    data, not the compression code the measurement expects: the stage says so
#    and does not refuse the image for it.
# 2. odm carries a precompiled SELinux policy for Android 11, and the system
#    carries plat_sepolicy_and_mapping.sha256. When the two agree, init uses the
#    factory precompiled policy; when they differ, init compiles the policy
#    itself. This stage writes the verdict, it changes nothing.
# 3. The boot image was rewritten by hw/boot/05-ramdisk-fstab.sh. This stage
#    opens the boot.img this run packs and reads the fstab and prop.default
#    inside it: a system row in ext4 before the erofs one, product in nofail,
#    and ro.sf.lcd_density=600. KERNEL_BOOT wins here exactly as it does in
#    ci/build12.sh, so this stage reads the file the zip carries.
#
# This stage writes reports/images-check.txt. Exit 1 when check 3 fails, or when
# an image is not a readable EROFS at all.
set -uo pipefail
W="${WORK:-$PWD/work}"; R="$PWD/reports/last-run.md"; O="$PWD/out"
C="$PWD/reports/images-check.txt"
HERE=$(cd "$(dirname "$0")" && pwd)
BAD=0

: > "$C"
say() { echo "$*" >> "$C"; }

# one file out of an EROFS image: fsck.erofs --path with the two prefixes this
# build uses, then a read-only loop mount. Sets PICK to the found file.
pick() { # pick <img> <rel>  -> echoes the local path, empty when not read
  img=$1; rel=$2
  tmp=$(mktemp -d)
  for pre in "" "/system"; do
    if sudo fsck.erofs --extract="$tmp" --path="$pre/$rel" "$img" >/dev/null 2>&1; then
      f=$(find "$tmp" -name "$(basename "$rel")" 2>/dev/null | head -1)
      if [ -n "$f" ]; then cp -f "$f" "$tmp/pick" 2>/dev/null && { echo "$tmp/pick"; rm -rf "$tmp"; return 0; }; fi
    fi
  done
  mnt=$(mktemp -d)
  if sudo mount -o loop,ro "$img" "$mnt" 2>/dev/null; then
    for pre in "" "system"; do
      if [ -f "$mnt/$pre/$rel" ]; then
        cp -f "$mnt/$pre/$rel" "$tmp/pick" && sudo umount "$mnt" && rmdir "$mnt" 2>/dev/null
        echo "$tmp/pick"; return 0
      fi
    done
    sudo umount "$mnt"; rmdir "$mnt" 2>/dev/null
  fi
  rm -rf "$tmp"
  return 1
}

say "IMAGES - $(date -Iseconds)"
say ""
say "== 1. EROFS: superblock, readability, and the four bytes at 9296"
for n in system system_ext product vendor odm; do
  f="$O/$n.img"
  [ -s "$f" ] || { say "   $n: absent, not checked"; continue; }
  magic=$(od -An -tx1 -N4 -j1024 "$f" | tr -d ' \n')
  if [ "$magic" != "e2e1f5e0" ]; then
    say "   $n: not EROFS (superblock magic $magic)"; BAD=1; continue
  fi
  blk=$(od -An -tu1 -N1 -j1036 "$f" | tr -d ' ')
  incomp=$(od -An -tx4 -N4 -j1104 "$f" | tr -d ' ')
  word=$(od -An -tx1 -N4 -j9296 "$f" | tr -d ' \n')
  fsck.erofs "$f" >/dev/null 2>&1
  rc=$?
  say "   $n: magic ok, block size $((1<<blk)), feature_incompat 0x$incomp, fsck.erofs exit $rc, bytes at 9296: $word"
  [ "$blk" = "12" ] || { say "      BAD block size is not 4096"; BAD=1; }
  [ "$rc" = "0" ] || { say "      BAD fsck.erofs cannot read the image"; BAD=1; }
  case "$word" in
    00000000|01000000|00000001|01000001) say "      compression code in {0,1}: the measurement holds here" ;;
    *) say "      not 0 or 1: the measurement does not hold on this image (ordinary data at that offset)" ;;
  esac
done

say ""
say "== 2. odm precompiled policy against the system policy"
odm_sha=""; sys_sha=""
if [ -s "$O/odm.img" ]; then
  f=$(pick "$O/odm.img" "etc/selinux/precompiled_sepolicy.plat_sepolicy_and_mapping.sha256")
  if [ -n "$f" ]; then odm_sha=$(tr -d ' \n' < "$f"); rm -f "$f"; fi
  if [ -z "$odm_sha" ]; then
    # the odm image is 528 Kio: extract all of it and look
    tmp=$(mktemp -d)
    sudo fsck.erofs --extract="$tmp" "$O/odm.img" >/dev/null 2>&1
    f=$(find "$tmp" -name 'precompiled_sepolicy.plat_sepolicy_and_mapping.sha256' 2>/dev/null | head -1)
    [ -n "$f" ] && odm_sha=$(tr -d ' \n' < "$f")
    rm -rf "$tmp"
  fi
fi
if [ -s "$O/system.img" ]; then
  f=$(pick "$O/system.img" "etc/selinux/plat_sepolicy_and_mapping.sha256")
  if [ -n "$f" ]; then sys_sha=$(tr -d ' \n' < "$f"); rm -f "$f"; fi
fi
say "   odm    precompiled: ${odm_sha:-not read}"
say "   system platform: ${sys_sha:-not read}"
if [ -n "$odm_sha" ] && [ -n "$sys_sha" ]; then
  if [ "$odm_sha" = "$sys_sha" ]; then
    say "   VERDICT: equal, init would use the factory precompiled policy"
  else
    say "   VERDICT: different, init compiles the policy itself"
  fi
else
  say "   VERDICT: not proven, one of the two files was not read"
fi

say ""
say "== 3. boot.img as produced (fstab and prop.default inside the ramdisk)"
BOOT="${KERNEL_BOOT:-$W/art/boot.img}"
if [ ! -s "$BOOT" ]; then
  say "   boot.img absent, not checked"
  BAD=1
else
  out=$(python3 - "$BOOT" "$HERE/../hw/boot/lib" <<'PY'
import gzip, importlib.util, os, sys
boot, lib = sys.argv[1], sys.argv[2]

def load(name):
    spec = importlib.util.spec_from_file_location(name, os.path.join(lib, name + ".py"))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod

bi = load("bootimg_ramdisk")
cpio = load("ramdisk_cpio")
img = bi.read(boot)
recs = {r.name: r for r in cpio.read(gzip.decompress(img["ramdisk"]))}
fstab = ""
for name in ("fstab.exynos990", "first_stage_ramdisk/fstab.exynos990"):
    if name in recs:
        fstab = recs[name].data.decode("utf-8", "replace")
        break
prop = recs.get("prop.default")
prop = prop.data.decode("utf-8", "replace") if prop else ""

# Every row, in file order: /system appears twice in the reference fstab, once
# in ext4 and once in erofs, and the first one must be the ext4 one.
rows = []
for line in fstab.splitlines():
    line = line.split("#", 1)[0].strip()
    if not line:
        continue
    cols = line.split()
    if len(cols) >= 5:
        rows.append((cols[1], cols[2], cols[4]))
system = [(fstype, flags) for mnt, fstype, flags in rows if mnt == "/system"]
product = [(fstype, flags) for mnt, fstype, flags in rows if mnt == "/product"]
bad = []
if not any(t == "ext4" for t, _ in system):
    bad.append("no /system row in ext4 (rows: %s)" % (system,))
elif system and system[0][0] != "ext4":
    bad.append("the first /system row is %s, want ext4 first (rows: %s)"
               % (system[0][0], system))
if not any("nofail" in f for _, f in product):
    bad.append("no /product row with nofail (rows: %s)" % (product,))
if "ro.sf.lcd_density=600" not in prop.splitlines():
    bad.append("prop.default has no ro.sf.lcd_density=600")
print("system rows %s | product rows %s | density %s"
      % (system, product, "600" if "ro.sf.lcd_density=600" in prop.splitlines() else "missing"))
for b in bad:
    print("BAD " + b)
sys.exit(1 if bad else 0)
PY
)
  echo "$out" | sed 's/^/   /' >> "$C"
  echo "$out" | grep -q "^BAD " && BAD=1
fi

say ""
if [ "$BAD" = 0 ]; then
  say "VERDICT: PASS"
else
  say "VERDICT: FAIL"
fi

{
  echo ""
  echo "## 24. Images check"
  echo ""
  sed 's/^/  /' "$C"
} >> "$R"
cat "$C"
[ "$BAD" = 0 ]
