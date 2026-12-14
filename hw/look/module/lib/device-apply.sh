#!/system/bin/sh
# device-apply.sh - put the OriginOS 7 look on an AOSP base.
#
# Runs on the phone: from service.sh of the Magisk module, or from the host
# wrapper hw/look/profile/look-profile.sh (which pushes this file next to the
# payload and calls it with LOOK_STATE on shared storage).
#
# Order: checks first, then apps, then the default home, then files, then
# settings. Nothing is written before the checks pass. A second run is safe:
# the saved values are not overwritten and a file that already exists is kept.

set -u
LOOK_MODDIR=${LOOK_MODDIR:-$(cd "$(dirname "$0")/.." && pwd)}
. "$LOOK_MODDIR/lib/look-lib.sh"

look_state_init || exit 1
look_log "apply: start (module $LOOK_MODDIR)"

look_check_base || {
    printf 'refused\n' > "$LOOK_STATE/refused"
    look_log "apply: refused, nothing was changed"
    exit 1
}

look_apps_install "$LOOK_MODDIR/apk"
look_home_set "$LOOK_HOME_PACKAGE"
look_files_place "$LOOK_MODDIR/files"
look_settings_apply "$LOOK_MODDIR/lib/settings.tsv"

look_report
look_log "apply: done"
exit 0
