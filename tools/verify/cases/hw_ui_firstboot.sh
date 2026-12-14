#!/bin/sh
# Case for hw/ui/firstboot.sh --dry-run: give it the fake adb.
set -eu
ROOT=${VERIFY_ROOT:?}
T=${VERIFY_TMP:?}
. "$ROOT/tools/verify/fixtures/lib.sh"
mkdir -p "$T"
export ADB_FAKE_LOG=$T/adb.log
: > "$ADB_FAKE_LOG"

PATH="$(fx_fake_adb "$T/bin"):$PATH"
export PATH

fx_run "$T/dry.log" env ORIGINOS_FIXTURE=1 \
    bash "$ROOT/hw/ui/firstboot.sh" --dry-run --scale 0.75 --120
fx_rc "firstboot.sh --dry-run on the fake adb" 0 "$FX_RC"
fx_has "the device is read" "$T/dry.log" "device: x1s  (SM-G980F)"
fx_has "the boot state is read" "$T/dry.log" "boot completed: 1"
fx_has "the name would be written" "$T/dry.log" \
    "would run: adb shell \"settings put global device_name 'Origin OS 7'\""
fx_has "the animation scale would be written" "$T/dry.log" \
    "would run: adb shell settings put global window_animation_scale 0.75"
fx_has "the refresh bounds would be written" "$T/dry.log" \
    "would run: adb shell settings put system peak_refresh_rate 120.0"
if grep -q -F 'settings put' "$ADB_FAKE_LOG"; then
    fx_bad "--dry-run sent a settings put to the device"
else
    fx_ok "--dry-run sent no settings put"
fi

fx_end
