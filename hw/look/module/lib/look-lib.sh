#!/system/bin/sh
# look-lib.sh - shared helpers of the OriginOS 7 look pack (plan B).
#
# Sourced by service.sh, uninstall.sh and lib/device-apply.sh. POSIX sh only:
# Magisk runs these files with busybox ash in standalone mode, and the same
# files run under dash on the build host in selftest.sh. No bash arrays, no
# ANSI-C quoting, no `local`.
#
# Every path that a test needs to move is taken from an environment variable:
#   LOOK_MODDIR        module root (default: ../ from this file)
#   LOOK_STATE         where the backup of what we replace lives
#   LOOK_SDCARD        our own folder on shared storage
#   LOOK_SDCARD_BASE   the root of shared storage (for Ringtones, ...)
# On the phone the defaults are the ones Magisk uses.

LOOK_STATE=${LOOK_STATE:-/data/adb/modules/originos7_look/state}
LOOK_SDCARD=${LOOK_SDCARD:-/sdcard/OriginOS7-look}
LOOK_SDCARD_BASE=${LOOK_SDCARD_BASE:-/sdcard}

# The launcher this pack installs and sets as Home. One line to change for
# another launcher.
LOOK_HOME_PACKAGE=${LOOK_HOME_PACKAGE:-app.lawnchair}
LOOK_HOME_ACTIVITY=${LOOK_HOME_ACTIVITY:-app.lawnchair/.LawnchairLauncher}

# Android 13 (API 33) to the first API after Android 17 (API 37). A base
# outside that range is refused before anything is written.
LOOK_SDK_MIN=${LOOK_SDK_MIN:-33}
LOOK_SDK_MAX=${LOOK_SDK_MAX:-40}

look_log() {
    printf '%s\n' "$*"
    if [ -n "${LOOK_STATE:-}" ] && [ -d "$LOOK_STATE" ]; then
        printf '%s %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*" >> "$LOOK_STATE/look.log" 2>/dev/null
    fi
    if command -v log >/dev/null 2>&1; then
        log -t OriginOS7Look "$*" >/dev/null 2>&1
    fi
}

look_warn() {
    printf 'warning: %s\n' "$*"
    if [ -d "${LOOK_STATE:-/nonexistent}" ]; then
        printf '%s warning: %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*" >> "$LOOK_STATE/look.log" 2>/dev/null
    fi
}

look_die() {
    printf 'error: %s\n' "$*" >&2
    if [ -d "${LOOK_STATE:-/nonexistent}" ]; then
        printf '%s error: %s\n' "$(date '+%Y-%m-%d %H:%M:%S')" "$*" >> "$LOOK_STATE/look.log" 2>/dev/null
    fi
    return 1
}

look_state_init() {
    mkdir -p "$LOOK_STATE" || { printf 'error: cannot create %s\n' "$LOOK_STATE" >&2; return 1; }
}

look_prop() {
    getprop "$1" 2>/dev/null | tr -d '\r'
}

# ----------------------------------------------------------------- 1. checks
# Read-only. Prints what it found. Returns 1, with the reason, when this base
# is not one this pack may touch.
look_check_base() {
    model=$(look_prop ro.boot.em.model)
    [ -n "$model" ] || model=$(look_prop ro.product.model)
    device=$(look_prop ro.product.device)
    [ -n "$device" ] || device=$(look_prop ro.build.product)
    sdk=$(look_prop ro.build.version.sdk)
    release=$(look_prop ro.build.version.release)
    vivo=$(look_prop ro.vivo.os.version)
    blur=$(look_prop ro.surface_flinger.supports_background_blur)
    rom=$(look_prop ro.build.display.id)

    look_log "base: model ${model:-unknown}, device ${device:-unknown}"
    look_log "base: Android ${release:-?} (API ${sdk:-?}), build ${rom:-unknown}"
    look_log "base: blur prop ro.surface_flinger.supports_background_blur=${blur:-unset}"

    case "$model" in
        SM-G980F|SM-G981B) ;;
        *) look_die "this pack is for SM-G980F / SM-G981B, found '${model:-unknown}'. Nothing was changed."; return 1 ;;
    esac
    case "$device" in
        x1s) ;;
        *) look_die "this pack is for x1s, found '${device:-unknown}'. Nothing was changed."; return 1 ;;
    esac
    case "$sdk" in
        ''|*[!0-9]*) look_die "no numeric ro.build.version.sdk ('${sdk:-empty}'). Nothing was changed."; return 1 ;;
    esac
    if [ "$sdk" -lt "$LOOK_SDK_MIN" ] || [ "$sdk" -gt "$LOOK_SDK_MAX" ]; then
        look_die "Android API $sdk is outside $LOOK_SDK_MIN..$LOOK_SDK_MAX. This pack targets an AOSP base from Android 13 to Android 17. Nothing was changed."
        return 1
    fi
    if [ -n "$vivo" ]; then
        look_die "this is the vivo system (ro.vivo.os.version=$vivo). Plan B is for an AOSP base and is not needed here. Nothing was changed."
        return 1
    fi
    look_log "base: accepted (AOSP base, no ro.vivo.os.version)"
    return 0
}

# ---------------------------------------------------------------- 2. settings
# settings.tsv: scope<TAB>key<TAB>value<TAB>note
# The value found before the first write is saved once, so a later revert puts
# the base back exactly as it was.
look_settings_apply() {
    tsv=$1
    [ -f "$tsv" ] || { look_die "missing settings list: $tsv"; return 1; }
    look_state_init || return 1
    tab=$(printf '\t')
    applied=0
    failed=0
    while IFS="$tab" read -r scope key value note; do
        case "${scope:-}" in ''|'#'*) continue ;; esac
        [ -n "${key:-}" ] || continue
        if ! look_old_has "$scope" "$key"; then
            old=$(settings get "$scope" "$key" 2>/dev/null | tr -d '\r')
            case "${old:-null}" in
                ''|null) old=null ;;
            esac
            printf '%s\t%s\t%s\n' "$scope" "$key" "$old" >> "$LOOK_STATE/settings.old"
        fi
        settings put "$scope" "$key" "$value" >/dev/null 2>&1
        now=$(settings get "$scope" "$key" 2>/dev/null | tr -d '\r')
        if [ "$now" = "$value" ]; then
            look_log "  settings: $scope/$key = $now"
            applied=$((applied + 1))
        else
            look_warn "settings: wrote '$value' into $scope/$key, the base reads back '$now'"
            failed=$((failed + 1))
        fi
    done < "$tsv"
    look_log "settings: $applied applied, $failed refused by the base"
    return 0
}

look_old_has() {
    [ -f "$LOOK_STATE/settings.old" ] || return 1
    tab=$(printf '\t')
    while IFS="$tab" read -r s k o; do
        [ "${s:-}" = "$1" ] && [ "${k:-}" = "$2" ] && return 0
    done < "$LOOK_STATE/settings.old"
    return 1
}

look_settings_revert() {
    f=$LOOK_STATE/settings.old
    [ -s "$f" ] || { look_log "settings: nothing saved, nothing to put back"; return 0; }
    tab=$(printf '\t')
    cp -f "$f" "$f.tmp" 2>/dev/null || cp "$f" "$f.tmp"
    while IFS="$tab" read -r scope key old; do
        case "${scope:-}" in ''|'#'*) continue ;; esac
        [ -n "${key:-}" ] || continue
        if [ "$old" = null ]; then
            settings delete "$scope" "$key" >/dev/null 2>&1
        else
            settings put "$scope" "$key" "$old" >/dev/null 2>&1
        fi
        now=$(settings get "$scope" "$key" 2>/dev/null | tr -d '\r')
        look_log "  settings: $scope/$key back to $now"
    done < "$f.tmp"
    rm -f "$f" "$f.tmp"
    return 0
}

# ------------------------------------------------------------------- 3. apps
# apks.tsv: file name without .apk<TAB>package name.
# A package that was already there is left alone and not removed on revert.
look_apps_install() {
    dir=$1
    [ -d "$dir" ] || { look_warn "no apk folder: $dir"; return 0; }
    found=0
    for apk in "$dir"/*.apk; do
        [ -f "$apk" ] || continue
        found=1
        base=${apk##*/}
        base=${base%.apk}
        pkg=$(look_pkg_for "$dir/apks.tsv" "$base")
        if [ -z "$pkg" ]; then
            look_warn "no package name for $base in apks.tsv"
            continue
        fi
        if pm list packages "$pkg" 2>/dev/null | grep -q "^package:$pkg$"; then
            printf '%s\n' "$pkg" >> "$LOOK_STATE/apps.preexisting"
            look_log "  app: $pkg was already installed, left alone"
            continue
        fi
        out=$(pm install -r -g --user 0 "$apk" 2>&1)
        case "$out" in
            *Success*)
                printf '%s\n' "$pkg" >> "$LOOK_STATE/apps.installed"
                look_log "  app: installed $pkg"
                ;;
            *)
                look_warn "app: install failed for $pkg: $out"
                ;;
        esac
    done
    [ "$found" = 1 ] || look_warn "no APK in $dir"
    return 0
}

look_pkg_for() {
    tsv=$1
    key=$2
    [ -f "$tsv" ] || return 1
    tab=$(printf '\t')
    while IFS="$tab" read -r name pkg rest; do
        case "${name:-}" in ''|'#'*) continue ;; esac
        [ "$name" = "$key" ] && { printf '%s' "$pkg"; return 0; }
    done < "$tsv"
    return 1
}

look_apps_remove() {
    f=$LOOK_STATE/apps.installed
    [ -s "$f" ] || { look_log "apps: none installed by this pack"; return 0; }
    cp -f "$f" "$f.tmp" 2>/dev/null || cp "$f" "$f.tmp"
    while IFS= read -r pkg; do
        [ -n "$pkg" ] || continue
        pm uninstall --user 0 "$pkg" >/dev/null 2>&1
        look_log "  app: removed $pkg"
    done < "$f.tmp"
    rm -f "$f" "$f.tmp"
    return 0
}

# ------------------------------------------------------------------- 4. home
look_home_current() {
    cmd package resolve-activity --brief -a android.intent.action.MAIN \
        -c android.intent.category.HOME 2>/dev/null | tr -d '\r' | tail -n 1
}

look_home_component() {
    pkg=$1
    hit=$(cmd package query-activities --brief -a android.intent.action.MAIN \
        -c android.intent.category.HOME 2>/dev/null | tr -d '\r' | grep "^$pkg/" | head -n 1)
    if [ -z "$hit" ]; then hit="$LOOK_HOME_ACTIVITY"; fi
    printf '%s' "$hit"
}

look_home_save() {
    f=$LOOK_STATE/home.before
    [ -s "$f" ] && return 0
    cur=$(look_home_current)
    case "$cur" in
        */*) printf '%s\n' "$cur" > "$f"; look_log "home: saved '$cur' before the change" ;;
        *) look_warn "home: cannot read the current home activity ('$cur'), no backup" ;;
    esac
}

look_home_set() {
    pkg=$1
    look_state_init || return 1
    look_home_save
    comp=$(look_home_component "$pkg")
    if cmd package set-home-activity "$comp" >/dev/null 2>&1; then
        look_log "home: $comp"
        printf '%s\n' "$comp" > "$LOOK_STATE/home.ours"
        return 0
    fi
    look_warn "home: the base refused set-home-activity $comp; choose the launcher by hand (Settings > Apps > Default apps > Home)"
    return 1
}

look_home_restore() {
    f=$LOOK_STATE/home.before
    ours=$LOOK_STATE/home.ours
    if [ -s "$f" ]; then
        cur=$(cat "$f")
        case "$cur" in
            */*) cmd package set-home-activity "$cur" >/dev/null 2>&1 \
                     && look_log "home: back to $cur" ;;
        esac
    elif [ -s "$ours" ]; then
        look_warn "home: no saved home activity; set the default launcher by hand"
    fi
    rm -f "$ours"
    return 0
}

# ------------------------------------------------------------------ 5. files
# Only files this pack created are recorded, so a revert never deletes a file
# that was already there. Nothing outside LOOK_SDCARD and LOOK_SDCARD_BASE is
# ever removed.
# The names start with an underscore on purpose: sh has no local variables,
# so a plain `src` here would overwrite the caller's `src` and the next loop of
# look_files_place would look in a file instead of a folder.
look_copy() {
    _src=$1
    _dest=$2
    [ -f "$_src" ] || return 0
    _target=$_dest/${_src##*/}
    if [ -e "$_target" ]; then
        look_warn "kept the existing $_target"
        return 0
    fi
    mkdir -p "$_dest" || { look_warn "cannot create $_dest"; return 1; }
    cp -f "$_src" "$_target" || { look_warn "copy failed: $_target"; return 1; }
    printf '%s\n' "$_target" >> "$LOOK_STATE/files.placed"
    look_log "  file: $_target"
    return 0
}

look_files_place() {
    src=$1
    [ -d "$src" ] || { look_warn "no files folder: $src"; return 0; }
    look_state_init || return 1
    mkdir -p "$LOOK_SDCARD" || { look_die "cannot create $LOOK_SDCARD"; return 1; }

    for f in "$src"/wallpapers/*; do
        [ -f "$f" ] && look_copy "$f" "$LOOK_SDCARD/wallpapers"
    done
    for f in "$src"/fonts/*; do
        [ -f "$f" ] && look_copy "$f" "$LOOK_SDCARD/fonts"
    done
    for f in "$src"/sounds/*; do
        [ -f "$f" ] || continue
        look_copy "$f" "$LOOK_SDCARD/sounds"
        case "${f##*/}" in
            *ring*)  look_copy "$f" "$LOOK_SDCARD_BASE/Ringtones" ;;
            *alarm*) look_copy "$f" "$LOOK_SDCARD_BASE/Alarms" ;;
            *)       look_copy "$f" "$LOOK_SDCARD_BASE/Notifications" ;;
        esac
    done
    return 0
}

look_files_remove() {
    f=$LOOK_STATE/files.placed
    [ -s "$f" ] || { look_log "files: none placed by this pack"; return 0; }
    cp -f "$f" "$f.tmp" 2>/dev/null || cp "$f" "$f.tmp"
    while IFS= read -r p; do
        [ -n "$p" ] || continue
        case "$p" in
            "$LOOK_SDCARD"/*|"$LOOK_SDCARD_BASE"/*)
                if [ -f "$p" ]; then
                    rm -f "$p" && look_log "  file: removed $p"
                fi
                ;;
            *)
                look_warn "files: not removing $p (outside the two known folders)"
                ;;
        esac
    done < "$f.tmp"
    rm -f "$f" "$f.tmp"
    # Its folders go only when they are empty.
    rmdir "$LOOK_SDCARD/wallpapers" "$LOOK_SDCARD/fonts" "$LOOK_SDCARD/sounds" \
          "$LOOK_SDCARD" 2>/dev/null
    return 0
}

# ------------------------------------------------------------- 6. read-back
# A short summary after apply and after revert. Read-only.
look_report() {
    look_log "report: model $(look_prop ro.boot.em.model), API $(look_prop ro.build.version.sdk)"
    look_log "report: home $(look_home_current)"
    for pkg in app.lawnchair; do
        if pm list packages "$pkg" 2>/dev/null | grep -q "^package:$pkg$"; then
            look_log "report: $pkg installed"
        else
            look_log "report: $pkg not installed"
        fi
    done
    for k in window_animation_scale transition_animation_scale animator_duration_scale; do
        look_log "report: global/$k = $(settings get global "$k" 2>/dev/null | tr -d '\r')"
    done
    look_log "report: blur prop = $(look_prop ro.surface_flinger.supports_background_blur)"
    return 0
}
