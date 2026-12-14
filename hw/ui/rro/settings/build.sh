#!/usr/bin/env bash
# Build the static RRO that relabels the Build number row of About phone to
# "Ported by", so the credit line reads as its own row.
#
# Needs: aapt2, zipalign, apksigner (Android build-tools) and keytool (a JDK).
# Output: out/OriginOS7SettingsOverlay.apk
#
# Usage:
#   ./build.sh [--sdk <build-tools dir>] [--target <package>]
#
#   --sdk     build-tools directory, if aapt2 is not in PATH
#   --target  package that owns About phone, default com.android.settings.
#             Take the real name from probe.sh. The manifest is rewritten in
#             out/, the file in the repo is not touched.
#
# The APK is signed with a throw-away key. A static overlay is not checked
# against the platform key, so any key works. A CarrierConfig overlay would
# need the platform key; this one does not.

set -euo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
OUT="$HERE/out"
SDK=${ANDROID_SDK_ROOT:-${ANDROID_HOME:-}}
TARGET=""

while [ $# -gt 0 ]; do
    case "$1" in
        --sdk) SDK=$2; shift 2 ;;
        --target) TARGET=$2; shift 2 ;;
        -h|--help) sed -n '2,18p' "$0"; exit 0 ;;
        *) echo "unknown option: $1" >&2; exit 2 ;;
    esac
done

find_tool() {
    local name=$1 hit
    if command -v "$name" >/dev/null 2>&1; then command -v "$name"; return; fi
    if [ -n "$SDK" ]; then
        hit=$(find "$SDK/build-tools" -maxdepth 2 -name "$name" -type f 2>/dev/null | sort -V | tail -1)
        [ -z "$hit" ] && hit=$(find "$SDK" -maxdepth 3 -name "$name" -type f 2>/dev/null | sort -V | tail -1)
        if [ -n "$hit" ]; then echo "$hit"; return; fi
    fi
    echo ""
}

AAPT2=$(find_tool aapt2)
ZIPALIGN=$(find_tool zipalign)
APKSIGNER=$(find_tool apksigner)
for t in AAPT2 ZIPALIGN APKSIGNER; do
    if [ -z "${!t}" ]; then
        echo "missing tool: ${t,,}. Install Android build-tools or pass --sdk." >&2
        echo "Check now:  ls \$ANDROID_HOME/build-tools" >&2
        exit 1
    fi
done

rm -rf "$OUT"
mkdir -p "$OUT/compiled"

MANIFEST="$HERE/AndroidManifest.xml"
if [ -n "$TARGET" ]; then
    echo "== retarget to $TARGET (out/AndroidManifest.xml)"
    sed -E 's#android:targetPackage="[^"]*"#android:targetPackage="'"$TARGET"'"#' \
        "$HERE/AndroidManifest.xml" >"$OUT/AndroidManifest.xml"
    MANIFEST="$OUT/AndroidManifest.xml"
fi

echo "== compile resources"
"$AAPT2" compile --dir "$HERE/res" -o "$OUT/compiled/res.zip"

echo "== link"
# android.jar is optional: it supplies the framework attributes. Link fails
# without it only if a framework attribute is unresolved, which is not the case
# for plain strings.
AJAR=""
if [ -n "$SDK" ] && [ -d "$SDK/platforms" ]; then
    PLATFORM=$(ls "$SDK/platforms" 2>/dev/null | sort -V | tail -1)
    [ -n "$PLATFORM" ] && [ -f "$SDK/platforms/$PLATFORM/android.jar" ] && AJAR="$SDK/platforms/$PLATFORM/android.jar"
fi
if [ -n "$AJAR" ]; then
    "$AAPT2" link -o "$OUT/unsigned.apk" -I "$AJAR" \
        --manifest "$MANIFEST" --min-sdk-version 34 --target-sdk-version 36 \
        "$OUT/compiled/res.zip"
else
    echo "   no android.jar found, linking without it"
    "$AAPT2" link -o "$OUT/unsigned.apk" \
        --manifest "$MANIFEST" --min-sdk-version 34 --target-sdk-version 36 \
        "$OUT/compiled/res.zip"
fi

echo "== align"
"$ZIPALIGN" -f -p 4 "$OUT/unsigned.apk" "$OUT/aligned.apk"

echo "== sign"
if [ ! -f "$OUT/debug.keystore" ]; then
    keytool -genkeypair -keystore "$OUT/debug.keystore" -storepass android \
        -keypass android -alias overlay -keyalg RSA -keysize 2048 \
        -validity 10000 -dname "CN=OriginOS7 settings overlay" >/dev/null 2>&1
fi
"$APKSIGNER" sign --ks "$OUT/debug.keystore" --ks-pass pass:android \
    --key-pass pass:android --out "$OUT/OriginOS7SettingsOverlay.apk" \
    "$OUT/aligned.apk"

echo "== check"
"$AAPT2" dump badging "$OUT/OriginOS7SettingsOverlay.apk" | grep -E "^package|overlay" || true
"$AAPT2" dump resources "$OUT/OriginOS7SettingsOverlay.apk" | grep -E "string/" | head -20 || true

echo
echo "APK: $OUT/OriginOS7SettingsOverlay.apk"
echo "Next: ./inject.sh --tree <product tree> --apply"
echo "Then, on the phone: bash probe.sh   (checks that the overlay is applied)"
