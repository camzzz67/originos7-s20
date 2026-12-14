#!/system/bin/sh
MODDIR=${0%/*}

# Wait until system is booted
while [ "$(getprop sys.boot_completed)" != "1" ]; do
    sleep 2
done

# 1. Navigation Bar & Gestures Force
cmd overlay fabricate --target android --name S20NavFix android:bool/config_showNavigationBar 0x12 0x1 2>/dev/null
cmd overlay enable com.android.shell:S20NavFix 2>/dev/null

settings put secure navigation_mode 2 2>/dev/null
settings put secure oplus_customize_navigation_bar_type 2 2>/dev/null
settings put system oplus_customize_navigation_bar_type 2 2>/dev/null
settings put secure hide_navigation_bar_enable 0 2>/dev/null
settings put system hide_navigation_bar_enable 0 2>/dev/null
settings put secure oplus_customize_gesture_side_slip 1 2>/dev/null
settings put system oplus_customize_gesture_side_slip 1 2>/dev/null
settings put secure oplus_customize_gesture_bar_enable 1 2>/dev/null
settings put system oplus_customize_gesture_bar_enable 1 2>/dev/null
settings put secure oplus_customize_gesture_slide_up_app_mode 1 2>/dev/null
settings put secure oplus_customize_both_sides_enable 1 2>/dev/null
settings put system oplus_customize_both_sides_enable 1 2>/dev/null
settings put secure nav_bar_kids_mode 0 2>/dev/null

# 2. Touchscreen & Fingerprint Wakeup
echo "fix_active_mode,1" > /sys/class/sec/tsp/cmd 2>/dev/null
echo "aot_enable,1" > /sys/class/sec/tsp/cmd 2>/dev/null
echo "aod_enable,1" > /sys/class/sec/tsp/cmd 2>/dev/null
echo "spay_enable,1" > /sys/class/sec/tsp/cmd 2>/dev/null
echo "fod_enable,1" > /sys/class/sec/tsp/cmd 2>/dev/null

# Ensure sec_efs is mounted for ultrasonic calibration
if [ ! -d /efs ]; then
    mkdir -p /efs 2>/dev/null
fi
if ! mountpoint -q /efs; then
    mount -o rw /dev/block/by-name/sec_efs /efs 2>/dev/null
fi
mkdir -p /data/vendor/biometrics/fp/User_0 /data/vendor/biometrics/meta 2>/dev/null
if [ -f /efs/biometrics/meta/sensor_id ] && [ ! -f /data/vendor/biometrics/meta/sensor_id ]; then
    cp -a /efs/biometrics/meta/sensor_id /data/vendor/biometrics/meta/ 2>/dev/null
fi
chown -R system:system /data/vendor/biometrics /efs/biometrics 2>/dev/null
chmod -R 770 /data/vendor/biometrics /efs/biometrics 2>/dev/null

# Start Samsung Fingerprint Daemon if stopped
if ! pgrep -f fingerprint-service.samsung > /dev/null; then
    nohup /vendor/bin/hw/android.hardware.biometrics.fingerprint-service.samsung > /dev/null 2>&1 &
fi
