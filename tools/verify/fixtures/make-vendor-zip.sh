#!/usr/bin/env bash
# make-vendor-zip.sh - build the fake vendor package for hw/vendor/selftest.sh.
#
# Same members and manifests as hw/vendor/build-vendor-zip.sh. vendor.img is
# 1 MiB of one byte; there is no odm.img, so the selftest also checks that the
# odm partition is left alone.
#
# Usage: bash tools/verify/fixtures/make-vendor-zip.sh OUTDIR

set -euo pipefail

OUT=${1:?usage: make-vendor-zip.sh OUTDIR}
HERE=$(cd "$(dirname "$0")" && pwd)
ROOT=$(cd "$HERE/../../.." && pwd)

NAME=OriginOS7-vendor-x1s.zip
P="$OUT/vendor/pkg"
rm -rf "$OUT/vendor"
mkdir -p "$P/META-INF/com/google/android"

head -c 1048576 /dev/zero | tr '\0' v > "$P/vendor.img"
VENDOR=$(stat -c%s "$P/vendor.img")

sed -e "s/^EXPECTED_VENDOR=.*/EXPECTED_VENDOR=$VENDOR/" \
    -e "s/^EXPECTED_ODM=.*/EXPECTED_ODM=0/" \
    "$ROOT/hw/vendor/check-vendor.sh" > "$P/check-vendor.sh"
chmod 0755 "$P/check-vendor.sh"
cp "$ROOT/hw/vendor/update-binary" "$P/META-INF/com/google/android/update-binary"
cp "$ROOT/hw/vendor/updater-script" "$P/META-INF/com/google/android/updater-script"
chmod 0755 "$P/META-INF/com/google/android/update-binary"

printf '%s  %s  vendor.img\n' "$(sha256sum "$P/vendor.img" | cut -d' ' -f1)" \
    "$VENDOR" > "$P/images.sha256"

{
    echo "Origin OS 7 - FAKE vendor package, built by tools/verify."
    echo
    printf '  %-8s %s bytes\n' vendor "$VENDOR"
    echo "  odm      not written (no odm image in this package)"
    echo
    echo "FAKE INPUT: vendor.img is not the LineageOS image. A real install"
    echo "must refuse this zip (FIXTURE-MARKER.txt)."
} > "$P/FLASH-INFO.txt"

{
    echo "FAKE INPUT - verification fixture"
    echo "Not a vendor package. hw/vendor/update-binary refuses it unless"
    echo "FIXTURE_OK=1 is set by hw/vendor/selftest.sh."
} > "$P/FIXTURE-MARKER.txt"

find "$P" -exec touch -t 202601010000 {} + 2>/dev/null || true
rm -f "$OUT/vendor/$NAME"
( cd "$P" && zip -X -9 -q "$OUT/vendor/$NAME" \
    vendor.img check-vendor.sh images.sha256 FLASH-INFO.txt FIXTURE-MARKER.txt \
    META-INF/com/google/android/update-binary \
    META-INF/com/google/android/updater-script )
printf '%s\n' "$OUT/vendor/$NAME"
