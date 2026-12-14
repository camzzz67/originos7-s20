#!/system/bin/sh
# originos-display.sh - put the panel in FHD 1080x2400 at 120 Hz at boot.
# Galaxy S20 (x1s, SM-G980F) on OriginOS 7.
#
# Installed as /product/bin/originos-display.sh and started once by
# /product/etc/init/originos-display.rc after sys.boot_completed.
# Design and limits: docs/DISPLAY.md section 2.6.
#
# What it does, in order:
#   1. reads the mode list the vendor composer publishes. That list is the
#      truth: no property and no setting can add a mode to it.
#   2. stops if no 1080x2400 at 120 Hz mode is in the list, and leaves the
#      phone at 60 Hz.
#   3. applies the mode: peak_refresh_rate and min_refresh_rate at 120, then
#      the AOSP user preferred display mode.
#   4. watches for 90 s. The vivo refresh service (rms) can vote the rate back
#      down. Each drift is logged and re-applied, up to MAX_ACTIONS writes.
#   5. if the mode is never accepted, falls back to 60 Hz and says why.
#
# Properties:
#   persist.sys.originos_display.enable    "0" disables the service, empty = on
#   persist.sys.originos_display.status    ok | fallback_60 | no_120_mode |
#                                          disabled | skipped
#   persist.sys.originos_display.actions   mode writes made during this boot
#
# Read after a boot:
#   adb logcat -s OriginDisplay
#   adb shell cat /data/local/tmp/originos-display/display.log
#   adb shell cat /data/local/tmp/originos-display/state.txt
#
# Idempotent: a second run writes the same values, sees the target mode
# already active, and changes nothing. It exits 0 on every path: a failure
# here must never block the boot.

TAG=OriginDisplay
DIR=/data/local/tmp/originos-display
LOG=$DIR/display.log
STATE=$DIR/state.txt
LOCK=$DIR/running

TARGET_W=1080
TARGET_H=2400
TARGET_FPS=120
ACCEPT_MIN_FPS=96
WATCH_CYCLES=18
WATCH_SLEEP=5
MAX_ACTIONS=8

mkdir -p "$DIR" 2>/dev/null

say() {
    if command -v log >/dev/null 2>&1; then
        log -t "$TAG" -p i "$1" 2>/dev/null
    fi
    echo "$(date '+%m-%d %H:%M:%S' 2>/dev/null) $1" >>"$LOG" 2>/dev/null
    return 0
}

warn() {
    if command -v log >/dev/null 2>&1; then
        log -t "$TAG" -p w "$1" 2>/dev/null
    fi
    echo "$(date '+%m-%d %H:%M:%S' 2>/dev/null) WARN $1" >>"$LOG" 2>/dev/null
    return 0
}

prop() { getprop "$1" 2>/dev/null | tr -d '\r'; }

# --------------------------------------------------------------- mode list
# One line per mode, spaces instead of commas:
#   id=3 width=1080 height=2400 fps=120.00001
# Built from dumpsys display, which prints mSupportedModes from the composer.
list_modes() {
    dumpsys display 2>/dev/null | tr -d '\r' \
        | grep -oE 'id=[0-9]+, *width=[0-9]+, *height=[0-9]+, *fps=[0-9.]+' \
        | sed 's/, */ /g'
}

load_modes() { MODES=$(list_modes); }

mode_line() {
    printf '%s\n' "$MODES" | grep -E "^id=$1 " | head -n 1
}

# mode_field <mode id> <width|height|fps>
mode_field() {
    mode_line "$1" | awk -v k="$2" '{
        for (i = 1; i <= NF; i++) {
            split($i, kv, "=")
            if (kv[1] == k) { print kv[2]; exit }
        }
    }'
}

# ID of the 1080x2400 mode at 120 Hz, or empty. The ID is assigned by the
# vendor HWC, so it is read here and never hardcoded.
target_mode_id() {
    printf '%s\n' "$MODES" | awk -v W="$TARGET_W" -v H="$TARGET_H" '{
        id = ""
        for (i = 1; i <= NF; i++) {
            split($i, kv, "=")
            if (kv[1] == "id")     id = kv[2]
            if (kv[1] == "width")  w  = kv[2]
            if (kv[1] == "height") h  = kv[2]
            if (kv[1] == "fps")    f  = kv[2]
        }
        if (id != "" && w == W && h == H && f + 0 >= 119) { print id; exit }
    }'
}

strip_id() { printf '%s' "$1" | sed 's/[^0-9]//g'; }

# The active mode id. Three sources, because the dump names differ between
# Android versions. An id that is not in the mode list is rejected.
current_mode_id() {
    v=$(cmd display get-displays 2>/dev/null | tr -d '\r' \
        | grep -oE 'activeModeId=[0-9]+' | head -n 1)
    if [ -n "$v" ]; then
        v=$(strip_id "$v")
        [ -n "$(mode_line "$v")" ] && { echo "$v"; return 0; }
    fi
    v=$(dumpsys display 2>/dev/null | tr -d '\r' \
        | grep -m1 'mBaseDisplayInfo=' | grep -oE 'modeId[= ][0-9]+' | head -n 1)
    if [ -n "$v" ]; then
        v=$(strip_id "$v")
        [ -n "$(mode_line "$v")" ] && { echo "$v"; return 0; }
    fi
    v=$(dumpsys SurfaceFlinger 2>/dev/null | tr -d '\r' \
        | grep -m1 -oE 'activeModeId=[0-9]+')
    if [ -n "$v" ]; then
        v=$(strip_id "$v")
        [ -n "$(mode_line "$v")" ] && { echo "$v"; return 0; }
    fi
    echo ""
}

# The real panel index from the kernel node, when the vendor exposes it.
# Read only. It is logged as a second opinion, never written.
panel_node() {
    for f in /sys/class/panel_drv/panel_drv_0/display_mode \
             /sys/class/panel_drv/panel_drv_0/mode; do
        if [ -r "$f" ]; then
            printf '%s=%s\n' "$f" "$(cat "$f" 2>/dev/null | tr -d '\r\n')"
            return 0
        fi
    done
    echo "panel_node=none"
}

describe() {
    cid=$1
    [ -z "$cid" ] && { echo "unknown"; return 0; }
    printf 'id=%s %sx%s fps=%s' "$cid" \
        "$(mode_field "$cid" width)" \
        "$(mode_field "$cid" height)" \
        "$(mode_field "$cid" fps)"
}

# Acceptable = the target mode, or the expected size at 96 Hz or more. A 96 Hz
# mode is a visible drift but still a high-rate mode, so it is not treated as
# a failure of the panel.
is_acceptable() {
    cid=$1
    [ -z "$cid" ] && return 1
    [ "$cid" = "$TARGET_ID" ] && return 0
    [ "$(mode_field "$cid" width)" = "$TARGET_W" ] || return 1
    [ "$(mode_field "$cid" height)" = "$TARGET_H" ] || return 1
    awk -v f="$(mode_field "$cid" fps)" 'BEGIN { exit !(f + 0 >= '"$ACCEPT_MIN_FPS"') }' || return 1
    return 0
}

# ------------------------------------------------------------------ actions
apply_mode() {
    settings put system peak_refresh_rate "${TARGET_FPS}.0" 2>/dev/null
    settings put system min_refresh_rate "${TARGET_FPS}.0" 2>/dev/null
    # Two forms exist: WIDTH HEIGHT FPS, and the bare mode ID. Try both.
    if cmd display set-user-preferred-display-mode \
            "$TARGET_W" "$TARGET_H" "$TARGET_FPS" >/dev/null 2>&1; then
        say "set-user-preferred-display-mode $TARGET_W $TARGET_H $TARGET_FPS sent"
    elif cmd display set-user-preferred-display-mode "$TARGET_ID" >/dev/null 2>&1; then
        say "set-user-preferred-display-mode $TARGET_ID sent"
    else
        warn "set-user-preferred-display-mode refused (old command or no permission)"
    fi
    ACTIONS=$((ACTIONS + 1))
    setprop persist.sys.originos_display.actions "$ACTIONS" 2>/dev/null
    return 0
}

# Not accepted: give the phone back a plain 60 Hz screen instead of a flicker
# loop or a half-applied mode.
revert_60() {
    cmd display clear-user-preferred-display-mode >/dev/null 2>&1
    settings put system peak_refresh_rate "60.0" 2>/dev/null
    settings put system min_refresh_rate "60.0" 2>/dev/null
    say "reverted to 60 Hz (preferred mode cleared, peak/min = 60.0)"
    return 0
}

write_state() {
    {
        echo "time=$(date '+%Y-%m-%d %H:%M:%S' 2>/dev/null)"
        echo "boot_id=$(cat /proc/sys/kernel/random/boot_id 2>/dev/null)"
        echo "status=$STATUS"
        echo "target=${TARGET_W}x${TARGET_H}@${TARGET_FPS}"
        echo "target_id=${TARGET_ID:-none}"
        echo "current=$(describe "$(current_mode_id)")"
        echo "actions=$ACTIONS"
        echo "held_cycles=$HELD"
        echo "drift_cycles=$DRIFT"
        echo "panel=$(panel_node)"
        echo "settings_peak=$(settings get system peak_refresh_rate 2>/dev/null)"
        echo "settings_min=$(settings get system min_refresh_rate 2>/dev/null)"
    } >"$STATE" 2>/dev/null
    say "state written to $STATE (status=$STATUS, actions=$ACTIONS)"
    return 0
}

finish() {
    setprop persist.sys.originos_display.status "$STATUS" 2>/dev/null
    write_state
    rm -f "$LOCK" 2>/dev/null
    say "done: $STATUS"
    exit 0
}

# --------------------------------------------------------------------- main
STATUS=skipped
ACTIONS=0
HELD=0
DRIFT=0
TARGET_ID=""

if [ "$(prop persist.sys.originos_display.enable)" = "0" ]; then
    STATUS=disabled
    say "disabled by persist.sys.originos_display.enable=0"
    finish
fi

case "$(prop ro.product.device)" in
    x1s|x1slte|r8s) ;;
    *)
        warn "device is '$(prop ro.product.device)', not an S20; nothing done"
        STATUS=skipped
        finish
        ;;
esac

if [ -f "$LOCK" ]; then
    p=$(cat "$LOCK" 2>/dev/null)
    if [ -n "$p" ] && kill -0 "$p" 2>/dev/null; then
        say "another run holds the lock (pid $p); exit"
        exit 0
    fi
fi
echo $$ >"$LOCK" 2>/dev/null
trap 'rm -f "$LOCK" 2>/dev/null' 0

i=0
while [ "$(prop sys.boot_completed)" != "1" ] && [ "$i" -lt 60 ]; do
    sleep 2
    i=$((i + 1))
done

say "start: $(prop ro.build.display.id) on $(prop ro.product.device)"

load_modes
if [ -z "$MODES" ]; then
    warn "no mode list in dumpsys display: composer not running or not declared"
    STATUS=no_120_mode
    revert_60
    finish
fi

TARGET_ID=$(target_mode_id)
if [ -z "$TARGET_ID" ]; then
    warn "no ${TARGET_W}x${TARGET_H}@${TARGET_FPS} mode published. Modes seen:"
    printf '%s\n' "$MODES" | while read -r l; do warn "  $l"; done
    STATUS=no_120_mode
    revert_60
    finish
fi

say "target mode id=$TARGET_ID (${TARGET_W}x${TARGET_H}@${TARGET_FPS}), panel $(panel_node)"

cur=$(current_mode_id)
if [ "$cur" = "$TARGET_ID" ]; then
    say "already in the target mode: $(describe "$cur")"
    # Still write the rate keys: a first boot after an update can have the
    # mode right and the settings wrong.
    settings put system peak_refresh_rate "${TARGET_FPS}.0" 2>/dev/null
    settings put system min_refresh_rate "${TARGET_FPS}.0" 2>/dev/null
else
    say "current mode: $(describe "$cur"); applying"
    apply_mode
fi

# Settle, then decide. Three checks over nine seconds.
sleep 3
accepted=0
n=0
while [ "$n" -lt 3 ]; do
    load_modes
    cur=$(current_mode_id)
    if is_acceptable "$cur"; then
        accepted=$((accepted + 1))
    fi
    n=$((n + 1))
    [ "$n" -lt 3 ] && sleep 3
done

if [ "$accepted" -eq 0 ]; then
    warn "the mode was not accepted: $(describe "$cur"). Falling back."
    STATUS=fallback_60
    revert_60
    finish
fi

say "mode accepted: $(describe "$cur"). Watching for $((WATCH_CYCLES * WATCH_SLEEP)) s."

n=0
while [ "$n" -lt "$WATCH_CYCLES" ]; do
    sleep "$WATCH_SLEEP"
    n=$((n + 1))
    load_modes
    cur=$(current_mode_id)
    if is_acceptable "$cur"; then
        HELD=$((HELD + 1))
        continue
    fi
    DRIFT=$((DRIFT + 1))
    if [ "$ACTIONS" -lt "$MAX_ACTIONS" ]; then
        warn "cycle $n: rate drifted to $(describe "$cur"); re-applying"
        apply_mode
    else
        warn "cycle $n: drifted to $(describe "$cur") after $ACTIONS writes; giving up this boot"
        STATUS=fallback_60
        revert_60
        finish
    fi
done

load_modes
cur=$(current_mode_id)
if is_acceptable "$cur"; then
    STATUS=ok
    say "held: $(describe "$cur") for $HELD of $((HELD + DRIFT)) checks, $ACTIONS mode writes"
else
    STATUS=fallback_60
    warn "final state is $(describe "$cur"); falling back"
    revert_60
fi

finish
