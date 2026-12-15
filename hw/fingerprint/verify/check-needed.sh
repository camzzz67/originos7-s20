#!/bin/sh
# check-needed.sh - every NEEDED library of the Samsung fingerprint service
# must be present in the tree.
#
# The service is vendor/bin/hw/vendor.samsung.hardware.biometrics.fingerprint@3.0-service.
# It links eleven libraries. Ten come from the vendor or from the vivo system;
# the eleventh is the HIDL 2.1 interface library, which the vivo system does not
# ship. This check reads the real NEEDED list and looks for each name in the
# tree, so a missing file is caught before the zip is built, not on the phone.
#
# Usage:
#   sh hw/fingerprint/verify/check-needed.sh --tree out
#   sh hw/fingerprint/verify/check-needed.sh --check --tree out
#   sh hw/fingerprint/verify/check-needed.sh --service PATH --libdir DIR [--libdir DIR]
#
# Exit codes: 0 every NEEDED is present, 1 one is missing, 2 bad usage,
# 3 readelf is absent.

set -u

SVC_NAME=vendor.samsung.hardware.biometrics.fingerprint@3.0-service
TREE=""
SERVICE=""
LIBDIRS=""

while [ $# -gt 0 ]; do
    case "$1" in
        --tree) TREE=${2:-}; shift 2 ;;
        --service) SERVICE=${2:-}; shift 2 ;;
        --libdir) LIBDIRS="$LIBDIRS ${2:-}"; shift 2 ;;
        --check) shift ;;
        -h|--help) sed -n '2,20p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "unknown option: $1" >&2; exit 2 ;;
    esac
done

if [ -n "$TREE" ]; then
    [ -d "$TREE" ] || { echo "error: $TREE is not a directory" >&2; exit 2; }
    SERVICE=$TREE/vendor/bin/hw/$SVC_NAME
    LIBDIRS="$TREE/system/lib64 $TREE/system/lib $TREE/vendor/lib64 $TREE/vendor/lib $TREE/vendor/lib64/hw"
elif [ -z "$SERVICE" ] || [ -z "$LIBDIRS" ]; then
    echo "error: --tree is required (or --service and --libdir)" >&2
    exit 2
fi

if [ ! -f "$SERVICE" ]; then
    # A tree without a vendor partition is not a packaging tree: say so and
    # pass. A tree that has vendor/ but no service is a real failure.
    if [ -n "$TREE" ] && [ ! -d "$TREE/vendor" ]; then
        echo "SKIP  no vendor tree at $TREE/vendor, nothing to link"
        exit 0
    fi
    echo "FAIL  $SERVICE is absent"
    exit 1
fi

command -v readelf >/dev/null 2>&1 || {
    echo "error: readelf is required" >&2
    exit 3
}

NEEDED=$(readelf -d "$SERVICE" 2>/dev/null | sed -n 's/.*Shared library: \[\(.*\)\]/\1/p')
if [ -z "$NEEDED" ]; then
    echo "FAIL  no NEEDED entry read in $SERVICE"
    exit 1
fi

MISSING=0
COUNT=0
for need in $NEEDED; do
    COUNT=$((COUNT + 1))
    found=""
    for dir in $LIBDIRS; do
        if [ -f "$dir/$need" ]; then
            found=$dir
            break
        fi
    done
    if [ -n "$found" ]; then
        echo "PASS  $need  $found"
    else
        echo "FAIL  $need  MISSING"
        MISSING=1
    fi
done

if [ "$MISSING" = "1" ]; then
    echo "FAIL  the service cannot link: a NEEDED library is not in the tree"
    exit 1
fi

echo "PASS  $COUNT NEEDED libraries, all present for $SVC_NAME"
exit 0
