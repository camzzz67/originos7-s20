#!/usr/bin/env bash
# Collect the radio state of the phone into probe-report/.
#
# Read-only: it runs dumpsys, getprop and logcat. It changes nothing.
#
# Usage:
#   ./probe.sh [-s <serial>] [-o <dir>]
#
# Output: probe-report/<timestamp>/ with one file per section, plus
# summary.txt that answers the first question: which radio HAL exists.

set -uo pipefail

SERIAL=""
OUT="probe-report"

while [ $# -gt 0 ]; do
    case "$1" in
        -s) SERIAL=$2; shift 2 ;;
        -o) OUT=$2; shift 2 ;;
        -h|--help) sed -n '2,12p' "$0"; exit 0 ;;
        *) echo "unknown option: $1" >&2; exit 2 ;;
    esac
done

ADB=(adb)
if [ -n "$SERIAL" ]; then
    ADB=(adb -s "$SERIAL")
fi

if ! "${ADB[@]}" get-state >/dev/null 2>&1; then
    echo "error: no device. Check 'adb devices' and the USB debugging setting." >&2
    exit 1
fi

STAMP=$(date +%Y%m%d-%H%M%S)
DIR="$OUT/$STAMP"
mkdir -p "$DIR"

say() { printf '%s\n' "$*"; }
run() {
    # run <file> <command...>
    local file=$1
    shift
    {
        echo "### $*"
        echo
        "${ADB[@]}" shell "$@" 2>&1
    } >"$DIR/$file" 2>&1
}

say "device: $("${ADB[@]}" get-serialno 2>/dev/null)"
say "output: $DIR"

# ---------------------------------------------------------------- identity
{
    "${ADB[@]}" shell getprop ro.product.model
    "${ADB[@]}" shell getprop ro.product.device
    "${ADB[@]}" shell getprop ro.build.fingerprint
    "${ADB[@]}" shell getprop ro.vendor.build.fingerprint
    "${ADB[@]}" shell getprop ro.build.version.release
    "${ADB[@]}" shell getprop ro.build.version.sdk
} >"$DIR/identity.txt" 2>&1

# ------------------------------------------------------------ radio HAL
"${ADB[@]}" shell lshal >"$DIR/lshal.txt" 2>&1
grep -i -E 'radio|sap|samsung' "$DIR/lshal.txt" >"$DIR/lshal-radio.txt" 2>&1

if grep -q 'android.hardware.radio' "$DIR/lshal.txt" 2>/dev/null; then
    if grep -q 'android.hardware.radio.*@' "$DIR/lshal.txt" 2>/dev/null; then
        MODE="HIDL"
    elif grep -q 'android.hardware.radio.*-V' "$DIR/lshal.txt" 2>/dev/null; then
        MODE="AIDL"
    else
        MODE="UNKNOWN"
    fi
else
    MODE="NONE"
fi

# ------------------------------------------------------------ properties
"${ADB[@]}" shell getprop >"$DIR/getprop.txt" 2>&1
grep -i -E 'radio|telephony|ril|ims|modem|sim|volte|epdg|mcc|mnc' \
    "$DIR/getprop.txt" >"$DIR/getprop-radio.txt" 2>&1

# ------------------------------------------------------------- services
"${ADB[@]}" shell ps -A >"$DIR/ps.txt" 2>&1
grep -i -E 'rild|cbd|secril|ims|radio' "$DIR/ps.txt" >"$DIR/ps-radio.txt" 2>&1
"${ADB[@]}" shell service list >"$DIR/service-list.txt" 2>&1
grep -i -E 'radio|ims|telephony|phone' "$DIR/service-list.txt" \
    >"$DIR/service-radio.txt" 2>&1

# ---------------------------------------------------------- vendor files
"${ADB[@]}" shell ls -l /vendor/etc/vintf/manifest/ >"$DIR/vintf-list.txt" 2>&1
"${ADB[@]}" shell sh -c 'for f in /vendor/etc/vintf/manifest/*radio*.xml; do echo "=== $f"; cat "$f"; done' \
    >"$DIR/vintf-radio.txt" 2>&1
"${ADB[@]}" shell sh -c 'ls -l /vendor/bin/hw/ | grep -iE "ril|cbd|secril"' \
    >"$DIR/vendor-ril-files.txt" 2>&1
"${ADB[@]}" shell sh -c 'ls -l /vendor/lib64/ | grep -iE "sec-ril|ril_sem|secril|samsung.hardware.radio"' \
    >"$DIR/vendor-ril-libs.txt" 2>&1
"${ADB[@]}" shell ls -l /efs >"$DIR/efs.txt" 2>&1

# ------------------------------------------------------------ telephony
"${ADB[@]}" shell dumpsys telephony.registry >"$DIR/telephony-registry.txt" 2>&1
"${ADB[@]}" shell dumpsys phone >"$DIR/dumpsys-phone.txt" 2>&1
"${ADB[@]}" shell dumpsys carrier_config >"$DIR/carrier-config.txt" 2>&1
"${ADB[@]}" shell dumpsys connectivity >"$DIR/connectivity.txt" 2>&1
"${ADB[@]}" shell dumpsys telecom >"$DIR/telecom.txt" 2>&1
"${ADB[@]}" shell dumpsys ims >"$DIR/ims.txt" 2>&1
"${ADB[@]}" shell dumpsys isms >"$DIR/isms.txt" 2>&1
"${ADB[@]}" shell dumpsys audio >"$DIR/audio.txt" 2>&1
"${ADB[@]}" shell content query --uri content://telephony/carriers \
    --projection name:apn:mcc:mnc:type:numeric >"$DIR/apn.txt" 2>&1
"${ADB[@]}" shell ip addr >"$DIR/ip.txt" 2>&1

# ---------------------------------------------------------------- logs
"${ADB[@]}" logcat -b radio -d >"$DIR/logcat-radio.txt" 2>&1
"${ADB[@]}" logcat -d -v threadtime | grep -i -E 'RILJ|Telephony|Ims|CarrierConfig|apn' \
    >"$DIR/logcat-system-radio.txt" 2>&1

# -------------------------------------------------------------- summary
{
    echo "radio HAL mode: $MODE"
    echo
    echo "--- lshal radio ---"
    cat "$DIR/lshal-radio.txt" 2>/dev/null
    echo
    echo "--- rild process ---"
    cat "$DIR/ps-radio.txt" 2>/dev/null
    echo
    echo "--- key properties ---"
    grep -E '^(ro\.telephony|persist\.radio|vendor\.sec\.rild|ro\.vendor\.epdg)' \
        "$DIR/getprop-radio.txt" 2>/dev/null
    echo
    echo "--- operator / data / ims from telephony.registry ---"
    grep -i -E 'mOperatorNumeric|mServiceState|mDataConnectionState|mSimState|mIms' \
        "$DIR/telephony-registry.txt" 2>/dev/null | head -40
} >"$DIR/summary.txt" 2>&1

say
cat "$DIR/summary.txt"
say
say "Send the whole folder: $DIR"
say "First line decides the path: HIDL -> docs/NETWORK.md step A, AIDL -> step B, NONE -> rild did not start."
