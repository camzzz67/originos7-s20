#!/bin/sh
# Case for hw/camera/gcam/install.sh --dry-run: give it a product tree.
set -eu
ROOT=${VERIFY_ROOT:?}
T=${VERIFY_TMP:?}
. "$ROOT/tools/verify/fixtures/lib.sh"
mkdir -p "$T"

P=$T/product
bash "$ROOT/tools/verify/fixtures/make-trees.sh" gcam-product "$P" >/dev/null

fx_run "$T/dry.log" env ORIGINOS_FIXTURE=1 \
    bash "$ROOT/hw/camera/gcam/install.sh" --product "$P" --dry-run
fx_rc "install.sh --dry-run on the product tree" 0 "$FX_RC"
fx_has "the plan names the APK target" "$T/dry.log" "APK target: $P/app/GCam/"
fx_has "the settings file is checked" "$T/dry.log" "settings:"
fx_has "nothing is written" "$T/dry.log" "dry run: nothing written"
fx_no_file "no app/GCam in the tree" "$P/app/GCam"

fx_run "$T/guard.log" env ORIGINOS_FIXTURE=0 \
    bash "$ROOT/hw/camera/gcam/install.sh" --product "$P" --dry-run
if [ "$FX_RC" -ne 0 ] && grep -q -F "FIXTURE-MARKER" "$T/guard.log"; then
    fx_ok "a real run refuses the marked tree (exit $FX_RC)"
else
    fx_bad "a real run did not refuse the marked tree (exit $FX_RC)"
fi

fx_end
