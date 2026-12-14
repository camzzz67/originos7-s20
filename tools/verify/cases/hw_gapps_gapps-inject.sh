#!/bin/sh
# Case for hw/gapps/gapps-inject.sh --dry-run: give it a zip and a tree.
set -eu
ROOT=${VERIFY_ROOT:?}
T=${VERIFY_TMP:?}
. "$ROOT/tools/verify/fixtures/lib.sh"
mkdir -p "$T"

P=$T/product
bash "$ROOT/tools/verify/fixtures/make-trees.sh" gapps-product "$P" >/dev/null
ZIP=$(bash "$ROOT/tools/verify/fixtures/make-gapps-zip.sh" "$T")
SHA=$(sha256sum "$ZIP" | cut -d' ' -f1)
fx_file "fake GApps zip built" "$ZIP"

fx_run "$T/dry.log" env ORIGINOS_FIXTURE=1 \
    bash "$ROOT/hw/gapps/gapps-inject.sh" --zip "$ZIP" --sha256 "$SHA" \
    --tree "$P" --dry-run
fx_rc "gapps-inject.sh --dry-run" 0 "$FX_RC"
fx_has "the zip hash is checked" "$T/dry.log" "(matches)"
fx_has "Phonesky is planned" "$T/dry.log" "priv-app/Phonesky/Phonesky.apk"
fx_has "the allowlist entry is found" "$T/dry.log" "ok      com.android.vending"
fx_has "the GMS allowlist entry is found" "$T/dry.log" "ok      com.google.android.gms"
fx_lacks "no required permission is reported missing" "$T/dry.log" "MISSING com.google"
fx_has "nothing is written" "$T/dry.log" "dry run: nothing was written"
fx_no_file "no Phonesky written into the tree" "$P/priv-app/Phonesky"

# A wrong hash is refused before anything else.
fx_run "$T/hash.log" env ORIGINOS_FIXTURE=1 \
    bash "$ROOT/hw/gapps/gapps-inject.sh" --zip "$ZIP" \
    --sha256 0000000000000000000000000000000000000000000000000000000000000000 \
    --tree "$P" --dry-run
fx_rc "a wrong SHA256 is refused" 3 "$FX_RC"
fx_has "the refusal names the mismatch" "$T/hash.log" "SHA256 mismatch"

fx_run "$T/guard.log" env ORIGINOS_FIXTURE=0 \
    bash "$ROOT/hw/gapps/gapps-inject.sh" --zip "$ZIP" --sha256 "$SHA" \
    --tree "$P" --dry-run
if [ "$FX_RC" -ne 0 ] && grep -q -F "FIXTURE-MARKER" "$T/guard.log"; then
    fx_ok "a real run refuses the marked tree (exit $FX_RC)"
else
    fx_bad "a real run did not refuse the marked tree (exit $FX_RC)"
fi

fx_end
