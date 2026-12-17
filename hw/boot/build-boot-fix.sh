#!/usr/bin/env bash
# build-boot-fix.sh - package a patched boot.img as a TWRP zip that writes only
# the boot partition, plus its sha256 files.
#
# Usage:
#   bash hw/boot/build-boot-fix.sh --boot <patched boot.img> --out <dir>
#        [--zip-name OriginOS7-boot-fix-v11.zip] [--expect-sha256 H]
#
# The zip holds boot.img, boot.sha256, images.sha256, FLASH-INFO.txt,
# META-INF/com/google/android/update-binary and updater-script. update-binary
# checks the model (SM-G980F / SM-G981B), the device (x1s), the boot.img sha256,
# backs up the current boot to /sdcard/OriginOS7-backup/, writes boot, then
# reads it back and compares the hash. It writes nothing else.
#
# Exit: 0 ok, 2 usage or missing file, 3 bad boot hash or size, 4 missing tool.
set -euo pipefail
export LC_ALL=C

HERE=$(cd "$(dirname "$0")" && pwd)
ROOT=$(cd "$HERE/../.." && pwd)
BOOT_MAX=61865984

BOOT=""
OUT=""
ZIP_NAME="OriginOS7-boot-fix-v11.zip"
EXPECT=""

die() { printf 'build-boot-fix: %s\n' "$1" >&2; exit "${2:-1}"; }

while [ $# -gt 0 ]; do
    case "$1" in
        --boot) BOOT=${2:-}; shift 2 ;;
        --out) OUT=${2:-}; shift 2 ;;
        --zip-name) ZIP_NAME=${2:-}; shift 2 ;;
        --expect-sha256) EXPECT=${2:-}; shift 2 ;;
        -h|--help) sed -n '2,20p' "$0"; exit 0 ;;
        *) die "unknown option: $1" 2 ;;
    esac
done

[ -n "$BOOT" ] || die "--boot is required" 2
[ -n "$OUT" ] || die "--out is required" 2
[ -s "$BOOT" ] || die "no such boot.img: $BOOT" 2
for t in zip sha256sum stat awk cp; do
    command -v "$t" >/dev/null || die "missing tool: $t" 4
done

SIZE=$(stat -c%s "$BOOT")
SHA=$(sha256sum "$BOOT" | awk '{print $1}')
[ "$SIZE" -le "$BOOT_MAX" ] || die "boot.img is $SIZE bytes, the boot partition holds $BOOT_MAX" 3
if [ -n "$EXPECT" ]; then
    EXPECT=$(printf '%s' "$EXPECT" | tr 'A-F' 'a-f')
    [ "$SHA" = "$EXPECT" ] || die "boot.img sha256 is $SHA, expected $EXPECT" 3
fi

mkdir -p "$OUT"
OUT=$(cd "$OUT" && pwd)
W=$(mktemp -d)
trap 'rm -rf "$W"' EXIT
mkdir -p "$W/META-INF/com/google/android"
cp -f "$BOOT" "$W/boot.img"
printf '%s  boot.img\n' "$SHA" > "$W/boot.sha256"
printf '%s  %d  boot.img\n' "$SHA" "$SIZE" > "$W/images.sha256"
cat > "$W/FLASH-INFO.txt" <<EOF
FORMAT=1
VERSION=v11
PACKAGE=OriginOS7-boot-fix-v11
BOOT_PARTITION=61865984
BOOT_IMAGE=$SIZE
BOOT_SHA256=$SHA
boot.img $SIZE bytes, sha256 $SHA
NOTE=boot-only fix; no super.img and no dtbo.img. Apply over v10. Writes boot only.
EOF
cp -f "$HERE/zip/update-binary" "$W/META-INF/com/google/android/update-binary"
cp -f "$HERE/zip/updater-script" "$W/META-INF/com/google/android/updater-script"
chmod 0755 "$W/META-INF/com/google/android/update-binary"

( cd "$W" && zip -q -X -r "$OUT/$ZIP_NAME" boot.img boot.sha256 images.sha256 FLASH-INFO.txt META-INF )
cp -f "$BOOT" "$OUT/boot.img"
printf '%s  boot.img\n' "$SHA" > "$OUT/boot.img.sha256"
cp -f "$W/images.sha256" "$OUT/images.sha256"
cp -f "$W/FLASH-INFO.txt" "$OUT/FLASH-INFO.txt"
ZSHA=$(sha256sum "$OUT/$ZIP_NAME" | awk '{print $1}')
printf '%s  %s\n' "$ZSHA" "$ZIP_NAME" > "$OUT/$ZIP_NAME.sha256"

printf 'boot.img: %s bytes, sha256 %s\n' "$SIZE" "$SHA"
printf 'zip: %s (%s bytes), sha256 %s\n' "$OUT/$ZIP_NAME" "$(stat -c%s "$OUT/$ZIP_NAME")" "$ZSHA"
