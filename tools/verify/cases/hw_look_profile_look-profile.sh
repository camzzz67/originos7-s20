#!/bin/sh
# Case for hw/look/profile/look-profile.sh --check: give it the fake adb.
set -eu
ROOT=${VERIFY_ROOT:?}
T=${VERIFY_TMP:?}
. "$ROOT/tools/verify/fixtures/lib.sh"
mkdir -p "$T"
export ADB_FAKE_LOG=$T/adb.log
: > "$ADB_FAKE_LOG"

PATH="$(fx_fake_adb "$T/bin"):$PATH"
export PATH

fx_run "$T/check.log" env ORIGINOS_FIXTURE=1 \
    bash "$ROOT/hw/look/profile/look-profile.sh" --check
fx_rc "look-profile.sh --check on the fake adb" 0 "$FX_RC"
fx_has "the device is read" "$T/check.log" "device: x1s (SM-G980F)"
fx_has "the base is read" "$T/check.log" "API 37"
fx_has "the launcher count is read" "$T/check.log" "1 package(s) named app.lawnchair"
fx_has "the density is read" "$T/check.log" "Physical density: 480"
fx_has "the check says it writes nothing" "$T/check.log" "mode: check, nothing is written"
if grep -q -E 'settings put|wm density [0-9]|adb push' "$ADB_FAKE_LOG"; then
    fx_bad "--check wrote to the device"
else
    fx_ok "--check wrote nothing to the device"
fi

fx_end
