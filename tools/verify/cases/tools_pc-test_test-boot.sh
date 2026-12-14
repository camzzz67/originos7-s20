#!/bin/sh
# Case for tools/pc-test/test-boot.sh: give it the fake adb.
#
# The script detects a device in system mode, collects getprop, dumpsys and
# logcat through adb, writes a run folder, and lets analyze.sh print the
# verdict. The fake adb answers; no phone is involved.
set -eu
ROOT=${VERIFY_ROOT:?}
T=${VERIFY_TMP:?}
. "$ROOT/tools/verify/fixtures/lib.sh"
mkdir -p "$T"
export ADB_FAKE_LOG=$T/adb.log
: > "$ADB_FAKE_LOG"

PATH="$(fx_fake_adb "$T/bin"):$PATH"
export PATH

fx_run "$T/run.log" env ORIGINOS_FIXTURE=1 \
    sh "$ROOT/tools/pc-test/test-boot.sh" --wait 4 --out "$T/runs"
fx_rc "test-boot.sh on the fake adb" 0 "$FX_RC"
fx_has "the mode is system" "$T/run.log" "Mode detecte : systeme"
fx_has "the collection starts" "$T/run.log" "Collecte du systeme"
fx_has "the verdict is printed" "$T/run.log" "DEMARRE CORRECTEMENT"

RUN=$(head -n 1 "$T/runs/latest.txt")
fx_file "getprop collected" "$RUN/getprop.txt"
fx_file "services collected" "$RUN/services.txt"
fx_has "the mode is in meta.txt" "$RUN/meta.txt" "mode: systeme"
fx_has "sys.boot_completed is in meta.txt" "$RUN/meta.txt" "sys.boot_completed: 1"
fx_has "analyze.sh wrote the verdict" "$RUN/VERDICT-fr.txt" "DEMARRE CORRECTEMENT"
fx_has "the serial of the fake device is used" "$RUN/meta.txt" "serial: FIXTURE01"

fx_end
