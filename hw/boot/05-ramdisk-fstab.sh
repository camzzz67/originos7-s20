#!/usr/bin/env bash
# 05-ramdisk-fstab.sh - the two ramdisk changes the reference port makes.
#
# The reference port of the S20+ (docs/REFERENCE-PORT-S20PLUS.md section 3)
# keeps the ArtisanROM x1s ramdisk and changes two rows of its fstab, plus a
# prop.default of 22 bytes:
#   - a `system` row in ext4, written before the erofs one;
#   - `product` in nofail;
#   - prop.default: ro.sf.lcd_density=600.
# The rest of the fstab is the S20 one, unchanged. The work is in
# lib/ramdisk_edit.py, which writes every other cpio entry back as it was and
# proves it: only fstab.exynos990 and prop.default may differ, and kernel,
# second and dtb stay byte for byte identical.
#
# The image this script writes is the boot.img the build packs. Its bytes and
# sha256 are pinned in kernel/boot-pinned.txt, the pin of the build boot. With
# --apply the script refuses an image that is not that pin, before writing it.
# The pin is updated on purpose only, with --repin, after the change is
# reviewed; the source boot stays pinned in kernel/boot-source-pinned.txt.
#
# Usage:
#   ./05-ramdisk-fstab.sh --boot <boot.img> [--apply] [--out <file>]
#                         [--diff <proof.txt>] [--repin]
# Without --apply, nothing is written: the script builds the new image in a
# temporary file and prints the diff and the proof.
# Environment: BOOT_PIN_FILE (default: the kernel/boot-pinned.txt of the repo),
#              BOOT_SOURCE_PIN_FILE (default: kernel/boot-source-pinned.txt).
#
# Exit: 0 good, 1 the ramdisk edit failed or the image is not the build pin,
#       2 bad usage or a missing file.
set -uo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
ROOT=$(cd "$HERE/../.." && pwd)
REF="$HERE/../ref/fstab.exynos990.s20plus"
BOOT=""
OUT=""
APPLY=0
REPIN=0
DIFF=""
PIN="${BOOT_PIN_FILE:-$ROOT/kernel/boot-pinned.txt}"
SPIN="${BOOT_SOURCE_PIN_FILE:-$ROOT/kernel/boot-source-pinned.txt}"
while [ $# -gt 0 ]; do
  case "$1" in
    --boot) BOOT=${2:-}; shift; [ $# -gt 0 ] && shift ;;
    --out) OUT=${2:-}; shift; [ $# -gt 0 ] && shift ;;
    --diff) DIFF=${2:-}; shift; [ $# -gt 0 ] && shift ;;
    --apply) APPLY=1; shift ;;
    --repin) REPIN=1; APPLY=1; shift ;;
    -h|--help) sed -n '2,31p' "$0"; exit 0 ;;
    *) echo "erreur: option inconnue: $1" >&2; exit 2 ;;
  esac
done
[ -n "$BOOT" ] || { echo "erreur: --boot est requis" >&2; exit 2; }
[ -f "$BOOT" ] || { echo "erreur: $BOOT introuvable" >&2; exit 2; }
[ -f "$REF" ] || { echo "erreur: $REF introuvable" >&2; exit 2; }
command -v python3 >/dev/null 2>&1 || { echo "erreur: python3 est requis" >&2; exit 2; }

W=$(mktemp -d)
trap 'rm -rf "$W"' EXIT

if [ -n "$DIFF" ]; then
  python3 "$HERE/lib/ramdisk_edit.py" --boot "$BOOT" --ref "$REF" --out "$W/boot.new" --diff "$DIFF"
else
  python3 "$HERE/lib/ramdisk_edit.py" --boot "$BOOT" --ref "$REF" --out "$W/boot.new"
fi
[ $? = 0 ] || { echo "ECHEC: le ramdisk n'a pas pu être modifié" >&2; exit 1; }

NBYTES=$(stat -c%s "$W/boot.new")
NSHA=$(sha256sum "$W/boot.new" | cut -d' ' -f1)
SBYTES=$(stat -c%s "$BOOT")
SSHA=$(sha256sum "$BOOT" | cut -d' ' -f1)

if [ "$APPLY" = 1 ]; then
  DEST="${OUT:-$BOOT}"
  # The pin described the source boot only when the edit has not run yet.
  if [ "$REPIN" = 1 ]; then
    ORIGIN="build/boot.img (source pin $SSHA + hw/boot/05-ramdisk-fstab.sh)"
    cat > "$PIN" <<EOF
# The boot.img the ROM build packs: the kernel boot of
# kernel/boot-source-pinned.txt AFTER hw/boot/05-ramdisk-fstab.sh (the fstab of
# the logical partitions and ro.sf.lcd_density=600 in prop.default).
#
# The edit is deterministic (gzip mtime 0, fixed cpio order, one reference
# fstab), so same source boot -> same bytes -> same sha256. ci/kernel-boot.sh
# checks the source against kernel/boot-source-pinned.txt, 05-ramdisk-fstab.sh
# refuses a result that is not this line, and tools/verify/check-zip.sh checks
# the boot.img of the zip against this line.
#
# The bytes below were measured on the built image, not written by hand:
#   bash hw/boot/05-ramdisk-fstab.sh --boot <kernel boot> --out <file> --repin
# bytes sha256 origin
$NBYTES $NSHA $ORIGIN
EOF
    echo "- pinned: $PIN ($NBYTES bytes, sha256 $NSHA)"
  else
    [ -s "$PIN" ] || { echo "ECHEC: no build boot pin at $PIN" >&2; exit 1; }
    read -r PBYTES PSHA _ < <(awk '!/^[[:space:]]*#/ && NF >= 2 { print; exit }' "$PIN")
    echo "- build boot pin: $PBYTES bytes, sha256 $PSHA ($PIN)"
    if [ "$NBYTES" != "$PBYTES" ] || [ "$NSHA" != "$PSHA" ]; then
      echo "ECHEC: the boot.img this edit produces is $NBYTES bytes, sha256 $NSHA; the build pin says $PBYTES bytes, sha256 $PSHA. The boot is not written. A new pin is a deliberate act: bash hw/boot/05-ramdisk-fstab.sh --boot $BOOT --out <file> --repin, then commit kernel/boot-pinned.txt." >&2
      exit 1
    fi
    echo "- pin OK: the ramdisk edit gives exactly the pinned build boot"
  fi
  [ -f "$DEST.orig" ] || cp -f "$BOOT" "$DEST.orig"
  cp -f "$W/boot.new" "$DEST" || { echo "ECHEC: cannot write $DEST" >&2; exit 1; }
  echo "- written: $DEST ($NBYTES bytes, sha256 $NSHA)"
  [ "$DEST" = "$BOOT" ] && echo "- original kept: $DEST.orig"
  if [ -s "$SPIN" ]; then
    read -r SPB SPS _ < <(awk '!/^[[:space:]]*#/ && NF >= 2 { print; exit }' "$SPIN")
    echo "- source boot: $SBYTES bytes, sha256 $SSHA; source pin: $SPB bytes, sha256 $SPS"
  fi
else
  echo "- dry run: nothing written (use --apply)"
  echo "- the edit would give: $NBYTES bytes, sha256 $NSHA"
fi
exit 0
