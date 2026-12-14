#!/usr/bin/env bash
# Find the vivo services that take CPU, and disable only what you name.
#
# Usage:
#   ./vivo-trim.sh audit
#   ./vivo-trim.sh disable com.vivo.a com.vivo.b
#   ./vivo-trim.sh enable  com.vivo.a
#
# Default is audit: it changes nothing.
#
# Rules, from docs/DEBLOAT.md, applied here:
#   - disable, test, and only remove in the image at the next build
#   - keep notifications, power management, Bluetooth, the installer, Google,
#     vivo EasyShare and the BBK account services
#   - com.vivo.pushservice and com.vivo.vms are the grey zone: keep the APK and
#     block their network, do not disable them, or third-party apps lose push
#
# Nothing here removes a file or touches the system image.

set -uo pipefail

RULE() { printf '%s\n' "------------------------------------------------------------"; }
say() { printf '%s\n' "$*"; }

command -v adb >/dev/null 2>&1 || { echo "adb not found" >&2; exit 1; }
adb get-state >/dev/null 2>&1 || { echo "no device" >&2; exit 1; }

sh_() { adb shell "$@" 2>/dev/null | tr -d '\r'; }

audit() {
    say "== top CPU, this session"
    sh_ dumpsys cpuinfo | head -20
    say
    RULE
    say "== vivo packages still installed"
    sh_ pm list packages | grep -iE 'vivo|bbk' | sed 's/^package://' | sort
    say
    RULE
    say "== biggest memory users"
    sh_ dumpsys meminfo | grep -iE 'vivo|bbk' | head -20
    say
    RULE
    say "== do not disable (docs/DEBLOAT.md)"
    say "  com.vivo.easyshare          file transfer, used by the port"
    say "  BBK account packages        system account and its services"
    say "  power management services   without them the phone sleeps or reboots badly"
    say "  SystemUI and notifications  no usable interface without them"
    say "  com.vivo.pushservice        keep, block its network instead"
    say "  com.vivo.vms                keep, block its network instead"
    say
    RULE
    say "== already disabled by the user"
    sh_ pm list packages -d | grep -iE 'vivo|bbk' | sed 's/^package://'
    say
    say "To disable one, name it:"
    say "  ./vivo-trim.sh disable com.vivo.example"
    say "Then use the phone for ten minutes, reboot, and read:"
    say "  adb logcat -b all | grep -i <package>"
}

set_state() {
    local state=$1; shift
    [ $# -ge 1 ] || { echo "error: name at least one package" >&2; exit 2; }
    for p in "$@"; do
        case "$p" in
            com.android.systemui|com.android.settings|com.vivo.easyshare|*pushservice*|*vms*)
                say "refused: $p is on the keep list (docs/DEBLOAT.md)"
                continue ;;
        esac
        say "$state: $p"
        if [ "$state" = enable ]; then
            sh_ pm enable --user 0 "$p"
        else
            sh_ pm disable-user --user 0 "$p"
        fi
        say "  state now: $(sh_ pm list packages -d | grep -qx "package:$p" && echo disabled || echo enabled-or-absent)"
    done
    say
    say "test after each step: notifications, Bluetooth, file transfer, app install,"
    say "then one reboot. A disabled system app can make a service log an error"
    say "forever, which costs more CPU than it saves."
}

case "${1:-audit}" in
    audit) audit ;;
    disable) shift; set_state disable "$@" ;;
    enable) shift; set_state enable "$@" ;;
    -h|--help) sed -n '2,22p' "$0" ;;
    *) echo "unknown command: $1 (audit, disable, enable)" >&2; exit 2 ;;
esac
