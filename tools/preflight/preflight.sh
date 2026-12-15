#!/usr/bin/env bash
# preflight.sh - one checklist: can this zip boot on the S20?
#
#   bash tools/preflight/preflight.sh OriginOS7-S20.zip
#   bash tools/preflight/preflight.sh OriginOS7-S20.zip --tree out
#   bash tools/preflight/preflight.sh --part URL1 --part URL2 --part URL3 --part URL4
#   bash tools/preflight/preflight.sh --list
#
# It opens the zip, reads super.img, the liblp table, the vendor and system
# partitions, and reads a tree when one is given. Every control prints PASS,
# FAIL or WARN with one reason and the exact correction. It ends with one line:
# ready to flash, or do not flash and why. Exit code 1 when a blocking control
# fails, 0 otherwise, 2 for bad usage.
#
# Read docs/PREFLIGHT.md before you trust a green line.
#
# Nothing is written to a device. The zip is never modified.

set -uo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)

for arg in "$@"; do
    case "$arg" in
        -h|--help)
            sed -n '2,19p' "$0" | sed 's/^# \{0,1\}//'
            exit 0
            ;;
    esac
done

if ! command -v python3 >/dev/null 2>&1; then
    echo "preflight: python3 is required" >&2
    exit 2
fi

# Fingerprint: the Samsung HAL needs one library that the vivo system does not
# ship, and every NEEDED of that service must resolve inside the tree. Both
# checks run only on a tree that holds the factory vendor service, so a fixture
# or another vendor is left alone. On a real packaging tree a missing library
# stops the build: a zip whose fingerprint service cannot link is not ready to
# flash.
TREE=""
prev=""
for arg in "$@"; do
    if [ "$prev" = "--tree" ]; then TREE=$arg; fi
    prev=$arg
done
FP_SVC=vendor/bin/hw/vendor.samsung.hardware.biometrics.fingerprint@3.0-service
if [ -n "$TREE" ] && [ -f "$TREE/$FP_SVC" ]; then
    FP=0
    bash "$HERE/../../hw/fingerprint/verify/check-lib.sh" --tree "$TREE" || FP=1
    bash "$HERE/../../hw/fingerprint/verify/check-needed.sh" --tree "$TREE" || FP=1
    if [ "$FP" = "1" ]; then
        echo "preflight: the fingerprint library or its NEEDED list is incomplete"
        echo "  see hw/fingerprint/verify/ and docs/FINGERPRINT-FEASIBILITY.md"
        exit 1
    fi
fi

exec python3 "$HERE/preflight.py" "$@"
