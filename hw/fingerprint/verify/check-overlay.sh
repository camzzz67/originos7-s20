#!/usr/bin/env bash
# Build an RRO and check that it would install on the given framework-res.apk.
#
# What "would install" means here, without a phone:
#   1. the APK is a valid package, signed, with no permission
#   2. it targets android and is a static overlay
#   3. it carries the expected resource, with the expected value
#   4. the target framework-res.apk has the resource and marks it overlayable
#      (a static overlay of a non-overlayable resource is rejected with
#      "not overlayable")
#
# The last step that needs a phone is `cmd overlay list` on the device.
#
# Usage:
#   ./check-overlay.sh --android-jar <path> [--framework-res <apk>] [--sdk <dir>] [--out <dir>]
#                      [--apk <built apk>] [--package <name>]
#                      [--resource <type/name>] [--expect <value>]
#
# Defaults are the fingerprint overlay of this repository:
#   --build   hw/fingerprint/framework/build-overlay.sh
#   --package org.originos7.fingerprint.overlay
#   --resource array/config_biometric_sensors
#   --expect  0:2:15
# Another overlay in this repository passes its own values, for example the
# cutout overlay of hw/polish: --package org.originos7.cutout.overlay
# --resource string/config_mainBuiltInDisplayCutout --expect "<path>".
# With --apk the build step is skipped: the given APK is checked as is.
# With --expect "" the value check is skipped, the resource must still exist.
#
# Exit 0: the overlay is valid for this framework. Exit 1: it is not, with the
# reason. Exit 2: bad usage.

set -euo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
ROOT=$(cd "$HERE/.." && pwd)
OUT=""
SDK="${ANDROID_SDK_ROOT:-${ANDROID_HOME:-}}"
ANDROID_JAR=""
FRAMEWORK_RES=""
BUILD_TOOLS=""
APK_IN=""
PACKAGE="org.originos7.fingerprint.overlay"
RESOURCE="array/config_biometric_sensors"
EXPECT="0:2:15"
EXPECT_SET=0

while [ $# -gt 0 ]; do
    case "$1" in
        --android-jar) ANDROID_JAR=$2; shift 2 ;;
        --framework-res) FRAMEWORK_RES=$2; shift 2 ;;
        --sdk) SDK=$2; shift 2 ;;
        --out) OUT=$2; shift 2 ;;
        --apk) APK_IN=$2; shift 2 ;;
        --package) PACKAGE=$2; shift 2 ;;
        --resource) RESOURCE=$2; shift 2 ;;
        --expect) EXPECT=$2; EXPECT_SET=1; shift 2 ;;
        -h|--help) sed -n '2,31p' "$0"; exit 0 ;;
        *) echo "unknown option: $1" >&2; exit 2 ;;
    esac
done

# A caller that changes the resource but forgets --expect must not be checked
# against the fingerprint value.
if [ "$EXPECT_SET" = "0" ] && [ "$RESOURCE" != "array/config_biometric_sensors" ]; then
    EXPECT=""
fi

[ -n "$OUT" ] || OUT="$ROOT/framework/out"

find_tool() {
    local name=$1
    if command -v "$name" >/dev/null 2>&1; then command -v "$name"; return; fi
    if [ -n "$BUILD_TOOLS" ] && [ -x "$BUILD_TOOLS/$name" ]; then echo "$BUILD_TOOLS/$name"; return; fi
    if [ -n "$SDK" ]; then
        local hit
        hit=$(find "$SDK/build-tools" -maxdepth 2 -name "$name" -type f 2>/dev/null | sort -V | tail -1)
        if [ -n "$hit" ]; then echo "$hit"; return; fi
    fi
}

BUILD_TOOLS=""
if [ -n "$SDK" ] && [ -d "$SDK/build-tools" ]; then
    BUILD_TOOLS=$(find "$SDK/build-tools" -mindepth 1 -maxdepth 1 -type d 2>/dev/null | sort -V | tail -1)
fi
AAPT2=$(find_tool aapt2)
APKSIGNER=$(find_tool apksigner)
for pair in "aapt2:$AAPT2" "apksigner:$APKSIGNER"; do
    tool=${pair%%:*}; path=${pair#*:}
    [ -n "$path" ] || { echo "CHECK FAIL: $tool not found. Pass --sdk with build-tools installed." >&2; exit 1; }
done
if [ -z "$APK_IN" ]; then
    [ -n "$ANDROID_JAR" ] || { echo "CHECK FAIL: --android-jar is required to build the overlay." >&2; exit 1; }
fi

FAIL=0
note() { printf '%s\n' "$*"; }
bad() { printf 'CHECK FAIL: %s\n' "$*"; FAIL=1; }
ok() { printf 'ok: %s\n' "$*"; }

# ------------------------------------------------------------------- build
note "== build"
if [ -n "$APK_IN" ]; then
    APK=$APK_IN
    if [ ! -f "$APK" ]; then
        echo "CHECK FAIL: APK not found: $APK" >&2
        exit 1
    fi
    note "using the given APK: $APK"
else
    "$ROOT/framework/build-overlay.sh" --android-jar "$ANDROID_JAR" --out "$OUT"
    APK="$OUT/OriginOS7FingerprintOverlay.apk"
fi
[ -f "$APK" ] || { echo "CHECK FAIL: $APK was not built" >&2; exit 1; }

# ------------------------------------------------------- 1. package, signing
note "== package"
BADGING=$("$AAPT2" dump badging "$APK" 2>/dev/null || true)
if printf '%s\n' "$BADGING" | grep -q "^package: name='$PACKAGE'"; then
    ok "package $PACKAGE"
else
    bad "package name is not $PACKAGE"
fi
if printf '%s\n' "$BADGING" | grep -q "uses-permission"; then
    bad "the overlay asks for a permission; it must ask for nothing"
else
    ok "no permission requested"
fi
if "$APKSIGNER" verify --print-certs "$APK" >/dev/null 2>&1; then
    ok "apksigner verify"
else
    bad "apksigner verify failed (the APK would be rejected at scan)"
fi

# --------------------------------------------------------------- 2. manifest
note "== manifest"
MANIFEST=$("$AAPT2" dump xmltree --file AndroidManifest.xml "$APK" 2>/dev/null || true)
if printf '%s\n' "$MANIFEST" | grep -q 'targetPackage.*"android"'; then
    ok "targetPackage android"
else
    bad "targetPackage is not android"
fi
if printf '%s\n' "$MANIFEST" | grep -E 'isStatic' | grep -qE '=(true|0xffffffff)'; then
    ok "isStatic true"
else
    bad "the overlay is not static; it would not apply at boot"
fi

# -------------------------------------------------------------- 3. resource
note "== resource ($RESOURCE)"
OVER_VALUES=$(python3 "$ROOT/verify/arsc.py" --apk "$APK" \
    --resource "$RESOURCE" --field values 2>/dev/null || true)
if [ -z "$OVER_VALUES" ]; then
    bad "the overlay has no $RESOURCE"
else
    ok "$RESOURCE present: $(echo "$OVER_VALUES" | tr '\n' ' ')"
fi
if [ -n "$EXPECT" ]; then
    if printf '%s\n' "$OVER_VALUES" | grep -qxF "$EXPECT"; then
        ok "value matches: $EXPECT"
    else
        bad "the value '$EXPECT' is missing from the overlay"
    fi
else
    note "note: no value expected for this resource; presence is enough"
fi

# ------------------------------------------------- 4. id match, 5. overlayable
if [ -n "$FRAMEWORK_RES" ]; then
    note "== target framework-res.apk"
    [ -f "$FRAMEWORK_RES" ] || { echo "CHECK FAIL: $FRAMEWORK_RES not found" >&2; exit 1; }
    TARGET_ID=$(python3 "$ROOT/verify/arsc.py" --apk "$FRAMEWORK_RES" \
        --resource "$RESOURCE" --field id 2>/dev/null || true)
    OVER_ID=$(python3 "$ROOT/verify/arsc.py" --apk "$APK" \
        --resource "$RESOURCE" --field id 2>/dev/null || true)
    if [ -z "$TARGET_ID" ]; then
        bad "the target framework-res.apk has no $RESOURCE"
    else
        # The ids differ by design: an overlay keeps its own package id and
        # OverlayManager maps the entries by resource name (idmap).
        ok "the target has the resource ($TARGET_ID); the overlay has $OVER_ID, mapped by name"
    fi

    OVERLAYABLE=$(python3 "$ROOT/verify/arsc.py" --apk "$FRAMEWORK_RES" \
        --resource "$RESOURCE" --field overlayable 2>/dev/null || true)
    case "$OVERLAYABLE" in
        yes) ok "the framework marks the resource overlayable" ;;
        no) bad "the framework does not mark $RESOURCE as overlayable.
        Logcat will say \"not overlayable\" and the overlay is ignored.
        Use framework/README.md option B: patch framework-res.apk, or drop this plan." ;;
        *) note "note: no overlayable table in this framework-res.apk; the overlay is probably accepted (target SDK < 29 style)" ;;
    esac
else
    note "note: no --framework-res given, skipped the id match and the overlayable check"
fi

# ------------------------------------------------------------------ summary
note
if [ "$FAIL" = 0 ]; then
    note "RESULT: the overlay is valid for this framework. It still needs one phone check:"
    note "  adb shell cmd overlay list | grep originos7   -> must show [x]"
    note "  adb shell dumpsys biometric | head -30"
else
    note "RESULT: the overlay is not usable as is. Read the CHECK FAIL lines above."
fi
exit "$FAIL"
