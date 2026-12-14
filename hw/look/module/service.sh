#!/system/bin/sh
# service.sh - Magisk late_start service of the OriginOS 7 look pack.
#
# Magisk runs this file as root after every boot, before the screen is usable
# for most users. The work is done once the system says the boot is complete.
#
# This module mounts nothing: there is no system/ folder, so no file of the
# base is replaced and no SELinux label can be lost. Everything it does is
# reversible by opening the Magisk app and removing the module, which runs
# uninstall.sh.

MODDIR=${0%/*}
. "$MODDIR/lib/look-lib.sh"

look_state_init

# Wait for the boot to finish, at most about 3 minutes. pm, cmd and settings
# are not usable before that.
i=0
while [ "$(getprop sys.boot_completed 2>/dev/null | tr -d '\r')" != "1" ]; do
    [ "$i" -ge 90 ] && { look_warn "service: the boot did not complete, nothing applied"; exit 0; }
    i=$((i + 1))
    sleep 2
done

LOOK_MODDIR=$MODDIR sh "$MODDIR/lib/device-apply.sh" || {
    look_warn "service: apply stopped; see $LOOK_STATE/look.log"
}

# A base outside the supported range disables the module instead of trying
# again on every boot. Remove the file and reboot after a ROM update.
if [ -f "$LOOK_STATE/refused" ]; then
    : > "$MODDIR/disable"
    look_log "service: module disabled for this base; delete disable in the module folder after a ROM update"
fi

exit 0
