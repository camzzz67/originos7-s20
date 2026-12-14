#!/system/bin/sh
MODDIR=${0%/*}

# Core prop overrides via resetprop
RP="/system/bin/resetprop"
[ ! -x "$RP" ] && RP="/data/adb/magisk/magisk resetprop"

# 1. Force Software Navigation Bar & Gestures
$RP qemu.hw.mainkeys 0 2>/dev/null
$RP ro.support.gesture.navigation true 2>/dev/null
$RP ro.oplus.gesture_support true 2>/dev/null

# 2. Ultrasonic Qualcomm 3D Sonic Sensor on S20 Ultra (G988B)
$RP persist.vendor.fingerprint.sensor_type ultrasonic 2>/dev/null
$RP ro.vendor.fingerprint.type udfps 2>/dev/null
$RP ro.vendor.fingerprint.sensor_location "540|1792|113" 2>/dev/null
$RP persist.vendor.fingerprint.optical.iconlocation 811 2>/dev/null
$RP persist.vendor.fingerprint.optical.iconsize 226 2>/dev/null
$RP persist.vendor.fingerprint.optical.iconnumber 1 2>/dev/null
$RP sys.gaia.device_has_detect_fingerprint_dev true 2>/dev/null
