#!/bin/sh
# fingerprint-check.sh - one verdict on the fingerprint path, on a booted phone.
#
# Run it on the PC, with the phone started and adb working. It pushes the
# diagnostic hw/fingerprint/probe.sh, runs it on the phone, pulls the report
# back and prints one verdict. The five blocks it reads (library, properties,
# dumpsys, lshal, logcat) are written by hw/fingerprint/probe.sh on the phone.
# It reads the phone; it writes only in /sdcard/fp-report on the phone, and in
# the output folder on the PC.
#
#   sh tools/device/fingerprint-check.sh
#   sh tools/device/fingerprint-check.sh --serial R58M --out /tmp/fp
#
# It needs a phone in Android: in TWRP, the HALs are not started, so the check
# refuses. Use hw/fingerprint/probe.sh directly when the system does not boot.
#
# Exit codes (one table: docs/FINGERPRINT-FEASIBILITY.md, section 11):
#   0  the sensor is registered and the framework answers for it
#   1  the library is absent from /system/lib64, or it is not the pinned file
#   2  the vendor service is not registered (the library is in place)
#   3  the service is registered, but the framework reports no sensor
#   4  the check could not run: bad option, no adb, no device, not Android,
#      probe push, run or pull failure, or missing pin
#
# It needs adb only.

set -u

VERSION="1.1"
SERIAL=""
OUT=""
REMOTE="/sdcard/fp-report"
PHONE_PROBE="/data/local/tmp/originos-fp-probe.sh"
LIB="android.hardware.biometrics.fingerprint@2.1.so"

say()  { printf '%s\n' "$*"; }
rule() { printf '%s\n' "------------------------------------------------------------"; }
die()  { printf 'STOP: %s\n' "$*" >&2; exit 4; }

HERE=$(CDPATH= cd -- "$(dirname -- "$0")" 2>/dev/null && pwd) || HERE="."
REPO=$(CDPATH= cd -- "$HERE/../.." 2>/dev/null && pwd) || REPO="."
PROBE="$REPO/hw/fingerprint/probe.sh"
PIN="$REPO/hw/fingerprint/lib64.sha256"

while [ $# -gt 0 ]; do
    case "$1" in
        -h|--help)
            sed -n '2,26p' "$0" | sed 's/^# \{0,1\}//'
            exit 0
            ;;
        --serial) [ $# -ge 2 ] || die "--serial needs a value"; SERIAL=$2; shift 2 ;;
        --out)    [ $# -ge 2 ] || die "--out needs a directory"; OUT=$2; shift 2 ;;
        *)        die "unknown option: $1" ;;
    esac
done

say ""
say "FINGERPRINT-CHECK - read-only check of the fingerprint path (v$VERSION)"
rule

command -v adb >/dev/null 2>&1 \
  || die "adb is not on PATH: install platform-tools (Debian/Ubuntu: sudo apt install adb)"
[ -f "$PROBE" ] \
  || die "hw/fingerprint/probe.sh is missing: this is not the repository root"
[ -r "$PIN" ] \
  || die "hw/fingerprint/lib64.sha256 is missing: run it from a full checkout"

if [ -n "$SERIAL" ]; then ADB="adb -s $SERIAL"; else ADB="adb"; fi

STATE=$($ADB get-state 2>/dev/null | tr -d '\r')
if [ -z "${STATE:-}" ]; then
    die "no device answers adb: start the phone, connect the cable, run 'adb devices'"
fi
if [ "$STATE" != "device" ]; then
    die "the phone is in '$STATE', not in Android: this check needs a booted system"
fi

TARGET=$($ADB shell getprop ro.product.device 2>/dev/null | tr -d ' \r\n')
say "  device    : ${TARGET:-unknown}"
say "  state     : $STATE"
say "  probe     : $PROBE"
say "  report    : $REMOTE/report.txt"

STAMP=$(date +%Y%m%d-%H%M%S 2>/dev/null || echo run)
case "$OUT" in "") OUT="$PWD/runs/fingerprint-$STAMP" ;; esac
mkdir -p "$OUT" || die "cannot create $OUT"

say ""
say "RUN"
rule

$ADB shell "rm -rf $REMOTE" >/dev/null 2>&1
$ADB push "$PROBE" "$PHONE_PROBE" >/dev/null 2>&1 \
  || die "cannot push the probe to $PHONE_PROBE"
say "  probe pushed"

$ADB shell "sh $PHONE_PROBE $REMOTE" >/dev/null 2>&1 \
  || die "the probe did not run on the phone"
say "  probe run"

$ADB pull "$REMOTE/report.txt" "$OUT/report.txt" >/dev/null 2>&1 && [ -s "$OUT/report.txt" ] \
  || die "cannot pull $REMOTE/report.txt"
say "  report pulled: $OUT/report.txt ($(wc -c < "$OUT/report.txt" | tr -d ' ') bytes)"

$ADB shell "getprop ro.build.fingerprint" > "$OUT/build-fingerprint.txt" 2>/dev/null || true
$ADB shell "getenforce" > "$OUT/selinux.txt" 2>/dev/null || true

# ------------------------------------------------------------------ verdict
# The pin is the one place that gives the expected size and sha256.
EXP_SIZE=""
EXP_SHA=""
while read -r sha size name; do
    case "$sha" in \#*|"") continue ;; esac
    if [ "$name" = "$LIB" ]; then
        EXP_SHA=$sha
        EXP_SIZE=$size
    fi
done < "$PIN"
[ -n "$EXP_SHA" ] || die "no pin for $LIB in $PIN"

# One block starts with "== <title> ==" and ends at the next "== ... ==" line.
block() {
    awk -v start="== $1 ==" '
        $0 == start { on = 1; next }
        on && /^== .* ==$/ { on = 0 }
        on { print }
    ' "$OUT/report.txt" 2>/dev/null
}

B1=$(block "1. library")
B3=$(block "3. dumpsys")
B4=$(block "4. lshal")

GOT_PRESENT=$(printf '%s\n' "$B1" | sed -n 's/^LIB_PRESENT=//p' | head -1 | tr -d '\r')
GOT_SIZE=$(printf '%s\n' "$B1" | sed -n 's/^LIB_SIZE=//p' | head -1 | tr -d '\r')
GOT_SHA=$(printf '%s\n' "$B1" | sed -n 's/^LIB_SHA256=//p' | head -1 | tr -d '\r')

say ""
say "VERDICT"
rule
say "  library   : /system/lib64/$LIB"

if [ "$GOT_PRESENT" != "1" ]; then
    say "            absent"
    say "VERDICT: 1 - the library is absent, the service cannot link"
    say ""
    say "  report    : $OUT/report.txt"
    say "  nothing was written to a partition."
    exit 1
fi
if [ "$GOT_SIZE" != "$EXP_SIZE" ]; then
    say "            size $GOT_SIZE, expected $EXP_SIZE"
    say "VERDICT: 1 - the library is not the pinned file, the service cannot link"
    say ""
    say "  report    : $OUT/report.txt"
    say "  nothing was written to a partition."
    exit 1
fi
if [ "$GOT_SHA" != "$EXP_SHA" ]; then
    say "            sha256 $GOT_SHA, expected $EXP_SHA"
    say "VERDICT: 1 - the library is not the pinned file, the service cannot link"
    say ""
    say "  report    : $OUT/report.txt"
    say "  nothing was written to a partition."
    exit 1
fi
say "            $GOT_SIZE bytes, sha256 $GOT_SHA (pinned)"

if ! printf '%s\n' "$B4" | grep -qi 'biometrics.fingerprint'; then
    say "  service   : vendor.samsung.hardware.biometrics.fingerprint@3.0 is not registered"
    say "VERDICT: 2 - the library is in place, the vendor service is not registered"
    say ""
    say "  report    : $OUT/report.txt"
    say "  nothing was written to a partition."
    exit 2
fi
say "  service   : a biometrics.fingerprint service is registered"

if printf '%s\n' "$B3" | grep -qi 'no sensors found'; then
    say "  framework : dumpsys fingerprint reports no sensor"
    rc=3
    msg="VERDICT: 3 - the service is registered, the framework reports no sensor"
elif printf '%s\n' "$B3" | grep -qiE 'sensor|modality'; then
    say "  framework : dumpsys fingerprint names a sensor"
    rc=0
    msg="VERDICT: 0 - the sensor is registered and the framework answers"
else
    say "  framework : dumpsys fingerprint gives no sensor"
    rc=3
    msg="VERDICT: 3 - the service is registered, the framework reports no sensor"
fi

say "$msg"
say ""
say "  report    : $OUT/report.txt"
say "  send it   : the folder $OUT, whole"
say "  nothing was written to a partition."
say ""
if [ "$rc" -eq 0 ]; then
    say "  What this does not say: whether the sensor recognises a finger."
    say "  That is a test on the phone: Settings > Security > Fingerprint."
    say "Done. The fingerprint path answers."
else
    say "Done. Read docs/FINGERPRINT-FEASIBILITY.md section 11 for the next step."
fi
exit "$rc"
