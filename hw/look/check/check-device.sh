#!/usr/bin/env bash
# check-device.sh - read-only report of the look pack on the phone.
#
# Usage:
#   bash hw/look/check/check-device.sh
#
# It runs no write command. It writes one folder of text files per run into
# ./look-check/, and prints the lines that decide.
#
# What to look at, and what "good" means:
#   1. the base is an AOSP build, not the vivo system;
#   2. Lawnchair is installed and is the Home app;
#   3. the files of the pack are on shared storage;
#   4. the three animation settings hold the profile values;
#   5. the blur property of the base, and whether SurfaceFlinger lists blur.

set -uo pipefail

command -v adb >/dev/null 2>&1 || { echo "adb not found" >&2; exit 1; }
adb get-state >/dev/null 2>&1 || { echo "no device" >&2; exit 1; }

OUT="look-check/$(date +%Y%m%d-%H%M%S)"
mkdir -p "$OUT" || exit 1

say() { printf '%s\n' "$*"; }
sh_() { adb shell "$@" 2>/dev/null | tr -d '\r'; }
cap() {
    local file=$1 label=$2
    shift 2
    {
        printf '# %s\n' "$label"
        printf '# command: %s\n\n' "$*"
        "$@"
        printf '\n'
    } >"$OUT/$file" 2>&1
    say "  wrote $OUT/$file"
}

say "report folder: $OUT"
say

say "== 1. the base"
cap 01-base.txt "model, device, API, ROM" bash -c \
    'for k in ro.boot.em.model ro.product.device ro.product.model ro.build.version.release ro.build.version.sdk ro.build.display.id ro.vivo.os.version ro.surface_flinger.supports_background_blur; do printf "%-46s %s\n" "$k" "$(adb shell getprop $k 2>/dev/null | tr -d "\r")"; done'
say "  model:   $(sh_ getprop ro.boot.em.model)"
say "  Android: $(sh_ getprop ro.build.version.release) (API $(sh_ getprop ro.build.version.sdk))"
say "  vivo:    '$(sh_ getprop ro.vivo.os.version)' (must be empty on an AOSP base)"
say

say "== 2. launcher and Home"
cap 02-launcher.txt "installed launcher and current Home" bash -c \
    'adb shell pm list packages 2>/dev/null | tr -d "\r" | grep -iE "lawnchair|launcher" ; echo ---; adb shell cmd package resolve-activity --brief -a android.intent.action.MAIN -c android.intent.category.HOME 2>/dev/null | tr -d "\r" | tail -3'
say "  home: $(sh_ cmd package resolve-activity --brief -a android.intent.action.MAIN -c android.intent.category.HOME | tail -1)"
say "  pass: the home line names app.lawnchair"
say "  fail: another package, or an empty line. Then choose it in Settings > Apps > Default apps."
say

say "== 3. files of the pack"
cap 03-files.txt "shared storage" bash -c \
    'for d in /sdcard/OriginOS7-look /sdcard/OriginOS7-look/wallpapers /sdcard/OriginOS7-look/fonts /sdcard/OriginOS7-look/sounds /sdcard/Notifications /sdcard/Ringtones /sdcard/Alarms; do echo "## $d"; adb shell ls "$d" 2>&1 | tr -d "\r"; done'
say "  pass: wallpapers/ has 2 files, fonts/ has 1, sounds/ has 4, and origin-*.wav"
say "  are in Notifications/, Ringtones/ and Alarms/."
say

say "== 4. settings profile"
cap 04-settings.txt "animation scales and the rest" bash -c \
    'for k in window_animation_scale transition_animation_scale animator_duration_scale; do printf "%s = %s\n" "$k" "$(adb shell settings get global $k 2>/dev/null | tr -d "\r")"; done; echo; adb shell wm density 2>&1 | tr -d "\r"; echo; for k in peak_refresh_rate min_refresh_rate; do printf "%s = %s\n" "$k" "$(adb shell settings get system $k 2>/dev/null | tr -d "\r")"; done'
for k in window_animation_scale transition_animation_scale animator_duration_scale; do
    say "  $k = $(sh_ settings get global "$k")"
done
say "  density: $(sh_ wm density | grep -i physical)"
say "  refresh: peak $(sh_ settings get system peak_refresh_rate), min $(sh_ settings get system min_refresh_rate)"
say

say "== 5. blur and refresh, as the base reports them"
cap 05-blur.txt "SurfaceFlinger blur and the modes" bash -c \
    'adb shell dumpsys SurfaceFlinger 2>/dev/null | grep -iE "blur|refresh|fps" | head -25; echo ---; adb shell dumpsys display 2>/dev/null | grep -iE "mSupportedModes|fps=" | head -12'
say "  blur prop: $(sh_ getprop ro.surface_flinger.supports_background_blur)"
say "  pass: the property is 1 and 'blur' appears in 05-blur.txt. Without it, no"
say "  panel of the base is frosted, and this pack does not force it."
say

say "== 6. the launcher log, if something fails"
cap 06-log.txt "errors naming the pack" bash -c \
    'adb logcat -b all -d 2>/dev/null | grep -iE "lawnchair|OriginOS7Look|set-home-activity" | tail -40'

say
say "This script changed nothing. It ran only read commands."
