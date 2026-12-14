#!/usr/bin/env bash
# build-base-zip.sh - build the ArtisanROM base restore zip for the S20 (x1s).
#
# The zip writes four partitions and nothing else:
#   boot, dtbo, vendor, odm   - the ArtisanROM Aether 4.0.2 hardware layer
#
# It does not write super, the GPT partition table, the bootloader, the
# recovery, vbmeta, the modem or EFS. It never erases or formats.
#
# The four images are not stored in this repository. They come from the ROM zip
# of the v0.1.0-pre release: boot.img and dtbo.img are files in it, vendor.img
# and odm.img are the two logical partitions inside super.img. Each image is
# checked against hw/base/base-images.sha256 before it goes into the zip.
#
#   bash hw/base/build-base-zip.sh
#   bash hw/base/build-base-zip.sh --images work/base       # images ready
#   bash hw/base/build-base-zip.sh --zip ~/OriginOS7-S20.zip # local ROM zip
#
# Then check it:
#   bash tools/audit/audit-zip.sh --deep out/OriginOS7-base-x1s.zip

set -uo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
ROOT=$(cd "$HERE/../.." && pwd)
OUT=${OUT:-$ROOT/out}
IMAGES=${IMAGES:-$ROOT/work/base}
ZIPSRC=${ZIPSRC:-release}
NAME=OriginOS7-base-x1s.zip

while [ $# -gt 0 ]; do
  case "$1" in
    --out) OUT=${2:-}; shift 2 ;;
    --images) IMAGES=${2:-}; shift 2 ;;
    --zip) ZIPSRC=${2:-}; shift 2 ;;
    -h|--help) sed -n '2,22p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "unknown option: $1"; exit 2 ;;
  esac
done

command -v python3 >/dev/null 2>&1 || { echo "python3 is required"; exit 2; }
command -v zip >/dev/null 2>&1 || { echo "zip is required"; exit 2; }
command -v sha256sum >/dev/null 2>&1 || { echo "sha256sum is required"; exit 2; }

MANIFEST=$HERE/base-images.sha256
[ -s "$MANIFEST" ] || { echo "ERROR: $MANIFEST is missing"; exit 1; }

echo "1. images"
if [ ! -s "$IMAGES/boot.img" ] || [ ! -s "$IMAGES/dtbo.img" ] \
   || [ ! -s "$IMAGES/vendor.img" ] || [ ! -s "$IMAGES/odm.img" ]; then
  echo "   some images are missing in $IMAGES: read them from the ROM zip"
  mkdir -p "$IMAGES" || exit 1
  python3 "$HERE/extract-base.py" --out "$IMAGES" --zip "$ZIPSRC" || exit 1
fi

BAD=0
while read -r SHA SIZE NAME_IMG; do
  [ -n "${NAME_IMG:-}" ] || continue
  F=$IMAGES/$NAME_IMG
  if [ ! -s "$F" ]; then
    echo "   MISSING $NAME_IMG"; BAD=1; continue
  fi
  RS=$(stat -c%s "$F")
  RH=$(sha256sum "$F" | cut -d' ' -f1)
  if [ "$RS" != "$SIZE" ] || [ "$RH" != "$SHA" ]; then
    echo "   MISMATCH $NAME_IMG: $RS bytes, sha256 $RH"
    echo "            expected: $SIZE bytes, sha256 $SHA"
    BAD=1
  else
    echo "   ok $NAME_IMG  $RS bytes  sha256 $RH"
  fi
done < "$MANIFEST"
[ "$BAD" = 0 ] || { echo "ERROR: the images do not match $MANIFEST. Nothing was built."; exit 1; }

BOOT=$(stat -c%s "$IMAGES/boot.img")
DTBO=$(stat -c%s "$IMAGES/dtbo.img")
VENDOR=$(stat -c%s "$IMAGES/vendor.img")
ODM=$(stat -c%s "$IMAGES/odm.img")

W="$OUT/base-work"
P="$W/pkg"
rm -rf "$W"
mkdir -p "$P/META-INF/com/google/android" || exit 1

echo "2. installer files"
cp "$IMAGES/boot.img" "$IMAGES/dtbo.img" "$IMAGES/vendor.img" "$IMAGES/odm.img" "$P/" || exit 1
# The size check holds the real size of the four images.
sed -e "s/^EXPECTED_BOOT=.*/EXPECTED_BOOT=$BOOT/" \
    -e "s/^EXPECTED_DTBO=.*/EXPECTED_DTBO=$DTBO/" \
    -e "s/^EXPECTED_VENDOR=.*/EXPECTED_VENDOR=$VENDOR/" \
    -e "s/^EXPECTED_ODM=.*/EXPECTED_ODM=$ODM/" \
    "$HERE/check-base.sh" > "$P/check-base.sh" || exit 1
chmod 0755 "$P/check-base.sh"
cp "$HERE/update-binary" "$P/META-INF/com/google/android/update-binary" || exit 1
chmod 0755 "$P/META-INF/com/google/android/update-binary"
cp "$HERE/updater-script" "$P/META-INF/com/google/android/updater-script" || exit 1

echo "3. manifests"
: > "$P/images.sha256"
for f in boot.img dtbo.img vendor.img odm.img; do
  S=$(stat -c%s "$P/$f")
  H=$(sha256sum "$P/$f" | cut -d' ' -f1)
  printf '%s  %s  %s\n' "$H" "$S" "$f" >> "$P/images.sha256"
done

{
  echo "Origin OS 7 - ArtisanROM base restore (x1s)"
  echo ""
  echo "This zip writes FOUR partitions and nothing else:"
  echo ""
  printf '  %-8s %s bytes\n' "boot" "$BOOT"
  printf '  %-8s %s bytes\n' "dtbo" "$DTBO"
  printf '  %-8s %s bytes\n' "vendor" "$VENDOR"
  printf '  %-8s %s bytes\n' "odm" "$ODM"
  echo ""
  echo "Files: ArtisanROM Aether 4.0.2 for x1s (boot, dtbo, vendor, odm)."
  echo ""
  echo "It does NOT write: super, the GPT partition table, the bootloader, the"
  echo "recovery, vbmeta, the modem or EFS. It never erases or formats."
  echo ""
  echo "vendor and odm are dynamic partitions: they are written to"
  echo "/dev/block/mapper/vendor and /dev/block/mapper/odm when the super table"
  echo "is mapped, else to /dev/block/by-name/vendor and /dev/block/by-name/odm."
  echo "With no super table the install stops and writes nothing."
  echo ""
  echo "Before the first write: model check, SHA256 of the four images, size of"
  echo "every partition, and a backup of boot and dtbo to"
  echo "/sdcard/OriginOS7-backup/. After every write the partition is read back"
  echo "and compared with its SHA256."
  echo ""
  echo "Install: TWRP > Install > this zip. Order: base, then the super table,"
  echo "then the ROM zip. See docs/BASE.md."
} > "$P/FLASH-INFO.txt"

for f in boot.img dtbo.img vendor.img odm.img check-base.sh images.sha256 FLASH-INFO.txt \
         META-INF/com/google/android/update-binary META-INF/com/google/android/updater-script; do
  [ -s "$P/$f" ] || { echo "ERROR: missing $f"; exit 1; }
done

echo "4. zip"
# Fixed timestamps and no extra fields: two builds of the same files give the
# same zip and the same SHA256.
find "$P" -exec touch -t 202601010000 {} + 2>/dev/null || true
rm -f "$OUT/$NAME"
( cd "$P" && zip -X -9 -q "$OUT/$NAME" \
    boot.img dtbo.img vendor.img odm.img check-base.sh images.sha256 FLASH-INFO.txt \
    META-INF/com/google/android/update-binary \
    META-INF/com/google/android/updater-script ) || exit 1

ZSZ=$(stat -c%s "$OUT/$NAME")
ZSH=$(sha256sum "$OUT/$NAME" | cut -d' ' -f1)
echo ""
echo "ZIP    $OUT/$NAME"
echo "SIZE   $ZSZ bytes"
echo "SHA256 $ZSH"
echo "IMAGES boot $BOOT, dtbo $DTBO, vendor $VENDOR, odm $ODM"
