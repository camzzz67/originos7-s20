#!/bin/sh
# camera-capture.sh - read-only camera capture from an S20 over adb.
#
# Run it on the PC with the S20 connected over adb, in Android or in TWRP.
# It writes only one dated report folder on /sdcard:
#   /sdcard/camera-report/<date>/
# No partition is written, nothing is flashed, no system file is changed.
#
#   sh tools/device/camera-capture.sh
#   sh tools/device/camera-capture.sh --serial R58M
#   adb pull /sdcard/camera-report/<date> ./camera-report
#
# The script prints REPORT_DIR and the exact adb pull command at the end.
# SUMMARY.txt answers three questions (seven libraries, service registered,
# SELinux denials) with YES, NO or UNKNOWN and the proof. Raw files are in
# raw/, the library comparison in libraries.tsv, the denials in
# selinux-denials.txt.
#
# Exit codes:
#   0  the report is written on the phone
#   2  no adb, no device, bad option, or missing repository manifest
#   3  the report could not be written or pushed to the phone
#
# It needs adb on the PC and a POSIX shell. Nothing is written in the repository.

set -u

HERE=$(CDPATH= cd -- "$(dirname -- "$0")" 2>/dev/null && pwd) || HERE=.
ROOT=$(CDPATH= cd -- "$HERE/../.." 2>/dev/null && pwd) || ROOT=.

BASE=/sdcard/camera-report
STAMP=$(date +%Y%m%d-%H%M%S 2>/dev/null || echo unknown)
SERIAL=""

say()  { printf '%s\n' "$*"; }
die()  { printf 'STOP: %s\n' "$1" >&2; exit "${2:-1}"; }
usage() { sed -n '2,30p' "$0" | sed 's/^# \{0,1\}//'; exit 0; }

while [ $# -gt 0 ]; do
    case "$1" in
        -h|--help) usage ;;
        --serial) [ $# -ge 2 ] || die "--serial needs a value" 2; SERIAL=$2; shift 2 ;;
        *) die "unknown option: $1 (try --help)" 2 ;;
    esac
done

command -v adb >/dev/null 2>&1 || die "adb is not on PATH: install platform-tools (Debian/Ubuntu: sudo apt install adb)" 2
command -v awk >/dev/null 2>&1 || die "awk is missing" 2
[ -s "$ROOT/hw/camera/prebuilt/REQUIRED" ] || die "MISSING $ROOT/hw/camera/prebuilt/REQUIRED" 2
[ -s "$ROOT/hw/camera/prebuilt/SHA256SUMS" ] || die "MISSING $ROOT/hw/camera/prebuilt/SHA256SUMS" 2

if [ -n "$SERIAL" ]; then
    adb_run() { adb -s "$SERIAL" "$@"; }
else
    adb_run() { adb "$@"; }
fi

STATE=$(adb_run get-state 2>/dev/null | tr -d '\r\n')
[ -n "$STATE" ] || die "no device answers adb: connect the S20, enable adb, run 'adb devices' (works in Android or TWRP)" 2
case "$STATE" in
    unauthorized|offline) die "device state is $STATE: accept the adb prompt or reconnect the cable" 2 ;;
esac
SERIALNO=$(adb_run get-serialno 2>/dev/null | tr -d '\r\n')
[ -n "$SERIALNO" ] || SERIALNO="$SERIAL"
[ -n "$SERIALNO" ] || SERIALNO="unknown"

DEST="$BASE/$STAMP"
LOCAL=$(mktemp -d 2>/dev/null || echo "/tmp/camera-capture-$$")
mkdir -p "$LOCAL/raw" || die "cannot create a temporary directory" 3
cleanup() { rm -rf "$LOCAL"; }
trap cleanup 0 1 2 15

# run_dev <raw file name> <shell command run on the phone>
run_dev() {
    _dev_name=$1
    _dev_cmd=$2
    _dev_file="$LOCAL/raw/$_dev_name"
    printf 'COMMAND: %s\n' "$_dev_cmd" > "$_dev_file"
    adb_run shell "$_dev_cmd" > "$LOCAL/.out" 2>&1
    _dev_rc=$?
    cat "$LOCAL/.out" >> "$_dev_file"
    [ "$_dev_rc" -ne 0 ] && printf '[exit %s]\n' "$_dev_rc" >> "$_dev_file"
    rm -f "$LOCAL/.out"
}

say "CAMERA-CAPTURE - read-only report to $DEST"

run_dev service-list.txt 'if command -v service >/dev/null 2>&1; then service list 2>&1 | grep -i camera || echo "NO_MATCH: service list camera"; else echo "COMMAND_MISSING: service"; fi'
run_dev dumpsys-media-camera.txt 'if command -v dumpsys >/dev/null 2>&1; then dumpsys media.camera 2>&1; else echo "COMMAND_MISSING: dumpsys"; fi'
run_dev dumpsys-media-camera-a.txt 'if command -v dumpsys >/dev/null 2>&1; then dumpsys media.camera -a 2>&1; else echo "COMMAND_MISSING: dumpsys"; fi'
run_dev getprop-camera.txt 'if command -v getprop >/dev/null 2>&1; then getprop | grep -i -e camera -e vendor.camera || echo "NO_MATCH: getprop camera"; else echo "COMMAND_MISSING: getprop"; fi'
run_dev getprop-ro-boot.txt 'if command -v getprop >/dev/null 2>&1; then getprop | grep -i "^\[ro\.boot\." || echo "NO_MATCH: ro.boot properties"; else echo "COMMAND_MISSING: getprop"; fi'
run_dev ls-dev.txt 'for p in /dev/video* /dev/v4l-subdev* /dev/ion /dev/dmabuf_container /dev/caminfo; do if [ -e "$p" ]; then ls -lZ "$p" 2>/dev/null || { echo "LS_Z_UNSUPPORTED: $p"; ls -l "$p" 2>&1; }; else echo "ABSENT: $p"; fi; done'
run_dev dmesg-camera.txt 'if command -v dmesg >/dev/null 2>&1; then dmesg 2>&1 | grep -i -e csis -e fimc -e isp -e csid -e camera -e ion || echo "NO_MATCH: dmesg camera/ion lines"; else echo "COMMAND_MISSING: dmesg"; fi'
run_dev logcat-camera.txt 'if command -v logcat >/dev/null 2>&1; then logcat -d -b all 2>&1 | grep -i -e camera -e "avc: denied" -e hwservicemanager -e cameraserver || echo "NO_MATCH: logcat camera/SELinux lines"; else echo "COMMAND_MISSING: logcat"; fi'
run_dev vendor-bin.txt 'for p in /vendor/bin/vendor.samsung.hardware.camera.provider@4.0-service_64 /vendor/bin/vendor.samsung.hardware.camera.provider@4.0-service; do if [ -e "$p" ]; then ls -lZ "$p" 2>/dev/null || ls -l "$p" 2>&1; else echo "ABSENT: $p"; fi; done'
run_dev getenforce.txt 'if command -v getenforce >/dev/null 2>&1; then getenforce; else echo "COMMAND_MISSING: getenforce"; fi'
run_dev proc-cmdline.txt 'cat /proc/cmdline 2>&1 || echo "MISSING: /proc/cmdline"'
run_dev uname.txt 'uname -a 2>&1 || echo "COMMAND_MISSING: uname"'

NAMES=$(awk '!/^[[:space:]]*#/ && !/^[[:space:]]*$/ { print $1 }' "$ROOT/hw/camera/prebuilt/REQUIRED" | tr '\n' ' ')
CMD_LIBS='for n in '"$NAMES"'; do p="/vendor/lib64/$n"; if [ -f "$p" ]; then s=$(wc -c < "$p" | tr -d " "); h=$(sha256sum "$p" 2>/dev/null | cut -d" " -f1); [ -n "$h" ] || h=nohash; echo "LIB $n $s $h"; else echo "LIB $n absent -"; fi; done'
run_dev vendor-libraries.txt "$CMD_LIBS"

# dumpsys media.camera -a may not exist on an older build. Mark the raw file
# instead of hiding the answer.
DUMPSYS_A="$LOCAL/raw/dumpsys-media-camera-a.txt"
if grep -qiE 'unknown option|invalid option|usage: dumpsys|not supported' "$DUMPSYS_A" 2>/dev/null; then
    { printf 'OPTION_NOT_AVAILABLE: dumpsys media.camera -a on this build\n'; cat "$DUMPSYS_A"; } > "$LOCAL/.d"
    mv "$LOCAL/.d" "$DUMPSYS_A"
fi

# ------------------------------------------------------- compare the ten files
awk 'NF >= 3 && $1 !~ /^#/ { print $3 " " $2 " " $1 }' "$ROOT/hw/camera/prebuilt/SHA256SUMS" > "$LOCAL/.pins"
awk '!/^[[:space:]]*#/ && !/^[[:space:]]*$/ { print $1 }' "$ROOT/hw/camera/prebuilt/REQUIRED" > "$LOCAL/.names"
printf 'soname\tstate\tbytes\tsha256\tpin_bytes\tpin_sha256\tmatch\n' > "$LOCAL/libraries.tsv"

SEVEN_TOTAL=0
SEVEN_OK=0
SEVEN_BAD=""
PROV_TOTAL=0
PROV_PRESENT=0
PROV_PINNED=0

while IFS= read -r n; do
    [ -n "$n" ] || continue
    _lib_line=$(grep -m1 "^LIB $n " "$LOCAL/raw/vendor-libraries.txt" 2>/dev/null || true)
    _state=unknown
    _bytes=-
    _sha=-
    set -- $_lib_line
    if [ "${1:-}" = "LIB" ] && [ -n "${3:-}" ]; then
        if [ "$3" = "absent" ]; then
            _state=absent
        elif [ -n "${4:-}" ] && [ "$4" != "nohash" ] && [ "$4" != "-" ]; then
            _state=present
            _bytes=$3
            _sha=$4
        fi
    fi
    set -- $(awk -v n="$n" '$1 == n { print $2, $3; exit }' "$LOCAL/.pins")
    _pin_bytes=${1:-}
    _pin_sha=${2:-}
    [ -n "$_pin_bytes" ] || _pin_bytes=-
    [ -n "$_pin_sha" ] || _pin_sha=-
    if [ "$_state" = present ]; then
        if [ "$_pin_bytes" = - ]; then
            _match=no-pin
        elif [ "$_bytes" = "$_pin_bytes" ] && [ "$_sha" = "$_pin_sha" ]; then
            _match=ok
        else
            _match=mismatch
        fi
    elif [ "$_state" = absent ]; then
        _match=absent
    else
        _match=unknown
    fi
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$n" "$_state" "$_bytes" "$_sha" "$_pin_bytes" "$_pin_sha" "$_match" >> "$LOCAL/libraries.tsv"
    case "$n" in
        *provider@2.*)
            PROV_TOTAL=$((PROV_TOTAL + 1))
            [ "$_state" = present ] && PROV_PRESENT=$((PROV_PRESENT + 1))
            [ "$_pin_bytes" != - ] && PROV_PINNED=$((PROV_PINNED + 1))
            ;;
        *)
            SEVEN_TOTAL=$((SEVEN_TOTAL + 1))
            if [ "$_match" = ok ]; then
                SEVEN_OK=$((SEVEN_OK + 1))
            else
                SEVEN_BAD="${SEVEN_BAD}${SEVEN_BAD:+, }$n ($_match)"
            fi
            ;;
    esac
done < "$LOCAL/.names"

if [ "$SEVEN_TOTAL" -eq 7 ] && [ "$SEVEN_OK" -eq 7 ]; then
    Q1=YES
    Q1_PROOF="7/7 present and match size and sha256 against hw/camera/prebuilt/SHA256SUMS."
else
    Q1=NO
    Q1_PROOF="$SEVEN_OK/$SEVEN_TOTAL present and match size and sha256; problems: ${SEVEN_BAD:-none}."
fi
Q1_PROVIDERS="provider libraries: $PROV_PRESENT/$PROV_TOTAL present, $PROV_PINNED/$PROV_TOTAL pinned in SHA256SUMS."

# ----------------------------------------------------------- service and logs
PROV_LINE=$(awk '
    tolower($0) ~ /camera/ && tolower($0) ~ /(provider|icameraprovider|isehcameraprovider)/ &&
    $0 !~ /^COMMAND:/ && $0 !~ /^\[exit/ && $0 !~ /^NO_MATCH/ && $0 !~ /^COMMAND_MISSING/ { print; exit }
' "$LOCAL/raw/service-list.txt" | tr '\t' ' ')
HW_LINE=$(awk '
    tolower($0) ~ /hwservicemanager/ && tolower($0) ~ /camera/ &&
    tolower($0) ~ /(registered|adding|added)/ &&
    tolower($0) !~ /(cannot|failed|refus|error)/ { print; exit }
' "$LOCAL/raw/logcat-camera.txt" | tr '\t' ' ')
HW_FAIL=$(awk '
    tolower($0) ~ /(hwservicemanager|cameraserver)/ && tolower($0) ~ /camera/ &&
    tolower($0) ~ /(refus|no match|cannot find|failed)/ { print; exit }
' "$LOCAL/raw/logcat-camera.txt" | tr '\t' ' ')

SERVICE_MISS=no
grep -q '^COMMAND_MISSING: service' "$LOCAL/raw/service-list.txt" && SERVICE_MISS=yes
LOGCAT_MISS=no
grep -q '^COMMAND_MISSING: logcat' "$LOCAL/raw/logcat-camera.txt" && LOGCAT_MISS=yes
DMESG_MISS=no
grep -q '^COMMAND_MISSING: dmesg' "$LOCAL/raw/dmesg-camera.txt" && DMESG_MISS=yes

if [ -n "$PROV_LINE" ]; then
    Q2=YES
    Q2_PROOF="service list: $PROV_LINE"
elif [ -n "$HW_LINE" ]; then
    Q2=YES
    Q2_PROOF="hwservicemanager log: $HW_LINE"
elif [ "$SERVICE_MISS" = yes ] && [ "$LOGCAT_MISS" = yes ]; then
    Q2=UNKNOWN
    Q2_PROOF="service and logcat commands are not available on this device; hwservicemanager registration cannot be checked."
else
    Q2=NO
    if [ "$SERVICE_MISS" = yes ]; then
        Q2_PROOF="service list: command not available on this device"
    else
        _svc_n=$(grep -ivE '^(COMMAND:|\[exit|NO_MATCH|COMMAND_MISSING)' "$LOCAL/raw/service-list.txt" 2>/dev/null | grep -ci camera || true)
        [ -n "$_svc_n" ] || _svc_n=0
        Q2_PROOF="service list: $_svc_n camera line(s), no ICameraProvider or ISehCameraProvider entry"
    fi
    [ -n "$HW_FAIL" ] && Q2_PROOF="$Q2_PROOF; logcat: $HW_FAIL"
    Q2_PROOF="$Q2_PROOF (see raw/service-list.txt and raw/logcat-camera.txt)."
fi

# --------------------------------------------------------------- SELinux
: > "$LOCAL/selinux-denials.txt"
for _rf in logcat-camera.txt dmesg-camera.txt; do
    [ -f "$LOCAL/raw/$_rf" ] || continue
    awk '
        tolower($0) ~ /avc: denied/ &&
        tolower($0) ~ /(camera|video_device|ion_device|hal_camera|caminfo|v4l_subdev|dmabuf|vendor_camera_prop|camera_config_prop|camera_device)/ &&
        $0 !~ /^COMMAND:/ { print }
    ' "$LOCAL/raw/$_rf" | sed "s|^|raw/$_rf: |" >> "$LOCAL/selinux-denials.txt"
done
DENIALS=$(grep -c . "$LOCAL/selinux-denials.txt" 2>/dev/null || true)
[ -n "$DENIALS" ] || DENIALS=0

if [ "$DENIALS" -gt 0 ]; then
    Q3=YES
    Q3_PROOF="$DENIALS camera-related \"avc: denied\" line(s) in logcat/dmesg; see selinux-denials.txt; first: $(head -n 1 "$LOCAL/selinux-denials.txt")"
elif [ "$LOGCAT_MISS" = yes ] && [ "$DMESG_MISS" = yes ]; then
    Q3=UNKNOWN
    Q3_PROOF="logcat and dmesg commands are not available on this device; SELinux denials cannot be checked."
else
    Q3=NO
    _logcat_avail=yes
    [ "$LOGCAT_MISS" = yes ] && _logcat_avail=no
    _dmesg_avail=yes
    [ "$DMESG_MISS" = yes ] && _dmesg_avail=no
    Q3_PROOF="0 camera-related \"avc: denied\" lines in collected logs (logcat available: $_logcat_avail; dmesg available: $_dmesg_avail)."
fi

# --------------------------------------------------------------- SUMMARY.txt
first_value() {
    awk '$0 !~ /^COMMAND:/ && $0 !~ /^\[exit/ && $0 !~ /^NO_MATCH/ && $0 !~ /^[[:space:]]*$/ { print; exit }' "$1" 2>/dev/null
}
ENFORCE=$(first_value "$LOCAL/raw/getenforce.txt")
[ -n "$ENFORCE" ] || ENFORCE="(no value)"
CMDLINE=$(first_value "$LOCAL/raw/proc-cmdline.txt")
[ -n "$CMDLINE" ] || CMDLINE="(no value)"
UNAME=$(first_value "$LOCAL/raw/uname.txt")
[ -n "$UNAME" ] || UNAME="(no value)"
MISSING_CMDS=$(grep -H '^COMMAND_MISSING:' "$LOCAL/raw/"* 2>/dev/null | sed "s|^$LOCAL/||" || true)
OPT_A_NOTE=$(grep -m1 '^OPTION_NOT_AVAILABLE:' "$DUMPSYS_A" 2>/dev/null || true)
LS_NOTE=$(grep -H '^LS_Z_UNSUPPORTED:' "$LOCAL/raw/ls-dev.txt" 2>/dev/null | sed "s|^$LOCAL/||" || true)

{
    echo "CAMERA CAPTURE SUMMARY"
    echo "date    : $STAMP"
    echo "serial  : $SERIALNO (adb state $STATE)"
    echo "report  : $DEST"
    echo ""
    echo "QUESTION 1 - Are the seven pinned camera libraries in /vendor/lib64?"
    echo "ANSWER 1   : $Q1"
    echo "PROOF 1    : $Q1_PROOF"
    echo "             $Q1_PROVIDERS"
    echo "             details: libraries.tsv"
    echo ""
    echo "QUESTION 2 - Is the camera service registered with hwservicemanager?"
    echo "ANSWER 2   : $Q2"
    echo "PROOF 2    : $Q2_PROOF"
    echo ""
    echo "QUESTION 3 - Are there SELinux denials for the camera?"
    echo "ANSWER 3   : $Q3"
    echo "PROOF 3    : $Q3_PROOF"
    echo ""
    echo "DEVICE"
    echo "  getenforce   : $ENFORCE"
    echo "  uname        : $UNAME"
    echo "  /proc/cmdline: $CMDLINE"
    echo ""
    echo "COMMANDS NOT AVAILABLE ON THIS DEVICE"
    if [ -n "$MISSING_CMDS" ]; then
        printf '%s\n' "$MISSING_CMDS" | sed 's/^/  /'
    else
        echo "  none"
    fi
    [ -n "$OPT_A_NOTE" ] && echo "  $OPT_A_NOTE"
    [ -n "$LS_NOTE" ] && printf '%s\n' "$LS_NOTE" | sed 's/^/  /'
    echo ""
    echo "RAW FILES"
    for _rf in "$LOCAL"/raw/*; do
        echo "  raw/$(basename "$_rf")"
    done
    echo "  libraries.tsv"
    echo "  selinux-denials.txt"
    echo ""
    echo "Nothing was written to the phone except this report folder."
} > "$LOCAL/SUMMARY.txt"

# ------------------------------------------------------------ write to phone
adb_run shell "mkdir -p '$DEST/raw'" >/dev/null 2>&1 || die "cannot create $DEST on the phone" 3
for _pf in "$LOCAL"/raw/*; do
    adb_run push "$_pf" "$DEST/raw/$(basename "$_pf")" >/dev/null 2>&1 \
        || die "cannot push $(basename "$_pf") to $DEST/raw" 3
done
for _pf in SUMMARY.txt libraries.tsv selinux-denials.txt; do
    adb_run push "$LOCAL/$_pf" "$DEST/$_pf" >/dev/null 2>&1 \
        || die "cannot push $_pf to $DEST" 3
done

say ""
say "REPORT_DIR: $DEST"
say "PULL: adb pull $DEST"
say ""
cat "$LOCAL/SUMMARY.txt"
exit 0
