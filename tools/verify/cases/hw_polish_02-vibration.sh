#!/bin/sh
# Case for hw/polish/02-vibration.sh --check: give it a ROM tree.
#
# The check delegates to hw/boot/verify-boot-kit.sh. On this tree the boot kit
# was never applied, so the correct answer is a refusal: the case proves that
# gate, and proves that --check wrote nothing. A green result here would need
# baksmali and a real patched services.jar.
set -eu
ROOT=${VERIFY_ROOT:?}
T=${VERIFY_TMP:?}
. "$ROOT/tools/verify/fixtures/lib.sh"
mkdir -p "$T"

P=$T/rom
bash "$ROOT/tools/verify/fixtures/make-trees.sh" polish-rom "$P" >/dev/null

fx_run "$T/check.log" env ORIGINOS_FIXTURE=1 \
    bash "$ROOT/hw/polish/02-vibration.sh" --tree "$P" --check
fx_rc "02-vibration.sh --check refuses a tree with no boot kit" 1 "$FX_RC"
fx_has "the refusal names the missing state file" "$T/check.log" \
    "no .boot-kit/applied.tsv"
fx_has "the check reports a failed result" "$T/check.log" "Result: FAIL"
fx_no_file "no .polish state written" "$P/.polish"
fx_no_file "no jar backup written" "$P/system/framework/services.jar.bak"

fx_run "$T/guard.log" env ORIGINOS_FIXTURE=0 \
    bash "$ROOT/hw/polish/02-vibration.sh" --tree "$P" --check
if [ "$FX_RC" -ne 0 ] && grep -q -F "FIXTURE-MARKER" "$T/guard.log"; then
    fx_ok "a real run refuses the marked tree (exit $FX_RC)"
else
    fx_bad "a real run did not refuse the marked tree (exit $FX_RC)"
fi

fx_end
