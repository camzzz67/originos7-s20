#!/usr/bin/env bash
# make-base-zip.sh - build the fake base package that hw/base/selftest.sh runs.
#
# It is shaped like the zip of hw/base/build-base-zip.sh (same members, same
# manifests, same check-base.sh with the real sizes) but the four images are
# a few Kio of one repeated byte, not firmware. The marker file and
# FIXTURE_OK=1 are what keep it out of a real install.
#
# Usage: bash tools/verify/fixtures/make-base-zip.sh OUTDIR

set -euo pipefail

OUT=${1:?usage: make-base-zip.sh OUTDIR}
HERE=$(cd "$(dirname "$0")" && pwd)
ROOT=$(cd "$HERE/../../.." && pwd)

NAME=OriginOS7-base-x1s.zip
P="$OUT/base/pkg"
rm -rf "$OUT/base"
mkdir -p "$P/META-INF/com/google/android"

img() { # path size byte
    head -c "$2" /dev/zero | tr '\0' "$3" > "$1"
}

img "$P/boot.img"   1048576 b
img "$P/dtbo.img"   65536   d
img "$P/vendor.img" 1048576 v
img "$P/odm.img"    4096    o

BOOT=$(stat -c%s "$P/boot.img")
DTBO=$(stat -c%s "$P/dtbo.img")
VENDOR=$(stat -c%s "$P/vendor.img")
ODM=$(stat -c%s "$P/odm.img")

sed -e "s/^EXPECTED_BOOT=.*/EXPECTED_BOOT=$BOOT/" \
    -e "s/^EXPECTED_DTBO=.*/EXPECTED_DTBO=$DTBO/" \
    -e "s/^EXPECTED_VENDOR=.*/EXPECTED_VENDOR=$VENDOR/" \
    -e "s/^EXPECTED_ODM=.*/EXPECTED_ODM=$ODM/" \
    "$ROOT/hw/base/check-base.sh" > "$P/check-base.sh"
chmod 0755 "$P/check-base.sh"
cp "$ROOT/hw/base/update-binary" "$P/META-INF/com/google/android/update-binary"
cp "$ROOT/hw/base/updater-script" "$P/META-INF/com/google/android/updater-script"
chmod 0755 "$P/META-INF/com/google/android/update-binary"

: > "$P/images.sha256"
for f in boot.img dtbo.img vendor.img odm.img; do
    printf '%s  %s  %s\n' "$(sha256sum "$P/$f" | cut -d' ' -f1)" \
        "$(stat -c%s "$P/$f")" "$f" >> "$P/images.sha256"
done

{
    echo "Origin OS 7 - FAKE base package, built by tools/verify."
    echo
    echo "This zip writes FOUR partitions and nothing else:"
    echo
    printf '  %-8s %s bytes\n' boot "$BOOT"
    printf '  %-8s %s bytes\n' dtbo "$DTBO"
    printf '  %-8s %s bytes\n' vendor "$VENDOR"
    printf '  %-8s %s bytes\n' odm "$ODM"
    echo
    echo "FAKE INPUT: the four images are not firmware. A real install must"
    echo "refuse this zip (FIXTURE-MARKER.txt). Only hw/base/selftest.sh, with"
    echo "FIXTURE_OK=1, may write it to a fake /dev/block."
} > "$P/FLASH-INFO.txt"

{
    echo "FAKE INPUT - verification fixture"
    echo "Not an ArtisanROM package. hw/base/update-binary refuses it unless"
    echo "FIXTURE_OK=1 is set by hw/base/selftest.sh."
} > "$P/FIXTURE-MARKER.txt"

find "$P" -exec touch -t 202601010000 {} + 2>/dev/null || true
rm -f "$OUT/base/$NAME"
( cd "$P" && zip -X -9 -q "$OUT/base/$NAME" \
    boot.img dtbo.img vendor.img odm.img check-base.sh images.sha256 \
    FLASH-INFO.txt FIXTURE-MARKER.txt \
    META-INF/com/google/android/update-binary \
    META-INF/com/google/android/updater-script )
printf '%s\n' "$OUT/base/$NAME"
