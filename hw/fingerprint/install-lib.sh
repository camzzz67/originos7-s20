#!/bin/sh
# install-lib.sh - fetch, verify and place the HIDL 2.1 interface library.
#
# The factory vendor service of x1s links
# android.hardware.biometrics.fingerprint@2.1.so. The vivo system does not ship
# it, so the service cannot link and the fingerprint never starts. This script
# puts the file in system/lib64 of an extracted tree, and refuses any file whose
# size or sha256 is not the pinned one.
#
# Where the file comes from:
#   the AOSP interface library of hardware/interfaces/biometrics/fingerprint/2.1,
#   taken from the LineageOS 18.1 GSI (Android 11, arm64) built by AndyYan on
#   2024-01-21, a public download. hw/fingerprint/fetch.sh does the download,
#   the sparse-to-raw conversion and the extraction, and checks the image and
#   the library against hw/fingerprint/lib64.sha256.
#
# Licence: Apache License 2.0. The file is AOSP code, not a Samsung or vivo
# blob. It is not stored in this repository: it is fetched, then checked.
#
# Usage:
#   sh hw/fingerprint/install-lib.sh --tree out --apply   # fetch, check, place
#   sh hw/fingerprint/install-lib.sh --tree out           # dry run, no write
#   sh hw/fingerprint/install-lib.sh --tree out --so FILE --apply
#                                                         # use a local copy
#
# Exit codes: 0 done, 1 a check failed, 2 bad usage.

set -u

HERE=$(cd "$(dirname "$0")" && pwd)
ROOT=$(cd "$HERE/../.." && pwd)
LIB=android.hardware.biometrics.fingerprint@2.1.so
SIZE=190984
SHA=f5be5187cf0bc821f2742cdde42d53975d2894f1c438c47745c85ba4ce3c4225
TREE=""
SO=""
APPLY=0

while [ $# -gt 0 ]; do
    case "$1" in
        --tree) TREE=${2:-}; shift 2 ;;
        --so) SO=${2:-}; shift 2 ;;
        --apply) APPLY=1; shift ;;
        -h|--help) sed -n '2,30p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "unknown option: $1" >&2; exit 2 ;;
    esac
done

die() { printf 'FAIL: %s\n' "$*" >&2; exit 1; }
say() { printf '%s\n' "$*"; }

[ -n "$TREE" ] || { echo "error: --tree is required" >&2; exit 2; }
[ -d "$TREE" ] || { echo "error: $TREE is not a directory" >&2; exit 2; }

say "library: $LIB"
say "  size   $SIZE bytes"
say "  sha256 $SHA"
say "  origin AOSP hardware/interfaces/biometrics/fingerprint/2.1,"
say "         taken from the LineageOS 18.1 GSI of 2024-01-21 (public download)"
say "  licence Apache License 2.0, AOSP code, no Samsung or vivo blob"
say ""

# ------------------------------------------------------------------- 1. fetch
if [ -z "$SO" ]; then
    say "1. fetch"
    sh "$HERE/fetch.sh" "$ROOT/out/fp/lib64" || die "fetch.sh failed"
    SO=$ROOT/out/fp/lib64/$LIB
else
    say "1. local copy: $SO"
fi

[ -f "$SO" ] || die "no file at $SO"

# ------------------------------------------------------------------ 2. verify
say ""
say "2. verify"
SZ=$(stat -c%s "$SO")
SH=$(sha256sum "$SO" | cut -d' ' -f1)
[ "$SZ" = "$SIZE" ] || die "$SO is $SZ bytes, the pinned size is $SIZE"
[ "$SH" = "$SHA" ] || die "$SO sha256 $SH, the pinned sha256 is $SHA"
say "   ok $SZ bytes, sha256 $SH"

# ------------------------------------------------------------------- 3. place
DEST=$TREE/system/lib64
say ""
say "3. place"
say "   target: $DEST/$LIB"
say "   mode 0644, root:root, label system_file (default for /system)"

if [ "$APPLY" = "1" ]; then
    mkdir -p "$DEST" || die "cannot make $DEST"
    cp -f "$SO" "$DEST/$LIB" || die "cannot write $DEST/$LIB"
    chmod 0644 "$DEST/$LIB" || die "cannot chmod $DEST/$LIB"
    say "   written"
else
    say "   would copy (add --apply to write)"
fi

# ------------------------------------------------------------------- 4. check
say ""
say "4. check"
if [ "$APPLY" = "1" ]; then
    sh "$HERE/verify/check-lib.sh" --tree "$TREE" || die "the tree copy does not match"
else
    say "   skipped in dry run"
fi

say ""
say "done"
