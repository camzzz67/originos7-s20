#!/sbin/sh
# capture.sh - read-only capture of one boot-log phase on the phone.
#
# Usage: sh capture.sh <pre|post> <run-id>
#
# Writes into /sdcard/boot-log-kit/runs/<run-id>/<phase>/ (or the directory
# given by BOOT_LOG_KIT_DIR). It reads logs only and never writes a partition.
# A missing source is recorded in inventory.txt and does not stop the capture.

set -u

PHASE="${1:-}"
RUN_ID="${2:-}"
case "$PHASE" in
    pre|post) ;;
    *) echo "usage: sh capture.sh <pre|post> <run-id>" >&2; exit 2 ;;
esac
[ -n "$RUN_ID" ] || { echo "capture.sh: missing run id" >&2; exit 2; }

KIT_DIR="${BOOT_LOG_KIT_DIR:-/sdcard/boot-log-kit}"
PSTORE_DIR="${BOOT_LOG_PSTORE_DIR:-/sys/fs/pstore}"
PROC_DIR="${BOOT_LOG_PROC_DIR:-/proc}"
TWRP_TMP="${BOOT_LOG_TWRP_TMP:-/tmp}"
TWRP_CACHE="${BOOT_LOG_TWRP_CACHE:-/cache/recovery}"

RUN_DIR="$KIT_DIR/runs/$RUN_ID/$PHASE"
mkdir -p "$RUN_DIR/context" "$RUN_DIR/twrp" "$RUN_DIR/pstore" || exit 1
INV="$RUN_DIR/inventory.txt"
: > "$INV"

note() {
    printf '%s\n' "$*" >> "$INV"
}

bytes_of() {
    wc -c < "$1" 2>/dev/null | tr -d ' \r\n'
}

sha_of() {
    if command -v sha256sum >/dev/null 2>&1; then
        sha256sum "$1" 2>/dev/null | cut -d' ' -f1
    elif command -v toybox >/dev/null 2>&1; then
        toybox sha256sum "$1" 2>/dev/null | cut -d' ' -f1
    elif command -v busybox >/dev/null 2>&1; then
        busybox sha256sum "$1" 2>/dev/null | cut -d' ' -f1
    else
        echo "unavailable"
    fi
}

# copy_one <source path> <path relative to the phase directory>
copy_one() {
    src="$1"
    rel="$2"
    dst="$RUN_DIR/$rel"
    mkdir -p "$(dirname "$dst")" 2>/dev/null || true
    if [ ! -e "$src" ]; then
        note "MISSING	$rel	$src"
        return 1
    fi
    if [ ! -r "$src" ]; then
        note "UNREADABLE	$rel	$src"
        return 1
    fi
    rm -f "$RUN_DIR/.copy.err"
    if ! cat "$src" > "$dst" 2>"$RUN_DIR/.copy.err"; then
        err=$(tr '\n\r' '  ' < "$RUN_DIR/.copy.err" 2>/dev/null)
        rm -f "$dst" "$RUN_DIR/.copy.err"
        note "FAILED	$rel	$src	$err"
        return 1
    fi
    rm -f "$RUN_DIR/.copy.err"
    n=$(bytes_of "$dst")
    if [ "${n:-0}" -gt 0 ]; then
        note "FOUND	$rel	$n	$(sha_of "$dst")	$src"
    else
        note "EMPTY	$rel	0	-	$src"
    fi
    return 0
}

# 1. pstore / ramoops: everything that survives in the reserved RAM region.
if [ -d "$PSTORE_DIR" ]; then
    ls -la "$PSTORE_DIR" > "$RUN_DIR/pstore-listing.txt" 2>&1 || true
    pcount=0
    for f in "$PSTORE_DIR"/*; do
        [ -e "$f" ] || continue
        [ -d "$f" ] && continue
        name=$(basename "$f")
        copy_one "$f" "pstore/$name"
        pcount=$((pcount + 1))
    done
    if [ "$pcount" -eq 0 ]; then
        note "EMPTY	$PSTORE_DIR	no pstore file is present"
    fi
else
    note "MISSING	$PSTORE_DIR	pstore directory absent"
fi

# 2. last_kmsg: procfs and the recovery copy.
copy_one "$PROC_DIR/last_kmsg" "last_kmsg.proc.txt"
copy_one "$TWRP_CACHE/last_kmsg" "last_kmsg.cache.txt"

# 3. dmesg of the running recovery or Android kernel, when the command exists.
if command -v dmesg >/dev/null 2>&1; then
    rm -f "$RUN_DIR/.dmesg.err"
    if dmesg > "$RUN_DIR/dmesg.txt" 2>"$RUN_DIR/.dmesg.err"; then
        rm -f "$RUN_DIR/.dmesg.err"
        dn=$(bytes_of "$RUN_DIR/dmesg.txt")
        if [ "${dn:-0}" -gt 0 ]; then
            note "FOUND	dmesg.txt	$dn	$(sha_of "$RUN_DIR/dmesg.txt")	dmesg"
        else
            note "EMPTY	dmesg.txt	0	-	dmesg"
        fi
    else
        derr=$(tr '\n\r' '  ' < "$RUN_DIR/.dmesg.err" 2>/dev/null)
        rm -f "$RUN_DIR/dmesg.txt" "$RUN_DIR/.dmesg.err"
        note "FAILED	dmesg.txt	dmesg	$derr"
    fi
else
    note "MISSING	dmesg	dmesg command absent in this shell"
fi

# 4. TWRP logs: current session and the copy kept across a reboot.
copy_one "$TWRP_TMP/recovery.log" "twrp/recovery.log"
copy_one "$TWRP_TMP/recovery.log.old" "twrp/recovery.log.old"
copy_one "$TWRP_CACHE/last_log" "twrp/last_log"
copy_one "$TWRP_CACHE/last_log.old" "twrp/last_log.old"

# 5. Context: what the phone is, at capture time.
copy_one "$PROC_DIR/cmdline" "context/cmdline.txt"
copy_one "$PROC_DIR/version" "context/version.txt"
copy_one "$PROC_DIR/uptime" "context/uptime.txt"
copy_one "$PROC_DIR/mounts" "context/mounts.txt"

if command -v getprop >/dev/null 2>&1; then
    if getprop > "$RUN_DIR/context/getprop.txt" 2>/dev/null; then
        gn=$(bytes_of "$RUN_DIR/context/getprop.txt")
        note "FOUND	context/getprop.txt	${gn:-0}	$(sha_of "$RUN_DIR/context/getprop.txt")	getprop"
    else
        rm -f "$RUN_DIR/context/getprop.txt"
        note "FAILED	context/getprop.txt	getprop"
    fi
else
    note "MISSING	context/getprop.txt	getprop command absent"
fi

stamp=$(date -u '+%Y-%m-%dT%H:%M:%SZ' 2>/dev/null || date '+%Y-%m-%dT%H:%M:%S')
printf '%s\n' "$stamp" > "$RUN_DIR/context/date-utc.txt"

# 6. Post phase only: Android logcat when Android finished booting.
if [ "$PHASE" = "post" ]; then
    boot=""
    if command -v getprop >/dev/null 2>&1; then
        boot=$(getprop sys.boot_completed 2>/dev/null | tr -d '\r\n')
    fi
    if [ "$boot" = "1" ] && command -v logcat >/dev/null 2>&1; then
        rm -f "$RUN_DIR/.logcat.err"
        if logcat -d -b all > "$RUN_DIR/logcat.txt" 2>"$RUN_DIR/.logcat.err"; then
            rm -f "$RUN_DIR/.logcat.err"
            ln=$(bytes_of "$RUN_DIR/logcat.txt")
            if [ "${ln:-0}" -gt 0 ]; then
                note "FOUND	logcat.txt	$ln	$(sha_of "$RUN_DIR/logcat.txt")	logcat -d -b all"
            else
                note "EMPTY	logcat.txt	0	-	logcat -d -b all"
            fi
        else
            lerr=$(tr '\n\r' '  ' < "$RUN_DIR/.logcat.err" 2>/dev/null)
            rm -f "$RUN_DIR/logcat.txt" "$RUN_DIR/.logcat.err"
            note "FAILED	logcat.txt	logcat -d -b all	$lerr"
        fi
    else
        note "SKIPPED	logcat.txt	phase=$PHASE sys.boot_completed=${boot:-unset}"
    fi
fi

{
    echo "phase: $PHASE"
    echo "run_id: $RUN_ID"
    echo "date_utc: $stamp"
    echo "kit_dir: $KIT_DIR"
    echo "pstore_dir: $PSTORE_DIR"
    echo "proc_dir: $PROC_DIR"
} > "$RUN_DIR/capture.txt"

rm -f "$RUN_DIR/.copy.err" "$RUN_DIR/.dmesg.err" "$RUN_DIR/.logcat.err"
exit 0
