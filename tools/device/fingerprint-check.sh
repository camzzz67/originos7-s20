#!/bin/sh
# fingerprint-check.sh - is the fingerprint HAL answering, on a booted phone?
#
# Run it on the PC, with the phone started and adb working. It pushes the
# existing diagnostic hw/fingerprint/probe.sh, runs it on the phone, pulls the
# report back and prints a verdict. It reads the phone; it writes only in
# /sdcard/fp-report on the phone, and in the output folder on the PC.
#
#   sh tools/device/fingerprint-check.sh
#   sh tools/device/fingerprint-check.sh --serial R58M --out /tmp/fp
#
# It needs a phone in Android: in TWRP, the HALs are not started, so the check
# refuses. Use hw/fingerprint/probe.sh directly when the system does not boot.
#
# Exit codes:
#   0  the report is pulled and a fingerprint HAL answers
#   1  bad option
#   2  no adb, no device, or the phone is not in Android
#   3  the report is pulled and no fingerprint HAL is found
#   4  the probe could not be pushed, run, or its report pulled
#
# It needs adb only.

set -u

VERSION="1.0"
SERIAL=""
OUT=""
REMOTE="/sdcard/fp-report"
PHONE_PROBE="/data/local/tmp/originos-fp-probe.sh"

say()  { printf '%s\n' "$*"; }
rule() { printf '%s\n' "------------------------------------------------------------"; }
die()  { printf 'STOP: %s\n' "$*" >&2; exit "$2"; }

HERE=$(CDPATH= cd -- "$(dirname -- "$0")" 2>/dev/null && pwd) || HERE="."
REPO=$(CDPATH= cd -- "$HERE/../.." 2>/dev/null && pwd) || REPO="."
PROBE="$REPO/hw/fingerprint/probe.sh"

while [ $# -gt 0 ]; do
    case "$1" in
        -h|--help)
            sed -n '2,22p' "$0" | sed 's/^# \{0,1\}//'
            exit 1
            ;;
        --serial) [ $# -ge 2 ] || die "--serial needs a value" 1; SERIAL=$2; shift 2 ;;
        --out)    [ $# -ge 2 ] || die "--out needs a directory" 1; OUT=$2; shift 2 ;;
        *)        die "unknown option: $1" 1 ;;
    esac
done

say ""
say "FINGERPRINT-CHECK - read-only check of the fingerprint path (v$VERSION)"
rule

command -v adb >/dev/null 2>&1 \
  || die "adb is not on PATH: install platform-tools (Debian/Ubuntu: sudo apt install adb)" 2
[ -f "$PROBE" ] \
  || die "hw/fingerprint/probe.sh is missing: this is not the repository root" 4

if [ -n "$SERIAL" ]; then ADB="adb -s $SERIAL"; else ADB="adb"; fi

STATE=$($ADB get-state 2>/dev/null | tr -d '\r')
if [ -z "${STATE:-}" ]; then
    die "no device answers adb: start the phone, connect the cable, run 'adb devices'" 2
fi
if [ "$STATE" != "device" ]; then
    die "the phone is in '$STATE', not in Android: this check needs a booted system" 2
fi

TARGET=$($ADB shell getprop ro.product.device 2>/dev/null | tr -d ' \r\n')
say "  device    : ${TARGET:-unknown}"
say "  state     : $STATE"
say "  probe     : $PROBE"
say "  report    : $REMOTE/report.txt"

STAMP=$(date +%Y%m%d-%H%M%S 2>/dev/null || echo run)
case "$OUT" in "") OUT="$PWD/runs/fingerprint-$STAMP" ;; esac
mkdir -p "$OUT" || die "cannot create $OUT" 4

say ""
say "RUN"
rule

$ADB shell "rm -rf $REMOTE" >/dev/null 2>&1
$ADB push "$PROBE" "$PHONE_PROBE" >/dev/null 2>&1 \
  || die "cannot push the probe to $PHONE_PROBE" 4
say "  probe pushed"

$ADB shell "sh $PHONE_PROBE $REMOTE" >/dev/null 2>&1 \
  || die "the probe did not run on the phone" 4
say "  probe run"

$ADB pull "$REMOTE/report.txt" "$OUT/report.txt" >/dev/null 2>&1 && [ -s "$OUT/report.txt" ] \
  || die "cannot pull $REMOTE/report.txt" 4
say "  report pulled: $OUT/report.txt ($(wc -c < "$OUT/report.txt" | tr -d ' ') bytes)"

$ADB shell "getprop ro.build.fingerprint" > "$OUT/build-fingerprint.txt" 2>/dev/null || true
$ADB shell "getenforce" > "$OUT/selinux.txt" 2>/dev/null || true

# ------------------------------------------------------------------ verdict
say ""
say "VERDICT"
rule

# A HAL is answering when the service list, lshal or the process list names it.
hal=0
for pat in 'biometrics.fingerprint' 'fingerprint@2' 'fingerprint.default' \
           'vendor.samsung.hardware.biometrics'; do
    if grep -qF -- "$pat" "$OUT/report.txt" 2>/dev/null; then
        say "  the report names $pat"
        hal=1
        break
    fi
done
# The vendor binary alone is not a service: it is a second, weaker sign.
bin=0
grep -qE 'bin/hw/.*finger' "$OUT/report.txt" 2>/dev/null && bin=1

denials=0
grep -q 'avc: *denied' "$OUT/report.txt" 2>/dev/null && denials=1

if [ "$hal" -eq 1 ]; then
    say "  fingerprint HAL: a service is registered. The path can answer."
    [ "$bin" -eq 1 ] && say "  the vendor binary is also on disk."
    [ "$denials" -eq 1 ] && say "  SELinux denials are in the report: read them before concluding."
    say "  What this does not say: whether the sensor recognises a finger."
    say "  That is a test on the phone: Settings > Security > Fingerprint."
    rc=0
elif [ "$bin" -eq 1 ]; then
    say "  fingerprint HAL: the vendor binary is on disk, and no service is registered."
    say "  The service failed to start, or it is not declared. Read the report."
    rc=3
else
    say "  fingerprint HAL: nothing found, neither a service nor a vendor binary."
    say "  This is the known limit of the port (docs/FINGERPRINT.md), not a boot"
    say "  failure: the rest of the phone can work without it."
    rc=3
fi

say ""
say "  report    : $OUT/report.txt"
say "  send it   : the folder $OUT, whole"
say "  nothing was written to a partition."
say ""
[ "$rc" -eq 0 ] && say "Done. The fingerprint path answers." \
                || say "Done. The fingerprint path does not answer; the report says why."
exit "$rc"
