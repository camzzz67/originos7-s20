#!/bin/sh
# Case for hw/fingerprint/verify/check-lib.sh.
#
# The real library is 190 984 bytes and is not in this repository, so the case
# proves the two refusals that need no download: an absent file, and a file of
# the wrong size. A green run of the real check needs the fetched file, and it
# runs in the build, not here.
set -eu
ROOT=${VERIFY_ROOT:?}
T=${VERIFY_TMP:?}
. "$ROOT/tools/verify/fixtures/lib.sh"

LIB=android.hardware.biometrics.fingerprint@2.1.so

# 1. a tree without the library is refused
mkdir -p "$T/tree1/system/lib64"
fx_marker "$T/tree1"
fx_run "$T/absent.log" sh "$ROOT/hw/fingerprint/verify/check-lib.sh" --tree "$T/tree1"
fx_rc "check-lib.sh refuses a tree without the library" 1 "$FX_RC"
fx_has "the absent file is named" "$T/absent.log" "$LIB is absent"
fx_has "the correction is printed" "$T/absent.log" "install-lib.sh --tree"

# 2. a file of the wrong size is refused, not accepted
mkdir -p "$T/tree2/system/lib64"
fx_marker "$T/tree2"
printf 'not the interface library\n' > "$T/tree2/system/lib64/$LIB"
fx_run "$T/size.log" sh "$ROOT/hw/fingerprint/verify/check-lib.sh" --tree "$T/tree2"
fx_rc "check-lib.sh refuses a file of the wrong size" 1 "$FX_RC"
fx_has "the size rule names the file" "$T/size.log" "the pinned size is 190984"

# 3. no tree is a usage error, not a pass
fx_run "$T/usage.log" sh "$ROOT/hw/fingerprint/verify/check-lib.sh" --check
fx_rc "check-lib.sh without --tree is a usage error" 2 "$FX_RC"

fx_end
