#!/bin/sh
# run-pc.sh - drive the boot-log kit on the S20 from the PC in TWRP.
#
# Usage, from the repository root (Git Bash, WSL or Linux):
#   sh tools/device/boot-log-kit/run-pc.sh
#   sh tools/device/boot-log-kit/run-pc.sh --serial <SERIAL>
#   sh tools/device/boot-log-kit/run-pc.sh --resume <RUN_ID>
#   sh tools/device/boot-log-kit/run-pc.sh --wait 1800
#   sh tools/device/boot-log-kit/run-pc.sh --out reports/device
#
# What it does:
#   1. checks adb, the phone in TWRP, and the kit files in LF;
#   2. pushes capture.sh, arm.sh and post.sh as files to /sdcard/boot-log-kit;
#   3. starts arm.sh with setsid and waits for runs/<id>/pre.done;
#   4. arm.sh runs "reboot system"; this script waits for the phone to leave
#      and come back (TWRP recovery or booted Android);
#   5. starts post.sh with setsid and waits for runs/<id>/post.done;
#   6. pulls runs/<id>/ into reports/device/<id>/ and writes MANIFEST.md and
#      SHA256SUMS, and decodes pstore *.enc.z files when python3 is present.
#
# Nothing is written to a partition. Only /sdcard/boot-log-kit is written on
# the phone, and the phone is rebooted once to the system.
#
# Exit codes:
#   0  pre and post captured, pulled, manifest and hashes written
#   1  logs pulled, but pre.done or post.done is missing or reports an error
#   2  no adb, no device, phone not in TWRP, or wrong input
#   3  the phone did not leave or did not return within --wait seconds
#   4  the report directory or a pulled file could not be written

set -u

HERE=$(cd "$(dirname "$0")" && pwd) || exit 2
REPO=$(cd "$HERE/../../.." && pwd) || exit 2
REMOTE="/sdcard/boot-log-kit"
KIT_FILES="capture.sh arm.sh post.sh"

SERIAL=""
WAIT_RETURN=1200
OUT="$REPO/reports/device"
RUN_ID=""
RESUME=""
STATE=""

say() { printf '%s\n' "$*"; }

die() {
    msg="$1"
    code="${2:-2}"
    printf 'STOP: %s\n' "$msg" >&2
    exit "$code"
}

usage() {
    sed -n '2,35p' "$0" | sed 's/^# \{0,1\}//'
}

while [ $# -gt 0 ]; do
    case "$1" in
        -h|--help)
            usage
            exit 0
            ;;
        --serial)
            [ $# -ge 2 ] || die "--serial needs a value" 2
            SERIAL="$2"
            shift 2
            ;;
        --wait)
            [ $# -ge 2 ] || die "--wait needs a number of seconds" 2
            case "$2" in
                ''|*[!0-9]*) die "--wait needs a number of seconds" 2 ;;
            esac
            WAIT_RETURN="$2"
            shift 2
            ;;
        --out)
            [ $# -ge 2 ] || die "--out needs a directory" 2
            OUT="$2"
            shift 2
            ;;
        --run-id)
            [ $# -ge 2 ] || die "--run-id needs a value" 2
            RUN_ID="$2"
            shift 2
            ;;
        --resume)
            [ $# -ge 2 ] || die "--resume needs a run id" 2
            RESUME="$2"
            shift 2
            ;;
        *)
            die "unknown option: $1 (use --help)" 2
            ;;
    esac
done

case "$OUT" in
    /*) ;;
    *) OUT="$REPO/$OUT" ;;
esac

# --------------------------------------------------------------- host checks
command -v adb >/dev/null 2>&1 || die "adb is not on PATH: install Android Platform-Tools" 2
command -v find >/dev/null 2>&1 || die "find is missing" 2
command -v sort >/dev/null 2>&1 || die "sort is missing" 2
command -v cp >/dev/null 2>&1 || die "cp is missing" 2
command -v mktemp >/dev/null 2>&1 || die "mktemp is missing" 2

if command -v sha256sum >/dev/null 2>&1; then
    HASH_TOOL="sha256sum"
elif command -v shasum >/dev/null 2>&1; then
    HASH_TOOL="shasum"
else
    die "sha256sum or shasum is required on the PC" 2
fi

hash_of() {
    if [ "$HASH_TOOL" = "sha256sum" ]; then
        sha256sum "$1" | cut -d' ' -f1
    else
        shasum -a 256 "$1" | cut -d' ' -f1
    fi
}

check_lf() {
    for f in $KIT_FILES; do
        [ -f "$HERE/$f" ] || die "missing kit file: $f" 2
        if ! tr -d '\r' < "$HERE/$f" | cmp -s - "$HERE/$f"; then
            die "$f contains CR characters: keep the kit files in LF" 2
        fi
    done
}

check_lf

# On Windows, Git Bash converts arguments that look like POSIX paths before it
# starts a native program. adb remote paths such as /sdcard/... must reach adb
# unchanged, while local host paths are converted to Windows paths when a
# native adb.exe expects them.
native_path() {
    if command -v cygpath >/dev/null 2>&1; then
        cygpath -w "$1"
    else
        printf '%s\n' "$1"
    fi
}

# --------------------------------------------------------------- adb helpers
adb_run() {
    if [ -n "$SERIAL" ]; then
        MSYS_NO_PATHCONV=1 MSYS2_ARG_CONV_EXCL='*' adb -s "$SERIAL" "$@"
    else
        MSYS_NO_PATHCONV=1 MSYS2_ARG_CONV_EXCL='*' adb "$@"
    fi
}

device_online() {
    adb_run get-state >/dev/null 2>&1
}

getprop_val() {
    adb_run shell "getprop $1 2>/dev/null" 2>/dev/null | tr -d '\r' | sed -n '1p'
}

device_mode() {
    if ! device_online; then
        echo "offline"
        return 0
    fi
    twrp_boot=$(getprop_val ro.twrp.boot)
    twrp_ver=$(getprop_val ro.twrp.version)
    android_boot=$(getprop_val sys.boot_completed)
    if [ "$twrp_boot" = "1" ] || [ -n "$twrp_ver" ]; then
        echo "recovery"
        return 0
    fi
    if [ "$android_boot" = "1" ]; then
        echo "android"
        return 0
    fi
    echo "booting"
}

device_serial() {
    if [ -n "$SERIAL" ]; then
        echo "$SERIAL"
    else
        adb_run get-serialno 2>/dev/null | tr -d '\r'
    fi
}

valid_run_id() {
    case "$1" in
        ''|*[!A-Za-z0-9._-]*) return 1 ;;
    esac
    return 0
}

push_kit() {
    adb_run shell "mkdir -p $REMOTE/runs/$RUN_ID" >/dev/null 2>&1 \
        || die "cannot create $REMOTE/runs/$RUN_ID on the phone" 2
    if ! adb_run shell "command -v setsid >/dev/null 2>&1" >/dev/null 2>&1; then
        die "setsid is not available in the device shell" 2
    fi
    for f in $KIT_FILES; do
        adb_run push "$(native_path "$HERE/$f")" "$REMOTE/$f" >/dev/null 2>&1 \
            || die "adb push failed for $f" 2
    done
}

launch_remote() {
    script="$1"
    logfile="$2"
    # The script is a pushed file, never sent inline. setsid detaches it from
    # the adb shell session; the redirections close the adb pipes; the marker
    # file tells this PC script when a phase is finished.
    adb_run shell "setsid sh $REMOTE/$script $RUN_ID </dev/null >$REMOTE/runs/$RUN_ID/$logfile 2>&1 &" \
        >/dev/null 2>&1 || die "cannot start $script on the phone" 2
}

# wait_marker <marker name> <seconds> <break|nobreak>
# Prints the marker content on success.
wait_marker() {
    marker="$1"
    max="$2"
    mode="$3"
    waited=0
    offline=0
    while [ "$waited" -lt "$max" ]; do
        if device_online; then
            offline=0
            content=$(adb_run shell "if [ -s $REMOTE/runs/$RUN_ID/$marker ]; then cat $REMOTE/runs/$RUN_ID/$marker; fi" 2>/dev/null | tr -d '\r')
            if [ -n "$content" ]; then
                printf '%s\n' "$content"
                return 0
            fi
        else
            offline=$((offline + 1))
            if [ "$mode" = "break" ] && [ "$offline" -ge 3 ]; then
                return 1
            fi
        fi
        sleep 1
        waited=$((waited + 1))
    done
    return 1
}

marker_status() {
    printf '%s\n' "$1" | sed -n 's/^status=//p' | sed -n '1p'
}

wait_ready() {
    max="$1"
    waited=0
    while [ "$waited" -lt "$max" ]; do
        m=$(device_mode)
        if [ "$m" = "recovery" ] || [ "$m" = "android" ]; then
            STATE="$m"
            return 0
        fi
        sleep 2
        waited=$((waited + 2))
    done
    return 1
}

# Pull the remote run directory into a temporary directory, then merge it into
# reports/device/<run-id>/.
pull_run() {
    FINAL="$OUT/$RUN_ID"
    mkdir -p "$OUT" || die "cannot create $OUT" 4
    TMP=$(mktemp -d "${TMPDIR:-/tmp}/boot-log-kit.XXXXXX") || die "cannot create a temporary directory" 4
    if ! adb_run pull "$REMOTE/runs/$RUN_ID" "$(native_path "$TMP/pull")" >/dev/null 2>&1; then
        # A missing optional file can make adb return non-zero after copying
        # the rest; the checks below decide whether the pull is usable.
        :
    fi
    if [ -d "$TMP/pull/pre" ] || [ -f "$TMP/pull/pre.done" ] || [ -f "$TMP/pull/arm.log" ]; then
        SRC="$TMP/pull"
    elif [ -d "$TMP/pull/$RUN_ID" ]; then
        SRC="$TMP/pull/$RUN_ID"
    else
        rm -rf "$TMP"
        die "adb pull produced no run directory for $RUN_ID" 4
    fi
    mkdir -p "$FINAL" || { rm -rf "$TMP"; die "cannot create $FINAL" 4; }
    cp -R "$SRC/." "$FINAL/" || { rm -rf "$TMP"; die "cannot copy pulled logs to $FINAL" 4; }
    rm -rf "$TMP"
}

decode_pstore() {
    FINAL="$OUT/$RUN_ID"
    if ! command -v python3 >/dev/null 2>&1; then
        return 0
    fi
    notes="$FINAL/decode-notes.txt"
    rm -f "$notes"
    ( cd "$FINAL" && find . -type f -name '*.enc.z' | LC_ALL=C sort ) | while IFS= read -r rel; do
        clean=${rel#./}
        raw="$FINAL/$clean"
        out="${raw%.enc.z}.decoded.txt"
        if python3 "$HERE/decode-ramoops.py" "$raw" > "$out" 2>/dev/null && [ -s "$out" ]; then
            :
        else
            rm -f "$out"
            printf 'decode failed: %s\n' "$clean" >> "$notes"
        fi
    done
    if [ -s "$notes" ]; then
        :
    else
        rm -f "$notes"
    fi
}

write_manifest() {
    FINAL="$OUT/$RUN_ID"
    DEV_SERIAL=$(device_serial)
    HOST_NOW=$(date -u '+%Y-%m-%dT%H:%M:%SZ' 2>/dev/null || date '+%Y-%m-%dT%H:%M:%S')
    PRE_STATUS=""
    POST_STATUS=""
    if [ -f "$FINAL/pre.done" ]; then
        PRE_STATUS=$(sed -n 's/^status=//p' "$FINAL/pre.done" | tr -d '\r' | sed -n '1p')
    fi
    if [ -f "$FINAL/post.done" ]; then
        POST_STATUS=$(sed -n 's/^status=//p' "$FINAL/post.done" | tr -d '\r' | sed -n '1p')
    fi

    FILES_TMP="$FINAL/.manifest-files.tmp"
    : > "$FILES_TMP"
    ( cd "$FINAL" && find . -type f ! -name 'MANIFEST.md' ! -name 'SHA256SUMS' | LC_ALL=C sort ) | while IFS= read -r rel; do
        clean=${rel#./}
        bytes=$(wc -c < "$FINAL/$clean" | tr -d ' ')
        hash=$(hash_of "$FINAL/$clean")
        printf '| `%s` | %s | `%s` |\n' "$clean" "$bytes" "$hash" >> "$FILES_TMP"
    done

    {
        echo "# Boot log capture - $RUN_ID"
        echo
        echo "- Date (UTC, PC): $HOST_NOW"
        echo "- Run ID: \`$RUN_ID\`"
        echo "- Serial: \`${DEV_SERIAL:-unknown}\`"
        echo "- State when the post capture started: \`${STATE:-unknown}\`"
        echo "- \`pre.done\` status: \`${PRE_STATUS:-missing}\`"
        echo "- \`post.done\` status: \`${POST_STATUS:-missing}\`"
        echo "- Hash file: \`SHA256SUMS\` (covers every file except itself)"
        echo
        echo "The run captures the phone in two phases: \`pre/\` is taken in TWRP"
        echo "before \`reboot system\`; \`post/\` is taken after the phone returns."
        echo "Each phase has an \`inventory.txt\` that lists every source as FOUND,"
        echo "EMPTY, MISSING, UNREADABLE, FAILED or SKIPPED. An absent pstore or"
        echo "\`/proc/last_kmsg\` is recorded there, not hidden."
        echo
        echo "## Files"
        echo
        echo "| File | Bytes | SHA-256 |"
        echo "|---|---:|---|"
        cat "$FILES_TMP"
        echo
        echo "## Pre-reboot inventory"
        echo
        echo '```'
        if [ -f "$FINAL/pre/inventory.txt" ]; then cat "$FINAL/pre/inventory.txt"; else echo "(pre/inventory.txt missing)"; fi
        echo '```'
        echo
        echo "## Post-reboot inventory"
        echo
        echo '```'
        if [ -f "$FINAL/post/inventory.txt" ]; then cat "$FINAL/post/inventory.txt"; else echo "(post/inventory.txt missing)"; fi
        echo '```'
        echo
        echo "## Markers"
        echo
        echo "\`pre.done\`:"
        echo
        echo '```'
        if [ -f "$FINAL/pre.done" ]; then cat "$FINAL/pre.done"; else echo "(missing)"; fi
        echo '```'
        echo
        echo "\`post.done\`:"
        echo
        echo '```'
        if [ -f "$FINAL/post.done" ]; then cat "$FINAL/post.done"; else echo "(missing)"; fi
        echo '```'
    } > "$FINAL/MANIFEST.md" || die "cannot write $FINAL/MANIFEST.md" 4
    rm -f "$FILES_TMP"

    (
        cd "$FINAL" || exit 1
        find . -type f ! -name 'SHA256SUMS' | LC_ALL=C sort | while IFS= read -r rel; do
            clean=${rel#./}
            printf '%s  %s\n' "$(hash_of "$FINAL/$clean")" "$clean"
        done
    ) > "$FINAL/SHA256SUMS" || die "cannot write $FINAL/SHA256SUMS" 4

    if [ "$PRE_STATUS" = "0" ] && [ "$POST_STATUS" = "0" ]; then
        RESULT=0
    else
        RESULT=1
    fi
    return "$RESULT"
}

# ------------------------------------------------------------------ main flow
say "BOOT-LOG-KIT - two-phase boot log capture for the Galaxy S20 (x1s)"
say "kit: $HERE"
say "phone: $REMOTE"

if [ -n "$RESUME" ]; then
    valid_run_id "$RESUME" || die "invalid run id for --resume: $RESUME" 2
    RUN_ID="$RESUME"
    RUNNED=1
else
    if [ -z "$RUN_ID" ]; then
        RUN_ID=$(date -u '+%Y%m%d-%H%M%S' 2>/dev/null || date '+%Y%m%d-%H%M%S')
    fi
    valid_run_id "$RUN_ID" || die "invalid run id: $RUN_ID" 2
    base_id="$RUN_ID"
    n=2
    while [ -e "$OUT/$RUN_ID" ]; do
        RUN_ID="$base_id-$n"
        n=$((n + 1))
    done
    valid_run_id "$RUN_ID" || die "invalid run id: $RUN_ID" 2
    RUNNED=0
fi

if ! device_online; then
    die "no device answers adb: connect the S20, boot TWRP, run 'adb devices'" 2
fi

if [ "$RUNNED" -eq 0 ]; then
    MODE=$(device_mode)
    if [ "$MODE" != "recovery" ]; then
        die "the phone is not in TWRP (state: $MODE): boot TWRP first" 2
    fi
    say "run id: $RUN_ID"
    say "state : TWRP recovery"
    say "step 1/5: pushing the kit files"
    push_kit

    say "step 2/5: starting arm.sh with setsid (capture pre, marker, reboot system)"
    launch_remote arm.sh arm.log
    pre_marker=$(wait_marker pre.done 90 break) || pre_marker=""
    if [ -n "$pre_marker" ]; then
        pre_rc=$(marker_status "$pre_marker")
        say "  pre.done found (status=${pre_rc:-unknown})"
        if [ "$pre_rc" != "0" ]; then
            die "arm.sh reported status $pre_rc before reboot; check $REMOTE/runs/$RUN_ID/arm.log" 2
        fi
    else
        say "  pre.done not read before the device left; it stays on /sdcard for the pull"
    fi

    say "step 3/5: waiting for the phone to leave TWRP"
    waited=0
    offline=0
    while [ "$waited" -lt 120 ]; do
        if device_online; then
            offline=0
        else
            offline=$((offline + 1))
            if [ "$offline" -ge 2 ]; then
                break
            fi
        fi
        sleep 1
        waited=$((waited + 1))
    done
    if [ "$offline" -lt 2 ]; then
        die "the phone stayed in TWRP for 120 s after arm.sh; check $REMOTE/runs/$RUN_ID/arm.log" 3
    fi
    say "  phone disconnected; waiting for its return (timeout ${WAIT_RETURN}s)"

    start=$(date +%s)
    last_report=0
    STATE=""
    while :; do
        elapsed=$(( $(date +%s) - start ))
        if [ "$elapsed" -ge "$WAIT_RETURN" ]; then
            break
        fi
        m=$(device_mode)
        if [ "$m" = "recovery" ] || [ "$m" = "android" ]; then
            STATE="$m"
            break
        fi
        if [ "$elapsed" -ge $((last_report + 30)) ]; then
            say "  ... ${elapsed}s: waiting for the phone (state: $m)"
            last_report=$elapsed
        fi
        sleep 2
    done
    if [ -z "$STATE" ]; then
        say ""
        say "The phone did not come back within ${WAIT_RETURN}s."
        say "It keeps its pre-reboot capture in $REMOTE/runs/$RUN_ID on /sdcard."
        die "when the phone is back in TWRP, run: sh tools/device/boot-log-kit/run-pc.sh --resume $RUN_ID" 3
    fi
    say "  phone is back in state: $STATE"
else
    say "resume run id: $RUN_ID"
    say "step 1/5: pushing the kit files"
    push_kit
    if ! wait_ready 300; then
        die "the phone did not reach TWRP or booted Android within 300 s" 3
    fi
    say "  state: $STATE"
fi

say "step 4/5: starting post.sh with setsid (capture new logs and write post.done)"
launch_remote post.sh post.log
post_marker=$(wait_marker post.done 180 nobreak) || post_marker=""
if [ -n "$post_marker" ]; then
    post_rc=$(marker_status "$post_marker")
    say "  post.done found (status=${post_rc:-unknown})"
else
    say "  warning: post.done was not seen within 180 s; pulling what exists"
fi

say "step 5/5: pulling logs and writing the manifest"
pull_run
decode_pstore
say "report: $OUT/$RUN_ID"
say "manifest: $OUT/$RUN_ID/MANIFEST.md"
say "hashes:   $OUT/$RUN_ID/SHA256SUMS"
if write_manifest; then
    rc=0
else
    rc=1
fi
if [ "$rc" -eq 0 ]; then
    say "result: pre and post captured (status 0)."
else
    say "result: logs pulled, but pre.done or post.done is missing or reports an error."
fi
exit "$rc"
