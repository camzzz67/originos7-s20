#!/sbin/sh
# Read the real size of the super partition and compare it with the size of
# super.img in this zip. This runs before any write. ci/build12.sh replaces
# EXPECTED_BYTES with the real size of the image it built.
#
# Exit codes: 0 the image fits, 10 the partition is too small,
#             11 no super partition, 12 the size cannot be read.
DEV=/dev/block/by-name/super
EXPECTED=EXPECTED_BYTES

echo "super size check: device $DEV, image $EXPECTED bytes"

if [ ! -e "$DEV" ]; then
  echo "super size check: no $DEV on this phone"
  exit 11
fi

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

if [ -z "$REAL" ] || [ "$REAL" -le 0 ]; then
  echo "super size check: cannot read the size of $DEV"
  exit 12
fi

echo "super size check: partition $REAL bytes, image $EXPECTED bytes"

if [ "$REAL" -lt "$EXPECTED" ]; then
  echo "super size check: TOO SMALL, the image needs $EXPECTED bytes and the partition has $REAL"
  exit 10
fi

echo "super size check: ok, $(( (REAL - EXPECTED) / 1048576 )) MiB stay free"
exit 0
