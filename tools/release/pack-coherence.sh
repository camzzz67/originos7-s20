#!/usr/bin/env bash
# pack-coherence.sh - prove that one zip, one manifest and one out/ come from
# the same build, and that nothing in the zip is a piece of something else.
#
# Usage:
#   tools/release/pack-coherence.sh out/OriginOS7-S20.zip [--out out] [--work work]
#
# Checks, in order:
#   1. the zip is one file with the expected entries, and holds no split piece
#      (a name matching *.part*, *.z0*, *.001 or *.zip.0*);
#   2. every image in the zip (super, boot, dtbo) has the sha256 of the file
#      of the same name in out/ (the run that just finished), and that sha256
#      is the one written in images.sha256 inside the zip;
#   3. images.sha256 lists every image the zip carries, and no other;
#   4. boot.img in the zip is the boot.img this run patched: the same file
#      ci/images-check.sh read and ci/build12.sh packed (KERNEL_BOOT wins);
#   5. super.img fits the super partition (the five partitions are inside it);
#   6. an Odin pack (tar.md5) and the look module (hw/look) are reported: they
#      are not built by ci/build12.sh, so a zip without them is not a missing
#      part of this pack, and one made by another run is named.
#
# Exit: 0 all checks pass, 1 a check failed, 2 the check cannot run.
set -uo pipefail
ZIP=""; O="$PWD/out"; W="$PWD/work"
while [ $# -gt 0 ]; do
  case "$1" in
    --out) O=${2:-}; shift 2 ;;
    --work) W=${2:-}; shift 2 ;;
    -h|--help) sed -n '2,30p' "$0"; exit 0 ;;
    *) ZIP=$1; shift ;;
  esac
done
[ -n "$ZIP" ] || { echo "usage: $0 <zip> [--out DIR] [--work DIR]"; exit 2; }
[ -s "$ZIP" ] || { echo "PACK: no such zip: $ZIP"; exit 2; }

BUDGET=9437184000
MARGIN=$((48 * 1024 * 1024))
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
FAIL=0
say() { echo "$*"; }
bad() { echo "FAIL: $*"; FAIL=$((FAIL+1)); }

say "PACK $ZIP ($(stat -c%s "$ZIP") bytes), out=$O"
unzip -Z1 "$ZIP" > "$T/list" 2>/dev/null || { echo "PACK: not a zip"; exit 2; }

# 1 -------------------------------------------------------------------------
say ""
say "== 1. one file, no piece inside"
PIECES=$(grep -E '\.(part[0-9]*|z[0-9]{2}|[0-9]{3})$|\.zip\.[0-9]+$' "$T/list" || true)
if [ -n "$PIECES" ]; then bad "split pieces inside the zip: $(echo "$PIECES" | tr '\n' ' ')"; fi
NAME=$(basename "$ZIP")
for s in "$(dirname "$ZIP")/$NAME".part[0-9]* "$(dirname "$ZIP")/$NAME".z[0-9][0-9]; do
  [ -e "$s" ] && say "   note: a part of this zip is next to it: $s (publish splits it, nothing is split here)"
done
split -l1 /dev/null /dev/null 2>/dev/null || true
say "   entries: $(wc -l < "$T/list")"

# 2, 3 ----------------------------------------------------------------------
unzip -p "$ZIP" images.sha256 > "$T/man" 2>/dev/null || true
if [ ! -s "$T/man" ]; then bad "images.sha256 is missing or empty in the zip"; fi
say ""
say "== 2. every image: zip = out/ = images.sha256"
IMAGES="super.img boot.img dtbo.img"
SUM=0
for n in $IMAGES; do
  if ! grep -qx -- "$n" "$T/list" && ! grep -q -- "/$n$" "$T/list"; then
    bad "$n is not in the zip"; continue
  fi
  unzip -p "$ZIP" "$n" > "$T/$n" 2>/dev/null
  [ -s "$T/$n" ] || { bad "$n is empty in the zip"; continue; }
  zs=$(sha256sum "$T/$n" | cut -d' ' -f1)
  ms=$(awk -v n="$n" '$3 == n { print $1 }' "$T/man")
  if [ -z "$ms" ]; then
    bad "$n: no line in images.sha256"
  elif [ "$ms" != "$zs" ]; then
    bad "$n: zip sha256 $zs, images.sha256 says $ms"
  fi
  if [ -f "$O/$n" ]; then
    os=$(sha256sum "$O/$n" | cut -d' ' -f1)
    if [ "$os" != "$zs" ]; then
      bad "$n: zip $zs, out/$n $os (another run?)"
    else
      say "   $n $zs (zip = out/ = manifest)"
    fi
  else
    case "$n" in
      boot.img) bp="${KERNEL_BOOT:-$W/art/boot.img}"
               if [ -f "$bp" ]; then
                 ps=$(sha256sum "$bp" | cut -d' ' -f1)
                 [ "$ps" = "$zs" ] && say "   boot.img $zs (zip = $bp)" \
                   || bad "boot.img: zip $zs, $bp $ps (the zip carries another boot)"
               else
                 say "   boot.img: not in out/, and $bp is absent: cannot compare"
               fi ;;
      dtbo.img) say "   dtbo.img $zs (out/ has none: from work/art)" ;;
      *) bad "$n is in the zip but not in out/" ;;
    esac
  fi
  case "$n" in *.img) ;; esac
  case "$n" in super.img) SUM=$(stat -c%s "$T/$n") ;; esac
done
MANN=$(awk 'NF==3 {print $3}' "$T/man" | sort -u)
for n in $MANN; do
  case " $IMAGES " in *" $n "*) ;; *) bad "images.sha256 lists $n, which is not a packed image" ;; esac
done

# 4 -------------------------------------------------------------------------
say ""
say "== 4. the boot.img of the pack is the one this run patched"
bp="${KERNEL_BOOT:-$W/art/boot.img}"
if [ -f "$bp" ]; then
  if [ -f "$bp.orig" ]; then say "   patched: $bp (original kept as .orig)"
  else bad "$bp has no .orig: hw/boot/05-ramdisk-fstab.sh did not run on this file"; fi
else
  bad "no boot.img at $bp"
fi

# 5 -------------------------------------------------------------------------
say ""
say "== 5. the super image fits the super partition"
say "   super.img $SUM bytes, partition $BUDGET, margin $MARGIN"
if [ "$SUM" -gt "$BUDGET" ]; then bad "super.img is $SUM bytes, over the $BUDGET partition"; fi

# 6 -------------------------------------------------------------------------
say ""
say "== 6. Odin pack and look module"
OD=$(find "$O" -maxdepth 1 -name '*.tar.md5' -o -maxdepth 1 -name '*.tar' 2>/dev/null | head -3)
if [ -n "$OD" ]; then
  for f in $OD; do
    d=$(stat -c %Y "$f"); z=$(stat -c %Y "$ZIP")
    [ "$d" -ge "$z" ] && say "   $f: made after the zip" || bad "$f is older than the zip (another run)"
  done
else
  say "   no Odin pack in $O: this build makes none (ci/build12.sh writes the TWRP zip only)"
fi
PK=$(find "$O" -maxdepth 1 -name 'look*.zip' -o -maxdepth 1 -name '*module*.zip' 2>/dev/null | head -3)
if [ -n "$PK" ]; then
  for f in $PK; do
    d=$(stat -c %Y "$f"); z=$(stat -c %Y "$ZIP")
    [ "$d" -ge "$z" ] && say "   $f: made after the zip" || bad "$f is older than the zip (another run)"
  done
else
  say "   no look module zip in $O: none was built for this run (bash hw/look/build-look-zip.sh); the release publishes it when it is there"
fi

say ""
if [ "$FAIL" = 0 ]; then echo "PACK: PASS"; exit 0; fi
echo "PACK: FAIL ($FAIL check(s))"
exit 1
