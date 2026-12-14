#!/usr/bin/env bash
# Read the About phone facts from the phone, before and after the RRO.
#
# Usage:
#   ./probe.sh [outdir]
#
# Writes one text file per topic into outdir (default: probe-<date>/). Nothing
# on the phone is changed.
#
# What it answers:
#   1. which package owns Settings on this ROM, and where its APK is
#   2. which resource names that APK has, so the RRO strings can be real names
#   3. whether those resources are overlayable, and the group name if any
#   4. whether the overlay is installed and enabled
#   5. whether SurfaceFlinger blur is on, and whether the panel is at 120 Hz

set -uo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
OUT=${1:-$HERE/probe-$(date +%Y%m%d-%H%M%S)}
mkdir -p "$OUT"

if ! adb get-state >/dev/null 2>&1; then
    echo "no device: adb device not found or not authorised" >&2
    exit 1
fi

echo "output: $OUT"

echo "== 1. Settings package"
{ adb shell pm list packages -f | grep -i settings ; } >"$OUT/01-package.txt" 2>&1
PKG=$(adb shell pm list packages 2>/dev/null | grep -iE 'settings' \
    | grep -viE 'provider|wrapper' | head -1 | sed 's/^package://' | tr -d '\r')
[ -z "$PKG" ] && PKG=com.android.settings
echo "   package: $PKG"
echo "$PKG" >"$OUT/01b-package-name.txt"

echo "== 2. resources of the APK"
APKPATH=$(adb shell pm path "$PKG" 2>/dev/null | sed 's/^package://' | tr -d '\r' | head -1)
if [ -n "$APKPATH" ]; then
    adb pull "$APKPATH" "$OUT/settings.apk" >/dev/null 2>&1
    if [ -f "$OUT/settings.apk" ] && command -v aapt2 >/dev/null 2>&1; then
        aapt2 dump resources "$OUT/settings.apk" >"$OUT/02-resources.txt" 2>&1
        grep -iE 'string/(build_number|about|battery|model|device|processor)' \
            "$OUT/02-resources.txt" >"$OUT/02b-candidates.txt" 2>&1
        grep -iE 'overlayable|targetName' "$OUT/02-resources.txt" \
            >"$OUT/02c-overlayable-list.txt" 2>&1
    else
        echo "no aapt2, or nothing pulled: install build-tools, then rerun" \
            >"$OUT/02-resources.txt"
    fi
else
    echo "pm path returned nothing" >"$OUT/02-resources.txt"
fi

echo "== 3. overlays"
{ adb shell dumpsys overlay | grep -iE -A3 'overlayable|targetName' ; } \
    >"$OUT/03-overlayable.txt" 2>&1
{ adb shell cmd overlay list ; } >"$OUT/03b-overlay-list.txt" 2>&1

echo "== 4. About phone values"
{ adb shell getprop | grep -E 'marketname|soc\.|camzzz|display\.id|product\.model' ; } \
    >"$OUT/04-about.txt" 2>&1
{ adb shell settings get global device_name ; } >"$OUT/04b-device-name.txt" 2>&1
{ adb shell dumpsys battery ; } >"$OUT/04c-battery.txt" 2>&1

echo "== 5. display and blur"
{ adb shell dumpsys SurfaceFlinger | grep -iE 'blur' ; } >"$OUT/05-blur.txt" 2>&1
{ adb shell dumpsys SurfaceFlinger | grep -iE 'refresh|fps' ; } >"$OUT/05b-refresh.txt" 2>&1
{ adb shell getprop ro.surface_flinger.supports_background_blur ; } >"$OUT/05c-blur-prop.txt" 2>&1
{ adb shell getprop debug.renderengine.blur_algorithm ; } >"$OUT/05d-blur-algo.txt" 2>&1

echo "== 6. memory and load, the fluidity baseline"
{ adb shell cat /proc/swaps ; } >"$OUT/06-swaps.txt" 2>&1
{ adb shell cat /sys/block/zram0/disksize ; } >"$OUT/06b-zram.txt" 2>&1
{ adb shell dumpsys cpuinfo ; } >"$OUT/06c-cpu.txt" 2>&1
{ adb shell free -m ; } >"$OUT/06d-meminfo.txt" 2>&1

echo
echo "read first:"
echo "  $OUT/02b-candidates.txt   -> real resource names for the RRO"
echo "  $OUT/03-overlayable.txt   -> is the resource overlayable, and its group"
echo "  $OUT/05-blur.txt          -> blur supported or not"
echo "  $OUT/05b-refresh.txt      -> the real rate, not the setting"
