#!/bin/sh
# boot-restore.sh - put the saved boot image back, and nothing else.
#
# The backup is /sdcard/OriginOS7-backup/boot.img on the phone. Its sha256 must
# be the pinned one below, or the script refuses to write. It reads the
# partition again after writing and compares, so a failed write is reported.
#
#   sh tools/device/boot-restore.sh                 # boot only
#   sh tools/device/boot-restore.sh --dry-run       # checks, writes nothing
#   sh tools/device/boot-restore.sh --dtbo          # boot, then dtbo
#   sh tools/device/boot-restore.sh --backup /sdcard/other
#
# It never writes to system, system_ext, product, vendor, odm or super.
#
# Exit codes:
#   0  written and read back identical
#   2  no adb, or no device
#   3  the backup is missing on the phone
#   4  the sha256 of the backup is not the expected one: nothing was written
#   5  the write failed
#   6  the write went through but the read-back differs: boot may be damaged
#
# The expected hash for boot is pinned. BOOT_EXPECTED_SHA256 overrides it for a
# test or for another build, and the script then says so in capitals.

set -u

BACKUP="/sdcard/OriginOS7-backup"
PINNED_BOOT="c0f7db77f326ecfa246706f23c8af4dbba99dd82c8a1fc72f13877788a34a0f9"
EXPECTED="${BOOT_EXPECTED_SHA256:-$PINNED_BOOT}"
NODE="/dev/block/by-name"
SERIAL=""
DTBO=0
DRY=0

say()  { printf '%s\n' "$*"; }
rule() { printf '%s\n' "------------------------------------------------------------"; }
die()  { printf 'STOP: %s\n' "$*" >&2; exit "$2"; }

while [ $# -gt 0 ]; do
    case "$1" in
        -h|--help) sed -n '2,25p' "$0" | sed 's/^# \{0,1\}//'; exit 2 ;;
        --serial)  [ $# -ge 2 ] || die "--serial needs a value" 2; SERIAL=$2; shift 2 ;;
        --backup)  [ $# -ge 2 ] || die "--backup needs a directory" 2; BACKUP=$2; shift 2 ;;
        --dtbo)    DTBO=1; shift ;;
        --dry-run) DRY=1; shift ;;
        *)         die "unknown option: $1" 2 ;;
    esac
done

say ""
say "BOOT-RESTORE - put the saved boot back"
rule

command -v adb >/dev/null 2>&1 || die "adb is not on PATH: install platform-tools" 2
command -v sha256sum >/dev/null 2>&1 || die "sha256sum is missing: sudo apt install coreutils" 2
if [ -n "$SERIAL" ]; then ADB="adb -s $SERIAL"; else ADB="adb"; fi
$ADB get-state >/dev/null 2>&1 || die "no device answers adb: boot TWRP, connect the cable, run 'adb devices'" 2

say "  backup    : $BACKUP"
say "  expected  : $EXPECTED"
if [ "$EXPECTED" = "$PINNED_BOOT" ]; then
    say "  source    : PINNED hash of this project"
else
    say "  source    : OVERRIDDEN by BOOT_EXPECTED_SHA256, NOT THE PINNED HASH"
fi
[ "$DRY" -eq 1 ] && say "  mode      : DRY RUN, nothing is written"

TMP=$(mktemp -d 2>/dev/null || echo "/tmp/boot-restore.$$")
mkdir -p "$TMP"
trap 'rm -rf "$TMP"' EXIT INT TERM

# ---------------------------------------------------------------- the checks
say ""
say "CHECKS"
rule

$ADB shell "test -f $BACKUP/boot.img" >/dev/null 2>&1 \
  || die "no $BACKUP/boot.img on the phone: nothing to restore" 3

$ADB pull "$BACKUP/boot.img" "$TMP/boot.img" >/dev/null 2>&1 && [ -s "$TMP/boot.img" ] \
  || die "cannot read $BACKUP/boot.img from the phone" 3

HAVE=$(sha256sum "$TMP/boot.img" | cut -d' ' -f1)
say "  backup sha256 : $HAVE"
if [ "$HAVE" != "$EXPECTED" ]; then
    say ""
    say "  REFUSED: the backup is not the image this project saved."
    say "  Nothing was written. Check the file, then run again."
    exit 4
fi
say "  backup matches the expected hash"

if [ "$DTBO" -eq 1 ]; then
    $ADB shell "test -f $BACKUP/dtbo.img" >/dev/null 2>&1 \
      || die "no $BACKUP/dtbo.img on the phone, and --dtbo was given" 3
    $ADB pull "$BACKUP/dtbo.img" "$TMP/dtbo.img" >/dev/null 2>&1 && [ -s "$TMP/dtbo.img" ] \
      || die "cannot read $BACKUP/dtbo.img from the phone" 3
    DTBO_SHA=$(sha256sum "$TMP/dtbo.img" | cut -d' ' -f1)
    say "  dtbo sha256   : $DTBO_SHA (this backup, verified after writing)"
fi

if [ "$DRY" -eq 1 ]; then
    say ""
    say "DRY RUN: the backup is correct, nothing was written."
    exit 0
fi

# ----------------------------------------------------------------- the write
say ""
say "WRITE"
rule
restore_one() { # <name> <local file> <sha>
    name=$1; local_file=$2; want=$3
    remote="/tmp/boot-restore-$name.img"
    $ADB push "$local_file" "$remote" >/dev/null 2>&1 \
      || die "cannot push the $name image to the phone (exit 5)" 5
    $ADB shell "dd if=$remote of=$NODE/$name bs=4096" >/dev/null 2>&1 \
      || { $ADB shell "rm -f $remote" >/dev/null 2>&1; die "the $name write failed (exit 5)" 5; }
    $ADB shell "rm -f $remote" >/dev/null 2>&1
    say "  $name written"

    got=$($ADB shell "sha256sum $NODE/$name" 2>/dev/null | tr -d '\r' | cut -d' ' -f1)
    say "  $name read back: $got"
    if [ "$got" != "$want" ]; then
        say ""
        say "  the read-back differs from the image that was written."
        say "  Do not reboot twice: restore again, or reflash the stock images."
        exit 6
    fi
    say "  $name verified: the partition holds the backup"
}

restore_one boot "$TMP/boot.img" "$HAVE"
[ "$DTBO" -eq 1 ] && restore_one dtbo "$TMP/dtbo.img" "$DTBO_SHA"

say ""
say "RESULT"
rule
say "  boot restored and verified"
[ "$DTBO" -eq 1 ] && say "  dtbo restored and verified"
say "  nothing else was written"
say ""
say "Done. Reboot to system from the TWRP menu."
exit 0
