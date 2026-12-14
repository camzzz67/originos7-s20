#!/system/bin/sh
# device-revert.sh - undo everything device-apply.sh did.
#
# Order matters: the default home goes back to the base launcher before the
# launcher of this pack is uninstalled, otherwise the home screen has no owner
# for a moment.
#
# Only what this pack created is removed. A package that was already installed
# is kept, a file that was already there is kept.

set -u
LOOK_MODDIR=${LOOK_MODDIR:-$(cd "$(dirname "$0")/.." && pwd)}
. "$LOOK_MODDIR/lib/look-lib.sh"

look_log "revert: start"
look_settings_revert
look_files_remove
look_home_restore
look_apps_remove
look_report
look_log "revert: done"
exit 0
