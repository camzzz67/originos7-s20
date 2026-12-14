#!/bin/sh
# Case for hw/sepolicy/02-vendor-permissive.sh --check: give it a vendor tree.
set -eu
ROOT=${VERIFY_ROOT:?}
T=${VERIFY_TMP:?}
. "$ROOT/tools/verify/fixtures/lib.sh"
mkdir -p "$T"

P=$T/vendor
bash "$ROOT/tools/verify/fixtures/make-trees.sh" sepolicy-vendor "$P" >/dev/null
CIL=$P/etc/selinux/vendor_sepolicy.cil

fx_run "$T/check.log" env ORIGINOS_FIXTURE=1 \
    sh "$ROOT/hw/sepolicy/02-vendor-permissive.sh" --tree "$P" --check
fx_rc "02-vendor-permissive.sh --check" 0 "$FX_RC"
fx_has "the domain of the CIL is found" "$T/check.log" "vivofixturedomain found in vendor cil"
fx_has "the statement to add is named" "$T/check.log" "(typepermissive vivofixturedomain)"
fx_has "nothing is written" "$T/check.log" "nothing written (--check)"
fx_no_file "no CIL backup written" "$CIL.orig"

# An unknown domain is refused before anything is written.
fx_run "$T/unknown.log" env ORIGINOS_FIXTURE=1 \
    sh "$ROOT/hw/sepolicy/02-vendor-permissive.sh" --tree "$P" --check --domain hal_fixture_default
fx_rc "an undeclared domain is refused" 3 "$FX_RC"
fx_has "the refusal names the unverified name" "$T/unknown.log" "name(s) unverified"

fx_run "$T/guard.log" env ORIGINOS_FIXTURE=0 \
    sh "$ROOT/hw/sepolicy/02-vendor-permissive.sh" --tree "$P" --check
if [ "$FX_RC" -ne 0 ] && grep -q -F "FIXTURE-MARKER" "$T/guard.log"; then
    fx_ok "a real run refuses the marked tree (exit $FX_RC)"
else
    fx_bad "a real run did not refuse the marked tree (exit $FX_RC)"
fi

fx_end
