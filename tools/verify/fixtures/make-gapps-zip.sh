#!/usr/bin/env bash
# make-gapps-zip.sh - build the fake GApps package for
# hw/gapps/gapps-inject.sh --dry-run.
#
# It has the layout the script reads: build.prop, product/priv-app payload and
# a privileged permission allowlist. The APKs are text files: nothing is
# installed and the run is a dry run.
#
# Usage: bash tools/verify/fixtures/make-gapps-zip.sh OUTDIR

set -euo pipefail

OUT=${1:?usage: make-gapps-zip.sh OUTDIR}
P="$OUT/gapps/pkg"
rm -rf "$OUT/gapps"
mkdir -p "$P/product/priv-app/Phonesky" "$P/product/priv-app/GmsCore" \
    "$P/product/etc/permissions" "$P/META-INF"

printf 'version=37\narch=arm64\n' > "$P/build.prop"
printf 'FAKE APK - verification fixture, not Phonesky\n' \
    > "$P/product/priv-app/Phonesky/Phonesky.apk"
printf 'FAKE APK - verification fixture, not GmsCore\n' \
    > "$P/product/priv-app/GmsCore/GmsCore.apk"
printf '<permissions>\n  <privapp-permissions package="com.android.vending">\n    <permission name="android.permission.INSTALL_PACKAGES"/>\n  </privapp-permissions>\n  <privapp-permissions package="com.google.android.gms">\n    <permission name="android.permission.INSTALL_PACKAGES"/>\n  </privapp-permissions>\n</permissions>\n' \
    > "$P/product/etc/permissions/privapp-permissions-google.xml"
printf 'FAKE INPUT - verification fixture, not a GApps package\n' \
    > "$P/META-INF/FIXTURE-MARKER.txt"

find "$P" -exec touch -t 202601010000 {} + 2>/dev/null || true
rm -f "$OUT/gapps/GApps-fixture-arm64.zip"
( cd "$P" && zip -X -9 -q "$OUT/gapps/GApps-fixture-arm64.zip" \
    build.prop product/priv-app/Phonesky/Phonesky.apk \
    product/priv-app/GmsCore/GmsCore.apk \
    product/etc/permissions/privapp-permissions-google.xml \
    META-INF/FIXTURE-MARKER.txt )
printf '%s\n' "$OUT/gapps/GApps-fixture-arm64.zip"
