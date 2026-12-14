#!/bin/sh
# Case for hw/base/selftest.sh: give it the fake base package.
set -eu
ROOT=${VERIFY_ROOT:?}
T=${VERIFY_TMP:?}
. "$ROOT/tools/verify/fixtures/lib.sh"
mkdir -p "$T"

bash "$ROOT/tools/verify/fixtures/make-base-zip.sh" "$T" > "$T/make.log" 2>&1 \
    || { cat "$T/make.log"; fx_bad "cannot build the fake base zip"; fx_end; }
ZIP=$T/base/OriginOS7-base-x1s.zip
fx_file "fake base zip built" "$ZIP"

fx_run "$T/selftest.log" env FIXTURE_OK=1 bash "$ROOT/hw/base/selftest.sh" "$ZIP"
fx_rc "hw/base/selftest.sh on the fake zip" 0 "$FX_RC"
fx_has "the installer wrote the four partitions" "$T/selftest.log" "0 echecs"
fx_has "the audit judged the zip" "$T/selftest.log" "audit: PASS"

# The marker must keep the real installer away: without FIXTURE_OK it refuses
# before any write.
mkdir -p "$T/guard"
unzip -p "$ZIP" META-INF/com/google/android/update-binary > "$T/guard/update-binary"
unzip -p "$ZIP" FIXTURE-MARKER.txt > "$T/guard/FIXTURE-MARKER.txt"
fx_run "$T/guard.log" env -u FIXTURE_OK sh "$T/guard/update-binary"
if [ "$FX_RC" -ne 0 ] && grep -q -F "verification fixture" "$T/guard.log"; then
    fx_ok "the installer refuses a marker without FIXTURE_OK (exit $FX_RC)"
else
    fx_bad "the installer did not refuse the fixture marker (exit $FX_RC)"
fi

fx_end
