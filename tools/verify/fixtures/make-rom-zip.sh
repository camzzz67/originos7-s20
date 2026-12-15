#!/usr/bin/env bash
# make-rom-zip.sh - build the fake ROM zip that
# tools/release/publish-release.sh --dry-run hands to verify-zip.sh.
#
# It carries the members verify-zip.sh requires and consistent images.sha256
# and FLASH-INFO.txt. The images are zeros: this zip is never flashed, never
# uploaded, and publish-release.sh refuses it outside the verification.
#
# Usage: bash tools/verify/fixtures/make-rom-zip.sh OUTDIR

set -euo pipefail

OUT=${1:?usage: make-rom-zip.sh OUTDIR}
P="$OUT/rom/pkg"
rm -rf "$OUT/rom"
mkdir -p "$P/META-INF/com/google/android"

head -c 65536 /dev/zero > "$P/super.img"
head -c 1048576 /dev/zero | tr '\0' b > "$P/boot.img"
head -c 65536 /dev/zero | tr '\0' d > "$P/dtbo.img"

printf '#!/sbin/sh\n# FAKE check-super.sh, built by tools/verify.\nEXPECTED=%s\nexit 0\n' \
    "$(stat -c%s "$P/super.img")" > "$P/check-super.sh"
printf '#!/sbin/sh\n# FAKE update-binary, built by tools/verify.\n# install-logical.sh\nexit 0\n' \
    > "$P/META-INF/com/google/android/update-binary"
printf '# FAKE updater-script, built by tools/verify.\n' \
    > "$P/META-INF/com/google/android/updater-script"
chmod 0755 "$P/check-super.sh" "$P/META-INF/com/google/android/update-binary"

: > "$P/images.sha256"
for f in super.img boot.img dtbo.img; do
    printf '%s  %s  %s\n' "$(sha256sum "$P/$f" | cut -d' ' -f1)" \
        "$(stat -c%s "$P/$f")" "$f" >> "$P/images.sha256"
done

{
    echo "Origin OS 7 - FAKE ROM zip, built by tools/verify."
    echo
    printf '  %-8s %s bytes\n' super "$(stat -c%s "$P/super.img")"
    printf '  %-8s %s bytes\n' boot "$(stat -c%s "$P/boot.img")"
    printf '  %-8s %s bytes\n' dtbo "$(stat -c%s "$P/dtbo.img")"
    echo
    echo "FAKE INPUT: the images are zeros. This zip is never flashed."
} > "$P/FLASH-INFO.txt"

{
    echo "FAKE INPUT - verification fixture"
    echo "Not a ROM. tools/release/publish-release.sh refuses it unless"
    echo "ORIGINOS_FIXTURE=1 and --dry-run are both given."
} > "$P/FIXTURE-MARKER.txt"

find "$P" -exec touch -t 202601010000 {} + 2>/dev/null || true
rm -f "$OUT/rom/OriginOS7-S20-fixture.zip"
( cd "$P" && zip -X -9 -q "$OUT/rom/OriginOS7-S20-fixture.zip" \
    super.img boot.img dtbo.img check-super.sh images.sha256 FLASH-INFO.txt \
    FIXTURE-MARKER.txt \
    META-INF/com/google/android/update-binary \
    META-INF/com/google/android/updater-script )
printf '%s\n' "$OUT/rom/OriginOS7-S20-fixture.zip"
