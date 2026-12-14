#!/bin/sh
# Case for ci/vivo-neutralize.sh: its own --selftest needs no tree and no phone.
# The journal must land where REPORT_FILE says, never in the work tree.
set -eu
ROOT=${VERIFY_ROOT:?}
T=${VERIFY_TMP:?}
. "$ROOT/tools/verify/fixtures/lib.sh"
mkdir -p "$T/reports"

fx_run "$T/selftest.log" env REPORT_FILE="$T/reports/last-run.md" \
    bash "$ROOT/ci/vivo-neutralize.sh" --selftest
fx_rc "ci/vivo-neutralize.sh --selftest" 0 "$FX_RC"
fx_has "the selftest reports PASS" "$T/selftest.log" "SELFTEST PASS"
fx_has "it reads the 7 fake .rc files" "$T/selftest.log" ".rc files read: 7"
fx_has "it never touches the AOSP file" "$T/selftest.log" "AOSP files never touched: 1"
fx_has "it neutralises the three vivo services" "$T/selftest.log" "neutralised: 3"
fx_lacks "it does not FAIL" "$T/selftest.log" "FAIL"
fx_end
