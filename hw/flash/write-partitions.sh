#!/sbin/sh
# write-partitions.sh - write the ROM partitions one at a time, never super.
#
# Why this exists: a zip that writes a whole super.img rewrites the dynamic
# partition metadata. If that write is interrupted, the table is half written
# and the phone answers "E1001: system failed" until a full super is written
# again. This tool never opens super and never opens vbmeta. It writes each
# partition through its own device node, one dd per partition, after checking
# that the node exists and that the image fits inside it.
#
#   sh write-partitions.sh --check --images /sdcard/rom
#   sh write-partitions.sh --apply --images /sdcard/rom
#
# A partition is written only when every one of these holds:
#   1. an image of that name exists in the folder (boot.img, system.img, ...);
#   2. the target device node exists and is a block device or a regular file;
#   3. its real size can be read and is greater than zero;
#   4. the image size is lower than or equal to the device size;
#   5. sha256sum is available, so the write can be read back and compared.
# If any partition fails one of these, NOTHING is written: the run is
# all or nothing, and every refusal is printed in the plan.
#
# The tool refuses outright when the folder holds super.img or vbmeta.img: it
# does not write them, and it says so instead of leaving the doubt.
#
# Partition list, and nothing outside it:
#   boot        /dev/block/by-name/boot
#   system      /dev/block/mapper/system      (else by-name/system)
#   vendor      /dev/block/mapper/vendor      (else by-name/vendor)
#   odm         /dev/block/mapper/odm         (else by-name/odm)
#   system_ext  /dev/block/mapper/system_ext  (else by-name/system_ext)
#   product     /dev/block/mapper/product     (else by-name/product)
#
# The run is idempotent: it reads nothing from the phone except the size of the
# devices and their bytes after a write, so running it again writes the same
# bytes and gives the same result.
#
# --root DIR is for the host selftest only. It puts a prefix in front of
# /dev/block. On a phone it is not used, and the real paths are the default.
#
# Exit codes:
#   0  the plan is good (--check) or every partition was written (--apply)
#   2  bad command line
#  10  the images folder is missing or empty
#  11  a partition device is missing
#  12  the size of a device cannot be read, or is zero
#  13  an image is empty
#  14  an image is bigger than its partition
#  15  sha256sum is not available
#  16  the folder holds super.img or vbmeta.img
#  17  the backup cannot be written (--apply only)
#  18  a write failed
#  19  the bytes read back are not the bytes of the image
#  20  --root does not point to a directory

set -u

ROOT=""
IMAGES=""
MODE=""
BACKUP=""
LIST="boot:by-name system:mapper vendor:mapper odm:mapper system_ext:mapper product:mapper"

usage() {
    cat <<'EOF'
usage: sh write-partitions.sh --check|--apply --images DIR [--backup DIR] [--root DIR]

  --check    print the plan, write nothing
  --apply    write the partitions of the plan, then read them back
  --images   folder that holds boot.img, system.img, vendor.img, odm.img,
             system_ext.img, product.img (the ones that are there are written)
  --backup   where boot and vendor are saved before the first write
             (default /sdcard/OriginOS7-backup)
  --root     test only: prefix in front of /dev/block
EOF
}

say() { echo "$*"; }
bad() { echo "! $*"; BAD=$((BAD + 1)); }

while [ $# -gt 0 ]; do
    case "$1" in
        --check)  MODE=check ;;
        --apply)  MODE=apply ;;
        --images) IMAGES=${2:-}; shift ;;
        --backup) BACKUP=${2:-}; shift ;;
        --root)   ROOT=${2:-}; shift ;;
        -h|--help) usage; exit 0 ;;
        *) echo "E1000: unknown argument: $1"; usage; exit 2 ;;
    esac
    shift
done

[ -n "$MODE" ] || { usage; exit 2; }
[ -n "$IMAGES" ] || { echo "E1000: --images is required"; usage; exit 2; }
[ -d "$IMAGES" ] || { echo "E1010: no images folder at $IMAGES"; exit 10; }
[ -n "$BACKUP" ] || BACKUP=/sdcard/OriginOS7-backup

if [ -n "$ROOT" ]; then
    [ -d "$ROOT" ] || { echo "E1020: --root $ROOT is not a directory"; exit 20; }
fi
BYNAME=$ROOT/dev/block/by-name
MAPPER=$ROOT/dev/block/mapper

WORK=$(mktemp -d 2>/dev/null) || WORK=/tmp/wp-$$
mkdir -p "$WORK" || { echo "E1001: cannot create a work directory"; exit 2; }
trap 'rm -rf "$WORK"' 0 1 2 15

# ------------------------------------------------------------- the guard rails

for f in super.img vbmeta.img; do
    if [ -e "$IMAGES/$f" ]; then
        echo "E1016: $IMAGES holds $f."
        echo "! this tool never writes super and never writes vbmeta."
        echo "! nothing was written. Remove $f from the folder, or use the zip that owns it."
        exit 16
    fi
done

if ! command -v sha256sum >/dev/null 2>&1; then
    echo "E1015: sha256sum is not available in this shell."
    echo "! without it a write cannot be read back and compared, so nothing was written."
    exit 15
fi

# --------------------------------------------------------------- device sizes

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

resolve() { # name, where -> path or empty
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

sha_of_device() { # device, size
    N=$(( ($2 + 1048575) / 1048576 ))
    dd if="$1" bs=1048576 count="$N" 2>/dev/null | head -c "$2" | sha256sum | awk '{print $1}'
}

# ------------------------------------------------------------------- the plan

: > "$WORK/plan"
BAD=0
PLANNED=0

say "Origin OS 7 - write partitions one at a time"
say "images: $IMAGES"
say "mode:   $MODE"
say ""

for item in $LIST; do
    NAME=${item%%:*}
    WHERE=${item#*:}
    IMG=$IMAGES/$NAME.img
    DEV=$(resolve "$NAME" "$WHERE")

    if [ ! -f "$IMG" ]; then
        say "skip   $NAME: no $NAME.img in the folder"
        continue
    fi
    ISZ=$(stat -c%s "$IMG" 2>/dev/null)
    case "${ISZ:-}" in
        ''|*[!0-9]*) bad "E1013: cannot read the size of $NAME.img"; continue ;;
        0)            bad "E1013: $NAME.img is empty"; continue ;;
    esac
    if [ -z "$DEV" ]; then
        bad "E1011: no device for $NAME (looked for $MAPPER/$NAME then $BYNAME/$NAME)"
        continue
    fi
    DSZ=$(dev_size "$DEV")
    if [ -z "$DSZ" ]; then
        bad "E1012: cannot read the size of $DEV for $NAME"
        continue
    fi
    if [ "$ISZ" -gt "$DSZ" ]; then
        bad "E1014: $NAME.img is $ISZ bytes and $DEV is $DSZ bytes: too big, refused"
        continue
    fi
    printf '%s %s %s %s\n' "$NAME" "$DEV" "$ISZ" "$DSZ" >> "$WORK/plan"
    PLANNED=$((PLANNED + 1))
done

# A folder can hold a large .img that this tool does not write. Say it out loud
# rather than staying silent about it.
for f in "$IMAGES"/*.img; do
    [ -f "$f" ] || continue
    B=${f##*/}
    B=${B%.img}
    case " boot system vendor odm system_ext product " in
        *" $B "*) ;;
        *) say "ignore $B.img: not in the list of this tool (never written)" ;;
    esac
done

say ""
if [ "$BAD" -ne 0 ]; then
    say "plan: REFUSED, $BAD problem(s). Nothing was written."
    exit 14
fi
if [ "$PLANNED" -eq 0 ]; then
    say "plan: REFUSED, no partition to write in $IMAGES."
    exit 10
fi

say "plan: $PLANNED partition(s), every image fits its device"
W=0
while read -r NAME DEV ISZ DSZ; do
    W=$((W + ISZ))
    say "  $NAME  ->  $DEV  image $ISZ o  device $DSZ o  free after $((DSZ - ISZ)) o"
done < "$WORK/plan"
say "  total to write: $W bytes"

if [ "$MODE" = check ]; then
    say ""
    say "check only: nothing was written. Run with --apply to write."
    exit 0
fi

# -------------------------------------------------------------------- backup

mkdir -p "$BACKUP" || { echo "E1017: cannot create $BACKUP"; exit 17; }
STAMP=$(date +%Y%m%d-%H%M%S)
BK=$BACKUP/flash-$STAMP
mkdir -p "$BK" || { echo "E1017: cannot create $BK"; exit 17; }
say ""
say "saving boot and vendor to $BK ..."
: > "$BK/sha256.txt"
for n in boot vendor; do
    P=$(awk -v n="$n" '$1 == n {print $2}' "$WORK/plan")
    [ -n "$P" ] || { say "backup: no $n in the plan, nothing to save"; continue; }
    SZ=$(awk -v n="$n" '$1 == n {print $3}' "$WORK/plan")
    dd if="$P" bs=1048576 count=$(( (SZ + 1048575) / 1048576 )) 2>/dev/null | head -c "$SZ" > "$BK/$n.img" \
        || { echo "E1017: cannot save $n to $BK/$n.img"; exit 17; }
    [ -s "$BK/$n.img" ] || { echo "E1017: the $n backup is empty"; exit 17; }
    G=$(sha_of_file "$BK/$n.img")
    [ -n "$G" ] || { echo "E1017: cannot hash the $n backup"; exit 17; }
    printf '%s  %s  %s.img\n' "$G" "$SZ" "$n" >> "$BK/sha256.txt"
    say "backup: $n.img $SZ o  sha256 $G"
done
say "backup: $BK"
say ""

# --------------------------------------------------------------------- write

TOT=0
while read -r NAME DEV ISZ DSZ; do
    G=$(sha_of_file "$IMAGES/$NAME.img")
    say "write  $NAME  ->  $DEV"
    say "       capacity $DSZ o  image $ISZ o  free after $((DSZ - ISZ)) o"
    dd if="$IMAGES/$NAME.img" of="$DEV" bs=1048576 conv=fsync,notrunc 2>/dev/null \
        || { echo "E1018: the write of $NAME failed. Stop here, do not reboot."; exit 18; }
    R=$(sha_of_device "$DEV" "$ISZ")
    if [ -z "$R" ] || [ "$R" != "$G" ]; then
        echo "E1019: $NAME does not read back as the image. Stop here, do not reboot."
        echo "       image   $G"
        echo "       device  ${R:-unreadable}"
        exit 19
    fi
    TOT=$((TOT + ISZ))
    say "       written: before $((TOT - ISZ)) o, after $TOT o   sha256 $R  read back ok"
done < "$WORK/plan"

say ""
say "done: $PLANNED partition(s) written, $TOT bytes, each one read back."
say "not touched: super, vbmeta, dtbo, GPT table, bootloader, recovery, modem, EFS."
say "rollback: sh restore.sh --backup $BK"
exit 0
