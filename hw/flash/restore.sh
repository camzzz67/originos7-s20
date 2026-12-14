#!/sbin/sh
# restore.sh - put boot and vendor back from a backup made by write-partitions.sh
#
#   sh restore.sh --check --backup /sdcard/OriginOS7-backup/flash-20261213-101500
#   sh restore.sh --apply --backup /sdcard/OriginOS7-backup/flash-20261213-101500
#
# The backup folder must hold boot.img or vendor.img (or both), and a
# sha256.txt manifest with one line per file: <sha256> <size> <name>.img
# write-partitions.sh writes that manifest with the backup. Without the
# manifest nothing is restored: the sha256 is checked BEFORE the write, and a
# hash that cannot be checked is treated as a failed backup.
#
# What it refuses, and why:
#   - no backup folder, or no sha256.txt in it: the bytes cannot be checked;
#   - a file whose size is not the size in the manifest: partial copy;
#   - a file whose sha256 is not the one in the manifest: damaged backup;
#   - no device for that partition: nothing to write to;
#   - a device smaller than the file: the write would be cut;
#   - a backup that holds no boot.img and no vendor.img: nothing to do.
#
# It never writes super, vbmeta, dtbo, the GPT table or anything else.
#
# Exit codes:
#   0  restored (--apply) or the plan is good (--check)
#   2  bad command line
#  20  no backup folder
#  21  no sha256.txt manifest, or an empty one
#  22  a file of the manifest is missing
#  23  a file does not have the size of the manifest
#  24  a file does not have the sha256 of the manifest
#  25  no device for a partition
#  26  the device is smaller than the file
#  27  the write failed
#  28  the bytes read back are not the bytes of the backup
#  29  the backup holds neither boot.img nor vendor.img

set -u

MODE=""
BACKUP=""
ROOT=""
LIST="boot vendor"

usage() {
    cat <<'EOF'
usage: sh restore.sh --check|--apply --backup DIR [--root DIR]

  --check    check the backup and print the plan, write nothing
  --apply    write boot and vendor back from the backup
  --backup   folder made by write-partitions.sh --apply
  --root     test only: prefix in front of /dev/block
EOF
}

say() { echo "$*"; }
bad() { echo "! $*"; BAD=$((BAD + 1)); }

while [ $# -gt 0 ]; do
    case "$1" in
        --check)  MODE=check ;;
        --apply)  MODE=apply ;;
        --backup) BACKUP=${2:-}; shift ;;
        --root)   ROOT=${2:-}; shift ;;
        -h|--help) usage; exit 0 ;;
        *) echo "E2000: unknown argument: $1"; usage; exit 2 ;;
    esac
    shift
done

[ -n "$MODE" ] || { usage; exit 2; }
[ -n "$BACKUP" ] || { echo "E2020: --backup is required"; usage; exit 2; }
[ -d "$BACKUP" ] || { echo "E2020: no backup folder at $BACKUP"; exit 20; }
if [ -n "$ROOT" ]; then
    [ -d "$ROOT" ] || { echo "E2020: --root $ROOT is not a directory"; exit 20; }
fi
BYNAME=$ROOT/dev/block/by-name
MAPPER=$ROOT/dev/block/mapper

if [ ! -s "$BACKUP/sha256.txt" ]; then
    echo "E2021: no sha256.txt in $BACKUP."
    echo "! without the manifest the bytes cannot be checked, so nothing was written."
    exit 21
fi

if ! command -v sha256sum >/dev/null 2>&1; then
    echo "E2021: sha256sum is not available in this shell."
    echo "! without it the backup cannot be checked, so nothing was written."
    exit 21
fi

dev_size() {
    D=$1
    N=""
    if command -v blockdev >/dev/null 2>&1; then
        N=$(blockdev --getsize64 "$D" 2>/dev/null)
    fi
    if [ -z "$N" ]; then
        L=$(readlink -f "$D" 2>/dev/null)
        L=${L##*/}
        if [ -n "$L" ] && [ -r "/sys/class/block/$L/size" ]; then
            N=$(( $(cat "/sys/class/block/$L/size") * 512 ))
        fi
    fi
    if [ -z "$N" ] && [ -f "$D" ]; then
        N=$(stat -c%s "$D" 2>/dev/null)
    fi
    case "${N:-}" in
        ''|*[!0-9]*) echo "" ;;
        0) echo "" ;;
        *) echo "$N" ;;
    esac
}

resolve() {
    case "$2" in
        by-name)
            [ -e "$BYNAME/$1" ] && { echo "$BYNAME/$1"; return; }
            echo "" ;;
        mapper)
            if [ -e "$MAPPER/$1" ]; then echo "$MAPPER/$1"; return; fi
            [ -e "$BYNAME/$1" ] && { echo "$BYNAME/$1"; return; }
            echo "" ;;
        *) echo "" ;;
    esac
}

sha_of_file() { sha256sum "$1" 2>/dev/null | awk '{print $1}'; }
sha_of_device() {
    N=$(( ($2 + 1048575) / 1048576 ))
    dd if="$1" bs=1048576 count="$N" 2>/dev/null | head -c "$2" | sha256sum | awk '{print $1}'
}
where_of() { [ "$1" = boot ] && echo by-name || echo mapper; }

say "Origin OS 7 - restore from a backup"
say "backup: $BACKUP"
say "mode:   $MODE"
say ""

WORK=$(mktemp -d 2>/dev/null) || WORK=/tmp/rs-$$
mkdir -p "$WORK" || exit 2
trap 'rm -rf "$WORK"' 0 1 2 15
: > "$WORK/plan"
BAD=0
N=0

for p in $LIST; do
    F=$BACKUP/$p.img
    if [ ! -f "$F" ]; then
        say "skip   $p: no $p.img in the backup"
        continue
    fi
    LINE=$(awk -v n="$p.img" '$3 == n {print; exit}' "$BACKUP/sha256.txt")
    if [ -z "$LINE" ]; then
        bad "E2022: $p.img is not in sha256.txt, its bytes cannot be checked"
        continue
    fi
    EXP=$(echo "$LINE" | awk '{print $1}')
    ESZ=$(echo "$LINE" | awk '{print $2}')
    RSZ=$(stat -c%s "$F" 2>/dev/null)
    if [ "$RSZ" != "$ESZ" ]; then
        bad "E2023: $p.img is $RSZ bytes, the manifest says $ESZ"
        continue
    fi
    GOT=$(sha_of_file "$F")
    if [ -z "$GOT" ] || [ "$GOT" != "$EXP" ]; then
        bad "E2024: $p.img does not have the sha256 of the manifest (backup damaged)"
        continue
    fi
    DEV=$(resolve "$p" "$(where_of "$p")")
    if [ -z "$DEV" ]; then
        bad "E2025: no device for $p"
        continue
    fi
    DSZ=$(dev_size "$DEV")
    if [ -z "$DSZ" ]; then
        bad "E2025: cannot read the size of $DEV for $p"
        continue
    fi
    if [ "$RSZ" -gt "$DSZ" ]; then
        bad "E2026: $p.img is $RSZ bytes and $DEV is $DSZ bytes: refused"
        continue
    fi
    printf '%s %s %s %s %s\n' "$p" "$DEV" "$RSZ" "$EXP" "$DSZ" >> "$WORK/plan"
    N=$((N + 1))
done

say ""
if [ "$BAD" -ne 0 ]; then
    say "plan: REFUSED, $BAD problem(s). Nothing was written."
    exit 24
fi
if [ "$N" -eq 0 ]; then
    say "plan: REFUSED, the backup holds neither boot.img nor vendor.img."
    exit 29
fi

say "plan: $N partition(s) to restore"
while read -r p DEV RSZ EXP DSZ; do
    say "  $p  ->  $DEV  file $RSZ o  device $DSZ o  free after $((DSZ - RSZ)) o  sha256 ok"
done < "$WORK/plan"

if [ "$MODE" = check ]; then
    say ""
    say "check only: nothing was written. Run with --apply to restore."
    exit 0
fi

say ""
TOT=0
while read -r p DEV RSZ EXP DSZ; do
    say "restore $p  ->  $DEV"
    dd if="$BACKUP/$p.img" of="$DEV" bs=1048576 conv=fsync,notrunc 2>/dev/null \
        || { echo "E2027: the write of $p failed. Stop here, do not reboot."; exit 27; }
    R=$(sha_of_device "$DEV" "$RSZ")
    if [ -z "$R" ] || [ "$R" != "$EXP" ]; then
        echo "E2028: $p does not read back as the backup. Stop here, do not reboot."
        exit 28
    fi
    TOT=$((TOT + RSZ))
    say "        written: before $((TOT - RSZ)) o, after $TOT o   read back ok"
done < "$WORK/plan"

say ""
say "done: $N partition(s) back from the backup, $TOT bytes, each one read back."
say "not touched: system, super, vbmeta, dtbo, GPT table, bootloader, modem, EFS."
exit 0
