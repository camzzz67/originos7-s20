#!/system/bin/sh
# Boot-time fingerprint preparation for OriginOS 7 on the Galaxy S20 (x1s).
#
# Installed as /product/bin/originos-fod.sh and started by
# /product/etc/init/originos-fod.rc as the originos-fod service, once, after
# sys.boot_completed. The owner flashes and reboots; this runs alone.
#
# Rules:
#   - idempotent: every step checks first, and a second run changes nothing;
#   - never breaks the boot: a missing sensor, EFS or HAL is logged, not fatal;
#   - exits 0 on every path;
#   - writes to logcat with tag OriginFOD, and to a file as a fallback.
#
# Read after the first boot:
#   adb logcat -s OriginFOD
#   adb shell cat /data/local/tmp/originos-fod.log
#
# The manual script (../originos-fod.sh) does the same work plus a report. This
# copy has no keyboard interaction and no output on stdout.

TAG=OriginFOD
LOGFILE=/data/local/tmp/originos-fod.log
FAIL=0

# Geometry: 1080x2400 working resolution, computed in calc-fod-geometry.py.
FOD_XYR="540|1723|126"

say() {
    if command -v log >/dev/null 2>&1; then
        log -t "$TAG" -p i "$1" 2>/dev/null
    fi
    echo "$(date '+%m-%d %H:%M:%S' 2>/dev/null) $1" >>"$LOGFILE" 2>/dev/null
}

warn() {
    if command -v log >/dev/null 2>&1; then
        log -t "$TAG" -p w "$1" 2>/dev/null
    fi
    echo "$(date '+%m-%d %H:%M:%S' 2>/dev/null) WARN $1" >>"$LOGFILE" 2>/dev/null
}

prop_get() { getprop "$1" 2>/dev/null; }

prop_set() {
    # resetprop changes ro.* too. On a ROM without root only setprop exists.
    if command -v resetprop >/dev/null 2>&1; then
        resetprop "$1" "$2" 2>/dev/null
    elif [ -x /data/adb/magisk/resetprop ]; then
        /data/adb/magisk/resetprop "$1" "$2" 2>/dev/null
    else
        setprop "$1" "$2" 2>/dev/null
    fi
    if [ "$(prop_get "$1")" = "$2" ]; then
        say "prop $1=$2"
    else
        warn "prop $1 not set to $2 (ro.* needs resetprop; not fatal)"
    fi
}

mount_efs() {
    mountpoint -q /efs 2>/dev/null && { say "/efs already mounted"; return 0; }
    [ -e /dev/block/by-name/sec_efs ] || { warn "no sec_efs block device"; return 0; }
    mkdir -p /efs 2>/dev/null
    if mount -o ro /dev/block/by-name/sec_efs /efs 2>/dev/null; then
        say "/efs mounted read-only"
    else
        warn "cannot mount /efs; continuing"
    fi
    return 0
}

prepare_data() {
    for d in /data/vendor/biometrics \
             /data/vendor/biometrics/fp \
             /data/vendor/biometrics/fp/User_0 \
             /data/vendor/biometrics/meta; do
        [ -d "$d" ] || mkdir -p "$d" 2>/dev/null
    done

    if [ -f /data/vendor/biometrics/meta/sensor_id ]; then
        say "sensor_id already present"
    elif [ -f /efs/biometrics/meta/sensor_id ]; then
        cp -a /efs/biometrics/meta/sensor_id /data/vendor/biometrics/meta/ 2>/dev/null \
            && say "sensor_id copied from /efs" \
            || warn "cannot copy sensor_id"
    else
        warn "no sensor_id on /efs; the HAL may create it on first use"
    fi

    if [ ! -f /data/vendor/biometrics/meta/cell_id ] && [ -r /sys/class/lcd/panel/cell_id ]; then
        cat /sys/class/lcd/panel/cell_id >/data/vendor/biometrics/meta/cell_id 2>/dev/null \
            && say "cell_id written" || warn "cannot write cell_id"
    fi

    chown -R system:system /data/vendor/biometrics 2>/dev/null
    chmod -R 0770 /data/vendor/biometrics 2>/dev/null
    restorecon -R /data/vendor/biometrics 2>/dev/null
    # /efs holds the IMEI: change the mode only if the directory exists, never
    # the owner. A denied chmod is logged and ignored.
    [ -d /efs/biometrics ] && chmod -R 0770 /efs/biometrics 2>/dev/null
    return 0
}

set_props() {
    prop_set persist.vendor.fingerprint.sensor_type ultrasonic
    prop_set ro.vendor.fingerprint.type udfps
    prop_set ro.vendor.fingerprint.sensor_location "$FOD_XYR"
    # OPPO props are not set: OriginOS does not run the OPPO fingerprint shim.
}

write_tsp() {
    node=/sys/class/sec/tsp/cmd
    if [ ! -e "$node" ]; then
        warn "$node missing; touch panel step skipped"
        return 0
    fi
    if echo "fod_enable,1" >"$node" 2>/dev/null; then
        say "fod_enable,1 sent"
    else
        warn "cannot write $node (SELinux or permissions)"
    fi
    return 0
}

find_hal() {
    HAL_BIN=""
    HAL_SVC=""
    for c in /vendor/bin/hw/*fingerprint*samsung* \
             /vendor/bin/hw/*biometrics.fingerprint*; do
        [ -x "$c" ] || continue
        case "$c" in *vivo*) continue ;; esac
        HAL_BIN=$c
        break
    done
    for rc in /vendor/etc/init/*fingerprint*samsung*.rc /vendor/etc/init/*fingerprint*.rc; do
        [ -f "$rc" ] || continue
        s=$(awk '/^service[ \t]/{print $2; exit}' "$rc" 2>/dev/null)
        [ -n "${s:-}" ] && { HAL_SVC=$s; break; }
    done
}

hal_running() {
    [ -n "$HAL_BIN" ] || return 1
    ps -A 2>/dev/null | grep -v grep | grep -q "$(basename "$HAL_BIN")"
}

start_hal() {
    find_hal
    if [ -z "$HAL_BIN" ]; then
        warn "no Samsung fingerprint HAL under /vendor/bin/hw; sensor step skipped"
        return 0
    fi
    if hal_running; then
        say "HAL already running: $HAL_BIN"
        return 0
    fi
    if [ -n "$HAL_SVC" ]; then
        setprop ctl.start "$HAL_SVC" 2>/dev/null
        sleep 2
        hal_running && { say "HAL started by init: $HAL_SVC"; return 0; }
    fi
    nohup "$HAL_BIN" >/dev/null 2>&1 &
    sleep 2
    if hal_running; then
        say "HAL started directly: $HAL_BIN"
    else
        warn "HAL did not stay up; read logcat and dmesg"
    fi
    return 0
}

check_libs() {
    for lib in libeden_rt.so libvpl.so libbauthserver.so libbauthtzcommon.so; do
        if [ -e "/vendor/lib64/$lib" ]; then
            say "lib ok: $lib"
        else
            warn "lib missing: $lib"
        fi
    done
}

# ---------------------------------------------------------------------- main
if [ "$(prop_get ro.product.device)" != "x1s" ]; then
    warn "device is '$(prop_get ro.product.device)', not x1s; nothing done"
    exit 0
fi

# Wait for the property, in case init starts us early.
i=0
while [ "$(prop_get sys.boot_completed)" != "1" ] && [ "$i" -lt 60 ]; do
    sleep 2
    i=$((i + 1))
done

say "start: $(prop_get ro.build.display.id) on $(prop_get ro.product.device)"
mount_efs
prepare_data
set_props
write_tsp
start_hal
check_libs
say "done"
exit 0
