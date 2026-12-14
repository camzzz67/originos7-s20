#!/usr/bin/env bash
# apply-look.sh - apply the proved OriginOS 7 look keys to an extracted system tree.
#
# It works offline, on a directory that holds an extracted vivo system tree:
#
#   <tree>/system/build.prop                 (or system/system, vendor, product, system_ext)
#   <tree>/data/system/users/0/settings_global.xml
#   <tree>/data/system/users/0/settings_system.xml
#
# It writes only the keys whose name AND reader are proved (see docs/LOOK.md
# section 4). A key whose name is known but whose reader is not is printed by
# --check and never written.
#
# Usage:
#   bash hw/look/apply-look.sh --check  --tree DIR
#   bash hw/look/apply-look.sh --apply  --tree DIR [--scale 0.85] [--refresh 120]
#   bash hw/look/apply-look.sh --revert --tree DIR
#
# Options:
#   --tree DIR     extracted system tree (required)
#   --state DIR    backup and manifest, default <tree>/.originos7-look-state
#   --scale N      animation scale, 0.5 to 1.0, default 0.85
#   --refresh N    peak and minimum refresh rate, 60 or 120, default 120
#   --quiet        only errors
#
# Exit codes:
#   0  check: every proved key is at its wanted value
#      apply: every proved key was written and reads back
#      revert: every file is back to its exact original bytes
#   1  check: at least one key differs; apply/revert: a write or a cmp failed
#   2  usage error
#   3  the tree is not a recognised vivo x1s system tree (nothing is written)
#   4  the tree holds no file this tool may write (nothing is written)
#   5  revert: no backup in the state folder (nothing to undo)
#
# What it does not do: it never adds a property that a person must read, it
# never touches ro.vivo.*, and it never guesses a vivo key name. It also does
# not choose the panel mode: 120 Hz exists only in 1080x2400 on this panel, and
# that choice belongs to hw/display/force/originos-display.sh.

set -u

usage() {
    sed -n '2,40p' "$0" | sed 's/^# \{0,1\}//'
}

die() {
    printf 'error: %s\n' "$*" >&2
    exit "${2:-1}"
}

MODE=""
TREE=""
STATE=""
SCALE="0.85"
REFRESH="120"
QUIET="0"

while [ $# -gt 0 ]; do
    case "$1" in
        --check|--apply|--revert) MODE=${1#--}; shift ;;
        --tree) TREE=${2:-}; shift 2 ;;
        --state) STATE=${2:-}; shift 2 ;;
        --scale) SCALE=${2:-}; shift 2 ;;
        --refresh) REFRESH=${2:-}; shift 2 ;;
        --quiet) QUIET=1; shift ;;
        -h|--help) usage; exit 0 ;;
        *) printf 'error: unknown option: %s\n' "$1" >&2; usage >&2; exit 2 ;;
    esac
done

say() { [ "$QUIET" = 1 ] || printf '%s\n' "$*"; }
warn() { printf 'warning: %s\n' "$*" >&2; }

[ -n "$MODE" ] || { usage >&2; exit 2; }
[ -n "$TREE" ] || die "--tree DIR is required" 2
[ -d "$TREE" ] || die "no such tree: $TREE" 2
TREE=${TREE%/}
STATE=${STATE:-$TREE/.originos7-look-state}
STATE=${STATE%/}

case "$SCALE" in
    0.5|0.5[0-9]|0.[6-9]|0.[6-9][0-9]|1|1.0) ;;
    *) die "--scale takes a value from 0.5 to 1.0, got '$SCALE'" 2 ;;
esac
case "$REFRESH" in
    60|120) ;;
    *) die "--refresh takes 60 or 120, got '$REFRESH'" 2 ;;
esac

# --------------------------------------------------------------- the key list
# Proved: the name was read in a vivo or AOSP source, and the reader of the key
# was found. Only these are written. Every line: file kind, key, value.
PROP_KEYS="ro.surface_flinger.supports_background_blur=1
debug.renderengine.blur_algorithm=kawase2"

GLOBAL_KEYS="disable_window_blurs=0
window_animation_scale=$SCALE
transition_animation_scale=$SCALE
animator_duration_scale=$SCALE"

SYSTEM_KEYS="peak_refresh_rate=$REFRESH.0
min_refresh_rate=$REFRESH.0"

# Known name, reader not proved: printed, never written.
ASSUMED_KEYS="global  vivo_performance_mode           (name not found; the vivo toggle has no public key)
system  persist.vivo.phone.fps_max=120    (read in a vivo OriginOS 4 build.prop, reader not proved)
system  persist.vivo.phone.vivo_promotion (read in a vivo build.prop, reader not proved)
system  persist.sys.private_fps           (read in a vivo build.prop, reader not proved)
cmd     power set-fixed-performance-mode-enabled true  (AOSP command, unverified on OriginOS)"

# ---------------------------------------------------------------- file lookup
PROP_NAMES="system/build.prop
system/system/build.prop
vendor/build.prop
product/build.prop
system_ext/build.prop
vendor/default.prop
build.prop"

prop_get() { # file key
    [ -f "$1" ] || return 1
    awk -v k="$2" '
        { line = $0; sub(/\r$/, "", line); i = index(line, "=")
          if (i > 1 && substr(line, 1, i - 1) == k) { v = substr(line, i + 1); found = 1 } }
        END { if (found) { print v; exit 0 } exit 1 }' "$1"
}

prop_set() { # file key value, idempotent, byte-minimal
    _f=$1
    _k=$2
    _v=$3
    if prop_get "$_f" "$_k" >/dev/null 2>&1; then
        awk -v k="$_k" -v v="$_v" '
            { line = $0; bare = line; sub(/\r$/, "", bare); i = index(bare, "=")
              if (i > 1 && substr(bare, 1, i - 1) == k) { print k "=" v; next }
              print line }' "$_f" > "$_f.look.new" || return 1
    else
        cp "$_f" "$_f.look.new" || return 1
        {
            if ! grep -q '^# --- originos7-look' "$_f"; then
                printf '\n# --- originos7-look: proved keys (removed by apply-look.sh --revert) ---\n'
            fi
            printf '%s=%s\n' "$_k" "$_v"
        } >> "$_f.look.new" || return 1
    fi
    mv "$_f.look.new" "$_f"
}

first_prop() { # key: value from the first property file that has it
    for _p in $PROP_NAMES; do
        [ -f "$TREE/$_p" ] || continue
        _v=$(prop_get "$TREE/$_p" "$1" 2>/dev/null) && { printf '%s' "$_v"; return 0; }
    done
    return 1
}

prop_file_for() { # key: the property file that already holds the key, else the first that exists
    for _p in $PROP_NAMES; do
        [ -f "$TREE/$_p" ] || continue
        if prop_get "$TREE/$_p" "$1" >/dev/null 2>&1; then
            printf '%s' "$TREE/$_p"
            return 0
        fi
    done
    for _p in $PROP_NAMES; do
        [ -f "$TREE/$_p" ] && { printf '%s' "$TREE/$_p"; return 0; }
    done
    return 1
}

GLOBAL_XML=$TREE/data/system/users/0/settings_global.xml
SYSTEM_XML=$TREE/data/system/users/0/settings_system.xml

xml_get() { # file key
    [ -f "$1" ] || return 1
    awk -v k="$2" '
        { line = $0
          if (!found && index(line, "name=\"" k "\"") > 0 && match(line, /value="[^"]*"/)) {
              s = substr(line, RSTART, RLENGTH); sub(/^value="/, "", s); sub(/"$/, "", s)
              print s; found = 1 } }
        END { if (!found) exit 1 }' "$1"
}

xml_max_id() { # file
    awk 'match($0, /id="[0-9]+"/) { s = substr($0, RSTART + 4, RLENGTH - 5); if (s + 0 > m) m = s + 0 }
         END { print m + 1 }' "$1"
}

xml_set() { # file key value, idempotent
    _f=$1
    _k=$2
    _v=$3
    if xml_get "$_f" "$_k" >/dev/null 2>&1; then
        awk -v k="$_k" -v v="$_v" '
            { line = $0
              if (index(line, "name=\"" k "\"") > 0) {
                  if (match(line, /value="[^"]*"/)) {
                      pre = substr(line, 1, RSTART - 1); post = substr(line, RSTART + RLENGTH)
                      line = pre "value=\"" v "\"" post
                  } else {
                      sub("name=\"" k "\"", "name=\"" k "\" value=\"" v "\"", line)
                  } }
              print line }' "$_f" > "$_f.look.new" || return 1
    else
        _id=$(xml_max_id "$_f")
        awk -v k="$_k" -v v="$_v" -v id="$_id" '
            /<\/settings>/ && !done {
                printf "    <setting id=\"%s\" name=\"%s\" value=\"%s\" package=\"android\" />\n", id, k, v
                done = 1 }
            { print }' "$_f" > "$_f.look.new" || return 1
    fi
    mv "$_f.look.new" "$_f"
}

# ------------------------------------------------------------------- 1. check
# The tree must be what it claims: a vivo OriginOS build for this phone.
recognise() {
    _vivo=$(first_prop ro.vivo.os.version || true)
    [ -n "$_vivo" ] || _vivo=$(first_prop ro.vivo.os.build.display.id || true)
    _dev=$(first_prop ro.product.device || true)
    _model=$(first_prop ro.boot.em.model || true)
    [ -n "$_model" ] || _model=$(first_prop ro.product.model || true)
    _sdk=$(first_prop ro.build.version.sdk || true)
    _rel=$(first_prop ro.build.version.release || true)

    if [ -z "$_vivo" ]; then
        die "not a vivo system tree: no ro.vivo.os.version and no ro.vivo.os.build.display.id in any build.prop under $TREE. Nothing was changed." 3
    fi
    case "$_dev" in
        x1s) ;;
        *)
            case "$_model" in
                SM-G980F|SM-G981B) ;;
                *) die "not an x1s tree: ro.product.device='${_dev:-absent}', model='${_model:-absent}'. This tool is for SM-G980F / SM-G981B (x1s). Nothing was changed." 3 ;;
            esac
            ;;
    esac
    case "$_sdk" in
        ''|*[!0-9]*) die "no numeric ro.build.version.sdk in the tree ('${_sdk:-empty}'). Nothing was changed." 3 ;;
    esac
    if [ "$_sdk" -lt 33 ] || [ "$_sdk" -gt 40 ]; then
        die "Android API $_sdk is outside 33..40. Nothing was changed." 3
    fi
    say "tree:  $TREE"
    say "base:  vivo OriginOS (${_vivo:-?}), device ${_dev:-?}, model ${_model:-?}, Android ${_rel:-?} (API $_sdk)"
}

backup() { # file: keep the first bytes of the file, once
    _rel=${1#$TREE/}
    [ -f "$STATE/manifest.tsv" ] || : > "$STATE/manifest.tsv"
    if awk -F'\t' -v r="$_rel" '$1 == r { f = 1 } END { exit !f }' "$STATE/manifest.tsv"; then
        return 0
    fi
    mkdir -p "$STATE/orig/$(dirname "$_rel")" || die "cannot create the backup folder"
    cp -p "$1" "$STATE/orig/$_rel" || die "cannot back up $1"
    _sum=$(sha256sum "$1" | cut -d' ' -f1)
    printf '%s\t%s\n' "$_rel" "$_sum" >> "$STATE/manifest.tsv"
}

report_prop() { # file key want: print one line, return 1 when the value differs
    _now=$(prop_get "$1" "$2" 2>/dev/null)
    if [ "${_now-}" = "$3" ]; then
        say "  [ok]      ${1#$TREE/}  $2 = $3  (proved)"
        return 0
    fi
    say "  [drift]   ${1#$TREE/}  $2 = ${_now:-absent}  ->  $3  (proved)"
    return 1
}

report_xml() { # file key want
    _now=$(xml_get "$1" "$2" 2>/dev/null)
    if [ "${_now-}" = "$3" ]; then
        say "  [ok]      ${1#$TREE/}  $2 = $3  (proved)"
        return 0
    fi
    say "  [drift]   ${1#$TREE/}  $2 = ${_now:-absent}  ->  $3  (proved)"
    return 1
}

do_check() {
    recognise
    drift=0
    targets=0

    say ""
    say "property keys (read by SurfaceFlinger and the render engine at boot):"

    while IFS= read -r line; do
        [ -n "$line" ] || continue
        key=${line%%=*}
        want=${line#*=}
        f=$(prop_file_for "$key" || true)
        if [ -z "$f" ]; then
            say "  [no file] no build.prop in the tree for $key"
            drift=1
            continue
        fi
        targets=$((targets + 1))
        report_prop "$f" "$key" "$want" || drift=1
    done <<EOF
$PROP_KEYS
EOF

    say ""
    say "global settings (Settings.Global, read by WindowManager and the animation framework):"
    if [ -f "$GLOBAL_XML" ]; then
        targets=$((targets + 1))
        while IFS= read -r line; do
            [ -n "$line" ] || continue
            report_xml "$GLOBAL_XML" "${line%%=*}" "${line#*=}" || drift=1
        done <<EOF
$GLOBAL_KEYS
EOF
    else
        say "  [no file] ${GLOBAL_XML#$TREE/} absent: a system-only extraction has no /data."
        say "            The on-device equivalent, once:"
        say "              adb shell settings put global disable_window_blurs 0"
        say "              adb shell settings put global window_animation_scale $SCALE"
        say "              adb shell settings put global transition_animation_scale $SCALE"
        say "              adb shell settings put global animator_duration_scale $SCALE"
    fi

    say ""
    say "system settings (Settings.System, the refresh-rate bounds):"
    if [ -f "$SYSTEM_XML" ]; then
        targets=$((targets + 1))
        while IFS= read -r line; do
            [ -n "$line" ] || continue
            report_xml "$SYSTEM_XML" "${line%%=*}" "${line#*=}" || drift=1
        done <<EOF
$SYSTEM_KEYS
EOF
    else
        say "  [no file] ${SYSTEM_XML#$TREE/} absent."
        say "              adb shell settings put system peak_refresh_rate $REFRESH.0"
        say "              adb shell settings put system min_refresh_rate $REFRESH.0"
    fi

    say ""
    say "read, not written (name known, reader not proved, or no public key):"
    printf '%s\n' "$ASSUMED_KEYS" | while IFS= read -r line; do say "  [assumed] $line"; done
    say "  [assumed] the vivo 'advanced material' switch (Settings > Wallpaper & style > texture) has no public key:"
    say "            turn it on by hand. It is the master switch of the vivo blur."
    if [ "$REFRESH" = 120 ]; then
        say "  [note]    120 Hz exists only in 1080x2400 on this panel; the mode itself is hw/display's decision."
    fi

    if [ "$targets" = 0 ]; then
        die "the tree holds no file this tool may write (no build.prop, no settings XML). Nothing was changed." 4
    fi
    say ""
    if [ "$drift" = 0 ]; then
        say "check: every proved key is at its wanted value."
        return 0
    fi
    say "check: at least one proved key differs. Run --apply to write them."
    return 1
}

# ------------------------------------------------------------------- 2. apply
do_apply() {
    recognise
    mkdir -p "$STATE" || die "cannot create $STATE"
    written=0
    failed=0
    targets=0

    while IFS= read -r line; do
        [ -n "$line" ] || continue
        key=${line%%=*}
        want=${line#*=}
        f=$(prop_file_for "$key" || true)
        if [ -z "$f" ]; then
            warn "no build.prop in the tree for $key"
            failed=$((failed + 1))
            continue
        fi
        targets=$((targets + 1))
        now=$(prop_get "$f" "$key" 2>/dev/null)
        if [ "${now-}" = "$want" ]; then
            say "  [kept]    ${f#$TREE/}  $key = $want"
            continue
        fi
        backup "$f"
        prop_set "$f" "$key" "$want" || { warn "write failed: $f"; failed=$((failed + 1)); continue; }
        after=$(prop_get "$f" "$key" 2>/dev/null)
        if [ "${after-}" = "$want" ]; then
            say "  [wrote]   ${f#$TREE/}  $key : ${now:-absent} -> $want"
            written=$((written + 1))
        else
            warn "wrote $key into $f, reads back '${after:-absent}'"
            failed=$((failed + 1))
        fi
    done <<EOF
$PROP_KEYS
EOF

    if [ -f "$GLOBAL_XML" ]; then
        targets=$((targets + 1))
        while IFS= read -r line; do
            [ -n "$line" ] || continue
            key=${line%%=*}
            want=${line#*=}
            now=$(xml_get "$GLOBAL_XML" "$key" 2>/dev/null)
            if [ "${now-}" = "$want" ]; then
                say "  [kept]    ${GLOBAL_XML#$TREE/}  $key = $want"
                continue
            fi
            backup "$GLOBAL_XML"
            xml_set "$GLOBAL_XML" "$key" "$want" || { warn "write failed: $GLOBAL_XML"; failed=$((failed + 1)); continue; }
            after=$(xml_get "$GLOBAL_XML" "$key" 2>/dev/null)
            if [ "${after-}" = "$want" ]; then
                say "  [wrote]   ${GLOBAL_XML#$TREE/}  $key : ${now:-absent} -> $want"
                written=$((written + 1))
            else
                warn "wrote $key into $GLOBAL_XML, reads back '${after:-absent}'"
                failed=$((failed + 1))
            fi
        done <<EOF
$GLOBAL_KEYS
EOF
    else
        warn "no ${GLOBAL_XML#$TREE/}: the four global keys are not applied to this tree"
    fi

    if [ -f "$SYSTEM_XML" ]; then
        targets=$((targets + 1))
        while IFS= read -r line; do
            [ -n "$line" ] || continue
            key=${line%%=*}
            want=${line#*=}
            now=$(xml_get "$SYSTEM_XML" "$key" 2>/dev/null)
            if [ "${now-}" = "$want" ]; then
                say "  [kept]    ${SYSTEM_XML#$TREE/}  $key = $want"
                continue
            fi
            backup "$SYSTEM_XML"
            xml_set "$SYSTEM_XML" "$key" "$want" || { warn "write failed: $SYSTEM_XML"; failed=$((failed + 1)); continue; }
            after=$(xml_get "$SYSTEM_XML" "$key" 2>/dev/null)
            if [ "${after-}" = "$want" ]; then
                say "  [wrote]   ${SYSTEM_XML#$TREE/}  $key : ${now:-absent} -> $want"
                written=$((written + 1))
            else
                warn "wrote $key into $SYSTEM_XML, reads back '${after:-absent}'"
                failed=$((failed + 1))
            fi
        done <<EOF
$SYSTEM_KEYS
EOF
    else
        warn "no ${SYSTEM_XML#$TREE/}: the two refresh-rate bounds are not applied to this tree"
    fi

    if [ "$targets" = 0 ]; then
        die "the tree holds no file this tool may write (no build.prop, no settings XML). Nothing was changed." 4
    fi
    say ""
    say "apply: $written key(s) written, $failed failed. State in $STATE"
    say "undo with: bash hw/look/apply-look.sh --revert --tree ${TREE}"
    [ "$failed" = 0 ] || return 1
    return 0
}

# ------------------------------------------------------------------ 3. revert
do_revert() {
    if [ ! -s "$STATE/manifest.tsv" ]; then
        die "no backup under $STATE/manifest.tsv: nothing to undo" 5
    fi
    bad=0
    TAB=$(printf '\t')
    say "revert: $TREE"
    while IFS=$TAB read -r rel sum; do
        [ -n "$rel" ] || continue
        if [ ! -f "$STATE/orig/$rel" ]; then
            warn "backup missing for $rel"
            bad=$((bad + 1))
            continue
        fi
        cp -p "$STATE/orig/$rel" "$TREE/$rel" || { warn "cannot restore $rel"; bad=$((bad + 1)); continue; }
        now=$(sha256sum "$TREE/$rel" | cut -d' ' -f1)
        if [ "$now" = "$sum" ]; then
            say "  [restored] $rel  (SHA-256 $sum)"
        else
            warn "$rel does not match its original SHA-256 after restore"
            bad=$((bad + 1))
        fi
    done < "$STATE/manifest.tsv"
    if [ "$bad" = 0 ]; then
        rm -rf "$STATE"
        say "revert: every file is back to its original bytes; the state folder is removed."
        return 0
    fi
    warn "$bad file(s) did not come back; the state folder is kept"
    return 1
}

case "$MODE" in
    check) do_check ;;
    apply) do_apply ;;
    revert) do_revert ;;
esac
