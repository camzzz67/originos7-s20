#!/usr/bin/env bash
# simulate-write.sh - replay the installer's writes on a model S20.
#
# No phone and no real 9 GiB file: the partitions are sparse files, and the
# bounds rule is applied to every byte of every image.
#
# Usage:
#   tools/audit/simulate-write.sh                 # sizes from devices.conf
#   tools/audit/simulate-write.sh OriginOS7.zip   # sizes and order from the zip
#   tools/audit/simulate-write.sh --device TEST

set -uo pipefail

DIR=$(cd "$(dirname "$0")" && pwd)
ROOT=$(cd "$DIR/../.." && pwd)
CONF=$DIR/devices.conf
DEVICE=S20
ZIP=""

usage() { echo "usage: $(basename "$0") [zip] [--device NAME] [--conf FILE]"; }

while [ $# -gt 0 ]; do
  case "$1" in
    --device) DEVICE=${2:-}; shift 2 ;;
    --conf)   CONF=${2:-};   shift 2 ;;
    -h|--help) usage; exit 0 ;;
    *) if [ -z "$ZIP" ]; then ZIP=$1; shift; else
         echo "simulate-write.sh: unexpected argument: $1"; exit 2
       fi ;;
  esac
done

[ -f "$CONF" ] || { echo "simulate-write.sh: no device file: $CONF"; exit 2; }
command -v python3 >/dev/null 2>&1 || { echo "simulate-write.sh: python3 is required"; exit 2; }

getval() {
  awk -v d="$DEVICE" -v k="$1" '
    $1 == d { for (i = 2; i <= NF; i++) {
                split($i, p, "="); if (p[1] == k) { print p[2]; exit } } }
  ' "$CONF"
}

SUPER_DEV=$(getval super)
BOOT_DEV=$(getval boot)
DTBO_DEV=$(getval dtbo)
MINFREE=$(getval min_free)
case "${SUPER_DEV}${BOOT_DEV}${DTBO_DEV}${MINFREE}" in
  ''|*[!0-9]*) echo "simulate-write.sh: device $DEVICE is incomplete in $CONF"; exit 2 ;;
esac

TMP=$(mktemp -d) || exit 2
trap 'rm -rf "$TMP"' EXIT

if [ -n "$ZIP" ]; then
  [ -f "$ZIP" ] || { echo "simulate-write.sh: no such file: $ZIP"; exit 2; }
  command -v unzip >/dev/null 2>&1 || { echo "simulate-write.sh: unzip is required"; exit 2; }
  unzip -p "$ZIP" META-INF/com/google/android/updater-script > "$TMP/updater-script" 2>/dev/null
  [ -s "$TMP/updater-script" ] || { echo "simulate-write.sh: no updater-script in $ZIP"; exit 2; }
  SRC=$TMP/updater-script
  img_size() { unzip -l "$ZIP" 2>/dev/null | awk -v n="$1.img" '$1 ~ /^[0-9]+$/ && $NF == n { print $1; exit }'; }
  SUPER_IMG=$(img_size super)
  BOOT_IMG=$(img_size boot)
  DTBO_IMG=$(img_size dtbo)
  for v in "$SUPER_IMG" "$BOOT_IMG" "$DTBO_IMG"; do
    case "$v" in ''|*[!0-9]*) echo "simulate-write.sh: the zip misses an image (super, boot or dtbo)"; exit 2 ;; esac
  done
  echo "sizes read from $ZIP"
else
  SRC=$ROOT/assets/updater-script
  [ -f "$SRC" ] || { echo "simulate-write.sh: no assets/updater-script"; exit 2; }
  # The build cuts the image to leave MINFREE bytes free at the end.
  SUPER_IMG=$(( SUPER_DEV - MINFREE ))
  BOOT_IMG=$BOOT_DEV
  DTBO_IMG=$DTBO_DEV
  echo "sizes from the build policy: super image = partition - $MINFREE"
fi

ORDER=$(sed 's/#.*$//' "$SRC" |
  sed -n 's/.*package_extract_file("[^"]*"[[:space:]]*,[[:space:]]*"\/dev\/block\/by-name\/\([a-z_]*\)".*/\1/p' |
  tr '\n' ',' | sed 's/,$//')

echo "writes found in the install script: $ORDER"
echo

exec python3 "$DIR/simulate-write.py" \
  --super-device "$SUPER_DEV" --boot-device "$BOOT_DEV" --dtbo-device "$DTBO_DEV" \
  --super-image "$SUPER_IMG" --boot-image "$BOOT_IMG" --dtbo-image "$DTBO_IMG" \
  --order "$ORDER"
