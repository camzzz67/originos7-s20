#!/usr/bin/env bash
# Apply the runtime settings of the UI work after the first complete boot.
#
# Usage:
#   ./firstboot.sh [--scale 0.75] [--device-name "Origin OS 7"] [--120] [--dry-run]
#
# What is a setting and not a property:
#   device name          Settings.Global.DEVICE_NAME, read by About phone and
#                        by Bluetooth. No property carries it.
#   animation scales     Settings.Global window_/transition_/animator_animation_scale
#   refresh rate bounds  Settings.System peak_/min_refresh_rate
#
# Default is to write. Add --dry-run to only print.
#
# Safe to rerun. Every value is printed before and after.
# Nothing here touches the vendor, the kernel or a system image.

set -uo pipefail

DEVICE_NAME="Origin OS 7"
SCALE=""
REFRESH120=0
DRY=0

while [ $# -gt 0 ]; do
    case "$1" in
        --scale) SCALE=$2; shift 2 ;;
        --device-name) DEVICE_NAME=$2; shift 2 ;;
        --120) REFRESH120=1; shift ;;
        --dry-run) DRY=1; shift ;;
        -h|--help) sed -n '2,18p' "$0"; exit 0 ;;
        *) echo "unknown option: $1" >&2; exit 2 ;;
    esac
done

command -v adb >/dev/null 2>&1 || { echo "adb not found" >&2; exit 1; }
adb get-state >/dev/null 2>&1 || { echo "no device" >&2; exit 1; }

say() { printf '%s\n' "$*"; }
put() {
    local scope=$1 key=$2 value=$3
    local now
    now=$(adb shell settings get "$scope" "$key" 2>/dev/null | tr -d '\r')
    say "  $scope/$key: '${now}' -> '$value'"
    if [ "$DRY" = "1" ]; then
        say "    would run: adb shell settings put $scope $key $value"
    else
        adb shell settings put "$scope" "$key" "$value" >/dev/null
        say "    now: $(adb shell settings get "$scope" "$key" 2>/dev/null | tr -d '\r')"
    fi
}

say "device: $(adb shell getprop ro.product.device | tr -d '\r')  ($(adb shell getprop ro.product.model | tr -d '\r'))"
say "boot completed: $(adb shell getprop sys.boot_completed | tr -d '\r')"
say

say "[1] device name (About phone and Bluetooth)"
if [ "$DRY" = "1" ]; then
    say "    would run: adb shell \"settings put global device_name '$DEVICE_NAME'\""
else
    # The value has spaces. adb splits its arguments, so the whole settings
    # command goes as one quoted string and the device shell keeps the spaces.
    adb shell "settings put global device_name '$DEVICE_NAME'" >/dev/null 2>&1 \
        || adb shell settings put global device_name "$DEVICE_NAME" >/dev/null
    say "    now: $(adb shell settings get global device_name 2>/dev/null | tr -d '\r')"
fi
say "    if the name comes back quoted, run it by hand without the quotes"
say

say "[2] animation scales"
if [ -n "$SCALE" ]; then
    put global window_animation_scale "$SCALE"
    put global transition_animation_scale "$SCALE"
    put global animator_duration_scale "$SCALE"
    say "    0.75 is the percepted-fluidity trial value. Back to stock: --scale 1.0"
else
    for k in window_animation_scale transition_animation_scale animator_duration_scale; do
        say "  $k = $(adb shell settings get global "$k" 2>/dev/null | tr -d '\r')"
    done
    say "  unchanged. Add --scale 0.75 to try the lower value."
fi
say

say "[3] refresh rate bounds"
if [ "$REFRESH120" = "1" ]; then
    put system peak_refresh_rate 120.0
    put system min_refresh_rate 120.0
    say "    the vivo service rms can override these. Check the real rate, not the setting:"
    say "      adb shell dumpsys SurfaceFlinger | grep -iE 'refresh|fps'"
else
    say "  peak_refresh_rate = $(adb shell settings get system peak_refresh_rate 2>/dev/null | tr -d '\r')"
    say "  min_refresh_rate  = $(adb shell settings get system min_refresh_rate 2>/dev/null | tr -d '\r')"
    say "  unchanged. Add --120 to force FHD 120. See docs/DISPLAY.md section 2.5."
fi
say

say "[4] check the result"
say "  adb shell settings get global device_name"
say "  adb shell dumpsys SurfaceFlinger | grep -iE 'blur|refresh'"
say "  Open Settings > About phone."
if [ "$DRY" = "0" ]; then
    say
    say "A settings write applies at once. If About phone still shows the old"
    say "name, close it from recents and open it again."
fi
