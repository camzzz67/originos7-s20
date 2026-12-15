#!/system/bin/sh
# Read-only fingerprint diagnostic for OriginOS 7 on Galaxy S20 (x1s).
#
# Usage, from a PC with the phone booted and adb working:
#   adb push hw/fingerprint/probe.sh /data/local/tmp/
#   adb shell sh /data/local/tmp/probe.sh
#   adb pull /sdcard/fp-report
# Or, from the PC, sh tools/device/fingerprint-check.sh pushes it, runs it,
# pulls the report and prints the verdict.
#
# The script writes files. It changes nothing on the phone.
# Some sections need root. Without root they are skipped and marked.

OUT=${1:-/sdcard/fp-report}
mkdir -p "$OUT" 2>/dev/null

log() {
    echo "== $1 ==" >> "$OUT/report.txt"
}

run() {
    # run <title> <command...>
    title=$1
    shift
    log "$title"
    echo "\$ $*" >> "$OUT/report.txt"
    "$@" >> "$OUT/report.txt" 2>&1
    echo "" >> "$OUT/report.txt"
}

run_sh() {
    # run_sh <title> <shell string>
    title=$1
    shift
    log "$title"
    echo "\$ $*" >> "$OUT/report.txt"
    sh -c "$*" >> "$OUT/report.txt" 2>&1
    echo "" >> "$OUT/report.txt"
}

: > "$OUT/report.txt"
log "fingerprint probe"
run date
run uname -a
run getprop ro.product.device
run getprop ro.build.version.release
run getprop ro.build.version.sdk
run getprop ro.build.fingerprint
run getprop ro.vendor.build.fingerprint
run getprop ro.boot.warranty_bit
run getprop ro.boot.flash.locked
run getenforce

# ---------------------------------------------------------------- properties
run_sh "properties: fingerprint, biometric, bauth, tee, keymaster" \
    "getprop | grep -iE 'finger|biometric|bauth|knox|tee|keymaster|keymint'"

# ------------------------------------------------------------ vendor: HAL files
run_sh "vendor: HAL binaries" "ls -l /vendor/bin/hw 2>/dev/null | grep -iE 'finger|gatekeeper|keymaster'"
run_sh "vendor: HAL libs" "ls -l /vendor/lib64/hw 2>/dev/null | grep -iE 'finger|gatekeeper|keymaster'"
run_sh "vendor: HAL interface libs" "ls -l /vendor/lib64 2>/dev/null | grep -iE 'biometrics.fingerprint|bauth|teecl|keymaster|samsung.hardware.biometrics'"
run_sh "vendor: init scripts" "ls -l /vendor/etc/init 2>/dev/null | grep -iE 'finger|bauth|teegris|gatekeeper|keymaster'"
run_sh "vendor: VINTF manifest fragments" "ls -l /vendor/etc/vintf/manifest 2>/dev/null"
run_sh "vendor: fingerprint manifest content" "cat /vendor/etc/vintf/manifest/*fingerprint* 2>/dev/null"
run_sh "vendor: permission XML" "ls -l /vendor/etc/permissions 2>/dev/null | grep -iE 'finger|biometric'"
run_sh "vendor: permission XML content" "cat /vendor/etc/permissions/android.hardware.fingerprint.xml 2>/dev/null"
run_sh "vendor: trustlets" "ls -l /vendor/tee /vendor/tee/driver 2>/dev/null"
run_sh "vendor: sensor test libs" "ls -l /vendor/lib64 2>/dev/null | grep -iE 'qfp|gf_in_system|egis|synaFp'"

# ------------------------------------------------------- framework: VINTF state
run_sh "framework: compatibility matrix fingerprint entries" \
    "grep -n -A4 -B2 'biometrics.fingerprint' /system/etc/vintf/compatibility_matrix.xml 2>/dev/null"
run_sh "framework: compatibility matrix keymaster entries" \
    "grep -n -A4 -B2 'keymaster' /system/etc/vintf/compatibility_matrix.xml 2>/dev/null"
run_sh "framework: system manifest fingerprint entries" \
    "grep -n -A4 -B2 'biometrics.fingerprint' /system/etc/vintf/manifest.xml 2>/dev/null"

# ------------------------------------------------------------ vivo components
run_sh "vivo: fingerprint packages" "pm list packages 2>/dev/null | grep -iE 'finger|biometric|bauth'"
run_sh "vivo: fingerprint feature" "pm list features 2>/dev/null | grep -iE 'finger|biometric'"
run_sh "vivo: framework jars with vivo fingerprint stubs" \
    "ls -l /system/framework 2>/dev/null | grep -iE 'vivo.hardware.biometrics|fingerprint'"
run_sh "vivo: fingerprint apps on disk" \
    "find /system /system_ext /product -maxdepth 4 -iname '*finger*' 2>/dev/null | head -40"

# ------------------------------------------------------------- live services
run_sh "services: registered" "service list 2>/dev/null | grep -iE 'finger|biometric|bauth|gatekeeper|keystore'"
run_sh "services: lshal" "lshal 2>/dev/null | grep -iE 'finger|keymaster|gatekeeper|biometric'"
run_sh "services: processes" "ps -A 2>/dev/null | grep -iE 'finger|bauth|tzdaemon|tzts|gatekeeper|keystore'"

# ------------------------------------------------------------------- dumpsys
run_sh "dumpsys: biometric" "dumpsys biometric 2>/dev/null"
run_sh "dumpsys: fingerprint" "dumpsys fingerprint 2>/dev/null"
run_sh "dumpsys: keystore2 head" "dumpsys keystore2 2>/dev/null | head -40"
run_sh "dumpsys: lock settings" "cmd lock_settings get-disabled 2>/dev/null"

# --------------------------------------------------------------------- logs
run_sh "logcat: fingerprint and friends" \
    "logcat -b all -d 2>/dev/null | grep -iE 'finger|bauth|biometric|teecl|tzdaemon|keymaster|km_compat' | tail -400"
run_sh "logcat: crash buffer" "logcat -b crash -d 2>/dev/null | tail -100"
run_sh "dmesg: avc and tee" "dmesg 2>/dev/null | grep -iE 'avc|tee|tz' | tail -200"

# ------------------------------------------ verdict inputs (read by the PC check)
# These five blocks have fixed titles. tools/device/fingerprint-check.sh reads
# them to choose its exit code. Keep the titles, and keep the LIB_* names.
log "1. library"
LIB=/system/lib64/android.hardware.biometrics.fingerprint@2.1.so
if [ -f "$LIB" ]; then
    echo "LIB_PRESENT=1" >> "$OUT/report.txt"
    echo "LIB_SIZE=$(stat -c%s "$LIB" 2>/dev/null | tr -d '\r')" >> "$OUT/report.txt"
    echo "LIB_SHA256=$(sha256sum "$LIB" 2>/dev/null | tr -d '\r' | cut -d' ' -f1)" >> "$OUT/report.txt"
else
    echo "LIB_PRESENT=0" >> "$OUT/report.txt"
fi
echo "" >> "$OUT/report.txt"

log "2. properties"
sh -c "getprop 2>/dev/null | grep -iE 'biometric|fingerprint'" >> "$OUT/report.txt" 2>&1
echo "" >> "$OUT/report.txt"

log "3. dumpsys"
sh -c "dumpsys -l 2>/dev/null | grep -i finger" >> "$OUT/report.txt" 2>&1
sh -c "dumpsys fingerprint 2>/dev/null" >> "$OUT/report.txt" 2>&1
echo "" >> "$OUT/report.txt"

log "4. lshal"
sh -c "lshal 2>/dev/null | grep -i 'biometrics.fingerprint'" >> "$OUT/report.txt" 2>&1
sh -c "service list 2>/dev/null | grep -i 'biometrics.fingerprint'" >> "$OUT/report.txt" 2>&1
echo "" >> "$OUT/report.txt"

log "5. logcat"
sh -c "logcat -b all -d 2>/dev/null | grep -iE 'fingerprint|biometric' | tail -25" >> "$OUT/report.txt" 2>&1
echo "" >> "$OUT/report.txt"

# --------------------------------------------------------------------- root
if [ "$(id -u)" = "0" ]; then
    run_sh "root: fingerprint data dir" "ls -la /data/vendor/fingerprint 2>/dev/null"
    run_sh "root: bauth data dir" "ls -la /data/vendor/bauth 2>/dev/null"
    run_sh "root: persist fingerprint files" "find /persist -maxdepth 3 -iname '*finger*' 2>/dev/null"
    run_sh "root: selinux denials" "dmesg 2>/dev/null | grep 'avc: denied' | tail -200"
else
    log "root sections skipped (not uid 0)"
    echo "Run again with: adb shell su -c 'sh /data/local/tmp/probe.sh'" >> "$OUT/report.txt"
fi

log "done"
echo "Report written to $OUT/report.txt"
