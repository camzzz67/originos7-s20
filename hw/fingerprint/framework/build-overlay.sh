#!/usr/bin/env bash
# Build the static RRO that declares the Samsung fingerprint sensor to the
# vivo framework.
#
# Needs: a JDK (keytool and apksigner), aapt2, zipalign, apksigner, and an
# android.jar. The SDK supplies the last four:
#   sdkmanager "platforms;android-34" "build-tools;34.0.0"
#
# Output: out/OriginOS7FingerprintOverlay.apk
#
# Usage:
#   ./build-overlay.sh --android-jar <android.jar> [--sdk <sdk dir>] [--out <dir>]
#
# The APK is signed with a throw-away key in out/. A static overlay is not
# checked against the platform key, so any key works.

set -euo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
OUT=""
SDK="${ANDROID_SDK_ROOT:-${ANDROID_HOME:-}}"
ANDROID_JAR="${ANDROID_JAR:-}"
MIN_SDK=34
TARGET_SDK=36

while [ $# -gt 0 ]; do
    case "$1" in
        --sdk) SDK=$2; shift 2 ;;
        --android-jar) ANDROID_JAR=$2; shift 2 ;;
        --out) OUT=$2; shift 2 ;;
        --min-sdk) MIN_SDK=$2; shift 2 ;;
        --target-sdk) TARGET_SDK=$2; shift 2 ;;
        -h|--help) sed -n '2,17p' "$0"; exit 0 ;;
        *) echo "unknown option: $1" >&2; exit 2 ;;
    esac
done

die() { printf 'BUILD FAIL: %s\n' "$*" >&2; exit 1; }
note() { printf '%s\n' "$*"; }

[ -n "$OUT" ] || OUT="$HERE/out"
mkdir -p "$OUT"

BUILD_TOOLS=""
if [ -n "$SDK" ] && [ -d "$SDK/build-tools" ]; then
    BUILD_TOOLS=$(find "$SDK/build-tools" -mindepth 1 -maxdepth 1 -type d 2>/dev/null | sort -V | tail -1)
fi

find_tool() {
    local name=$1
    if command -v "$name" >/dev/null 2>&1; then command -v "$name"; return; fi
    if [ -n "$BUILD_TOOLS" ] && [ -x "$BUILD_TOOLS/$name" ]; then echo "$BUILD_TOOLS/$name"; return; fi
}

AAPT2=$(find_tool aapt2)
ZIPALIGN=$(find_tool zipalign)
APKSIGNER=$(find_tool apksigner)
[ -n "$AAPT2" ] || die "aapt2 not found. Install build-tools, or pass --sdk <dir>."
[ -n "$ZIPALIGN" ] || die "zipalign not found. Install build-tools, or pass --sdk <dir>."
[ -n "$APKSIGNER" ] || die "apksigner not found. Install build-tools, or pass --sdk <dir>."

if [ -z "$ANDROID_JAR" ] && [ -n "$SDK" ] && [ -d "$SDK/platforms" ]; then
    ANDROID_JAR=$(find "$SDK/platforms" -maxdepth 2 -name android.jar 2>/dev/null | sort -V | tail -1)
fi
[ -n "$ANDROID_JAR" ] || die "android.jar not found. Pass --android-jar, or set ANDROID_SDK_ROOT with platforms;android-34 installed."
[ -f "$ANDROID_JAR" ] || die "android.jar not found at $ANDROID_JAR"

KEYTOOL=""
if [ -n "${JAVA_HOME:-}" ] && [ -x "$JAVA_HOME/bin/keytool" ]; then
    KEYTOOL="$JAVA_HOME/bin/keytool"
elif command -v keytool >/dev/null 2>&1; then
    KEYTOOL=$(command -v keytool)
fi
[ -n "$KEYTOOL" ] || die "keytool not found. Install a JDK 17."

note "aapt2      : $AAPT2"
note "android.jar: $ANDROID_JAR"

rm -rf "$OUT/compiled" "$OUT/gen"
mkdir -p "$OUT/compiled"

note "== compile resources"
"$AAPT2" compile --dir "$HERE/overlay/res" -o "$OUT/compiled/res.zip"

note "== link"
"$AAPT2" link \
    -o "$OUT/unsigned.apk" \
    -I "$ANDROID_JAR" \
    --manifest "$HERE/overlay/AndroidManifest.xml" \
    --min-sdk-version "$MIN_SDK" \
    --target-sdk-version "$TARGET_SDK" \
    "$OUT/compiled/res.zip"

note "== align"
"$ZIPALIGN" -f -p 4 "$OUT/unsigned.apk" "$OUT/aligned.apk"

note "== sign"
if [ ! -f "$OUT/debug.keystore" ]; then
    "$KEYTOOL" -genkeypair -keystore "$OUT/debug.keystore" -storepass android \
        -keypass android -alias overlay -keyalg RSA -keysize 2048 \
        -validity 10000 -dname "CN=OriginOS7 fingerprint overlay" >/dev/null 2>&1 \
        || die "keytool could not make the throw-away key"
fi
rm -f "$OUT/OriginOS7FingerprintOverlay.apk"
"$APKSIGNER" sign --ks "$OUT/debug.keystore" --ks-pass pass:android \
    --key-pass pass:android --out "$OUT/OriginOS7FingerprintOverlay.apk" \
    "$OUT/aligned.apk"
"$APKSIGNER" verify "$OUT/OriginOS7FingerprintOverlay.apk" >/dev/null \
    || die "apksigner made an APK that does not verify"

note "== result"
ls -l "$OUT/OriginOS7FingerprintOverlay.apk"
note
note "Next: hw/fingerprint/verify/check-overlay.sh (static checks), then inject/inject.sh."
note "  adb shell cmd overlay list | grep originos7   -> must show [x]"
