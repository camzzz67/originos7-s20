#!/usr/bin/env bash
# Read-only checks for the four polish defects, over adb.
#
# Usage:
#   bash check/check-device.sh gallery|vibration|cutout|brightness|all
#
# It runs no write command: no setprop, no settings put, no echo into sysfs.
# It writes one text file per run into ./polish-check/ and sends nothing.
#
# Nothing here proves a fix by itself. It collects the lines that decide, so
# the result is written in docs/POLISH.md and not guessed.

set -uo pipefail

AREA=${1:-all}
case "$AREA" in
    gallery|vibration|cutout|brightness|all) ;;
    -h|--help) sed -n '2,12p' "$0"; exit 0 ;;
    *) echo "unknown area: $AREA (gallery, vibration, cutout, brightness, all)" >&2; exit 2 ;;
esac

command -v adb >/dev/null 2>&1 || { echo "adb not found" >&2; exit 1; }
adb get-state >/dev/null 2>&1 || { echo "no device" >&2; exit 1; }

OUT="polish-check/$(date +%Y%m%d-%H%M%S)-$AREA"
mkdir -p "$OUT" || exit 1

say() { printf '%s\n' "$*"; }
sh_() { adb shell "$@" 2>/dev/null | tr -d '\r'; }

# cap <file> <label> <command...>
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

boot_ok() {
    local b
    b=$(sh_ getprop sys.boot_completed)
    say "boot_completed: ${b:-empty}"
    [ "$b" = "1" ] || { say "the system is not up; the checks below mean little."; }
}

gallery() {
    say "== gallery: the vivo algorithm service"
    boot_ok
    cap 01-packages.txt "vivo algorithm packages still installed" \
        bash -c 'adb shell pm list packages 2>/dev/null | tr -d "\r" | grep -iE "algo|vivo" | sort'
    cap 02-paths.txt "package paths" \
        bash -c 'adb shell pm path Vivo3rdAlgoService 2>&1; adb shell pm path com.vivo.algo 2>&1'
    cap 03-running.txt "processes that name the service" \
        bash -c 'adb shell ps -A 2>/dev/null | tr -d "\r" | grep -i algo'
    cap 04-crash.txt "crashes that name it" \
        bash -c 'adb logcat -b crash -d 2>/dev/null | grep -iE "algo|gallery" | tail -40'
    cap 05-loop.txt "repeating errors" \
        bash -c 'adb logcat -b all -d 2>/dev/null | grep -iE "Vivo3rdAlgo|algo service|bindService.*algo" | tail -40'
    say
    say "Pass: 01-packages has no Vivo3rdAlgoService, 04 and 05 are empty, and the"
    say "gallery opens, scrolls and shows thumbnails."
    say "Fail: the gallery still freezes, or 05 repeats the package name."
    say "Then: 01-gallery-algo.sh --tree <tree> --revert, and read the log again."
}

vibration() {
    say "== vibration: the vivo effect id"
    boot_ok
    cap 01-vibrator-manager.txt "vibrator_manager" \
        bash -c 'adb shell dumpsys vibrator_manager 2>&1 | head -60'
    cap 02-vibrator.txt "the HAL side" \
        bash -c 'adb shell dumpsys vibrator 2>&1 | head -40'
    cap 03-hal.txt "which vibrator HAL is registered" \
        bash -c 'adb shell lshal 2>/dev/null | grep -i vibrat'
    cap 04-sysfs.txt "vendor nodes" \
        bash -c 'adb shell ls -l /sys/class/timed_output/vibrator/ 2>&1'
    cap 05-settings.txt "haptic settings" \
        bash -c 'for k in haptic_feedback_enabled vibrate_on vibrate_when_ringing; do printf "%s=" "$k"; adb shell settings get system "$k" 2>/dev/null | tr -d "\r"; done'
    cap 06-log.txt "effect id in the log" \
        bash -c 'adb logcat -b all -d 2>/dev/null | grep -iE "getEffectId|effectId|VibratorController|VibrationEffect" | tail -40'
    say
    say "Then, by hand, three gestures and the expected result:"
    say "  1. Settings > Sound > vibration: one short buzz, then silence."
    say "  2. long-press the home screen: one short buzz."
    say "  3. a key press on the dialer: light click, no long buzz."
    say
    say "Pass: a buzz ends by itself. 02 shows the default vibrator."
    say "Fail: no buzz at all, or a buzz that does not stop."
    say "Then: 02-vibration.sh --tree <tree> --revert (it restores the whole jar)."
}

cutout() {
    say "== cutout and status bar"
    boot_ok
    cap 01-overlay.txt "is the overlay enabled" \
        bash -c 'adb shell cmd overlay list 2>/dev/null | grep -iE "originos7|cutout"'
    cap 02-cutout.txt "the cutout the framework uses" \
        bash -c 'adb shell dumpsys window displays 2>/dev/null | grep -i -B2 -A6 "cutout"'
    cap 03-display.txt "display size and density" \
        bash -c 'adb shell wm size 2>&1; adb shell wm density 2>&1'
    cap 04-modes.txt "the panel modes" \
        bash -c 'adb shell dumpsys display 2>/dev/null | grep -E "mSupportedModes|fps=" | head -20'
    cap 05-overlay-log.txt "overlay errors" \
        bash -c 'adb logcat -b all -d 2>/dev/null | grep -iE "overlay|not overlayable|targetName|cutout" | tail -40'
    say
    say "Pass: 01-overlay lists org.originos7.cutout.overlay as enabled, 02-cutout"
    say "shows a path 24 dp wide and 35 dp tall at the centre of the top edge, and"
    say "the clock and the battery icon sit beside the hole, not under it."
    say "Fail: the overlay is missing from 01 (wrong path or lost SELinux label),"
    say "or 05 says 'not overlayable' (vivo did not open the resource), or the"
    say "clock is still under the hole (the vivo SystemUI uses its own dimens)."
}

brightness() {
    say "== automatic brightness"
    boot_ok
    cap 01-files.txt "display config files in the image" \
        bash -c 'adb shell ls -l /vendor/etc/displays/ 2>&1'
    cap 02-mapping.txt "the mapping the service loaded" \
        bash -c 'adb shell dumpsys display 2>/dev/null | grep -iE "mDisplayBrightnessMapping|mBrightness|nits|autoBrightness|displayBrightness" | head -40'
    cap 03-settings.txt "brightness settings" \
        bash -c 'for k in screen_brightness screen_brightness_mode; do printf "%s=" "$k"; adb shell settings get system "$k" 2>/dev/null | tr -d "\r"; done'
    cap 04-sensor.txt "the light sensor" \
        bash -c 'adb shell dumpsys sensorservice 2>/dev/null | grep -iE "light|proximity" | head -20'
    cap 05-log.txt "config errors" \
        bash -c 'adb logcat -b all -d 2>/dev/null | grep -iE "DisplayDeviceConfig|display config|BrightnessMapping|autoBrightness" | tail -40'
    say
    say "Pass: 02-mapping shows a mapping or a brightness list, 05 has no parse"
    say "error, and the screen follows the light without jumping."
    say "Fail: 05 says 'error while reading/parsing display config file' -> the"
    say "framework rejected the file and uses config.xml; the curve has no effect."
    say "Then: 04-brightness.sh --tree <tree> --revert."
}

say "report folder: $OUT"
say
case "$AREA" in
    gallery) gallery ;;
    vibration) vibration ;;
    cutout) cutout ;;
    brightness) brightness ;;
    all) gallery; say; vibration; say; cutout; say; brightness ;;
esac

say
say "This script changed nothing. It ran only read commands."
