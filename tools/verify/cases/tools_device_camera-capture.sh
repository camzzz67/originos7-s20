#!/bin/sh
# Case for tools/device/camera-capture.sh: three dry phone states.
#
# A fake adb replays "all present", "seven libraries but no service" and
# "SELinux denial". The real script runs, writes the report through the fake
# adb, and SUMMARY.txt must answer the three questions correctly. No phone is
# involved and nothing is written in the repository.
set -eu
ROOT=${VERIFY_ROOT:?}
T=${VERIFY_TMP:?}
. "$ROOT/tools/verify/fixtures/lib.sh"
mkdir -p "$T/bin"
cp "$ROOT/tools/verify/fixtures/bin/camera-adb" "$T/bin/adb"
chmod +x "$T/bin/adb"
PATH="$T/bin:$PATH"
export PATH

run_case() { # name case
    name=$1
    mode=$2
    store="$T/store-$name"
    log="$T/$name.log"
    fx_run "$log" env ORIGINOS_FIXTURE=1 CAMERA_ADB_ROOT="$ROOT" \
        CAMERA_ADB_CASE="$mode" CAMERA_ADB_STORE="$store" \
        ADB_FAKE_LOG="$T/adb-$name.log" \
        sh "$ROOT/tools/device/camera-capture.sh"
    fx_rc "$name: camera-capture.sh" 0 "$FX_RC"
    dir=$(sed -n 's/^REPORT_DIR: //p' "$log" | tail -1)
    if [ -n "$dir" ]; then fx_ok "$name: prints REPORT_DIR"; else fx_bad "$name: no REPORT_DIR line"; fi
    case "$dir" in
        /sdcard/camera-report/*) fx_ok "$name: dated folder under /sdcard/camera-report" ;;
        *) fx_bad "$name: bad report folder: ${dir:-none}" ;;
    esac
    rep="$store$dir"
    fx_file "$name: SUMMARY.txt" "$rep/SUMMARY.txt"
    fx_file "$name: libraries.tsv" "$rep/libraries.tsv"
    if [ -f "$rep/selinux-denials.txt" ]; then fx_ok "$name: selinux-denials.txt"; else fx_bad "$name: no selinux-denials.txt"; fi
    for f in service-list.txt dumpsys-media-camera.txt dumpsys-media-camera-a.txt \
        getprop-camera.txt getprop-ro-boot.txt ls-dev.txt dmesg-camera.txt \
        logcat-camera.txt vendor-bin.txt vendor-libraries.txt getenforce.txt \
        proc-cmdline.txt uname.txt; do
        fx_file "$name: raw/$f" "$rep/raw/$f"
    done

    # The report must be retrievable by adb pull.
    fx_run "$T/pull-$name.log" env ORIGINOS_FIXTURE=1 CAMERA_ADB_ROOT="$ROOT" \
        CAMERA_ADB_CASE="$mode" CAMERA_ADB_STORE="$store" \
        "$T/bin/adb" pull "$dir/SUMMARY.txt" "$T/pulled-$name.txt"
    fx_rc "$name: adb pull SUMMARY.txt" 0 "$FX_RC"
    fx_has "$name: pulled SUMMARY has ANSWER 1" "$T/pulled-$name.txt" "ANSWER 1"
}

# 1. All present: seven pinned libraries, service registered, no denial.
run_case all all
all_sum=$(sed -n 's/^REPORT_DIR: //p' "$T/all.log" | tail -1)
fx_has "all: Q1 yes" "$T/store-all$all_sum/SUMMARY.txt" "ANSWER 1   : YES"
fx_has "all: Q2 yes" "$T/store-all$all_sum/SUMMARY.txt" "ANSWER 2   : YES"
fx_has "all: Q3 no" "$T/store-all$all_sum/SUMMARY.txt" "ANSWER 3   : NO"
fx_has "all: seven of seven matched" "$T/store-all$all_sum/SUMMARY.txt" "7/7 present and match size and sha256"
fx_has "all: service list is the proof" "$T/store-all$all_sum/SUMMARY.txt" "service list:"
fx_has "all: no denial proof" "$T/store-all$all_sum/SUMMARY.txt" "0 camera-related"

# 2. Seven libraries present, camera service not registered, no denial.
run_case seven-no-service seven-no-service
seven_sum=$(sed -n 's/^REPORT_DIR: //p' "$T/seven-no-service.log" | tail -1)
fx_has "seven-no-service: Q1 yes" "$T/store-seven-no-service$seven_sum/SUMMARY.txt" "ANSWER 1   : YES"
fx_has "seven-no-service: Q2 no" "$T/store-seven-no-service$seven_sum/SUMMARY.txt" "ANSWER 2   : NO"
fx_has "seven-no-service: Q3 no" "$T/store-seven-no-service$seven_sum/SUMMARY.txt" "ANSWER 3   : NO"
fx_has "seven-no-service: no provider entry named" "$T/store-seven-no-service$seven_sum/SUMMARY.txt" "no ICameraProvider or ISehCameraProvider entry"

# 3. Seven libraries present, forbidden access shows in logcat.
run_case selinux-denied selinux-denied
selinux_sum=$(sed -n 's/^REPORT_DIR: //p' "$T/selinux-denied.log" | tail -1)
fx_has "selinux-denied: Q1 yes" "$T/store-selinux-denied$selinux_sum/SUMMARY.txt" "ANSWER 1   : YES"
fx_has "selinux-denied: Q2 no" "$T/store-selinux-denied$selinux_sum/SUMMARY.txt" "ANSWER 2   : NO"
fx_has "selinux-denied: Q3 yes" "$T/store-selinux-denied$selinux_sum/SUMMARY.txt" "ANSWER 3   : YES"
fx_has "selinux-denied: proof names avc denied" "$T/store-selinux-denied$selinux_sum/SUMMARY.txt" "avc: denied"
fx_has "selinux-denied: raw denial file has hal_camera_default" "$T/store-selinux-denied$selinux_sum/selinux-denials.txt" "hal_camera_default"

fx_end
