#!/usr/bin/env bash
# zram on the S20: read the state, or test it for one session.
#
# Usage:
#   ./zram.sh status
#   ./zram.sh enable [size-mb]     default: half of MemTotal
#   ./zram.sh disable
#
# Why this is a test and not a setting:
#   zram is a kernel block device. It needs CONFIG_ZRAM and a compressor in the
#   kernel of the vendor (ArtisanROM). Our ROM does not build that kernel, and
#   nothing in the system image turns zram on at boot.
#   So `enable` lasts until the phone reboots. It is a measurement, not a fix.
#
# Refused on purpose:
#   - when /sys/block/zram0 is missing (kernel without zram)
#   - when zram0 is already in use (the vendor boot may have set it up)
#   - without root: it writes /sys and runs mkswap
#
# A bigger swap does not make the phone faster. It moves the cost from a kill
# to a compression and a decompression on the CPU. On the Exynos 990 the win is
# small and the wake-up cost is real. Measure with perf/gfxinfo.sh, keep the
# result, and only then ask the build chat to make it permanent.

set -uo pipefail

SU() { adb shell su -c "$1" 2>&1; }
say() { printf '%s\n' "$*"; }

command -v adb >/dev/null 2>&1 || { echo "adb not found" >&2; exit 1; }
adb get-state >/dev/null 2>&1 || { echo "no device" >&2; exit 1; }

has_root() { [ "$(adb shell su -c id -u 2>/dev/null | tr -d '\r')" = "0" ]; }

status() {
    say "== root"
    if has_root; then say "  yes"; else say "  no (only status and read work)"; fi
    say
    say "== zram device"
    if adb shell test -e /sys/block/zram0 2>/dev/null; then
        say "  /sys/block/zram0 present"
        say "  disksize      $(adb shell cat /sys/block/zram0/disksize 2>/dev/null | tr -d '\r')"
        say "  comp_algorithm $(adb shell cat /sys/block/zram0/comp_algorithm 2>/dev/null | tr -d '\r')"
    else
        say "  /sys/block/zram0 MISSING: this kernel has no zram."
        say "  Nothing below can work. Stop here."
        return
    fi
    say
    say "== active swap"
    adb shell cat /proc/swaps 2>/dev/null | tr -d '\r'
    say
    say "== memory"
    adb shell free -m 2>/dev/null | tr -d '\r'
    say
    say "== pressure (some kernels do not have it)"
    adb shell cat /proc/pressure/memory 2>/dev/null | tr -d '\r' || say "  not available"
}

enable() {
    local mb=${1:-0}
    has_root || { echo "error: root is required (su)." >&2; exit 1; }
    adb shell test -e /sys/block/zram0 2>/dev/null || {
        echo "error: no /sys/block/zram0, the kernel has no zram." >&2; exit 1; }
    if adb shell cat /proc/swaps 2>/dev/null | grep -q zram0; then
        echo "error: zram0 is already in use. Read it with 'status'. Not touching it." >&2
        exit 1
    fi
    if [ "$mb" -eq 0 ] 2>/dev/null; then
        mb=$(adb shell awk '/MemTotal/{printf "%d", $2/2048}' 2>/dev/null | tr -d '\r')
    fi
    [ -n "$mb" ] && [ "$mb" -ge 512 ] 2>/dev/null || { echo "error: bad size" >&2; exit 1; }

    say "size: ${mb} MB, compressor: lz4"
    SU "swapoff /dev/block/zram0" >/dev/null 2>&1 || true
    SU "echo 1 > /sys/block/zram0/reset" || true
    SU "echo lz4 > /sys/block/zram0/comp_algorithm" || true
    SU "echo $((mb * 1024 * 1024)) > /sys/block/zram0/disksize" || exit 1
    SU "mkswap /dev/block/zram0" || exit 1
    SU "swapon /dev/block/zram0" || exit 1
    say
    adb shell cat /proc/swaps 2>/dev/null | tr -d '\r'
    say
    say "active until the next reboot. Measure, then decide:"
    say "  bash hw/ui/perf/gfxinfo.sh com.android.settings after-zram"
}

disable() {
    has_root || { echo "error: root is required (su)." >&2; exit 1; }
    SU "swapoff /dev/block/zram0" || exit 1
    adb shell cat /proc/swaps 2>/dev/null | tr -d '\r'
}

case "${1:-status}" in
    status) status ;;
    enable) shift; enable "${1:-0}" ;;
    disable) disable ;;
    -h|--help) sed -n '2,25p' "$0" ;;
    *) echo "unknown command: $1 (status, enable, disable)" >&2; exit 2 ;;
esac
