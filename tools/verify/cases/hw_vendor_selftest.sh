#!/bin/sh
# Case for hw/vendor/selftest.sh: give it the fake vendor package.
set -eu
ROOT=${VERIFY_ROOT:?}
T=${VERIFY_TMP:?}
. "$ROOT/tools/verify/fixtures/lib.sh"
mkdir -p "$T"

bash "$ROOT/tools/verify/fixtures/make-vendor-zip.sh" "$T" > "$T/make.log" 2>&1 \
    || { cat "$T/make.log"; fx_bad "cannot build the fake vendor zip"; fx_end; }
ZIP=$T/vendor/OriginOS7-vendor-x1s.zip
fx_file "fake vendor zip built" "$ZIP"

fx_run "$T/selftest.log" env FIXTURE_OK=1 bash "$ROOT/hw/vendor/selftest.sh" "$ZIP"
fx_rc "hw/vendor/selftest.sh on the fake zip" 0 "$FX_RC"
fx_has "vendor written and read back" "$T/selftest.log" "0 echecs"
fx_has "the odm partition is left alone" "$T/selftest.log" "install: odm left alone"
fx_has "the audit judged the zip" "$T/selftest.log" "audit: PASS"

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
