#!/bin/sh
# first-boot-capture.sh - collect everything that explains a failed start.
#
# Run it on the PC, with the phone in TWRP and adb working. It reads only: no
# partition is written, nothing is erased.
#
#   sh tools/device/first-boot-capture.sh
#   sh tools/device/first-boot-capture.sh --serial R58M --out /tmp/capture
#   sh tools/device/first-boot-capture.sh --images /sdcard/OriginOS7-images
#
# It writes one directory and one zip: the directory holds raw and text files,
# the zip is what you send. resume.txt at the top of both says what was found
# and what was missing.
#
# Exit codes:
#   0  the zip is written and every item was found
#   1  the zip is written, some items were missing (resume.txt lists them)
#   2  no adb, or no device
#   3  the output directory or the zip could not be written
#
# It needs adb, sha256sum, and zip (or python3 for the zip).

set -u

STAMP=$(date +%Y%m%d-%H%M%S 2>/dev/null || echo unknown)
OUT=""
SERIAL=""
IMAGES="/sdcard/OriginOS7-images"
PARTS="system system_ext product vendor odm"
NODE="/dev/block/by-name"

say()  { printf '%s\n' "$*"; }
rule() { printf '%s\n' "------------------------------------------------------------"; }
die()  { printf 'STOP: %s\n' "$*" >&2; exit "$2"; }

while [ $# -gt 0 ]; do
    case "$1" in
        -h|--help) sed -n '2,23p' "$0" | sed 's/^# \{0,1\}//'; exit 2 ;;
        --serial)  [ $# -ge 2 ] || die "--serial needs a value" 2; SERIAL=$2; shift 2 ;;
        --out)     [ $# -ge 2 ] || die "--out needs a directory" 2; OUT=$2; shift 2 ;;
        --images)  [ $# -ge 2 ] || die "--images needs a directory" 2; IMAGES=$2; shift 2 ;;
        *)         die "unknown option: $1" 2 ;;
    esac
done
case "$OUT" in "") OUT="$PWD/first-boot-$STAMP" ;; esac

say ""
say "FIRST-BOOT-CAPTURE - read-only collection for a failed start"
rule

command -v adb >/dev/null 2>&1 || die "adb is not on PATH: install platform-tools (Debian/Ubuntu: sudo apt install adb)" 2
command -v sha256sum >/dev/null 2>&1 || die "sha256sum is missing: sudo apt install coreutils" 2

if [ -n "$SERIAL" ]; then ADB="adb -s $SERIAL"; else ADB="adb"; fi

if ! $ADB get-state >/dev/null 2>&1; then
    die "no device answers adb: boot the phone into TWRP, connect the cable, run 'adb devices'" 2
fi

mkdir -p "$OUT/raw" "$OUT/text" || die "cannot create $OUT" 3

FOUND="$OUT/.found"
: > "$FOUND"

note() { printf '%s\n' "$*" >> "$FOUND"; }
# An optional item is a second place that may hold the same evidence (the
# /sys/fs/pstore directory already carries console-ramoops*, and last_kmsg is
# a legacy name). Its absence does not make the capture partial.
note_optional() { printf 'OPTIONAL %s\n' "$*" >> "$FOUND"; }

# run_text <file name> <shell command>
run_text() {
    f="$OUT/text/$1"
    $ADB shell "$2" > "$f" 2>/dev/null || true
    if [ -s "$f" ]; then
        note "found   $1 ($(wc -c < "$f" | tr -d ' ') bytes)"
    else
        rm -f "$f"
        note "MISSING $1  ($2 gave nothing)"
    fi
}

# pull_path <remote> <local name>
pull_path() {
    d="$OUT/raw/$2"
    mkdir -p "$(dirname "$d")"
    if $ADB pull "$1" "$d" >/dev/null 2>&1 && [ -s "$d" ]; then
        note "found   raw/$2 ($(wc -c < "$d" | tr -d ' ') bytes)"
    else
        rm -rf "$d"
        note "MISSING raw/$2  ($1 not readable)"
    fi
}

pull_optional() { # <remote> <local name> <why it may be absent>
    d="$OUT/raw/$2"
    mkdir -p "$(dirname "$d")"
    if $ADB pull "$1" "$d" >/dev/null 2>&1 && [ -s "$d" ]; then
        note "found   raw/$2 ($(wc -c < "$d" | tr -d ' ') bytes)"
    else
        rm -rf "$d"
        note_optional "raw/$2 not on this phone ($3)"
    fi
}

say ""
say "TEXT"
rule
run_text getprop.txt "getprop"
run_text dmesg.txt "dmesg"
run_text lshal.txt "lshal"
run_text logcat.txt "logcat -d -b all"
run_text lpdump.txt "lpdump"
run_text byname.txt "ls -l $NODE"
run_text mounts.txt "mount"
run_text cmdline.txt "cat /proc/cmdline"
run_text version.txt "cat /proc/version"

say ""
say "CRASH LOGS"
rule
pull_path "/sys/fs/pstore" "pstore"
pull_path "/tmp/recovery.log" "recovery.log"
pull_path "/cache/recovery/last_log" "recovery-last_log"
pull_optional "/proc/last_kmsg" "last_kmsg" "it is a legacy name, removed since Android 10"
pull_optional "/cache/recovery/last_kmsg" "recovery-last_kmsg" "old recoveries only"

say ""
say "PARTITIONS"
rule
report_partition() { # <name> <device node>
    p=$1; node=$2
    size=$($ADB shell "blockdev --getsize64 $node" 2>/dev/null | tr -d '\r')
    case "$size" in ''|*[!0-9]*) size="?" ;; esac
    sha=$($ADB shell "sha256sum $node" 2>/dev/null | tr -d '\r' | cut -d' ' -f1)
    case "$sha" in *[!0-9a-f]*) sha="?" ;; esac
    [ -z "$sha" ] && sha="?"
    printf '%s\t%s\t%s\n' "$p" "$size" "$sha" >> "$OUT/partitions.tsv"
    note "found   $p : $size bytes, sha256 $sha"
}

: > "$OUT/partitions.tsv"
report_partition boot "$NODE/boot"
report_partition dtbo "$NODE/dtbo"
report_partition super "$NODE/super"

for p in $PARTS; do
    if $ADB shell "test -f $IMAGES/$p.img" >/dev/null 2>&1; then
        pull_path "$IMAGES/$p.img" "images/$p.img"
        f="$OUT/raw/images/$p.img"
        if [ -s "$f" ]; then
            sha=$(sha256sum "$f" | cut -d' ' -f1)
            printf '%s\t%s\t%s\n' "$p" "$(wc -c < "$f" | tr -d ' ')" "$sha" >> "$OUT/partitions.tsv"
            note "found   $p image: sha256 $sha"
        fi
    else
        sz=$(awk -v n="$p" '$1==n {print $2}' "$OUT/text/lpdump.txt" 2>/dev/null | head -1)
        printf '%s\t%s\t%s\n' "$p" "${sz:-?}" "no-image-on-device" >> "$OUT/partitions.tsv"
        note "MISSING $p image  ($IMAGES/$p.img not on the device; size from lpdump: ${sz:-?})"
    fi
done

# ---------------------------------------------------------------- resume
missing=$(awk '/^MISSING/ {n++} END {print n+0}' "$FOUND")
found=$(awk '/^found/ {n++} END {print n+0}' "$FOUND")
optional=$(awk '/^OPTIONAL/ {n++} END {print n+0}' "$FOUND")

{
    echo "FIRST BOOT CAPTURE"
    echo "date    : $STAMP"
    echo "device  : $( [ -n "$SERIAL" ] && echo "$SERIAL" || $ADB get-serialno 2>/dev/null )"
    echo "found   : $found item(s)"
    echo "missing : $missing item(s)"
    echo "optional: $optional item(s) absent, and that is normal"
    echo ""
    echo "WHAT WAS FOUND, AND WHERE"
    echo "  text/getprop.txt     the properties of the boot that failed"
    echo "  text/dmesg.txt       the kernel ring buffer"
    echo "  text/lshal.txt       the registered HALs, when the service manager answers"
    echo "  text/logcat.txt      the last logs, when they survived"
    echo "  text/lpdump.txt      the logical partitions of super"
    echo "  text/byname.txt      the block nodes of the phone"
    echo "  raw/pstore/          the kernel crash files, when the kernel left some"
    echo "  raw/recovery.log     the log of this recovery session"
    echo "  partitions.tsv       partition, bytes, sha256"
    echo ""
    echo "THE LIST"
    cat "$FOUND"
    echo ""
    [ "$missing" -eq 0 ] && echo "VERDICT: complete. Every item was readable." \
                         || echo "VERDICT: partial. $missing item(s) are listed as MISSING above."
} > "$OUT/resume.txt"

rm -f "$FOUND"

# ------------------------------------------------------------------- zip
ZIP="$OUT.zip"
rm -f "$ZIP"
if command -v zip >/dev/null 2>&1; then
    ( cd "$(dirname "$OUT")" && zip -q -r "$ZIP" "$(basename "$OUT")" )
else
    python3 - "$OUT" "$ZIP" <<'PY2'
import os, sys, zipfile
root, dst = sys.argv[1], sys.argv[2]
with zipfile.ZipFile(dst, "w", zipfile.ZIP_DEFLATED) as z:
    for base, _, files in os.walk(root):
        for f in files:
            p = os.path.join(base, f)
            z.write(p, os.path.relpath(p, os.path.dirname(root)))
PY2
fi
[ -s "$ZIP" ] || die "the zip could not be written: give --out another directory" 3

say ""
say "RESULT"
rule
say "  directory : $OUT"
say "  zip       : $ZIP ($(wc -c < "$ZIP" | tr -d ' ') bytes)"
say "  found     : $found"
say "  missing   : $missing"
say "  optional  : $optional (absence is normal)"
say "  resume    : $OUT/resume.txt"
say ""
say "Send the zip, or its resume.txt first. Nothing was written to the phone."
[ "$missing" -eq 0 ] && exit 0
exit 1
