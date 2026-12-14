#!/system/bin/sh
# uninstall.sh - Magisk runs this file as root before it deletes the module.
#
# It puts back the settings, the default launcher and the files that
# device-apply.sh changed or added, then removes the launcher this pack
# installed. The state folder is deleted by Magisk with the rest of the module.

MODDIR=${0%/*}
. "$MODDIR/lib/look-lib.sh"

LOOK_MODDIR=$MODDIR sh "$MODDIR/lib/device-revert.sh"
exit 0
