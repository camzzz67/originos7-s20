#!/bin/sh
# Case for hw/vivo/neutralize-boot-services.sh --check: give it a vivo tree.
set -eu
ROOT=${VERIFY_ROOT:?}
T=${VERIFY_TMP:?}
. "$ROOT/tools/verify/fixtures/lib.sh"
mkdir -p "$T"

P=$T/system
bash "$ROOT/tools/verify/fixtures/make-trees.sh" vivo-system "$P" >/dev/null

fx_run "$T/check.log" env ORIGINOS_FIXTURE=1 \
    bash "$ROOT/hw/vivo/neutralize-boot-services.sh" --tree "$P" --check
fx_rc "neutralize-boot-services.sh --check" 0 "$FX_RC"
fx_has "a listed service is reported active" "$T/check.log" "actif  aisealhostservice.rc"
fx_has "an already neutralised file is reported" "$T/check.log" "neutralise  roundphone.rc"
fx_has "the counters are printed" "$T/check.log" "services de la liste actifs"
fx_has "nothing is written" "$T/check.log" "Rien n'a ete ecrit"
fx_file "the .rc file is still in place" "$P/system/etc/init/aisealhostservice.rc"
fx_no_file "no .rc.off was created" "$P/system/etc/init/aisealhostservice.rc.off"

# A tree that is not the vivo system is refused, even by --check.
fx_run "$T/wrong.log" env ORIGINOS_FIXTURE=1 \
    bash "$ROOT/hw/vivo/neutralize-boot-services.sh" --tree "$ROOT" --check
fx_rc "a tree with no vivo build.prop is refused" 3 "$FX_RC"
fx_has "the refusal lists what is required" "$T/wrong.log" "systeme non reconnu"

fx_run "$T/guard.log" env ORIGINOS_FIXTURE=0 \
    bash "$ROOT/hw/vivo/neutralize-boot-services.sh" --tree "$P" --check
if [ "$FX_RC" -ne 0 ] && grep -q -F "FIXTURE-MARKER" "$T/guard.log"; then
    fx_ok "a real run refuses the marked tree (exit $FX_RC)"
else
    fx_bad "a real run did not refuse the marked tree (exit $FX_RC)"
fi

fx_end
