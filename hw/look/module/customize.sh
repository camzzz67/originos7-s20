#!/system/bin/sh
# customize.sh - Magisk calls this file once, at install time, before the
# module is enabled. Magisk sets MODPATH, API and ARCH.
#
# This is where the Android version is checked. The files are already
# unpacked in $MODPATH at this point, but nothing on the phone has been
# changed yet: the module does its work in service.sh, after a boot.

set -u

refuse() {
    ui_print "! $1"
    abort "! Nothing was changed. Remove the zip."
}

ui_print "OriginOS 7 look pack - plan B for an AOSP base"
ui_print "model $(getprop ro.boot.em.model 2>/dev/null | tr -d '\r'), device $(getprop ro.product.device 2>/dev/null | tr -d '\r')"
ui_print "Android API ${API:-unknown}, arch ${ARCH:-unknown}"

case "$ARCH" in
    arm64|arm) ;;
    *) refuse "this module is for arm64 phones, not ${ARCH:-unknown}" ;;
esac

case "$(getprop ro.boot.em.model 2>/dev/null | tr -d '\r')" in
    SM-G980F|SM-G981B) ;;
    *) refuse "this module is for the Galaxy S20 SM-G980F / SM-G981B" ;;
esac

case "$(getprop ro.product.device 2>/dev/null | tr -d '\r')" in
    x1s) ;;
    *) refuse "this module is for the device code x1s" ;;
esac

case "${API:-}" in
    ''|*[!0-9]*) refuse "no numeric API level from Magisk" ;;
esac
if [ "$API" -lt 33 ] || [ "$API" -gt 40 ]; then
    refuse "Android API $API is outside 33..40 (Android 13 to Android 17)"
fi

vivo=$(getprop ro.vivo.os.version 2>/dev/null | tr -d '\r')
if [ -n "$vivo" ]; then
    refuse "this is the vivo system (ro.vivo.os.version=$vivo). Plan B is for an AOSP base and is not needed here"
fi

ui_print "- base: an AOSP build of Android $API, no vivo framework"
ui_print "- this module mounts no system file: nothing of the base is replaced"
ui_print "- it installs the launcher, places the look files on shared storage and sets the profile"
ui_print "- remove it in the Magisk app to undo all of it, then reboot"
ui_print "- log after the next boot: /data/adb/modules/originos7_look/state/look.log"
exit 0
