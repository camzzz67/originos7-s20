#!/sbin/sh
# check-base.sh - read the real size of every target partition and compare it
# with the size of the image this zip carries. It runs before the first write.
#
# hw/base/build-base-zip.sh replaces the four EXPECTED_ values with the real
# size of the images it puts in the zip.
#
# Exit codes: 0 every image fits, 10 a partition is too small,
#             11 a partition is missing, 12 a size cannot be read.

EXPECTED_BOOT=61865984
EXPECTED_DTBO=8388608
EXPECTED_VENDOR=1072431104
EXPECTED_ODM=540672

size_of() {
    DEV=$1
    REAL=""
    if command -v blockdev >/dev/null 2>&1; then
        REAL=$(blockdev --getsize64 "$DEV" 2>/dev/null)
    fi
    if [ -z "$REAL" ]; then
        N=$(readlink -f "$DEV" 2>/dev/null)
        N=${N##*/}
        if [ -n "$N" ] && [ -r "/sys/class/block/$N/size" ]; then
            REAL=$(( $(cat "/sys/class/block/$N/size") * 512 ))
        fi
    fi
    if [ -z "$REAL" ] && [ -f "$DEV" ]; then
        REAL=$(stat -c%s "$DEV" 2>/dev/null)
    fi
    echo "$REAL"
}

check() {
    NAME=$1
    DEV=$2
    EXPECTED=$3
    if [ ! -e "$DEV" ]; then
        echo "size check: no $DEV for $NAME"
        return 11
    fi
    REAL=$(size_of "$DEV")
    if [ -z "$REAL" ] || [ "$REAL" -le 0 ]; then
        echo "size check: cannot read the size of $DEV for $NAME"
        return 12
    fi
    echo "size check: $NAME on $DEV, partition $REAL bytes, image $EXPECTED bytes"
    if [ "$REAL" -lt "$EXPECTED" ]; then
        echo "size check: TOO SMALL, $NAME needs $EXPECTED bytes and the partition has $REAL"
        return 10
    fi
    echo "size check: $NAME ok"
    return 0
}

check boot   /dev/block/by-name/boot   "$EXPECTED_BOOT"   || exit $?
check dtbo   /dev/block/by-name/dtbo   "$EXPECTED_DTBO"   || exit $?

if [ -e /dev/block/mapper/vendor ]; then
    check vendor /dev/block/mapper/vendor "$EXPECTED_VENDOR" || exit $?
else
    check vendor /dev/block/by-name/vendor "$EXPECTED_VENDOR" || exit $?
fi

if [ -e /dev/block/mapper/odm ]; then
    check odm /dev/block/mapper/odm "$EXPECTED_ODM" || exit $?
else
    check odm /dev/block/by-name/odm "$EXPECTED_ODM" || exit $?
fi

exit 0
