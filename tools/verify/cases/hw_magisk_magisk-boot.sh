#!/bin/sh
# Case for hw/magisk/magisk-boot.sh --dry-run: give it a boot image and its hash.
set -eu
ROOT=${VERIFY_ROOT:?}
T=${VERIFY_TMP:?}
. "$ROOT/tools/verify/fixtures/lib.sh"
mkdir -p "$T"

head -c 1048576 /dev/zero | tr '\0' b > "$T/fake-boot.img"
SHA=$(sha256sum "$T/fake-boot.img" | cut -d' ' -f1)

fx_run "$T/dry.log" bash "$ROOT/hw/magisk/magisk-boot.sh" \
    --boot "$T/fake-boot.img" --expect-sha256 "$SHA" --out "$T/out" --dry-run
fx_rc "magisk-boot.sh --dry-run" 0 "$FX_RC"
fx_has "the input hash matches" "$T/dry.log" "expected  : match"
fx_has "the dry run writes nothing" "$T/dry.log" "dry run: input checked, nothing written"
fx_no_file "no zip was produced" "$T/out/magisk-boot-v31.1.zip"

# The wrong kernel must stop the run: a wrong boot.img does not boot.
fx_run "$T/bad.log" bash "$ROOT/hw/magisk/magisk-boot.sh" \
    --boot "$T/fake-boot.img" \
    --expect-sha256 0000000000000000000000000000000000000000000000000000000000000000 \
    --out "$T/out" --dry-run
fx_rc "a wrong boot.img is refused" 3 "$FX_RC"
fx_has "the refusal names the wrong kernel" "$T/bad.log" "Wrong kernel = no boot"

fx_end
