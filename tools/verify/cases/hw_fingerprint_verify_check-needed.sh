#!/bin/sh
# Case for hw/fingerprint/verify/check-needed.sh.
#
# The real service is a Samsung binary and is not in this repository. The case
# puts a real ELF file under the service name, so readelf reads a real NEEDED
# list, and proves three things: a missing library is a failure, the same
# library present is a pass, and a tree without a vendor partition is skipped.
set -eu
ROOT=${VERIFY_ROOT:?}
T=${VERIFY_TMP:?}
. "$ROOT/tools/verify/fixtures/lib.sh"

SVC=vendor.samsung.hardware.biometrics.fingerprint@3.0-service

# A real ELF file, copied under the service name. Its NEEDED list is real.
ELF=""
for c in /bin/true /usr/bin/true /bin/sh; do
    [ -f "$c" ] && { ELF=$c; break; }
done
if [ -z "$ELF" ]; then
    fx_bad "no ELF file on this machine to stand in for the service"
    fx_end
fi
command -v readelf >/dev/null 2>&1 || { fx_bad "readelf is absent"; fx_end; }

# 1. the service is there, one of its NEEDED libraries is not
mkdir -p "$T/tree1/vendor/bin/hw" "$T/tree1/system/lib64"
fx_marker "$T/tree1"
cp "$ELF" "$T/tree1/vendor/bin/hw/$SVC"
fx_run "$T/missing.log" sh "$ROOT/hw/fingerprint/verify/check-needed.sh" --tree "$T/tree1"
fx_rc "check-needed.sh refuses a missing NEEDED library" 1 "$FX_RC"
fx_has "the missing name is printed" "$T/missing.log" "MISSING"
fx_has "the link failure is named" "$T/missing.log" "cannot link"

# 2. the same tree, with the library present, passes
NEEDED=$(readelf -d "$ELF" 2>/dev/null | sed -n 's/.*Shared library: \[\(.*\)\]/\1/p' | head -1)
if [ -z "$NEEDED" ]; then
    fx_bad "the stand-in ELF has no NEEDED entry"
    fx_end
fi
: > "$T/tree1/system/lib64/$NEEDED"
fx_run "$T/present.log" sh "$ROOT/hw/fingerprint/verify/check-needed.sh" --tree "$T/tree1"
fx_rc "check-needed.sh passes when every NEEDED is present" 0 "$FX_RC"
fx_has "the library is reported" "$T/present.log" "PASS  $NEEDED"

# 3. a tree without a vendor partition is skipped, not failed
mkdir -p "$T/tree2/system/lib64"
fx_marker "$T/tree2"
fx_run "$T/skip.log" sh "$ROOT/hw/fingerprint/verify/check-needed.sh" --tree "$T/tree2"
fx_rc "a tree without vendor is skipped" 0 "$FX_RC"
fx_has "the skip is explained" "$T/skip.log" "SKIP"

fx_end
