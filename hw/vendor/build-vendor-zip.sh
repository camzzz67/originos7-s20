#!/usr/bin/env bash
# build-vendor-zip.sh - build the vendor replacement zip for the S20 (x1s).
#
# The zip writes the vendor partition, and odm too when an odm image is given.
# It writes nothing else: no boot, no dtbo, no super, no GPT, no bootloader,
# no recovery, no vbmeta, no modem, no EFS. It never erases or formats.
#
# The images are not stored in this repository. They are read from
# work/vendor/ and checked against hw/vendor/vendor-images.sha256:
#
#   vendor.img  LineageOS 24.0 x1s, build 20261211 (Android 17, level 7)
#   odm.img     optional, no verified source yet (see docs/VENDOR.md)
#
# Get vendor.img with hw/vendor/fetch-vendor.sh.
#
#   bash hw/vendor/build-vendor-zip.sh
#   bash hw/vendor/build-vendor-zip.sh --images work/vendor
#   bash hw/vendor/build-vendor-zip.sh --out out
#
# Then check it:
#   bash tools/audit/audit-zip.sh --deep out/OriginOS7-vendor-x1s.zip

set -uo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
ROOT=$(cd "$HERE/../.." && pwd)
OUT=${OUT:-$ROOT/out}
IMAGES=${IMAGES:-$ROOT/work/vendor}
NAME=OriginOS7-vendor-x1s.zip

while [ $# -gt 0 ]; do
  case "$1" in
    --out) OUT=${2:-}; shift 2 ;;
    --images) IMAGES=${2:-}; shift 2 ;;
    -h|--help) sed -n '2,24p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "unknown option: $1"; exit 2 ;;
  esac
done

command -v sha256sum >/dev/null 2>&1 || { echo "sha256sum is required"; exit 2; }
command -v zip >/dev/null 2>&1 || { echo "zip is required"; exit 2; }

MANIFEST=$HERE/vendor-images.sha256
[ -s "$MANIFEST" ] || { echo "ERROR: $MANIFEST is missing"; exit 1; }

echo "1. images"
[ -s "$IMAGES/vendor.img" ] || {
  echo "ERROR: $IMAGES/vendor.img is missing. Run hw/vendor/fetch-vendor.sh first."
  exit 1
}
[ -s "$IMAGES/odm.img" ] || echo "   no odm.img: the zip will write vendor only"

BAD=0
HAVE_VENDOR=0
HAVE_ODM=0
while read -r SHA SIZE NAME_IMG; do
  [ -n "${NAME_IMG:-}" ] || continue
  case "$SHA" in \#*) continue ;; esac
  F=$IMAGES/$NAME_IMG
  [ -s "$F" ] || { echo "   MISSING $NAME_IMG"; BAD=1; continue; }
  RS=$(stat -c%s "$F")
  RH=$(sha256sum "$F" | cut -d' ' -f1)
  if [ "$RS" != "$SIZE" ] || [ "$RH" != "$SHA" ]; then
    echo "   MISMATCH $NAME_IMG: $RS bytes, sha256 $RH"
    echo "             expected: $SIZE bytes, sha256 $SHA"
    BAD=1
  else
    echo "   ok $NAME_IMG  $RS bytes  sha256 $RH"
  fi
  [ "$NAME_IMG" = vendor.img ] && HAVE_VENDOR=1
  [ "$NAME_IMG" = odm.img ] && HAVE_ODM=1
done < "$MANIFEST"
[ "$BAD" = 0 ] || { echo "ERROR: the images do not match $MANIFEST. Nothing was built."; exit 1; }
[ "$HAVE_VENDOR" = 1 ] || { echo "ERROR: $MANIFEST lists no vendor.img"; exit 1; }

# An odm image with no manifest line cannot be verified: refuse it.
if [ -s "$IMAGES/odm.img" ] && [ "$HAVE_ODM" = 0 ]; then
  echo "ERROR: $IMAGES/odm.img is present but $MANIFEST has no line for it."
  echo "       Add its sha256 and its size to the manifest, or remove the file."
  exit 1
fi

VENDOR=$(stat -c%s "$IMAGES/vendor.img")
ODM=0
[ "$HAVE_ODM" = 1 ] && ODM=$(stat -c%s "$IMAGES/odm.img")

W="$OUT/vendor-work"
P="$W/pkg"
rm -rf "$W"
mkdir -p "$P/META-INF/com/google/android" || exit 1

echo "2. installer files"
cp "$IMAGES/vendor.img" "$P/" || exit 1
[ "$HAVE_ODM" = 1 ] && { cp "$IMAGES/odm.img" "$P/" || exit 1; }
sed -e "s/^EXPECTED_VENDOR=.*/EXPECTED_VENDOR=$VENDOR/" \
    -e "s/^EXPECTED_ODM=.*/EXPECTED_ODM=$ODM/" \
    "$HERE/check-vendor.sh" > "$P/check-vendor.sh" || exit 1
chmod 0755 "$P/check-vendor.sh"
cp "$HERE/update-binary" "$P/META-INF/com/google/android/update-binary" || exit 1
chmod 0755 "$P/META-INF/com/google/android/update-binary"
cp "$HERE/updater-script" "$P/META-INF/com/google/android/updater-script" || exit 1

echo "3. manifests"
: > "$P/images.sha256"
for f in vendor.img odm.img; do
  [ -s "$P/$f" ] || continue
  S=$(stat -c%s "$P/$f")
  H=$(sha256sum "$P/$f" | cut -d' ' -f1)
  printf '%s  %s  %s\n' "$H" "$S" "$f" >> "$P/images.sha256"
done

{
  echo "Origin OS 7 - vendor layer replacement (x1s)"
  echo ""
  echo "This zip writes the vendor partition, and odm too when odm.img is in it."
  echo ""
  printf '  %-8s %s bytes\n' "vendor" "$VENDOR"
  if [ "$HAVE_ODM" = 1 ]; then
    printf '  %-8s %s bytes\n' "odm" "$ODM"
  else
    echo "  odm      not written (no odm image in this package)"
  fi
  echo ""
  echo "vendor: LineageOS 24.0 for x1s, build 20261211, Android 17, VINTF target-level 7."
  echo ""
  echo "It does NOT write: boot, dtbo, super, the GPT partition table, the bootloader,"
  echo "the recovery, vbmeta, the modem or EFS. It never erases or formats."
  echo ""
  echo "vendor and odm are dynamic partitions: they are written to"
  echo "/dev/block/mapper/vendor and /dev/block/mapper/odm when the super table"
  echo "is mapped, else to /dev/block/by-name/vendor and /dev/block/by-name/odm."
  echo ""
  echo "Before the first write: model check, SHA256 of every image, size of every"
  echo "partition, and a backup of the current vendor to /sdcard/OriginOS7-backup/"
  echo "when there is room. After the write the partition is read back and compared"
  echo "with its SHA256."
  echo ""
  echo "Rollback: flash OriginOS7-base-x1s.zip (release base-v1.0.0)."
} > "$P/FLASH-INFO.txt"

FILES="vendor.img check-vendor.sh images.sha256 FLASH-INFO.txt META-INF/com/google/android/update-binary META-INF/com/google/android/updater-script"
[ "$HAVE_ODM" = 1 ] && FILES="vendor.img odm.img $FILES"
for f in $FILES; do
  [ -s "$P/$f" ] || { echo "ERROR: missing $f"; exit 1; }
done

echo "4. zip"
find "$P" -exec touch -t 202601010000 {} + 2>/dev/null || true
rm -f "$OUT/$NAME"
( cd "$P" && zip -X -9 -q "$OUT/$NAME" $FILES ) || exit 1

ZSZ=$(stat -c%s "$OUT/$NAME")
ZSH=$(sha256sum "$OUT/$NAME" | cut -d' ' -f1)
echo ""
echo "ZIP    $OUT/$NAME"
echo "SIZE   $ZSZ bytes"
echo "SHA256 $ZSH"
echo "IMAGES vendor $VENDOR${ODM:+, odm $ODM}"
