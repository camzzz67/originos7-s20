#!/usr/bin/env bash
# display-verify.sh - one command from a PC, over adb, that answers four
# questions about the screen of the S20 on OriginOS 7:
#
#   1. which modes does the panel offer,
#   2. which mode is active now,
#   3. what refresh rate is really running, measured over a few seconds,
#   4. did the mode survive a reboot (with --reboot).
#
# Usage:
#   bash hw/display/verify/display-verify.sh                 # report now
#   bash hw/display/verify/display-verify.sh --reboot         # report, reboot, report
#   bash hw/display/verify/display-verify.sh --no-input       # never touch the screen
#   bash hw/display/verify/display-verify.sh --out DIR        # output folder
#
# READ ONLY, except with --reboot (the reboot) and the small swipe the script
# may send to keep frames flowing. It never writes a setting, never changes the
# mode and never echoes into /sys. Safe on a phone in use.
#
# Exit codes: 0 report produced, 2 no adb, 3 no device, 4 measurement failed
# with --reboot, 5 the mode did not survive the reboot.
#
# How the rate is measured: SurfaceFlinger keeps the last 128 present
# timestamps of each layer. The script reads them with
# `dumpsys SurfaceFlinger --latency <layer>` three times, one second apart, and
# takes the median interval between two presented frames. That interval is the
# panel cadence: 8.33 ms is 120 Hz, 16.67 ms is 60 Hz. The value reported by
# the framework (mSupportedModes / DisplayInfo) is shown next to it, but it is
# a claim, not a measurement.

set -uo pipefail

OUT="display-report"
DO_REBOOT=0
ALLOW_INPUT=1
ROUNDS=3
REBOOT_TIMEOUT=240

while [ $# -gt 0 ]; do
    case "$1" in
        --reboot)   DO_REBOOT=1 ;;
        --no-input) ALLOW_INPUT=0 ;;
        --out)      shift; OUT="${1:-display-report}" ;;
        -h|--help)  sed -n '2,30p' "$0"; exit 0 ;;
        *)          echo "unknown option: $1 (try --help)" >&2; exit 2 ;;
    esac
    shift
done

mkdir -p "$OUT" || exit 1

TARGET_W=1080
TARGET_H=2400
TARGET_FPS=120
STATE_BEFORE="$OUT/state-before.txt"
STATE_AFTER="$OUT/state-after.txt"

say() { printf '%s\n' "$*"; }
err() { printf '%s\n' "$*" >&2; }

# --------------------------------------------------------------- adb helpers
adb_sh() { adb shell "$1" 2>/dev/null | tr -d '\r'; }

need_device() {
    if ! command -v adb >/dev/null 2>&1; then
        err "adb not found in PATH. Install platform-tools, then run again."
        exit 2
    fi
    if ! adb get-state >/dev/null 2>&1; then
        err "No device. Check 'adb devices', the cable, and USB debugging."
        err "Nothing to verify without a phone: the panel mode is chosen on the device."
        exit 3
    fi
}

# --------------------------------------------------------------- mode list
# One line per mode: "id=3 width=1080 height=2400 fps=120.00001"
list_modes() {
    adb_sh 'dumpsys display' \
        | grep -oE 'id=[0-9]+, *width=[0-9]+, *height=[0-9]+, *fps=[0-9.]+' \
        | sed 's/, */ /g'
}

mode_line() { printf '%s\n' "$MODES" | grep -E "^id=$1 " | head -n 1; }

mode_field() {
    mode_line "$1" | awk -v k="$2" '{
        for (i = 1; i <= NF; i++) {
            split($i, kv, "=")
            if (kv[1] == k) { print kv[2]; exit }
        }
    }'
}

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

current_mode_id() {
    local v
    v=$(adb_sh 'cmd display get-displays' | grep -oE 'activeModeId=[0-9]+' | head -n 1)
    if [ -n "$v" ]; then
        v=$(strip_id "$v")
        [ -n "$(mode_line "$v")" ] && { printf '%s' "$v"; return 0; }
    fi
    v=$(adb_sh 'dumpsys display' | grep -m1 'mBaseDisplayInfo=' \
        | grep -oE 'modeId[= ][0-9]+' | head -n 1)
    if [ -n "$v" ]; then
        v=$(strip_id "$v")
        [ -n "$(mode_line "$v")" ] && { printf '%s' "$v"; return 0; }
    fi
    v=$(adb_sh 'dumpsys SurfaceFlinger' | grep -m1 -oE 'activeModeId=[0-9]+')
    if [ -n "$v" ]; then
        v=$(strip_id "$v")
        [ -n "$(mode_line "$v")" ] && { printf '%s' "$v"; return 0; }
    fi
    printf ''
}

# ------------------------------------------------------------- measurement
sf_layers() {
    adb_sh 'dumpsys SurfaceFlinger --list' | sed '/^[[:space:]]*$/d'
}

# Present timestamps (ns) of the last frames of one layer.
latency_frames() {
    adb_sh "dumpsys SurfaceFlinger --latency '$1'" \
        | awk 'NR > 1 && NF >= 3 && $3 ~ /^[0-9]+$/ && $3 != 0 { print $3 }'
}

# Intervals between two presents. 4 to 25 ms keeps 40 to 250 Hz and drops the
# long gaps of an idle screen.
deltas_of() {
    awk 'NR > 1 { d = $1 - p; if (d >= 4000000 && d <= 25000000) print d } { p = $1 }'
}

nudge_screen() {
    [ "$ALLOW_INPUT" = "1" ] || return 0
    adb_sh 'input keyevent KEYCODE_WAKEUP' >/dev/null 2>&1
    adb_sh 'input swipe 540 1800 540 1200 120' >/dev/null 2>&1
    sleep 0.4
    adb_sh 'input swipe 540 1200 540 1800 120' >/dev/null 2>&1
    return 0
}

# Measure once. Sets MEAS_FPS, MEAS_MS, MEAS_SAMPLES, MEAS_LAYER, MEAS_IDLE.
measure_rate() {
    MEAS_FPS=""
    MEAS_MS=""
    MEAS_SAMPLES=0
    MEAS_LAYER=""
    MEAS_IDLE=0

    local listf raws deltaf layer n med last_first last_last i
    listf=$(mktemp)
    deltaf=$(mktemp)
    raws=$(mktemp)
    sf_layers | head -n 25 >"$listf"

    if [ ! -s "$listf" ]; then
        rm -f "$listf" "$deltaf" "$raws"
        return 1
    fi

    while IFS= read -r layer; do
        case "$layer" in ''|*"'"*) continue ;; esac
        : >"$deltaf"
        last_first=""
        last_last=""
        i=0
        while [ "$i" -lt "$ROUNDS" ]; do
            { latency_frames "$layer" >"$raws"; } 2>/dev/null || true
            deltas_of <"$raws" >>"$deltaf"
            last_last=$(awk 'END { print $1 }' "$raws")
            [ -z "$last_first" ] && last_first=$last_last
            i=$((i + 1))
            [ "$i" -lt "$ROUNDS" ] && sleep 1
        done
        n=$(wc -l <"$deltaf" | tr -d ' ')
        if [ "${n:-0}" -ge 20 ]; then
            med=$(sort -n "$deltaf" | awk '{ a[NR] = $1 } END { if (NR < 3) exit 1; print a[int((NR + 1) / 2)] }')
            if [ -n "${med:-}" ]; then
                MEAS_MS=$(awk -v d="$med" 'BEGIN { printf "%.2f", d / 1000000 }')
                MEAS_FPS=$(awk -v d="$med" 'BEGIN { printf "%.1f", 1000000000 / d }')
                MEAS_SAMPLES=$n
                MEAS_LAYER=$layer
                if [ -n "$last_first" ] && [ "$last_first" = "$last_last" ]; then
                    MEAS_IDLE=1
                fi
                break
            fi
        fi
    done <"$listf"

    rm -f "$listf" "$deltaf" "$raws"
    [ -n "$MEAS_FPS" ]
}

# Retry once with a small swipe when the screen was idle: an idle screen keeps
# its last frames, and an old frame set is a weaker measurement.
measure_rate_retry() {
    measure_rate && [ "$MEAS_IDLE" = "0" ] && return 0
    if [ "$ALLOW_INPUT" = "1" ]; then
        nudge_screen
        sleep 0.5
        measure_rate && [ "$MEAS_IDLE" = "0" ] && return 0
    fi
    [ -n "${MEAS_FPS:-}" ]
}

# ------------------------------------------------------------------ gather
CUR_ID=""
CUR_DESC=""
MEAS_FPS=""
MEAS_MS=""
MEAS_SAMPLES=0
MEAS_LAYER=""
MEAS_IDLE=0
SVC_STATUS=""
SVC_ACTIONS=""
SVC_LOG=""
MODEL=""
DEVICE=""
PANEL_NODE=""

describe() {
    local cid=$1
    [ -z "$cid" ] && { printf 'unknown'; return 0; }
    printf 'id=%s %sx%s @ %s Hz' "$cid" \
        "$(mode_field "$cid" width)" \
        "$(mode_field "$cid" height)" \
        "$(mode_field "$cid" fps)"
}

gather() {
    MODEL=$(adb_sh 'getprop ro.product.model')
    DEVICE=$(adb_sh 'getprop ro.product.device')
    MODES=$(list_modes)
    CUR_ID=$(current_mode_id)
    CUR_DESC=$(describe "$CUR_ID")
    PANEL_NODE=$(adb_sh 'for f in /sys/class/panel_drv/panel_drv_0/display_mode /sys/class/panel_drv/panel_drv_0/mode; do [ -r "$f" ] && echo "$f=$(cat $f)"; done')
    SVC_STATUS=$(adb_sh 'getprop persist.sys.originos_display.status')
    SVC_ACTIONS=$(adb_sh 'getprop persist.sys.originos_display.actions')
    SVC_LOG=$(adb_sh 'tail -n 4 /data/local/tmp/originos-display/display.log 2>/dev/null')
    measure_rate_retry
}

save_state() {
    {
        echo "model=$MODEL"
        echo "device=$DEVICE"
        echo "current_id=$CUR_ID"
        echo "current=$CUR_DESC"
        echo "measured_fps=${MEAS_FPS:-none}"
        echo "measured_ms=${MEAS_MS:-none}"
        echo "measured_samples=$MEAS_SAMPLES"
        echo "service_status=${SVC_STATUS:-none}"
        echo "service_actions=${SVC_ACTIONS:-none}"
    } >"$1" 2>/dev/null
    return 0
}

state_field() { sed -n "s/^$1=//p" "$2" 2>/dev/null | head -n 1; }

# ------------------------------------------------------------------- report
print_modes() {
    if [ -z "$MODES" ]; then
        say "  no mode list. The vendor composer is not running or not declared."
        say "  This is a vendor problem, not a setting. See docs/DISPLAY.md 2.4."
        return 0
    fi
    printf '  %-4s %-6s %-6s %-9s %s\n' id width height fps flag
    local target_id line fid
    target_id=$(target_mode_id)
    printf '%s\n' "$MODES" | while IFS= read -r line; do
        fid=$(printf '%s' "$line" | sed -n 's/^id=\([0-9]*\).*/\1/p')
        fw=$(printf '%s' "$line" | sed -n 's/.*width=\([0-9]*\).*/\1/p')
        fh=$(printf '%s' "$line" | sed -n 's/.*height=\([0-9]*\).*/\1/p')
        ff=$(printf '%s' "$line" | sed -n 's/.*fps=\([0-9.]*\).*/\1/p')
        flag="-"
        [ "$fid" = "$target_id" ] && flag="<- FHD 120 Hz, the target"
        [ "$fid" = "$CUR_ID" ] && flag="$flag (active)"
        printf '  %-4s %-6s %-6s %-9s %s\n' "$fid" "$fw" "$fh" "$ff" "$flag"
    done
    if [ -z "$target_id" ]; then
        say "  No ${TARGET_W}x${TARGET_H} at ${TARGET_FPS} Hz mode is published."
        say "  120 Hz is impossible on this build until the vendor composer"
        say "  publishes it. A property cannot add a mode."
    fi
}

verdict_line() {
    local f=$1
    if [ -z "$f" ]; then
        say "  verdict: no measurement (screen idle, or SurfaceFlinger gives no frames)"
        return 0
    fi
    awk -v f="$f" 'BEGIN {
        if (f >= 110)     print "  verdict: 120 Hz is real"
        else if (f >= 90) print "  verdict: high rate, not 120 Hz"
        else if (f >= 55) print "  verdict: 60 Hz"
        else              print "  verdict: below 60 Hz, the panel or the composer is in trouble"
    }'
}

print_report() {
    local title=$1
    say ""
    say "== $title =="
    say ""
    say "-- 1. modes the panel offers (from the vendor composer) --"
    print_modes
    say ""
    say "-- 2. active mode --"
    if [ -z "$CUR_ID" ]; then
        say "  could not read the active mode id from dumpsys. Read the measurement below."
    else
        say "  $CUR_DESC"
    fi
    [ -n "$PANEL_NODE" ] && say "  kernel node: $PANEL_NODE"
    say ""
    say "-- 3. measured refresh --"
    if [ -n "$MEAS_FPS" ]; then
        say "  $MEAS_FPS Hz, median interval ${MEAS_MS} ms, $MEAS_SAMPLES frames"
        say "  source: SurfaceFlinger present timestamps, layer '$MEAS_LAYER'"
        [ "$MEAS_IDLE" = "1" ] && say "  note: the last frame set did not move (screen idle was likely)"
    else
        say "  no measurement. Unlock the phone, scroll a list, run again."
    fi
    verdict_line "$MEAS_FPS"
    say ""
    say "-- 4. boot service --"
    case "${SVC_STATUS:-}" in
        ok)          say "  status ok, $SVC_ACTIONS mode writes this boot" ;;
        fallback_60) say "  status fallback_60: the mode was not accepted, the phone is at 60 Hz" ;;
        no_120_mode) say "  status no_120_mode: the composer publishes no FHD 120 Hz mode" ;;
        disabled)    say "  status disabled: persist.sys.originos_display.enable=0" ;;
        "")          say "  not installed, or not run yet (no persist.sys.originos_display.status)" ;;
        *)           say "  status $SVC_STATUS" ;;
    esac
    [ -n "$SVC_LOG" ] && printf '%s\n' "$SVC_LOG" | sed 's/^/  log: /'
    say ""
}

# ------------------------------------------------------------------- reboot
reboot_and_wait() {
    say "rebooting. The phone comes back in about 40 to 90 s."
    adb reboot >/dev/null 2>&1
    sleep 5
    adb wait-for-device >/dev/null 2>&1
    local i=0
    while [ "$i" -lt "$REBOOT_TIMEOUT" ]; do
        if [ "$(adb_sh 'getprop sys.boot_completed')" = "1" ]; then
            break
        fi
        sleep 5
        i=$((i + 5))
    done
    if [ "$(adb_sh 'getprop sys.boot_completed')" != "1" ]; then
        err "the phone did not finish booting after ${REBOOT_TIMEOUT} s. Check it by hand."
        return 1
    fi
    # The boot service watches the rate for 90 s. Wait for it, so the reading
    # after the reboot is a reading of a settled screen, not of a race.
    say "booted. Waiting for the boot service to finish its watch loop (up to 120 s)."
    i=0
    while [ "$i" -lt 120 ]; do
        local up
        up=$(adb_sh 'cut -d. -f1 /proc/uptime')
        [ "${up:-0}" -ge 100 ] 2>/dev/null && break
        sleep 10
        i=$((i + 10))
    done
    say "settled."
    return 0
}

# --------------------------------------------------------------------- main
need_device

say "== OriginOS 7 / S20 - display verification =="
adb devices -l | sed -n '2,3p' | sed 's/^/  /'
say "  host date: $(date '+%Y-%m-%d %H:%M:%S')"

gather
print_report "now"
save_state "$STATE_BEFORE"

HELD="not tested"
exit_code=0

if [ "$DO_REBOOT" = "1" ]; then
    if ! measure_rate >/dev/null 2>&1; then
        err "no measurement before the reboot; the comparison would be meaningless."
        exit 4
    fi
    reboot_and_wait || exit 4
    gather
    print_report "after the reboot"
    save_state "$STATE_AFTER"

    before_id=$(state_field current_id "$STATE_BEFORE")
    after_id=$(state_field current_id "$STATE_AFTER")
    before_fps=$(state_field measured_fps "$STATE_BEFORE")
    after_fps=$(state_field measured_fps "$STATE_AFTER")

    say "-- 5. did the mode hold after the reboot? --"
    say "  before: ${before_id:-unknown} (${before_fps:-no measurement} Hz)"
    say "  after : ${after_id:-unknown} (${after_fps:-no measurement} Hz)"
    if [ -n "$after_fps" ] && awk -v f="$after_fps" 'BEGIN { exit !(f >= 110) }'; then
        HELD="yes: still a high-rate FHD mode after the reboot"
        say "  result: HELD. $HELD"
    else
        HELD="no: the rate is not 120 Hz after the reboot"
        say "  result: NOT HELD. $HELD"
        say "  If status is ok and the rate is 60, the vivo refresh service won the"
        say "  vote after the boot service finished. See docs/DISPLAY.md 2.6."
        exit_code=5
    fi
fi

say ""
say "== summary =="
say "  device        : ${MODEL:-?} (${DEVICE:-?})"
say "  active mode   : ${CUR_DESC}"
say "  measured      : ${MEAS_FPS:-none} Hz (${MEAS_SAMPLES} frames)"
say "  boot service  : ${SVC_STATUS:-not installed}"
say "  held reboot   : $HELD"
say "  state saved   : $STATE_BEFORE"
say ""
say "  Write the two numbers in hw/display/configs/modes.tsv and docs/DISPLAY.md."
say "  Rollback of the boot service: bash hw/display/verify/rollback.sh"

exit "$exit_code"
