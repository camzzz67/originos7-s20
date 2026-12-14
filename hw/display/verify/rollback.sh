#!/usr/bin/env bash
# rollback.sh - undo the FHD 120 Hz boot service from a PC, over adb.
#
# Usage:
#   bash hw/display/verify/rollback.sh              # runtime revert only
#   bash hw/display/verify/rollback.sh --remove     # also delete the installed files
#   bash hw/display/verify/rollback.sh --yes        # no question
#
# What it does, in this order:
#   1. sets persist.sys.originos_display.enable=0, so the service does nothing
#      at the next boot;
#   2. puts the framework back on the stock path: preferred mode cleared,
#      peak_refresh_rate and min_refresh_rate at 60.0;
#   3. with --remove, deletes /product/etc/init/originos-display.rc and
#      /product/bin/originos-display.sh. That needs root on the phone.
#
# It never touches the vendor image, the panel node or the kernel. The mode was
# chosen by the framework, so clearing the choice is enough: a reboot after
# this gives the stock boot state (WQHD+ 60 Hz, mode 1).
#
# Exit codes: 0 done, 2 no adb, 3 no device, 4 --remove without root.

set -uo pipefail

REMOVE=0
ASSUME_YES=0

while [ $# -gt 0 ]; do
    case "$1" in
        --remove) REMOVE=1 ;;
        --yes|-y) ASSUME_YES=1 ;;
        -h|--help) sed -n '2,22p' "$0"; exit 0 ;;
        *) echo "unknown option: $1 (try --help)" >&2; exit 2 ;;
    esac
    shift
done

say() { printf '%s\n' "$*"; }
err() { printf '%s\n' "$*" >&2; }
adb_sh() { adb shell "$1" 2>/dev/null | tr -d '\r'; }

if ! command -v adb >/dev/null 2>&1; then
    err "adb not found in PATH."
    exit 2
fi
if ! adb get-state >/dev/null 2>&1; then
    err "No device. Check 'adb devices' and the cable."
    exit 3
fi

say "rollback of the display boot service on:"
adb devices -l | sed -n '2p' | sed 's/^/  /'
say ""
say "This will:"
say "  - stop the service from acting at the next boot;"
say "  - clear the preferred display mode;"
say "  - set peak_refresh_rate and min_refresh_rate to 60.0."
[ "$REMOVE" = "1" ] && say "  - delete the service files from /product."
say ""

if [ "$ASSUME_YES" != "1" ]; then
    printf 'Continue? [y/N] '
    reply=""
    read -r reply || true
    case "$reply" in
        y|Y|yes|YES) ;;
        *) say "nothing done."; exit 0 ;;
    esac
fi

say ""
say "[1] disable the service"
adb_sh 'setprop persist.sys.originos_display.enable 0' >/dev/null
say "    persist.sys.originos_display.enable=$(adb_sh 'getprop persist.sys.originos_display.enable')"

say "[2] clear the preferred mode"
adb_sh 'cmd display clear-user-preferred-display-mode' >/dev/null 2>&1
say "    cmd display clear-user-preferred-display-mode sent"

say "[3] rate keys back to 60.0"
adb_sh 'settings put system peak_refresh_rate 60.0' >/dev/null 2>&1
adb_sh 'settings put system min_refresh_rate 60.0' >/dev/null 2>&1
say "    peak_refresh_rate=$(adb_sh 'settings get system peak_refresh_rate')"
say "    min_refresh_rate=$(adb_sh 'settings get system min_refresh_rate')"

if [ "$REMOVE" = "1" ]; then
    say "[4] delete the installed files"
    uid=$(adb_sh 'id -u')
    if [ "${uid:-1}" != "0" ]; then
        err "    root needed. Run 'adb root' (userdebug build) or delete by hand:"
        err "      /product/etc/init/originos-display.rc"
        err "      /product/bin/originos-display.sh"
        exit 4
    fi
    adb_sh 'mount -o rw,remount /product' >/dev/null 2>&1
    adb_sh 'rm -f /product/etc/init/originos-display.rc /product/bin/originos-display.sh' >/dev/null 2>&1
    left=$(adb_sh 'ls /product/etc/init/originos-display.rc /product/bin/originos-display.sh 2>/dev/null')
    if [ -n "$left" ]; then
        err "    still present: $left"
        err "    check that /product is mounted read-write."
        exit 4
    fi
    say "    files removed"
fi

say ""
say "done. The next reboot comes up on the stock path: WQHD+ 60 Hz (mode 1)."
say "To confirm after the reboot:"
say "  bash hw/display/verify/display-verify.sh"
say ""
say "Full stock reset of the rate keys, if you want them gone instead of 60.0:"
say "  adb shell settings delete system peak_refresh_rate"
say "  adb shell settings delete system min_refresh_rate"
