#!/bin/sh
# Case for tools/release/publish-release.sh --dry-run: give it a ROM zip.
#
# The dry run runs verify-zip.sh, splits, hashes and writes the notes, then
# stops before the draft. No network, no gh.
set -eu
ROOT=${VERIFY_ROOT:?}
T=${VERIFY_TMP:?}
. "$ROOT/tools/verify/fixtures/lib.sh"
mkdir -p "$T"

ZIP=$(bash "$ROOT/tools/verify/fixtures/make-rom-zip.sh" "$T")
SIZE=$(stat -c%s "$ZIP")
SHA=$(sha256sum "$ZIP" | cut -d' ' -f1)
fx_file "fake ROM zip built" "$ZIP"

fx_run "$T/dry.log" env ORIGINOS_FIXTURE=1 \
    bash "$ROOT/tools/release/publish-release.sh" "$ZIP" --tag rom-fixture \
    --dry-run --work-dir "$T/release" \
    --announced-size "$SIZE" --announced-sha256 "$SHA"
fx_rc "publish-release.sh --dry-run" 0 "$FX_RC"
fx_has "verify-zip.sh accepted the zip" "$T/dry.log" "VERIFY: PASS"
fx_has "the zip is not split under 2 GiB" "$T/dry.log" "one file, no split"
fx_has "the size file is written" "$T/dry.log" "sizes.txt written"
fx_has "the run stops before the draft" "$T/dry.log" "dry run: stops here"
fx_file "sha256.txt written" "$T/release/sha256.txt"
fx_has "sha256.txt holds the real hash" "$T/release/sha256.txt" "$SHA"

# Nothing may be published from a fixture outside the dry run.
fx_run "$T/guard.log" env ORIGINOS_FIXTURE=0 \
    bash "$ROOT/tools/release/publish-release.sh" "$ZIP" --tag rom-fixture \
    --dry-run --work-dir "$T/release2" \
    --announced-size "$SIZE" --announced-sha256 "$SHA"
if [ "$FX_RC" -ne 0 ] && grep -q -F "verification fixture" "$T/guard.log"; then
    fx_ok "a real run refuses the fixture zip (exit $FX_RC)"
else
    fx_bad "a real run did not refuse the fixture zip (exit $FX_RC)"
fi

fx_end
