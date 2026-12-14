#!/usr/bin/env bash
# rebuild-vendor.sh - one SELinux fragment, one vendor image, one small zip.
#
# What it does, in order:
#   1. checks the base vendor image against a manifest (sha256 and size),
#   2. extracts it (ext4 by debugfs, EROFS by fsck.erofs),
#   3. appends one CIL fragment to vendor/etc/selinux/vendor_sepolicy.cil,
#   4. compiles the whole policy with secilc, and stops if it does not compile,
#   5. rebuilds vendor.img as EROFS with the options of the build,
#   6. packs OriginOS7-vendor-x1s.zip, whose installer writes vendor and nothing
#      else, checks the sha256 before the write, and reads the partition back.
#
# What it refuses: a base image that does not match its manifest, a missing or
# empty fragment, a policy that does not compile, an image bigger than the
# partition, an existing zip (unless --force), a missing secilc (unless
# --no-compile-check). It never writes super, boot, dtbo, odm or the GPT.
#
# Default base: work/base/vendor.img, sha256 and size read in
# hw/base/base-images.sha256 (1c08aef3...c321a2, 1 072 431 104 bytes).
# Default fragment: hw/camera/sepolicy/camera-aidl.cil.
#
# Exit codes: 0 built; 2 bad usage; 3 a tool is missing; 10 base mismatch;
#             11 cannot extract; 12 no policy file in the image; 13 bad fragment;
#             20 secilc missing; 21 the policy does not compile; 22 mkfs.erofs
#             failed; 30 image too big; 40 zip already present; 41 packaging
#             failed.
#
# Nothing here is applied by default: this script runs only when called.

set -uo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
ROOT=$(cd "$HERE/../.." && pwd)

IMG=${IMG:-$ROOT/work/base/vendor.img}
FRAG=${FRAG:-$ROOT/hw/camera/sepolicy/camera-aidl.cil}
OUT=${OUT:-$ROOT/out}
WORK=${WORK:-$OUT/vendor-rebuild}
MANIFEST=${MANIFEST:-$ROOT/hw/base/base-images.sha256}
NAME=OriginOS7-vendor-x1s.zip
# The vendor partition of the S20 x1s, from hw/partitions/device-layout.tsv.
PART_MAX=1072431104
CHECK_POLICY=1
FORCE=0
PLAT_CIL=${PLAT_CIL:-}
SECILC=${SECILC_BIN:-secilc}

say()  { printf '%s\n' "$*"; }
ok()   { printf 'OK    %s\n' "$*"; }
warn() { printf 'WARN  %s\n' "$*" >&2; }
die()  { local code=$1; shift; printf 'ERROR %s\n' "$*" >&2; exit "$code"; }

usage() { sed -n '2,30p' "$0" | sed 's/^# \{0,1\}//'; exit 0; }

while [ $# -gt 0 ]; do
  case "$1" in
    --img) IMG=${2:-}; shift 2 ;;
    --cil) FRAG=${2:-}; shift 2 ;;
    --out) OUT=${2:-}; shift 2 ;;
    --work) WORK=${2:-}; shift 2 ;;
    --manifest) MANIFEST=${2:-}; shift 2 ;;
    --plat-cil) PLAT_CIL=${2:-}; shift 2 ;;
    --no-compile-check) CHECK_POLICY=0; shift ;;
    --force) FORCE=1; shift ;;
    -h|--help) usage ;;
    *) die 2 "unknown option: $1" ;;
  esac
done

OUTZIP=$OUT/$NAME

say "1. tools"
for t in sha256sum awk stat zip unzip; do
  command -v "$t" >/dev/null 2>&1 || die 3 "$t is missing"
done
ok "sha256sum, awk, stat, zip, unzip"

say
say "2. base image"
[ -s "$IMG" ] || die 10 "no base image at $IMG (see hw/base/README.md)"
[ -s "$MANIFEST" ] || die 10 "no manifest at $MANIFEST"
read -r WANT_SHA WANT_SIZE <<EOF
$(awk -v n="vendor.img" '$3==n {print $1, $2; exit}' "$MANIFEST")
EOF
[ -n "${WANT_SHA:-}" ] || die 10 "$MANIFEST has no line for vendor.img"
GOT_SIZE=$(stat -c%s "$IMG")
GOT_SHA=$(sha256sum "$IMG" | awk '{print $1}')
if [ "$GOT_SIZE" != "$WANT_SIZE" ] || [ "$GOT_SHA" != "$WANT_SHA" ]; then
  say "   base   $IMG"
  say "   got    $GOT_SIZE bytes, sha256 $GOT_SHA"
  say "   wanted $WANT_SIZE bytes, sha256 $WANT_SHA"
  die 10 "the base image does not match $MANIFEST. Nothing was built."
fi
ok "base $GOT_SIZE bytes, sha256 $GOT_SHA"

if [ -e "$OUTZIP" ] && [ "$FORCE" != 1 ]; then
  die 40 "$OUTZIP already exists. Move it, or pass --force."
fi

say
say "3. extract"
TREE=$WORK/tree
rm -rf "$WORK"
mkdir -p "$TREE" "$OUT" || die 11 "cannot create $TREE"
MAGIC_EXT4=$(od -An -tx1 -j1080 -N2 "$IMG" | tr -d ' \n')
MAGIC_EROFS=$(od -An -tx1 -j1024 -N4 "$IMG" | tr -d ' \n')
if [ "$MAGIC_EROFS" = "e2e1f5e0" ]; then
  command -v fsck.erofs >/dev/null 2>&1 || die 3 "fsck.erofs is missing (package erofs-utils)"
  fsck.erofs --extract="$TREE" "$IMG" >"$WORK/extract.log" 2>&1 \
    || die 11 "fsck.erofs failed: see $WORK/extract.log"
  ok "EROFS tree extracted"
elif [ "$MAGIC_EXT4" = "53ef" ]; then
  command -v debugfs >/dev/null 2>&1 || die 3 "debugfs is missing (package e2fsprogs)"
  debugfs -R "rdump / $TREE" "$IMG" >"$WORK/extract.log" 2>&1 \
    || die 11 "debugfs failed: see $WORK/extract.log"
  ok "ext4 tree extracted"
else
  die 11 "$IMG is neither EROFS nor ext4 (magic $MAGIC_EXT4 / $MAGIC_EROFS)"
fi

say
say "4. policy"
CIL=$TREE/etc/selinux/vendor_sepolicy.cil
FCTX=$TREE/etc/selinux/vendor_file_contexts
[ -s "$CIL" ] || die 12 "the image carries no vendor/etc/selinux/vendor_sepolicy.cil"
[ -s "$FCTX" ] || die 12 "the image carries no vendor/etc/selinux/vendor_file_contexts"
[ -s "$FRAG" ] || die 13 "no fragment at $FRAG"
cp "$CIL" "$WORK/vendor_sepolicy.cil.base" || die 12 "cannot save the original CIL"
mkdir -p "$WORK/plat"
# The public platform CIL of the vendor, useful for the check below.
if [ -s "$TREE/etc/selinux/plat_pub_versioned.cil" ] && [ -z "$PLAT_CIL" ]; then
  PLAT_CIL=$TREE/etc/selinux/plat_pub_versioned.cil
fi

# Refuse a fragment that is not CIL at all: one statement per non-comment line.
BAD=0
while IFS= read -r line; do
  case "$line" in
    ''|\;*|'(allow '*) : ;;
    *) BAD=$((BAD+1)); printf '   not a CIL statement: %s\n' "$line" >&2 ;;
  esac
done < "$FRAG"
[ "$BAD" -eq 0 ] || die 13 "$FRAG has $BAD line(s) that are not CIL statements"

# Remove a block written by an earlier run, then append the current fragment.
awk '
  /^;; --- begin rebuild-vendor fragment ---$/ { skip=1; next }
  /^;; --- end rebuild-vendor fragment ---$/   { skip=0; next }
  skip!=1 { print }
' "$CIL" > "$WORK/cil.clean" || die 13 "cannot clean the CIL"
{
  printf ';; --- begin rebuild-vendor fragment ---\n'
  grep -v '^$' "$FRAG"
  printf ';; --- end rebuild-vendor fragment ---\n'
} >> "$WORK/cil.clean" || die 13 "cannot append the fragment"
cp "$WORK/cil.clean" "$CIL" || die 13 "cannot write the CIL"
ADDED=$(grep -c '^(allow ' "$FRAG")
ok "fragment from $FRAG: $ADDED allow rule(s), CIL now $(stat -c%s "$CIL") bytes"

say
say "5. policy compile"
if [ "$CHECK_POLICY" = 0 ]; then
  warn "--no-compile-check: the policy was NOT compiled. A syntax error stops the boot."
else
  command -v "$SECILC" >/dev/null 2>&1 || {
    cp "$WORK/vendor_sepolicy.cil.base" "$CIL"
    die 20 "$SECILC is missing. Build it from the Android tree, or pass --no-compile-check."
  }
  [ -n "$PLAT_CIL" ] && [ -s "$PLAT_CIL" ] || {
    cp "$WORK/vendor_sepolicy.cil.base" "$CIL"
    die 20 "no platform CIL found (looked for etc/selinux/plat_pub_versioned.cil)."
  }
  "$SECILC" -o /dev/null -f /dev/null "$PLAT_CIL" "$CIL" >"$WORK/secilc.log" 2>&1
  if [ $? -ne 0 ]; then
    cp "$WORK/vendor_sepolicy.cil.base" "$CIL"
    sed -n '1,10p' "$WORK/secilc.log" >&2
    die 21 "secilc refused the policy. The original CIL is back in the tree."
  fi
  ok "secilc accepted $PLAT_CIL + the vendor CIL with the fragment"
fi

say
say "6. rebuild the image"
command -v mkfs.erofs >/dev/null 2>&1 || die 3 "mkfs.erofs is missing (package erofs-utils)"
NEW=$WORK/vendor.img
rm -f "$NEW"
mkfs.erofs -zlz4hc,12 --mount-point=/vendor \
  --file-contexts="$FCTX" \
  ${IMG_UUID:+--uuid="$IMG_UUID"} \
  "$NEW" "$TREE" >"$WORK/mkfs.log" 2>&1 || {
    sed -n '1,10p' "$WORK/mkfs.log" >&2
    die 22 "mkfs.erofs failed"
  }
[ -s "$NEW" ] || die 22 "mkfs.erofs wrote no image"
NEW_SIZE=$(stat -c%s "$NEW")
LIMIT=$PART_MAX
[ "$WANT_SIZE" -lt "$LIMIT" ] && LIMIT=$WANT_SIZE
if [ "$NEW_SIZE" -gt "$LIMIT" ]; then
  die 30 "new image is $NEW_SIZE bytes, above the $LIMIT limit. Nothing was packed."
fi
NEW_SHA=$(sha256sum "$NEW" | awk '{print $1}')
ok "vendor.img $NEW_SIZE bytes, sha256 $NEW_SHA"

say
say "7. package"
IMGDIR=$WORK/images
mkdir -p "$IMGDIR" || die 41 "cannot create $IMGDIR"
cp "$NEW" "$IMGDIR/vendor.img" || die 41 "cannot copy the image"
IMG_SHA=$(sha256sum "$IMGDIR/vendor.img" | awk '{print $1}')

PKG=$WORK/pkg
mkdir -p "$PKG/META-INF/com/google/android" || die 41 "cannot create the package"
cp "$IMGDIR/vendor.img" "$PKG/vendor.img" || die 41 "cannot copy the image"
sed -e "s/^EXPECTED_VENDOR=.*/EXPECTED_VENDOR=$NEW_SIZE/" \
    -e "s/^EXPECTED_ODM=.*/EXPECTED_ODM=0/" \
    "$HERE/check-vendor.sh" > "$PKG/check-vendor.sh" || die 41 "cannot write check-vendor.sh"
chmod 0755 "$PKG/check-vendor.sh"
cp "$HERE/update-binary" "$PKG/META-INF/com/google/android/update-binary" || die 41 "no update-binary"
chmod 0755 "$PKG/META-INF/com/google/android/update-binary"
cp "$HERE/updater-script" "$PKG/META-INF/com/google/android/updater-script" || die 41 "no updater-script"
printf '%s  %s  %s\n' "$IMG_SHA" "$NEW_SIZE" vendor.img > "$PKG/images.sha256" || die 41 "cannot write images.sha256"

{
  echo "Origin OS 7 - vendor layer, rebuilt with one SELinux fragment (x1s)"
  echo ""
  echo "This zip writes the vendor partition. It carries no odm image."
  echo ""
  printf '  %-8s %s bytes\n' "vendor" "$NEW_SIZE"
  echo "  odm      not written (no odm image in this package)"
  echo ""
  echo "Fragment: $(basename "$FRAG")"
  echo "Image:    sha256 $IMG_SHA"
  echo ""
  echo "It does NOT write: boot, dtbo, super, the GPT partition table, the bootloader,"
  echo "the recovery, vbmeta, the modem or EFS. It never erases or formats."
  echo ""
  echo "vendor is a dynamic partition: it is written to /dev/block/mapper/vendor when"
  echo "the super table is mapped, else to /dev/block/by-name/vendor."
  echo ""
  echo "Before the write: model check, sha256 of the image, size of the partition,"
  echo "and a backup of the current vendor to /sdcard/OriginOS7-backup/ when there is"
  echo "room. After the write the partition is read back and compared with the sha256."
  echo ""
  echo "Rollback: flash OriginOS7-base-x1s.zip (release base-v1.0.0)."
} > "$PKG/FLASH-INFO.txt" || die 41 "cannot write FLASH-INFO.txt"

FILES="vendor.img check-vendor.sh images.sha256 FLASH-INFO.txt META-INF/com/google/android/update-binary META-INF/com/google/android/updater-script"
for f in $FILES; do
  [ -s "$PKG/$f" ] || die 41 "package file $f is missing"
done
find "$PKG" -exec touch -t 202601010000 {} + 2>/dev/null || true
rm -f "$OUTZIP"
( cd "$PKG" && zip -X -9 -q "$OUTZIP" $FILES ) || die 41 "zip failed"
[ -s "$OUTZIP" ] || die 41 "zip wrote no file"
ZIP_SHA=$(sha256sum "$OUTZIP" | awk '{print $1}')
ZIP_SIZE=$(stat -c%s "$OUTZIP")
ok "$OUTZIP $ZIP_SIZE bytes, sha256 $ZIP_SHA"

say
say "8. read the zip back"
GOT=$(unzip -p "$OUTZIP" vendor.img | sha256sum | awk '{print $1}')
[ "$GOT" = "$IMG_SHA" ] || die 41 "the image inside the zip is not the image just built"
ok "the vendor.img inside the zip is the image just built"
unzip -l "$OUTZIP" | awk 'NR>3 && $4!="" {print "   " $4}'

say
say "DONE"
say "  image $NEW"
say "  zip   $OUTZIP"
say "  flash the zip from TWRP. It writes vendor only."
exit 0
