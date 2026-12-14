#!/system/bin/sh
# OriginOS 7 fingerprint bring-up for the Galaxy S20 (x1s).
#
# This is the ColorOS 16 hotfix by @sushnac (pixeldrain uMXN9Vgp), rewritten
# for OriginOS 7. The mechanical steps are the same:
#
#   1. mount /efs and read the sensor identity
#   2. prepare /data/vendor/biometrics with sensor_id
#   3. set the fingerprint properties
#   4. send fod_enable,1 to the Samsung touch panel
#   5. start the Samsung fingerprint HAL and keep it running
#   6. check libeden_rt.so and libvpl.so
#
# What changed: the system properties (no OPPO props by default), the HAL and
# init service names are detected (ArtisanROM vendor), no permissive SELinux,
# no unrelated changes (navigation bar, battery label, root hiding, NFC mock,
# camera configs). Read README.md and docs/FINGERPRINT.md before you run it.
#
# NOT TESTED ON A PHONE. Nothing here is known to work on OriginOS 7.
#
# Usage, from a PC with adb and root:
#   adb push originos-fod.sh /data/local/tmp/
#   adb shell su -c 'sh /data/local/tmp/originos-fod.sh check'
#   adb shell su -c 'sh /data/local/tmp/originos-fod.sh apply'
#
# Modes:
#   check   read-only report. Default.
#   apply   do the steps now.
#   boot    wait for sys.boot_completed, then apply. For a boot service.
#
# For a KernelSU / Magisk boot service, copy this file and the .env file to
# /data/adb/service.d/ and create a small wrapper, see README.md:
#   sh /data/adb/service.d/originos-fod.sh boot
#
# Options:
#   --force   run on a device that is not x1s (S20 / S20 5G)
#
# Exit codes: 0 ok or check finished, 1 error, 2 usage, 3 not rooted.

set -u

HERE=$(cd "$(dirname "$0")" 2>/dev/null && pwd)
[ -f "$HERE/fod-geometry.env" ] && . "$HERE/fod-geometry.env"

: "${FOD_XYR:=540|1723|126}"
: "${FOD_ICON_LOCATION:=902}"
: "${FOD_ICON_SIZE:=252}"
: "${FOD_SET_OPLUS_PROPS:=0}"
: "${FOD_EFS_RW:=0}"
: "${FOD_TSP_EXTRA:=0}"

MODE=check
FORCE=0
LOG=/data/local/tmp/originos-fod.log
HAL_BIN=""
HAL_SVC=""
HAL_RC=""
FAIL=0

for arg in "$@"; do
    case "$arg" in
        check|apply|boot) MODE=$arg ;;
        --force) FORCE=1 ;;
        -h|--help) sed -n '2,40p' "$0"; exit 0 ;;
        *) echo "unknown argument: $arg" >&2; exit 2 ;;
    esac
done

say() { printf '%s\n' "$*"; }
ok()  { printf '  [ ok ] %s\n' "$*"; }
no()  { printf '  [ .. ] %s\n' "$*"; }
bad() { printf '  [fail] %s\n' "$*"; FAIL=1; }
warn(){ printf '  [warn] %s\n' "$*"; }

prop_get() { getprop "$1" 2>/dev/null; }

prop_set() {
    # resetprop changes ro.* too. setprop cannot. Use the first tool present.
    old=$(prop_get "$1")
    if command -v resetprop >/dev/null 2>&1; then
        resetprop "$1" "$2" 2>/dev/null
    elif [ -x /data/adb/magisk/resetprop ]; then
        /data/adb/magisk/resetprop "$1" "$2" 2>/dev/null
    elif [ -x /system/bin/resetprop ]; then
        /system/bin/resetprop "$1" "$2" 2>/dev/null
    else
        setprop "$1" "$2" 2>/dev/null
    fi
    now=$(prop_get "$1")
    if [ "$now" = "$2" ]; then
        ok "$1 = $2 (was ${old:-<unset>})"
    else
        no "$1 = $2 not applied (still ${now:-<unset>}); ro.* needs resetprop"
    fi
}

is_root() { [ "$(id -u 2>/dev/null)" = "0" ]; }

# ---------------------------------------------------------------- discovery
find_hal() {
    for c in /vendor/bin/hw/*fingerprint*samsung* \
             /vendor/bin/hw/*biometrics.fingerprint*samsung* \
             /vendor/bin/hw/*biometrics.fingerprint*; do
        [ -x "$c" ] || continue
        case "$c" in *vivo*) continue ;; esac
        HAL_BIN=$c
        break
    done
    for rc in /vendor/etc/init/*fingerprint*samsung*.rc /vendor/etc/init/*fingerprint*.rc; do
        [ -f "$rc" ] || continue
        svc=$(awk '/^service[ \t]/{print $2; exit}' "$rc" 2>/dev/null)
        if [ -n "${svc:-}" ]; then
            HAL_RC=$rc
            HAL_SVC=$svc
            break
        fi
    done
}

hal_running() {
    [ -n "$HAL_BIN" ] || return 1
    base=$(basename "$HAL_BIN")
    # pidof matches comm, which is cut to 15 chars. ps is safer.
    ps -A 2>/dev/null | grep -v grep | grep -q "$base"
}

# ------------------------------------------------------------------- report
do_check() {
    say "OriginOS fingerprint report — $(date 2>/dev/null)"
    say "device:  $(prop_get ro.product.device) / $(prop_get ro.product.model)"
    say "build:   $(prop_get ro.build.display.id) ($(prop_get ro.build.version.release), sdk $(prop_get ro.build.version.sdk))"
    say "vendor:  $(prop_get ro.vendor.build.fingerprint)"
    say "selinux: $(getenforce 2>/dev/null)"
    say ""

    say "display"
    wm size 2>/dev/null | sed 's/^/  wm size: /'
    wm density 2>/dev/null | sed 's/^/  wm density: /'
    [ -r /sys/class/lcd/panel/cell_id ] && say "  cell_id: $(cat /sys/class/lcd/panel/cell_id 2>/dev/null)"
    say ""

    say "HAL"
    find_hal
    if [ -n "$HAL_BIN" ]; then ok "binary: $HAL_BIN"; else bad "no fingerprint HAL under /vendor/bin/hw"; fi
    if [ -n "$HAL_SVC" ]; then ok "init service: $HAL_SVC ($HAL_RC)"; else no "no init .rc with a service line"; fi
    if hal_running; then ok "process running"; else no "process not running"; fi
    service list 2>/dev/null | grep -i fingerprint | sed 's/^/  /'
    say ""

    say "libraries"
    for lib in libeden_rt.so libvpl.so libbauthserver.so libbauthtzcommon.so libteecl.so \
               android.hardware.biometrics.fingerprint@2.3.so; do
        if [ -e "/vendor/lib64/$lib" ]; then ok "/vendor/lib64/$lib"; else no "missing /vendor/lib64/$lib"; fi
    done
    say ""

    say "EFS"
    if mountpoint -q /efs 2>/dev/null; then
        ok "/efs mounted"
        ls -la /efs 2>/dev/null | head -n 10 | sed 's/^/  /'
        [ -f /efs/biometrics/meta/sensor_id ] && ok "sensor_id present" || no "no /efs/biometrics/meta/sensor_id"
    else
        no "/efs not mounted"
    fi
    say ""

    say "data"
    ls -la /data/vendor/biometrics 2>/dev/null | sed 's/^/  /' || no "/data/vendor/biometrics missing"
    say ""

    say "properties"
    getprop 2>/dev/null | grep -iE 'fingerprint|biometric' | sed 's/^/  /'
    getprop 2>/dev/null | grep -iE 'vivo.*finger|finger.*vivo' | sed 's/^/  vivo: /'
    say ""

    say "touch panel"
    [ -e /sys/class/sec/tsp/cmd ] && ok "/sys/class/sec/tsp/cmd exists" || bad "/sys/class/sec/tsp/cmd missing"
    say ""

    say "recent denials"
    dmesg 2>/dev/null | grep 'avc: denied' | tail -n 20 | sed 's/^/  /'
    logcat -b all -d 2>/dev/null | grep -iE 'finger|bauth|biometric' | tail -n 20 | sed 's/^/  /'
    say ""
}

# ------------------------------------------------------------------- steps
mount_efs() {
    if mountpoint -q /efs 2>/dev/null; then
        ok "/efs already mounted"
        return 0
    fi
    [ -e /dev/block/by-name/sec_efs ] || { bad "no /dev/block/by-name/sec_efs"; return 1; }
    mkdir -p /efs 2>/dev/null
    opt=ro
    [ "$FOD_EFS_RW" = "1" ] && opt=rw
    if mount -o "$opt" /dev/block/by-name/sec_efs /efs 2>/dev/null; then
        ok "/efs mounted ($opt)"
    else
        bad "cannot mount /efs ($opt)"
        return 1
    fi
}

prepare_data() {
    mkdir -p /data/vendor/biometrics/fp/User_0 /data/vendor/biometrics/meta 2>/dev/null
    [ -d /data/vendor/biometrics ] || { bad "cannot create /data/vendor/biometrics"; return 1; }

    if [ -f /efs/biometrics/meta/sensor_id ] && [ ! -f /data/vendor/biometrics/meta/sensor_id ]; then
        cp -a /efs/biometrics/meta/sensor_id /data/vendor/biometrics/meta/ 2>/dev/null \
            && ok "copied sensor_id from /efs" || warn "cannot copy sensor_id"
    elif [ -f /data/vendor/biometrics/meta/sensor_id ]; then
        ok "sensor_id already in /data/vendor/biometrics/meta"
    else
        warn "no sensor_id on /efs; the HAL may create it on first use"
    fi

    if [ -r /sys/class/lcd/panel/cell_id ] && [ ! -f /data/vendor/biometrics/meta/cell_id ]; then
        cat /sys/class/lcd/panel/cell_id > /data/vendor/biometrics/meta/cell_id 2>/dev/null \
            && ok "wrote cell_id" || warn "cannot write cell_id"
    fi

    chown -R system:system /data/vendor/biometrics 2>/dev/null \
        && ok "owner system:system on /data/vendor/biometrics" || warn "chown failed"
    chmod -R 0770 /data/vendor/biometrics 2>/dev/null
    restorecon -R /data/vendor/biometrics 2>/dev/null
    # /efs belongs to root on a Samsung image. Do not chown it.
    [ -d /efs/biometrics ] && chmod -R 0770 /efs/biometrics 2>/dev/null
    return 0
}

set_props() {
    prop_set persist.vendor.fingerprint.sensor_type ultrasonic
    prop_set ro.vendor.fingerprint.type udfps
    prop_set ro.vendor.fingerprint.sensor_location "$FOD_XYR"
    if [ "$FOD_SET_OPLUS_PROPS" = "1" ]; then
        prop_set persist.vendor.fingerprint.optical.iconlocation "$FOD_ICON_LOCATION"
        prop_set persist.vendor.fingerprint.optical.iconsize "$FOD_ICON_SIZE"
        prop_set persist.vendor.fingerprint.optical.iconnumber 1
    else
        no "OPPO optical props skipped (FOD_SET_OPLUS_PROPS=0); OriginOS likely ignores them"
    fi
}

enable_tsp() {
    node=/sys/class/sec/tsp/cmd
    [ -e "$node" ] || { bad "$node missing"; return 1; }
    if echo "fod_enable,1" > "$node" 2>/dev/null; then
        ok "fod_enable,1 sent to $node"
    else
        bad "cannot write $node (SELinux or permissions)"
        return 1
    fi
    if [ "$FOD_TSP_EXTRA" = "1" ]; then
        for c in fix_active_mode,1 aot_enable,1 aod_enable,1 spay_enable,1; do
            echo "$c" > "$node" 2>/dev/null && ok "$c sent" || warn "$c failed"
        done
    fi
}

start_hal() {
    if hal_running; then
        ok "HAL already running"
        return 0
    fi
    [ -n "$HAL_BIN" ] || { bad "no HAL binary to start"; return 1; }

    if [ -n "$HAL_SVC" ]; then
        setprop ctl.start "$HAL_SVC" 2>/dev/null
        sleep 2
    fi
    if hal_running; then
        ok "HAL started by init: $HAL_SVC"
        return 0
    fi

    nohup "$HAL_BIN" >/dev/null 2>&1 &
    sleep 2
    if hal_running; then
        ok "HAL started directly: $HAL_BIN"
    else
        bad "HAL did not stay up; read logcat and dmesg"
        return 1
    fi
}

do_apply() {
    say "OriginOS fingerprint bring-up — $(date 2>/dev/null)"
    say "mode: apply"
    is_root || { bad "not root. Run: su -c 'sh $0 apply'"; exit 3; }
    find_hal
    say ""
    say "[1] /efs"
    mount_efs
    say "[2] /data/vendor/biometrics"
    prepare_data
    say "[3] properties (geometry $FOD_XYR)"
    set_props
    say "[4] touch panel"
    enable_tsp
    say "[5] HAL"
    start_hal
    say "[6] libraries"
    for lib in libeden_rt.so libvpl.so libbauthserver.so libbauthtzcommon.so; do
        if [ -e "/vendor/lib64/$lib" ]; then ok "$lib"; else warn "$lib missing"; fi
    done
    say ""
    if [ "$FAIL" = "0" ]; then
        say "steps done. Nothing proves the sensor works yet."
        say "Next: Settings > Security > Fingerprint, and watch:"
        say "  logcat -b all | grep -iE 'finger|bauth|biometric'"
    else
        say "one or more steps failed. Read the [fail] lines and docs/FINGERPRINT.md."
    fi
}

# -------------------------------------------------------------------- entry
if [ "$MODE" = "boot" ]; then
    # Boot service: wait, then apply once. Keep the log for the first try.
    i=0
    while [ "$(prop_get sys.boot_completed)" != "1" ] && [ "$i" -lt 120 ]; do
        sleep 2
        i=$((i + 1))
    done
    [ "$(prop_get sys.boot_completed)" = "1" ] || exit 1
    {
        echo "=== originos-fod boot $(date 2>/dev/null) ==="
        do_apply
    } >>"$LOG" 2>&1
    exit 0
fi

if [ "$MODE" = "check" ]; then
    do_check
    exit 0
fi

if [ "$MODE" = "apply" ]; then
    dev=$(prop_get ro.product.device)
    if [ "$dev" != "x1s" ] && [ "$FORCE" != "1" ]; then
        say "this device is '$dev', not x1s. Add --force to run anyway."
        exit 2
    fi
    do_apply
    [ "$FAIL" = "0" ] || exit 1
    exit 0
fi
