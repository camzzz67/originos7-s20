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
# lib/ramdisk_edit.py, which writes every other cpio entry back as it was.
#
# Usage:
#   ./05-ramdisk-fstab.sh --boot <boot.img> [--apply] [--out <file>]
# Without --apply, nothing is written: the script builds the new image in a
# temporary file and prints the diff.
set -uo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
REF="$HERE/../ref/fstab.exynos990.s20plus"
BOOT=""
OUT=""
APPLY=0
while [ $# -gt 0 ]; do
  case "$1" in
    --boot) BOOT=${2:-}; shift; [ $# -gt 0 ] && shift ;;
    --out) OUT=${2:-}; shift; [ $# -gt 0 ] && shift ;;
    --apply) APPLY=1; shift ;;
    -h|--help) sed -n '2,18p' "$0"; exit 0 ;;
    *) echo "erreur: option inconnue: $1" >&2; exit 2 ;;
  esac
done
[ -n "$BOOT" ] || { echo "erreur: --boot est requis" >&2; exit 2; }
[ -f "$BOOT" ] || { echo "erreur: $BOOT introuvable" >&2; exit 2; }
[ -f "$REF" ] || { echo "erreur: $REF introuvable" >&2; exit 2; }
command -v python3 >/dev/null 2>&1 || { echo "erreur: python3 est requis" >&2; exit 2; }

W=$(mktemp -d)
trap 'rm -rf "$W"' EXIT

python3 "$HERE/lib/ramdisk_edit.py" --boot "$BOOT" --ref "$REF" --out "$W/boot.new"
[ $? = 0 ] || { echo "ECHEC: le ramdisk n'a pas pu être modifié" >&2; exit 1; }

if [ "$APPLY" = 1 ]; then
  DEST="${OUT:-$BOOT}"
  [ -f "$DEST.orig" ] || cp -f "$BOOT" "$DEST.orig"
  cp -f "$W/boot.new" "$DEST" || { echo "ECHEC: cannot write $DEST" >&2; exit 1; }
  echo "- written: $DEST ($(stat -c%s "$DEST") bytes, sha256 $(sha256sum "$DEST" | cut -d' ' -f1))"
  [ "$DEST" = "$BOOT" ] && echo "- original kept: $DEST.orig"
else
  echo "- dry run: nothing written (use --apply)"
fi
exit 0
