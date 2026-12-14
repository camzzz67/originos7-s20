#!/system/bin/sh
# S20 Ultra Ultimate System-Level Init Service (ColorOS 16)
# Ported & Customized by @sushnac

# 1. Vendor & System Overlays Mounts
if [ -d /system/etc/s20_fixes ]; then
    mount -o bind /system/etc/s20_fixes/sec_touchscreen.kl /vendor/usr/keylayout/sec_touchscreen.kl 2>/dev/null
    mount -o bind /system/etc/s20_fixes/gpio_keys.kl /vendor/usr/keylayout/gpio_keys.kl 2>/dev/null
    mount -o bind /system/etc/s20_fixes/powerhint.json /vendor/etc/powerhint.json 2>/dev/null
    mount -o bind /system/etc/s20_fixes/android.hardware.biometrics.fingerprint-service.samsung /vendor/bin/hw/android.hardware.biometrics.fingerprint-service.samsung 2>/dev/null
    mount -o bind /system/etc/s20_fixes/libeden_rt.so /vendor/lib64/libeden_rt.so 2>/dev/null
    mount -o bind /system/etc/s20_fixes/libvpl.so /vendor/lib64/libvpl.so 2>/dev/null
    if [ -f /data/adb/s20_fixes/libsn100nfc_nci.so ]; then
        mount -o bind /data/adb/s20_fixes/libsn100nfc_nci.so /system/lib64/libsn100nfc_nci.so 2>/dev/null
    elif [ -f /system/etc/s20_fixes/libsn100nfc_nci.so ]; then
        mount -o bind /system/etc/s20_fixes/libsn100nfc_nci.so /system/lib64/libsn100nfc_nci.so 2>/dev/null
    fi

    # 1.1 Start NFC Mock daemon early
    if [ -f /data/adb/s20_fixes/oplus_mock.jar ]; then
        pkill -f "oplus.nfc.OplusNfcMock" 2>/dev/null
        setsid app_process -Djava.class.path=/data/adb/s20_fixes/oplus_mock.jar /system/bin oplus.nfc.OplusNfcMock >/dev/null 2>&1 &
    elif [ -f /system/etc/s20_fixes/oplus_mock.jar ]; then
        pkill -f "oplus.nfc.OplusNfcMock" 2>/dev/null
        setsid app_process -Djava.class.path=/system/etc/s20_fixes/oplus_mock.jar /system/bin oplus.nfc.OplusNfcMock >/dev/null 2>&1 &
    fi

    mount -o bind /system/etc/s20_fixes/WifiResCommon_Sys.apk /system/product/overlay/WifiResCommon_Sys.apk 2>/dev/null
    mount -o bind /system/etc/s20_fixes/android_framework_res_overlay.display.product.25821.apk /my_product/overlay/android_framework_res_overlay.display.product.25821.apk 2>/dev/null
    mount -o bind /system/etc/s20_fixes/com.oppo.features_allnet_android.xml /my_product/etc/permissions/com.oppo.features_allnet_android.xml 2>/dev/null
    mount -o bind /system/etc/s20_fixes/com.oplus.oplus-feature.xml /my_product/etc/extension/com.oplus.oplus-feature.xml 2>/dev/null
    mount -o bind /system/etc/s20_fixes/config_processor_com.android.settings.xml /my_stock/etc/extension/config_processor_com.android.settings.xml 2>/dev/null
    mount -o bind /system/etc/s20_fixes/config_processor_com.android.settings.xml /my_product/etc/extension/config_processor_com.android.settings.xml 2>/dev/null
    if [ -f /system/etc/s20_fixes/SystemUIFingerprintRes_16_0_HY.apk ]; then
        mount -o bind /system/etc/s20_fixes/SystemUIFingerprintRes_16_0_HY.apk /my_product/overlay/SystemUIFingerprintRes_16_0_HY.apk 2>/dev/null
    fi
fi

# 2. Prevent Fastboot Mode fallback (clear BCB)
dd if=/dev/zero of=/dev/block/by-name/misc bs=2048 count=1 conv=notrunc 2>/dev/null

# 3. Mount EFS for Ultrasonic Fingerprint
if [ ! -d /efs ]; then
    mkdir -p /efs 2>/dev/null
fi
if ! mountpoint -q /efs; then
    mount -o rw /dev/block/by-name/sec_efs /efs 2>/dev/null
fi
mkdir -p /data/vendor/biometrics/fp/User_0 /data/vendor/biometrics/meta 2>/dev/null
if [ -f /sys/class/lcd/panel/cell_id ]; then
    cat /sys/class/lcd/panel/cell_id > /data/vendor/biometrics/meta/cell_id 2>/dev/null
fi
if [ -f /efs/biometrics/meta/sensor_id ] && [ ! -f /data/vendor/biometrics/meta/sensor_id ]; then
    cp -a /efs/biometrics/meta/sensor_id /data/vendor/biometrics/meta/ 2>/dev/null
fi
chown -R system:system /data/vendor/biometrics /efs/biometrics 2>/dev/null
chmod -R 770 /data/vendor/biometrics /efs/biometrics 2>/dev/null

# 4. Stop log flooding
setprop ctl.stop boot_lc_main 2>/dev/null
setprop ctl.stop criticallog 2>/dev/null

# 5. Core properties
RP="/system/bin/resetprop"
[ ! -x "$RP" ] && RP="/data/adb/magisk/magisk resetprop"

$RP ro.product.cpuinfo "Exynos 990 Octa core" 2>/dev/null
$RP ro.product.oplus.cpuinfo "Exynos 990 Octa core" 2>/dev/null
$RP ro.vendor.oplus.market.name "Galaxy S20 Ultra" 2>/dev/null
$RP ro.build.version.oplusrom.display "16.0.4 | @sushnac" 2>/dev/null
$RP ro.soc.model vsoc_arm64 2>/dev/null
# 1. Ultrasonic Fingerprint (Qualcomm 3D Sonic Sensor on S20 Ultra G988B)
$RP persist.vendor.fingerprint.sensor_type ultrasonic 2>/dev/null
$RP qemu.hw.mainkeys 0 2>/dev/null
$RP ro.support.gesture.navigation true 2>/dev/null
$RP ro.oplus.gesture_support true 2>/dev/null
$RP ro.vendor.fingerprint.type udfps 2>/dev/null
$RP ro.vendor.fingerprint.sensor_location "540|1792|113" 2>/dev/null
$RP persist.vendor.fingerprint.optical.iconlocation 811 2>/dev/null
$RP persist.vendor.fingerprint.optical.iconsize 226 2>/dev/null
$RP persist.vendor.fingerprint.optical.iconnumber 1 2>/dev/null
$RP ro.vendor.fingerprint.uses_percentage_samples false 2>/dev/null
$RP sys.gaia.device_has_detect_fingerprint_dev true 2>/dev/null
$RP persist.sys.assert.panic false 2>/dev/null
$RP persist.sys.assert.panic.camera false 2>/dev/null
$RP sys.oplus.minidump off 2>/dev/null
$RP persist.sys.oplus.need_log 0 2>/dev/null
$RP ro.boot.hardware qcom 2>/dev/null
$RP persist.sys.oplus.display.rate.mode 1 2>/dev/null
$RP debug.sf.disable_hwc_overlays 1 2>/dev/null

# Bank App & Security Root Hiding
$RP ro.debuggable 0 2>/dev/null
$RP ro.force.debuggable 0 2>/dev/null
$RP ro.build.type user 2>/dev/null
$RP ro.odm.build.type user 2>/dev/null
$RP ro.vendor.build.type user 2>/dev/null
$RP ro.boot.verifiedbootstate green 2>/dev/null
$RP ro.boot.flash.locked 1 2>/dev/null
$RP ro.boot.vbmeta.device_state locked 2>/dev/null
$RP ro.boot.warranty_bit 0 2>/dev/null
$RP ro.warranty_bit 0 2>/dev/null
rm -f /system/product/bin/su /product/bin/su /system/xbin/su 2>/dev/null
magisk --denylist enable 2>/dev/null
magisk --denylist add kz.kaspi.mobile 2>/dev/null
magisk --denylist add com.android.vending 2>/dev/null
magisk --denylist add com.google.android.gms 2>/dev/null

# 6. Touchscreen & DT2W Daemon
echo "fix_active_mode,1" > /sys/class/sec/tsp/cmd 2>/dev/null
echo "aot_enable,1" > /sys/class/sec/tsp/cmd 2>/dev/null
echo "aod_enable,1" > /sys/class/sec/tsp/cmd 2>/dev/null
echo "singletap_enable,1" > /sys/class/sec/tsp/cmd 2>/dev/null
echo "spay_enable,1" > /sys/class/sec/tsp/cmd 2>/dev/null

pkill -9 -f s20_dt2w 2>/dev/null
if [ -x /system/bin/s20_dt2w ]; then
    nohup /system/bin/s20_dt2w > /dev/null 2>&1 &
fi

# 7. Asynchronous Boot Enforcer (Settings, Fabricated Battery 5000, Fast AOD, Guardian)
(
    while [ "$(getprop sys.boot_completed)" != "1" ]; do
        sleep 2
    done

    # Fabricate Battery 5000 overlay
    # 1. Force Software Navigation Bar & Gestures Overlay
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

    # 2. Ultrasonic Feature Mount
    if [ -f /data/adb/modules/s20u_gestures_fingerprint_fix/system/etc/permissions/com.oplus.software.fp.ultrasonic_support.xml ]; then
        mount -o bind /data/adb/modules/s20u_gestures_fingerprint_fix/system/etc/permissions/com.oplus.software.fp.ultrasonic_support.xml /my_product/etc/permissions/com.oplus.software.fp.ultrasonic_support.xml 2>/dev/null
    fi
    echo "fod_enable,1" > /sys/class/sec/tsp/cmd 2>/dev/null

    cmd overlay fabricate --target com.android.settings --name BatteryFix com.android.settings:string/oplus_capacity_type_mah 0x03 "5000 мА·ч (ТИП)" 2>/dev/null
    cmd overlay enable com.android.shell:BatteryFix 2>/dev/null

    # NFC Auto-enable
    (
        for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do
            if service check vendor.oplus.hardware.nfc.IOplusNfc/default 2>/dev/null | grep -q "found"; then
                sleep 2
                settings put global nfc_on 1 2>/dev/null
                svc nfc enable 2>/dev/null
                break
            fi
            sleep 2
        done
    ) &

    settings put global revise_device_name "Galaxy S20 Ultra" 2>/dev/null
    settings put global device_name "Galaxy S20 Ultra" 2>/dev/null
    settings put secure double_tap_to_wake 1 2>/dev/null
    settings put system double_tap_to_wake 1 2>/dev/null
    settings put secure oplus_customize_gesture_double_touch 1 2>/dev/null
    settings put system oplus_customize_gesture_double_touch 1 2>/dev/null
    settings put secure oplus_customize_gesture_wake_up_arouse 1 2>/dev/null
    settings put system oplus_customize_gesture_wake_up_arouse 1 2>/dev/null
    settings put system double_wake_status 1 2>/dev/null
    settings put secure doze_pulse_on_double_tap 1 2>/dev/null
    settings put system peak_refresh_rate 120.0 2>/dev/null
    settings put system min_refresh_rate 120.0 2>/dev/null

    # Fast AOD & Instant Power Key Wake/Sleep
    settings put system Setting_AodEnable 1 2>/dev/null
    settings put secure doze_always_on 1 2>/dev/null
    settings put system Setting_Aod_ShowWallpaper 1 2>/dev/null
    settings put system doze_to_on_during 0 2>/dev/null
    settings put system on_to_doze_during 0 2>/dev/null
    settings put system panoramic_aod_rate 0 2>/dev/null
    settings put system Setting_doze_without_dim_policy 1 2>/dev/null

    # Remove all artificial software delays on power button
    settings put secure multi_press_timeout 0 2>/dev/null
    settings put system multi_press_timeout 0 2>/dev/null
    settings put global multi_press_timeout 0 2>/dev/null
    settings put secure emergency_gesture_enabled 0 2>/dev/null
    settings put secure emergency_gesture_power_button_cooldown_period_ms 0 2>/dev/null
    settings put global emergency_gesture_power_button_cooldown_period_ms 0 2>/dev/null
    settings put secure double_tap_power_button_gesture_enabled 0 2>/dev/null
    settings put secure camera_double_tap_power_gesture_disabled 1 2>/dev/null
    settings put secure power_button_double_press_action 0 2>/dev/null
    settings put global power_button_double_press_action 0 2>/dev/null
    settings put secure power_button_long_press 0 2>/dev/null
    settings put secure power_button_instantly_locks 1 2>/dev/null

    # Status Bar Battery Percentage
    settings put system status_bar_show_battery_percent 1 2>/dev/null
    settings put system show_battery_percentage 1 2>/dev/null
    settings put secure show_battery_percentage 1 2>/dev/null
    settings put global show_battery_percentage 1 2>/dev/null
    settings put system display_battery_percentage 1 2>/dev/null

    # Ensure Athena and Games are enabled
    pm enable com.oplus.athena 2>/dev/null
    pm enable com.oplus.games 2>/dev/null
    pm enable com.nearme.gamecenter 2>/dev/null

    # Chrome, Network Freedom & Latency Optimizer
    echo "chrome --single-process --no-sandbox" > /data/local/tmp/chrome-command-line 2>/dev/null
    chmod 777 /data/local/tmp/chrome-command-line 2>/dev/null

    settings put global captive_portal_mode 0 2>/dev/null
    settings put global captive_portal_detection_enabled 0 2>/dev/null
    settings put global captive_portal_use_https 1 2>/dev/null
    settings put global captive_portal_https_url "https://www.google.com/generate_204" 2>/dev/null
    settings put global captive_portal_http_url "http://connectivitycheck.gstatic.com/generate_204" 2>/dev/null
    settings put global captive_portal_fallback_url "http://www.google.com/gen_204" 2>/dev/null
    settings put global captive_portal_other_fallback_urls "https://cp.cloudflare.com/generate_204,https://www.qualcomm.cn/generate_204" 2>/dev/null

    settings put global private_dns_mode "off" 2>/dev/null
    setprop net.dns1 8.8.8.8 2>/dev/null
    setprop net.dns2 1.1.1.1 2>/dev/null
    setprop net.dns3 8.8.4.4 2>/dev/null
    setprop net.dns4 1.0.0.1 2>/dev/null

    setprop persist.sys.ocloud.url "" 2>/dev/null
    setprop persist.sys.oplus.httpdns false 2>/dev/null
    setprop persist.sys.oplus.httpdns.enable false 2>/dev/null
    $RP persist.sys.ocloud.url "" 2>/dev/null
    $RP persist.sys.oplus.httpdns false 2>/dev/null

    settings put global oplus_customize_network_traffic_control 0 2>/dev/null
    settings put global network_traffic_control_state 0 2>/dev/null
    settings put system oplus_firewall_rule 0 2>/dev/null
    settings put global deepsleep_network_disable_state 0 2>/dev/null
    settings put global data_saver_mode 0 2>/dev/null
    settings put global mobile_data_always_on 1 2>/dev/null
    settings put global oplus_network_evaluating_enable 0 2>/dev/null
    settings put global wifi_cellular_data_fallback 1 2>/dev/null
    settings put global network_scoring_ui_enabled 0 2>/dev/null
    settings put global network_recommendations_enabled 0 2>/dev/null

    cmd netpolicy set restrict-background false 2>/dev/null
    device_config put connectivity data_stall_evaluation_type 0 2>/dev/null
    device_config put connectivity data_stall_consecutive_dns_timeout_threshold 15 2>/dev/null

    for pkg in com.google.android.gms com.android.vending com.google.android.gsf com.google.android.googlequicksearchbox com.google.android.youtube kz.kaspi.mobile; do
        dumpsys deviceidle whitelist +$pkg 2>/dev/null
        UID=$(pm list packages -U $pkg 2>/dev/null | grep $pkg | head -n 1 | sed -n 's/.*uid:\([0-9]*\).*/\1/p')
        if [ -n "$UID" ]; then
            cmd netpolicy add restrict-background-whitelist $UID 2>/dev/null
            cmd netpolicy add app-idle-whitelist $UID 2>/dev/null
            cmd netpolicy remove restrict-background-blacklist $UID 2>/dev/null
        fi
    done

    # Gallery / Photo Editor Fix
    appops set com.coloros.gallery3d MANAGE_EXTERNAL_STORAGE allow 2>/dev/null
    appops set com.coloros.gallery3d LEGACY_STORAGE allow 2>/dev/null
    appops set com.coloros.gallery3d NO_ISOLATED_STORAGE allow 2>/dev/null
    mkdir -p /data/media/0/Android/data/com.coloros.gallery3d/cache/edit 2>/dev/null
    GALLERY_UID=$(pm list packages -U com.coloros.gallery3d 2>/dev/null | grep com.coloros.gallery3d | head -n 1 | sed -n 's/.*uid:\([0-9]*\).*/\1/p')
    if [ -n "$GALLERY_UID" ]; then
        chown -R ${GALLERY_UID}:1078 /data/media/0/Android/data/com.coloros.gallery3d/cache 2>/dev/null
    fi
    chmod -R 770 /data/media/0/Android/data/com.coloros.gallery3d/cache 2>/dev/null

    # Camera Aux Lenses & Auto-Configuration Seed
    setprop vendor.camera.aux.packagelist "android,com.oneplus.camera,com.oppo.camera,com.oplus.engineercamera,com.oplus.camera,com.samsung.android.scan3d,com.google.android.GoogleCamera,net.sourceforge.opencamera" 2>/dev/null
    setprop persist.vendor.camera.privapp.list "com.oneplus.camera,com.oppo.camera,com.oplus.engineercamera,com.oplus.camera,com.samsung.android.scan3d,com.google.android.GoogleCamera" 2>/dev/null
    setprop persist.camera.privapp.list "com.samsung.android.scan3d,com.google.android.GoogleCamera" 2>/dev/null

    # Auto-seed working camera preferences if wiped or missing
    if [ -d /data/data/com.samsung.android.scan3d ] && [ ! -s /data/data/com.samsung.android.scan3d/shared_prefs/com.samsung.android.scan3d_preferences.xml ]; then
        mkdir -p /data/data/com.samsung.android.scan3d/shared_prefs 2>/dev/null
        PREF_SRC=""
        if [ -f /system/etc/s20_fixes/lmc_working_prefs.xml ]; then
            PREF_SRC="/system/etc/s20_fixes/lmc_working_prefs.xml"
        elif [ -f /data/adb/s20_fixes/lmc_working_prefs.xml ]; then
            PREF_SRC="/data/adb/s20_fixes/lmc_working_prefs.xml"
        fi
        if [ -n "$PREF_SRC" ]; then
            cp "$PREF_SRC" /data/data/com.samsung.android.scan3d/shared_prefs/com.samsung.android.scan3d_preferences.xml 2>/dev/null
            SCAN_UID=$(pm list packages -U com.samsung.android.scan3d 2>/dev/null | grep com.samsung.android.scan3d | head -n 1 | sed -n 's/.*uid:\([0-9]*\).*/\1/p')
            if [ -n "$SCAN_UID" ]; then
                chown -R ${SCAN_UID}:${SCAN_UID} /data/data/com.samsung.android.scan3d/shared_prefs 2>/dev/null
            fi
            chmod 660 /data/data/com.samsung.android.scan3d/shared_prefs/com.samsung.android.scan3d_preferences.xml 2>/dev/null
        fi
    fi

    # Pre-seed LMC 8.4 Configs to storage
    mkdir -p /sdcard/LMC8.4 /data/media/0/LMC8.4 2>/dev/null
    if [ -f /system/etc/s20_fixes/lmc_s20_stable.xml ]; then
        cp /system/etc/s20_fixes/lmc_s20_stable.xml /sdcard/LMC8.4/ 2>/dev/null
        cp /system/etc/s20_fixes/lmc_s20_stable.xml /data/media/0/LMC8.4/ 2>/dev/null
    fi

    # Self-healing Magisk service script
    if [ -d /data/adb/service.d ] && [ ! -f /data/adb/service.d/00_s20_fixes.sh ]; then
        cp /system/bin/s20_init.sh /data/adb/service.d/00_s20_fixes.sh 2>/dev/null
        chmod 755 /data/adb/service.d/00_s20_fixes.sh 2>/dev/null
    fi

    # Guardian loop for DT2W & Camera & Fingerprint & NFC Mock
    while true; do
        if ! pgrep s20_dt2w > /dev/null; then
            echo aot_enable,1 > /sys/class/sec/tsp/cmd 2>/dev/null
            echo aod_enable,1 > /sys/class/sec/tsp/cmd 2>/dev/null
            echo singletap_enable,1 > /sys/class/sec/tsp/cmd 2>/dev/null
            echo spay_enable,1 > /sys/class/sec/tsp/cmd 2>/dev/null
            nohup /system/bin/s20_dt2w > /dev/null 2>&1 &
        fi
        if ! pgrep -f fingerprint-service.samsung > /dev/null; then
            nohup /vendor/bin/hw/android.hardware.biometrics.fingerprint-service.samsung > /dev/null 2>&1 &
        fi
        if ! pgrep -f "oplus.nfc.OplusNfcMock" > /dev/null; then
            if [ -f /system/etc/s20_fixes/oplus_mock.jar ]; then
                nohup app_process -Djava.class.path=/system/etc/s20_fixes/oplus_mock.jar /system/bin oplus.nfc.OplusNfcMock >/dev/null 2>&1 &
            elif [ -f /data/adb/s20_fixes/oplus_mock.jar ]; then
                nohup app_process -Djava.class.path=/data/adb/s20_fixes/oplus_mock.jar /system/bin oplus.nfc.OplusNfcMock >/dev/null 2>&1 &
            fi
        fi
        if pidof cameraserver >/dev/null; then
            cmd media.camera set-watchdog 0 2>/dev/null
        fi
        sleep 15
    done
) &
