#!/sbin/sh
# arm.sh - capture the pre-reboot logs, write the marker, then reboot to system.
#
# Usage: sh arm.sh <run-id>
#
# Run it through setsid with its output redirected to a file, so TWRP does not
# stop it when the adb shell session closes:
#   setsid sh /sdcard/boot-log-kit/arm.sh <run-id> </dev/null >.../arm.log 2>&1 &
#
# The marker is runs/<run-id>/pre.done. It is written before reboot.

set -u

KIT_DIR="${BOOT_LOG_KIT_DIR:-/sdcard/boot-log-kit}"
RUN_ID="${1:-}"
if [ -z "$RUN_ID" ]; then
    RUN_ID=$(date -u '+%Y%m%d-%H%M%S' 2>/dev/null || date '+%Y%m%d-%H%M%S')
fi

RUN_ROOT="$KIT_DIR/runs/$RUN_ID"
mkdir -p "$RUN_ROOT/pre" || exit 1

now_utc() {
    date -u '+%Y-%m-%dT%H:%M:%SZ' 2>/dev/null || date '+%Y-%m-%dT%H:%M:%S'
}

echo "[arm] start run=$RUN_ID date=$(now_utc)"
sh "$KIT_DIR/capture.sh" pre "$RUN_ID"
rc=$?
echo "[arm] capture.sh pre finished status=$rc"

tmp="$RUN_ROOT/.pre.done.tmp"
{
    echo "phase=pre"
    echo "run_id=$RUN_ID"
    echo "date_utc=$(now_utc)"
    echo "status=$rc"
} > "$tmp" || exit 1
sync
mv "$tmp" "$RUN_ROOT/pre.done" || exit 1
sync

if [ "$rc" -ne 0 ]; then
    echo "[arm] pre capture failed; no reboot was requested"
    exit 1
fi

echo "[arm] pre.done written; rebooting system in 3 s"
sleep 3
sync

# Primary command. The bootloader target is the Android system.
if command -v reboot >/dev/null 2>&1; then
    echo "[arm] reboot system"
    reboot system
    echo "[arm] reboot system returned status=$?"
fi

# Fallbacks for recovery shells where reboot does not accept a target argument.
if [ -x /system/bin/reboot ]; then
    echo "[arm] fallback: /system/bin/reboot system"
    /system/bin/reboot system
fi
if command -v twrp >/dev/null 2>&1; then
    echo "[arm] fallback: twrp reboot"
    twrp reboot
fi
if command -v setprop >/dev/null 2>&1; then
    echo "[arm] fallback: setprop sys.powerctl reboot,reboot"
    setprop sys.powerctl reboot,reboot
fi

echo "[arm] every reboot method returned without rebooting"
exit 1
