#!/usr/bin/env bash
# selftest.sh - prove the verifier and the rollback without a phone.
#
# It puts a fake `adb` in a temp folder, feeds it canned dumps from a real
# S20 layout, and checks what display-verify.sh and rollback.sh print:
#
#   1. a 120 Hz phone            -> "120 Hz is real", target mode flagged
#   2. a 60 Hz phone             -> "verdict: 60 Hz"
#   3. a build with no 120 mode  -> "No 1080x2400 at 120 Hz mode is published."
#   4. --reboot, mode holds      -> "result: HELD", exit 0
#   5. --reboot, mode drops      -> "result: NOT HELD", exit 5
#   6. rollback --yes            -> peak/min set to 60.0, enable=0
#
# This proves the parsing, the measurement arithmetic and the verdict logic.
# It proves nothing about a real panel: the timestamps are synthetic.
#
# Usage: bash hw/display/verify/selftest.sh
# Exit: 0 all checks pass, 1 one or more failed.

set -uo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' 0

PASS=0
FAIL=0

check() {
    local name=$1 needle=$2 file=$3
    if grep -qF -- "$needle" "$file"; then
        printf '  PASS  %s\n' "$name"
        PASS=$((PASS + 1))
    else
        printf '  FAIL  %s (looked for: %s)\n' "$name" "$needle"
        printf '        in %s\n' "$file"
        FAIL=$((FAIL + 1))
    fi
}

check_exit() {
    local name=$1 want=$2 got=$3
    if [ "$want" = "$got" ]; then
        printf '  PASS  %s (exit %s)\n' "$name" "$got"
        PASS=$((PASS + 1))
    else
        printf '  FAIL  %s (wanted exit %s, got %s)\n' "$name" "$want" "$got"
        FAIL=$((FAIL + 1))
    fi
}

# --- fake adb ------------------------------------------------------------
# FAKE_DIR holds: scenario (before=120|60|none, after=...), and a "rebooted"
# marker that `adb reboot` creates. Every answer is read from that state.
mkdir -p "$TMP/bin"
cat >"$TMP/bin/adb" <<'FAKEADB'
#!/bin/sh
D="$FAKE_DIR"
[ -f "$D/rebooted" ] && cur=$(sed -n 's/^after=//p' "$D/scenario") || cur=$(sed -n 's/^before=//p' "$D/scenario")
[ -z "$cur" ] && cur=none

step() {
    case "$cur" in
        120) echo 8333333 ;;
        60)  echo 16666666 ;;
        *)   echo 16666666 ;;
    esac
}

active_id() {
    case "$cur" in
        120) echo 3 ;;
        60)  echo 1 ;;
        *)   echo 1 ;;
    esac
}

case "$1" in
    get-state) echo device; exit 0 ;;
    devices)
        echo "List of devices attached"
        echo "FAKE123 device product:x1s model:SM_G980F device:x1s transport_id:1"
        exit 0 ;;
    reboot)
        : >"$D/rebooted"
        exit 0 ;;
    shell)
        shift
        cmd="$*"
        case "$cmd" in
            "getprop ro.product.model") echo "SM-G980F" ;;
            "getprop ro.product.device") echo "x1s" ;;
            "getprop sys.boot_completed") echo 1 ;;
            "getprop persist.sys.originos_display.status") echo ok ;;
            "getprop persist.sys.originos_display.actions") echo 2 ;;
            setprop*) set -- $cmd; shift; printf '%s=%s\n' "$1" "$2" >>"$D/props" ;;
            getprop*) set -- $cmd; shift; sed -n "s/^$1=//p" "$D/props" 2>/dev/null | tail -n 1 ;;
            "settings put"*) set -- $cmd; printf 'settings_%s=%s\n' "$4" "$5" >>"$D/props" ;;
            "settings get"*) set -- $cmd; sed -n "s/^settings_$4=//p" "$D/props" 2>/dev/null | tail -n 1 ;;
            "cut -d. -f1 /proc/uptime") echo 150 ;;
            *"tail -n 4"*) echo "12-12 22:00:01 held: id=3 1080x2400 fps=120.00001" ;;
            *"display_mode"*) echo "/sys/class/panel_drv/panel_drv_0/display_mode=3" ;;
            "cmd display get-displays") echo "Display 0: mDisplayId=0 activeModeId=$(active_id)" ;;
            *"dumpsys display"*)
                if [ "$cur" = "none" ]; then
                    echo 'mSupportedModes=[{id=1, width=1440, height=3200, fps=60.000004}, {id=2, width=1440, height=3200, fps=48.0}]'
                    echo 'mBaseDisplayInfo=DisplayInfo{, modeId 1}'
                else
                    echo 'mSupportedModes=[{id=1, width=1440, height=3200, fps=60.000004}, {id=2, width=1440, height=3200, fps=48.0}, {id=3, width=1080, height=2400, fps=120.00001}, {id=5, width=1080, height=2400, fps=60.0}, {id=7, width=720, height=1600, fps=120.0}]'
                    echo 'mBaseDisplayInfo=DisplayInfo{, modeId '"$(active_id)"'}'
                fi ;;
            *"SurfaceFlinger --list"*) echo "SurfaceView[FakeApp]#0" ;;
            *"--latency"*)
                echo 8000000
                awk -v step="$(step)" 'BEGIN { t = 1000000000; for (i = 0; i < 128; i++) { printf "0 %d %d\n", t, t; t += step } }' ;;
            *) echo "" ;;
        esac
        exit 0 ;;
    *) exit 0 ;;
esac
FAKEADB
chmod +x "$TMP/bin/adb"

run_verify() {
    FAKE_DIR="$1" PATH="$TMP/bin:$PATH" bash "$HERE/display-verify.sh" --out "$1/report" 2>&1
}

run_verify_reboot() {
    FAKE_DIR="$1" PATH="$TMP/bin:$PATH" bash "$HERE/display-verify.sh" --reboot --out "$1/report" 2>&1
}

new_case() {
    local dir="$TMP/$1" before=$2 after=$3
    mkdir -p "$dir"
    printf 'before=%s\nafter=%s\n' "$before" "$after" >"$dir/scenario"
    : >"$dir/props"
    printf '%s' "$dir"
}

echo "fake adb in: $TMP"
echo ""

echo "case 1: a phone at 120 Hz"
d=$(new_case c1 120 120)
run_verify "$d" >"$d/out.txt"
check "target mode flagged"      "<- FHD 120 Hz, the target" "$d/out.txt"
check "active mode read"         "id=3 1080x2400 @ 120.00001 Hz" "$d/out.txt"
check "measured 120"             "120.0 Hz, median interval 8.33 ms" "$d/out.txt"
check "verdict 120"              "verdict: 120 Hz is real" "$d/out.txt"
check "service status ok"        "status ok, 2 mode writes this boot" "$d/out.txt"

echo ""
echo "case 2: a phone at 60 Hz"
d=$(new_case c2 60 60)
run_verify "$d" >"$d/out.txt"
check "measured 60"              "60.0 Hz, median interval 16.67 ms" "$d/out.txt"
check "verdict 60"               "verdict: 60 Hz" "$d/out.txt"

echo ""
echo "case 3: a build with no 1080x2400@120 mode"
d=$(new_case c3 none none)
run_verify "$d" >"$d/out.txt"
check "no target mode"           "No 1080x2400 at 120 Hz mode is published." "$d/out.txt"

echo ""
echo "case 4: --reboot, the mode holds"
d=$(new_case c4 120 120)
run_verify_reboot "$d" >"$d/out.txt"
check "held"                     "result: HELD" "$d/out.txt"
check "summary held"             "held reboot   : yes" "$d/out.txt"
check_exit "held exit"           0 "$?"

echo ""
echo "case 5: --reboot, the mode drops to 60"
d=$(new_case c5 120 60)
FAKE_DIR="$d" PATH="$TMP/bin:$PATH" bash "$HERE/display-verify.sh" --reboot --out "$d/report" >"$d/out.txt" 2>&1
rc=$?
check "not held"                 "result: NOT HELD" "$d/out.txt"
check_exit "not held exit"       5 "$rc"

echo ""
echo "case 6: rollback"
d=$(new_case c6 120 120)
FAKE_DIR="$d" PATH="$TMP/bin:$PATH" bash "$HERE/rollback.sh" --yes >"$d/rollback.txt" 2>&1
check "preferred mode cleared"   "clear-user-preferred-display-mode sent" "$d/rollback.txt"
check "60.0 written"             "peak_refresh_rate=60.0" "$d/rollback.txt"
check "enable=0"                 "persist.sys.originos_display.enable=0" "$d/rollback.txt"

echo ""
echo "cases: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ] || exit 1
exit 0
