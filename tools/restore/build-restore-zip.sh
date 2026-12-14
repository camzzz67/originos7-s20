#!/usr/bin/env bash
# build-restore-zip.sh - build the restore zip for the S20 (x1s).
#
# The zip writes one partition: super. It puts the dynamic partition table back
# to the five partitions the phone had (rom-v1: system, system_ext, product,
# vendor, odm), at their stock sizes, with no data in them. It writes nothing
# else: no boot, no dtbo, no vbmeta, no recovery, no bootloader, no modem, no
# EFS.
#
# Why no boot.img or dtbo.img: the table has no system, so the phone cannot boot
# Android from it. The ROM zip writes boot and dtbo itself. The ArtisanROM images
# are not in this repository and CREDITS.md says they are not redistributed
# here, so this zip does not carry them.
#
#   bash tools/restore/build-restore-zip.sh
#   bash tools/restore/build-restore-zip.sh --out /tmp/out --size 67108864
#
# The five sizes are the ones in hw/partitions/device-layout.tsv, and step 2
# reads them back with tools/super/lp-read.py before anything is zipped.
#
# Then check it:
#   bash tools/audit/audit-zip.sh out/OriginOS7-restore-super-x1s.zip

set -uo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
ROOT=$(cd "$HERE/../.." && pwd)
OUT=${OUT:-$ROOT/out}
SIZE=67108864
DEVICE=9432989696
NAME=OriginOS7-restore-super-x1s.zip
LPREAD=${LPREAD:-$ROOT/tools/super/lp-read.py}

while [ $# -gt 0 ]; do
  case "$1" in
    --out) OUT=${2:-}; shift 2 ;;
    --size) SIZE=${2:-}; shift 2 ;;
    --device) DEVICE=${2:-}; shift 2 ;;
    -h|--help) sed -n '2,22p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "unknown option: $1"; exit 2 ;;
  esac
done

case "${SIZE}${DEVICE}" in
  ''|*[!0-9]*) echo "size and device must be numbers"; exit 2 ;;
esac

command -v python3 >/dev/null 2>&1 || { echo "python3 is required"; exit 2; }
command -v zip >/dev/null 2>&1 || { echo "zip is required"; exit 2; }

W="$OUT/restore-work"
P="$W/pkg"
rm -rf "$W"
mkdir -p "$P/META-INF/com/google/android" || exit 1

echo "1. super table with the five stock partitions"
python3 "$HERE/make-stock-super.py" "$P/super.img" --size "$SIZE" --device "$DEVICE" || exit 1

echo "2. read the table back"
if ! python3 "$LPREAD" "$P/super.img" \
     system=7258865664 system_ext=357175296 product=391098368 \
     vendor=1072431104 odm=540672 > "$W/lp-read.log" 2>&1; then
  echo "ERROR: the reader refuses the table:"; cat "$W/lp-read.log"; exit 1
fi
sed -n '/^partition/p;/^TABLE/p' "$W/lp-read.log"

echo "3. installer files"
sed "s/EXPECTED_BYTES/$SIZE/" "$ROOT/assets/check-super.sh" > "$P/check-super.sh" || exit 1
chmod 0755 "$P/check-super.sh"
cp "$HERE/update-binary" "$P/META-INF/com/google/android/update-binary" || exit 1
chmod 0755 "$P/META-INF/com/google/android/update-binary"
cp "$HERE/updater-script" "$P/META-INF/com/google/android/updater-script" || exit 1

SHA=$(sha256sum "$P/super.img" | cut -d' ' -f1)
printf '%s  super.img\n' "$SHA" > "$P/super.sha256"
printf '%s  %s  super.img\n' "$SHA" "$SIZE" > "$P/images.sha256"

{
  echo "Origin OS 7 - restore the super partition (x1s)"
  echo ""
  echo "This zip writes ONE partition: super."
  echo ""
  printf '  %-8s %s bytes\n' "super" "$SIZE"
  echo ""
  echo "It replaces the dynamic partition table with the table the phone had:"
  echo "five partitions, the sizes of rom-v1, and no data."
  echo ""
  echo "  partition      table bytes"
  printf '  %-12s %11s\n' system 7258865664
  printf '  %-12s %11s\n' system_ext 357175296
  printf '  %-12s %11s\n' product 391098368
  printf '  %-12s %11s\n' vendor 1072431104
  printf '  %-12s %11s\n' odm 540672
  printf '  %-12s %11s\n' total 9080111104
  echo ""
  echo "The device holds $DEVICE bytes; 352878592 bytes stay free after the five."
  echo ""
  echo "Each partition is one zero extent: it reads as zeros, and no byte of the"
  echo "previous ROM can be read through this table. They are writable, so an"
  echo "installer that writes each image in place can use them."
  echo ""
  echo "What it does NOT do:"
  echo "  - it does not erase the bytes after the first 64 MiB of super; the table"
  echo "    points at none of them;"
  echo "  - it restores no file: system, product, vendor and odm are empty;"
  echo "  - it also writes nothing else: no boot, dtbo, vbmeta, recovery,"
  echo "    bootloader, modem, EFS;"
  echo "  - it cannot undo a boot, a dtbo or a vendor partition already overwritten."
  echo ""
  echo "A phone with this table has no system: it cannot boot Android until a ROM"
  echo "zip is installed over it."
  echo ""
  echo "Before writing, boot and dtbo are saved to /sdcard/OriginOS7-backup/."
  echo "After writing, the partition is read back and compared with the SHA256."
  echo ""
  echo "Install: TWRP > Install > this zip. Then flash the ROM zip."
} > "$P/FLASH-INFO.txt"

for f in super.img check-super.sh super.sha256 images.sha256 FLASH-INFO.txt \
         META-INF/com/google/android/update-binary META-INF/com/google/android/updater-script; do
  [ -s "$P/$f" ] || { echo "ERROR: missing $f"; exit 1; }
done

echo "4. zip"
# Fixed timestamps and no extra fields: two builds of the same files give the
# same zip and the same SHA256, on any machine.
find "$P" -exec touch -t 202601010000 {} + 2>/dev/null || true
rm -f "$OUT/$NAME"
( cd "$P" && zip -X -9 -q "$OUT/$NAME" \
    super.img check-super.sh super.sha256 images.sha256 FLASH-INFO.txt \
    META-INF/com/google/android/update-binary \
    META-INF/com/google/android/updater-script ) || exit 1

ZSZ=$(stat -c%s "$OUT/$NAME")
ZSH=$(sha256sum "$OUT/$NAME" | cut -d' ' -f1)
rm -rf "$W"
echo ""
echo "ZIP   $OUT/$NAME"
echo "SIZE  $ZSZ bytes"
echo "SHA256 $ZSH"
echo "SUPER $SIZE bytes, sha256 $SHA"
