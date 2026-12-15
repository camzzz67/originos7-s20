#!/usr/bin/env bash
# Stage 12a: build ONE super.img from the six images of out/.
#
# The old installer wrote each image into a logical partition of the table the
# phone already had (hw/partitions/device-layout.tsv). Two images have grown
# past that table, and the table cannot grow on the phone. So the build stops
# using it: it writes a new table, with sizes taken from the images, and the
# installer writes the whole super partition in one pass.
#
# The numbers, all written out here:
#   device   9 437 184 000 bytes  the super partition of the S20
#   margin      52 MiB            kept free at the end of the image
#   partition   each image size, rounded up to 1 MiB
#   group     main                one group, maximum = device - 2 MiB
#   metadata  65 536 bytes, 2 slots
#
# lpmake reads exactly partition_size bytes from each image, so a padded copy is
# made in work/super/ when the image is smaller than its rounded size. The
# copies are removed after the run; the image in out/ is never modified.
#
# Usage: bash ci/make-super.sh
# Environment: SUPER_DEVICE (the 64 MiB bench of ci/super-selftest.sh sets it),
#              OUT, WORK, REPORT, LPM (lpmake binary name).
#
# Exit: 0 image written, table read back, six partitions at the expected sizes
#       3  no lpmake on PATH (install it, or run the bench of ci/super-selftest.sh)
#       4  an image is missing or empty, or system_ext cannot be rebuilt
#       5  lpmake failed
#       6  the table does not list the six partitions at the expected sizes
#       7  the partitions plus the margin do not fit the super partition
set -uo pipefail
HERE=$(cd "$(dirname "$0")/.." && pwd)
O="${OUT:-$PWD/out}"
W="${WORK:-$PWD/work}"
R="${REPORT:-$PWD/reports/last-run.md}"
DEVICE="${SUPER_DEVICE:-9437184000}"
MARGIN="${SUPER_MARGIN:-$(( 52 * 1024 * 1024 ))}"
LIMIT=$(( DEVICE - MARGIN ))
ROUND=$(( 1024 * 1024 ))
LPM="${LPM:-lpmake}"
LPD="${LPD:-lpdumps}"
PARTS="system system_ext product vendor odm vendor_dlkm"

say() { echo "$*"; }
note() { [ "$R" = "-" ] || echo "$*" >> "$R"; }
die() { echo "ERROR: $2"; note "- ECHEC: $2"; exit "$1"; }

command -v "$LPM" >/dev/null 2>&1 \
  || die 3 "no $LPM on PATH. Install lpmake (tools step of .github/workflows/build.yml), or run bash ci/super-selftest.sh for the bench."
[ -d "$O" ] || die 4 "no out/ folder: nothing to pack"
mkdir -p "$W/super" || die 4 "cannot create $W/super"

# system_ext.img: always rebuilt from the OTA tree, never copied from the stock
# image. The stock image of the OTA is 5.4-format EROFS (feature_incompat 0x1,
# 701 inodes in data layout 3) and the 4.19 kernel of the boot image cannot
# mount it: the EROFS guard of ci/images-fit.sh refused it on run 49445983454
# (docs/IMAGES.md section 10). The tree is extracted by ci/build2.sh.
if [ ! -f "$O/system_ext.img" ]; then
  T="$W/vivo/root/system_ext"; [ -d "$T/system_ext" ] && T="$T/system_ext"
  [ -d "$T/app" ] || [ -d "$T/priv-app" ] || [ -d "$T/etc" ] \
    || die 4 "system_ext tree absent ($T): the stock OTA image is 5.4-format EROFS and cannot be packed"
  FC=""
  for c in "$T/etc/selinux/system_ext_file_contexts" "$W/vivo/root/system_ext/etc/selinux/system_ext_file_contexts"; do
    [ -s "$c" ] && { FC="$c"; break; }
  done
  # The system_ext_file_contexts of the OTA lists the special types, not the
  # generic rules: unmatched files, etc/selinux and the shared libraries get
  # no label with that file alone (v5: 93 of 120 sampled files unlabelled).
  # libselinux 3.5 keeps the last matching regex rule: the generic rules must
  # come BEFORE THE system_ext rules, or plat `/system_ext(/.*)?` and the
  # catch-all override the special types (v6 run 49633701910: 34 labels
  # different from stock). Order: catch-all, plat_file_contexts remapped to
  # /system_ext (same fallback as product in ci/build7.sh), then the unchanged
  # system_ext rules last. The stock system_ext carries the same labels.
  PLAT=""
  for c in "$W/vivo/root/system/system/etc/selinux/plat_file_contexts" \
           "$W/vivo/root/system/etc/selinux/plat_file_contexts"; do
    [ -s "$c" ] && { PLAT="$c"; break; }
  done
  [ -n "$PLAT" ] || die 4 "no plat_file_contexts for the system_ext label fallback"
  CTX=$(mktemp /tmp/system_ext_contexts.XXXXXX) || die 4 "cannot create the system_ext contexts file"
  printf '/(.*)? u:object_r:system_file:s0\n' > "$CTX"
  sudo awk -v mp=/system_ext '
    {
      line=$0
      if (line ~ /^[[:space:]]*#/ || NF < 2) { print line; next }
      p=$1
      if (p ~ /^\/system(\/|\(|$)/) p = mp substr(p, 8)
      $1=p
      print
    }' "$PLAT" >> "$CTX" || { rm -f "$CTX"; die 4 "cannot read $PLAT"; }
  if [ -n "$FC" ]; then
    sudo cat "$FC" >> "$CTX" || { rm -f "$CTX"; die 4 "cannot read $FC"; }
    note "- system_ext contexts: system_file catch-all + plat_file_contexts remapped to /system_ext + $FC ($(grep -c . "$FC") lines), mount point /system_ext ($(grep -c . "$CTX") lines total)"
  else
    note "- system_ext contexts: system_file catch-all + plat_file_contexts remapped to /system_ext, no system_ext_file_contexts ($(grep -c . "$CTX") lines total)"
  fi
  # -E legacy-compress: data layout 1, the only compressed layout of a 4.19
  # kernel that still ships drivers/staging/erofs. See ci/build9.sh.
  sudo mkfs.erofs -zlz4hc -E legacy-compress --mount-point=/system_ext --file-contexts="$CTX" \
    "$O/system_ext.img" "$T" 2>>"$R"
  RC=$?
  rm -f "$CTX"
  [ "$RC" = 0 ] || die 4 "system_ext.img rebuild failed"
  note "- system_ext rebuilt from tree $T ($(sudo du -sm "$T" | cut -f1) MiB), with labels"
fi

# vendor_dlkm.img: the sixth logical partition. The gate of the zip
# (tools/verify/check-zip.sh, check-super.sh) requires it, and the ramdisk
# fstab mounts /vendor_dlkm. The vivo tree has /system/vendor_dlkm as an empty
# mount point and the 4.19 kernel of the S20 loads no module from it, so when
# the tree has no file the image is an EROFS with one empty etc/ directory.
if [ ! -f "$O/vendor_dlkm.img" ]; then
  T="$W/vivo/root/system/vendor_dlkm"; [ -d "$T/vendor_dlkm" ] && T="$T/vendor_dlkm"
  if [ ! -d "$T" ] || [ -z "$(ls -A "$T" 2>/dev/null)" ]; then
    T="$W/vendor_dlkm_tree"; rm -rf "$T"; mkdir -p "$T/etc" || die 4 "cannot create $T"
    note "- vendor_dlkm: no file in the vivo tree, empty tree $T"
  fi
  FC=""
  for c in "$T/etc/selinux/vendor_dlkm_file_contexts" "$W/vivo/root/system/vendor_dlkm/etc/selinux/vendor_dlkm_file_contexts"; do
    [ -s "$c" ] && { FC="$c"; break; }
  done
  if [ -n "$FC" ]; then
    sudo mkfs.erofs -zlz4hc -E legacy-compress --mount-point=/vendor_dlkm --file-contexts="$FC" \
      "$O/vendor_dlkm.img" "$T" 2>>"$R" || die 4 "vendor_dlkm.img build failed"
  else
    sudo mkfs.erofs -zlz4hc -E legacy-compress --mount-point=/vendor_dlkm \
      "$O/vendor_dlkm.img" "$T" 2>>"$R" || die 4 "vendor_dlkm.img build failed"
  fi
  note "- vendor_dlkm rebuilt from tree $T, mount point /vendor_dlkm"
fi

note ""
note "## 16b. One super image, sizes taken from the images"
note ""

ARGS=""
IMGS=""
SUM=0
EXPECT=""
for p in $PARTS; do
  f="$O/$p.img"
  [ -s "$f" ] || die 4 "$p.img is missing or empty in $O"
  sz=$(stat -c%s "$f")
  part=$(( (sz + ROUND - 1) / ROUND * ROUND ))
  SUM=$(( SUM + part ))
  if [ "$sz" -lt "$part" ]; then
    cp -f "$f" "$W/super/$p.img" || die 4 "cannot copy $p.img to $W/super"
    truncate -s "$part" "$W/super/$p.img" || die 4 "cannot pad $p.img to $part bytes"
    src="$W/super/$p.img"
  else
    src="$f"
  fi
  ARGS="$ARGS --partition $p:readonly:$part:main --image $p=$src"
  IMGS="$IMGS $p.img"
  EXPECT="$EXPECT $p=$part"
  note "- $p: image $sz bytes, partition $part bytes (rounded up to 1 MiB)"
done

note "- sum of the six partitions: $SUM bytes"
if [ "$SUM" -gt "$LIMIT" ]; then
  die 7 "the six partitions need $SUM bytes, the image limit is $LIMIT bytes ($(( SUM - LIMIT )) too many)"
fi
note "- image limit: $LIMIT bytes (device $DEVICE less margin $MARGIN), $(( LIMIT - SUM )) bytes stay free"

rm -f "$O/super.img"
say "lpmake: device $DEVICE, 6 partitions, $SUM bytes of data"
# shellcheck disable=SC2086
"$LPM" --device "super:$DEVICE" --metadata-size 65536 --super-name super \
  --metadata-slots 2 --group "main:$(( DEVICE - 2 * ROUND ))" \
  $ARGS --output "$O/super.img" >>"$R" 2>&1 \
  || die 5 "$LPM failed, see $R"

[ -s "$O/super.img" ] || die 5 "lpmake wrote no super.img"
FULL=$(stat -c%s "$O/super.img")
note "- lpmake wrote $FULL bytes (the whole device)"
# A raw image of the whole device would fill the partition to its last byte and
# leave nothing for a bad block. The image is cut to LIMIT; the cut removes only
# zero padding after the last extent.
if [ "$FULL" -gt "$LIMIT" ]; then
  truncate -s "$LIMIT" "$O/super.img" || die 5 "cannot cut super.img to $LIMIT bytes"
  note "- super.img cut from $FULL to $LIMIT bytes, $MARGIN bytes stay free"
fi
SSZ=$(stat -c%s "$O/super.img")
[ "$SSZ" -le "$DEVICE" ] || die 7 "super.img is $SSZ bytes, the super partition is $DEVICE bytes"

MAGIC=$(od -An -tx1 -j 4096 -N4 "$O/super.img" | tr -d ' \n')
[ "$MAGIC" = "67446c61" ] || die 6 "no liblp geometry at offset 4096 (magic $MAGIC)"
SPARSE=$(od -An -tx1 -N4 "$O/super.img" | tr -d ' \n')
[ "$SPARSE" != "3aff26ed" ] || die 6 "super.img is sparse, it must be raw to be written with dd"

# The table, read back. lpdumps when it is installed, and always the reader of
# this repository, which computes each partition size from its extents and
# compares it with the size lpmake was asked for.
: > "$W/super/table.txt"
if command -v "$LPD" >/dev/null 2>&1; then
  "$LPD" "$O/super.img" >> "$W/super/table.txt" 2>&1 \
    || die 6 "$LPD cannot read the table of super.img"
  say "table read with $LPD"
fi
python3 "$HERE/tools/super/lp-read.py" "$O/super.img" $EXPECT > "$W/super/sizes.txt" 2>&1 \
  || { cat "$W/super/sizes.txt" >&2; die 6 "the table does not list the six partitions at the expected sizes"; }
say "table checked with tools/super/lp-read.py"
cat "$W/super/sizes.txt" >> "$W/super/table.txt"
for p in $PARTS; do
  want=""
  for e in $EXPECT; do [ "${e%%=*}" = "$p" ] && want=${e#*=}; done
  got=$(awk -v n="$p" '$1 == "partition" && $2 == n { print $3 }' "$W/super/sizes.txt")
  [ "$got" = "$want" ] || die 6 "$p is '${got:-absent}' in the table, lpmake was asked for $want bytes"
  note "- in the table: $p $got bytes"
done
{ echo ""; sed 's/^/  /' "$W/super/table.txt"; echo ""; } >> "$R"

rm -rf "$W/super"
SHA=$(sha256sum "$O/super.img" | cut -d' ' -f1)
note "- super.img: $SSZ bytes, sha256 $SHA, device $DEVICE, margin $(( DEVICE - SSZ )) bytes"
say "SUPER $SSZ $SHA"
say "device $DEVICE bytes, image $SSZ bytes, $(( (DEVICE - SSZ) / 1048576 )) MiB free"
exit 0
