#!/bin/sh
# check-lib.sh - the HIDL 2.1 interface library must be in the tree.
#
# The factory vendor service of x1s links
# android.hardware.biometrics.fingerprint@2.1.so, and the vivo system does not
# ship it. Without the file the service cannot link, so the fingerprint never
# starts. This check fails the packaging when the file is absent or different.
#
# Usage:
#   sh hw/fingerprint/verify/check-lib.sh --tree out
#   sh hw/fingerprint/verify/check-lib.sh --check --tree out
#
# Exit codes: 0 present and exact, 1 absent or different, 2 bad usage.

set -u

LIB=android.hardware.biometrics.fingerprint@2.1.so
SIZE=190984
SHA=f5be5187cf0bc821f2742cdde42d53975d2894f1c438c47745c85ba4ce3c4225
TREE=""

while [ $# -gt 0 ]; do
    case "$1" in
        --tree) TREE=${2:-}; shift 2 ;;
        --check) shift ;;
        -h|--help) sed -n '2,16p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "unknown option: $1" >&2; exit 2 ;;
    esac
done

[ -n "$TREE" ] || { echo "error: --tree is required" >&2; exit 2; }
[ -d "$TREE" ] || { echo "error: $TREE is not a directory" >&2; exit 2; }

F=$TREE/system/lib64/$LIB

if [ ! -f "$F" ]; then
    echo "FAIL  $F is absent"
    echo "      the vendor service needs it. Put it there with:"
    echo "      sh hw/fingerprint/install-lib.sh --tree $TREE --apply"
    exit 1
fi

SZ=$(stat -c%s "$F")
SH=$(sha256sum "$F" | cut -d' ' -f1)

if [ "$SZ" != "$SIZE" ]; then
    echo "FAIL  $F is $SZ bytes, the pinned size is $SIZE"
    exit 1
fi
if [ "$SH" != "$SHA" ]; then
    echo "FAIL  $F sha256 $SH, the pinned sha256 is $SHA"
    exit 1
fi

MODE=$(stat -c%a "$F")
echo "PASS  $LIB  $SZ bytes  sha256 $SH  mode $MODE"
[ "$MODE" = "644" ] || echo "WARN  mode $MODE, expected 644"
exit 0
