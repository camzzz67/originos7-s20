#!/usr/bin/env bash
# look-profile.sh - install the look pack over adb, with no Magisk module.
#
# It pushes the module tree that build-look-zip.sh assembled, runs the same
# device scripts the module runs, and then applies the settings of the profile:
# density, refresh rate bounds and night mode. Every one of them is optional.
#
# Usage:
#   bash hw/look/profile/look-profile.sh --check
#   bash hw/look/profile/look-profile.sh --apply [--density 560] [--refresh 120] [--night yes]
#   bash hw/look/profile/look-profile.sh --revert
#
# Options:
#   --module DIR   module tree, default out/look-build/module
#   --density N    wm density, for example 560. Reverted by --revert.
#   --refresh N    120 or 60: peak_refresh_rate and min_refresh_rate.
#   --night MODE   yes or no: cmd uimode night.
#
# What is written where:
#   /data/local/tmp/look      the module tree, removed by --revert
#   /sdcard/OriginOS7-look    wallpapers, font, sounds, and the state folder
#
# No root is needed for the adb path. The device scripts use `pm`, `cmd` and
# `settings`, which the shell user may call. If `cmd package set-home-activity`
# is refused on your base, set the home app by hand; the script says so and
# the rest still applies.

set -uo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
ROOT=$(cd "$HERE/../../.." && pwd)
MODULE=$ROOT/out/look-build/module
DEV=/data/local/tmp/look
STATE=/sdcard/OriginOS7-look/state

MODE=""
DENSITY=""
REFRESH=""
NIGHT=""

while [ $# -gt 0 ]; do
    case "$1" in
        --apply|--revert|--check) MODE=${1#--}; shift ;;
        --module) MODULE=${2:-}; shift 2 ;;
        --density) DENSITY=${2:-}; shift 2 ;;
        --refresh) REFRESH=${2:-}; shift 2 ;;
        --night) NIGHT=${2:-}; shift 2 ;;
        -h|--help) sed -n '2,31p' "$0"; exit 0 ;;
        *) echo "unknown option: $1" >&2; exit 2 ;;
    esac
done
[ -n "$MODE" ] || { sed -n '2,31p' "$0" | sed 's/^# \{0,1\}//'; exit 2; }

# A module tree made by tools/verify carries FIXTURE-MARKER. Only --check, run
# by the verification, may read it: a real run must never push a fake payload.
if [ -d "$MODULE" ] && [ -e "$MODULE/FIXTURE-MARKER" ]; then
    if [ "${ORIGINOS_FIXTURE:-0}" != "1" ] || [ "$MODE" != "check" ]; then
        echo "error: refus: $MODULE is a verification fixture (FIXTURE-MARKER)" >&2
        exit 1
    fi
fi

command -v adb >/dev/null 2>&1 || { echo "error: adb not found" >&2; exit 1; }
adb get-state >/dev/null 2>&1 || { echo "error: no device" >&2; exit 1; }

say() { printf '%s\n' "$*"; }
sh_() { adb shell "$@" 2>/dev/null | tr -d '\r'; }
prop() { sh_ getprop "$1"; }

say "device: $(prop ro.product.device) ($(prop ro.boot.em.model))"
say "base:   Android $(prop ro.build.version.release) API $(prop ro.build.version.sdk)"
say "now:    $(sh_ cmd package resolve-activity --brief -a android.intent.action.MAIN -c android.intent.category.HOME | tail -1)"
say

if [ "$MODE" = check ]; then
    say "mode: check, nothing is written"
    say "  launcher:  $(sh_ pm list packages app.lawnchair | grep -c app.lawnchair) package(s) named app.lawnchair"
    say "  home:      $(sh_ cmd package resolve-activity --brief -a android.intent.action.MAIN -c android.intent.category.HOME | tail -1)"
    say "  files:     $(sh_ ls /sdcard/OriginOS7-look 2>/dev/null | tr '\n' ' ')"
    say "  blur prop: $(prop ro.surface_flinger.supports_background_blur)"
    say "  density:   $(sh_ wm density | grep -i physical)"
    say "  refresh:   peak $(sh_ settings get system peak_refresh_rate), min $(sh_ settings get system min_refresh_rate)"
    for k in window_animation_scale transition_animation_scale animator_duration_scale; do
        say "  $k = $(sh_ settings get global "$k")"
    done
    exit 0
fi

if [ "$MODE" = apply ]; then
    [ -d "$MODULE" ] || {
        echo "error: no module tree at $MODULE" >&2
        echo "Build it first: bash hw/look/build-look-zip.sh" >&2
        exit 1
    }
    say "1. push the payload to $DEV"
    sh_ rm -rf "$DEV"
    adb shell mkdir -p "$DEV" >/dev/null
    adb push "$MODULE/." "$DEV" >/dev/null || { echo "error: adb push failed" >&2; exit 1; }

    say "2. run the device scripts"
    adb shell "LOOK_MODDIR=$DEV LOOK_STATE=$STATE sh $DEV/lib/device-apply.sh" | sed 's/^/   /'

    say "3. optional profile settings"
    : > /tmp/look-device.conf
    if [ -n "$DENSITY" ]; then
        old=$(sh_ wm density | sed -n 's/^Physical density: *//p')
        say "   density: $old -> $DENSITY"
        adb shell wm density "$DENSITY" >/dev/null 2>&1
        printf 'density\t%s\n' "$old" >> /tmp/look-device.conf
    fi
    if [ -n "$REFRESH" ]; then
        for k in peak_refresh_rate min_refresh_rate; do
            old=$(sh_ settings get system "$k")
            printf '%s\t%s\n' "$k" "$old" >> /tmp/look-device.conf
            adb shell settings put system "$k" "$REFRESH.0" >/dev/null 2>&1
        done
        say "   refresh: peak and min set to $REFRESH.0 (the real rate is in dumpsys SurfaceFlinger)"
    fi
    if [ -n "$NIGHT" ]; then
        printf 'night\t%s\n' "$(sh_ cmd uimode night)" >> /tmp/look-device.conf
        adb shell cmd uimode night "$NIGHT" >/dev/null 2>&1
        say "   night mode: $NIGHT"
    fi
    if [ -s /tmp/look-device.conf ]; then
        adb shell mkdir -p "$STATE" >/dev/null 2>&1
        adb push /tmp/look-device.conf "$STATE/device.conf" >/dev/null 2>&1
        say "   saved the previous values in $STATE/device.conf"
    fi
    rm -f /tmp/look-device.conf

    say
    say "done. Next, on the phone:"
    say "  Home settings: icon shape squircle, 4x7 grid, font Inter"
    say "  Wallpaper and style > Files > OriginOS7-look > wallpapers"
    say "  Settings > Sound > notification sound: origin-*"
    say "  bash hw/look/check/check-device.sh    (read-only report)"
    exit 0
fi

# --------------------------------------------------------------------- revert
say "1. undo the device scripts"
adb shell "LOOK_MODDIR=$DEV LOOK_STATE=$STATE sh $DEV/lib/device-revert.sh" 2>/dev/null | sed 's/^/   /'

say "2. optional profile settings"
conf="$STATE/device.conf"
if sh_ test -s "$conf" 2>/dev/null; then
    adb pull "$conf" /tmp/look-device.conf >/dev/null 2>&1
    tab=$(printf '\t')
    while IFS="$tab" read -r key old; do
        [ -n "${key:-}" ] || continue
        case "$key" in
            density)
                if [ "$old" = "-" ] || [ -z "$old" ]; then
                    adb shell wm density reset >/dev/null 2>&1
                else
                    adb shell wm density "$old" >/dev/null 2>&1
                fi
                say "   density -> ${old:-reset}"
                ;;
            night)
                case "$old" in
                    *yes) adb shell cmd uimode night yes >/dev/null 2>&1; say "   night -> yes" ;;
                    *no)  adb shell cmd uimode night no >/dev/null 2>&1;  say "   night -> no" ;;
                    *)    say "   night: saved '$old', left as it is" ;;
                esac
                ;;
            *)
                case "$key" in
                    peak_refresh_rate|min_refresh_rate)
                        if [ "$old" = null ] || [ -z "$old" ]; then
                            adb shell settings delete system "$key" >/dev/null 2>&1
                        else
                            adb shell settings put system "$key" "$old" >/dev/null 2>&1
                        fi
                        say "   $key -> $old"
                        ;;
                esac
                ;;
        esac
    done < /tmp/look-device.conf
    rm -f /tmp/look-device.conf
    adb shell rm -f "$conf" >/dev/null 2>&1
else
    say "   no saved profile values"
fi

say "3. remove the pushed payload"
adb shell rm -rf "$DEV" >/dev/null 2>&1

say
say "revert done. The launcher is uninstalled only if this pack installed it."
say "Check: bash hw/look/check/check-device.sh"
