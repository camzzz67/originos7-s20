#!/usr/bin/env bash
# Stage 12a: build ONE super.img from the five images of out/.
#
# The old installer wrote each image into a logical partition of the table the
# phone already had (hw/partitions/device-layout.tsv). Two images have grown
# past that table, and the table cannot grow on the phone. So the build stops
# using it: it writes a new table, with sizes taken from the images, and the
# installer writes the whole super partition in one pass.
#
# The numbers, all written out here:
#   device     9 437 184 000 bytes  the super partition of the S20
#   margin         0 MiB            lpmake writes the whole device; table keeps 64 MiB zero tail
#   group      group_basic          maximum device - 4 MiB (GROUP_MAX)
#   partitions five, rounded up to 1 MiB:
#              system, system_ext, product, vendor, odm
#   metadata   65 536 bytes, 2 slots
#
# lpmake reads exactly partition_size bytes from each image, so a padded copy is
# made in work/super/ when the image is smaller than its rounded size. The
# copies are removed after the run; the image in out/ is never modified.
#
# Tools: an absolute path in LPM or LPD is used as given. Otherwise lpmake is
# looked for in PATH first (the real tool installed on the build machine),
# then assets/lpmake, then the repository test double ci/rehearse/bin/lpmake.
# A build machine with lpmake in PATH therefore never packs a bench image by
# mistake. lpdump/lpdumps is looked for in the repository first, then PATH;
# when no lpdump tool is present the table is still read with
# tools/super/lp-read.py. The tool actually used is printed and recorded.
#
# Usage: bash ci/make-super.sh [--dry-run]
#        --dry-run prints the five-partition table and writes nothing.
# Environment: SUPER_DEVICE (the 64 MiB bench of ci/super-selftest.sh sets it),
#              SUPER_GROUP (default: device - 4 MiB on the S20),
#              OUT, WORK, REPORT, LPM, LPD.
#
# Exit: 0 image written, table read back, five partitions at the expected sizes
#       2  bad usage
#       3  no lpmake tool found (or LPM does not name one)
#       4  an image is missing or empty, or system_ext cannot be rebuilt
#       5  lpmake failed
#       6  the table does not list the five partitions in group_basic at the
#          expected sizes, or its group maximum or device size is wrong
#       7  the partitions plus the margin do not fit the super partition
set -uo pipefail
DRY_RUN=0
case "${1:-}" in
  --dry-run) DRY_RUN=1 ;;
  "") ;;
  *) echo "usage: bash ci/make-super.sh [--dry-run]" >&2; exit 2 ;;
esac
HERE=$(cd "$(dirname "$0")/.." && pwd)
O="${OUT:-$PWD/out}"
W="${WORK:-$PWD/work}"
R="${REPORT:-$PWD/reports/last-run.md}"
DEVICE="${SUPER_DEVICE:-9437184000}"
MARGIN="${SUPER_MARGIN:-$(( 0 * 1024 * 1024 ))}"
LIMIT=$(( DEVICE - MARGIN ))
ROUND=$(( 1024 * 1024 ))
GROUP_NAME="group_basic"
GROUP_MAX="${SUPER_GROUP:-$(( DEVICE - 4 * ROUND ))}"
PARTS="system system_ext product vendor odm"

say() { echo "$*"; }
note() { [ "$DRY_RUN" = 1 ] || [ "$R" = "-" ] || echo "$*" >> "$R"; }
die() { echo "ERROR: $2"; [ "$DRY_RUN" = 1 ] || note "- ECHEC: $2"; exit "$1"; }

# Search the repository before PATH. An explicit absolute override is kept.
choose_tool() { # override tool-name repo-candidates...
  local override=$1 name=$2 c
  shift 2
  if [ -n "$override" ]; then
    case "$override" in
      */*)
        [ -x "$override" ] && { printf '%s\n' "$override"; return 0; }
        return 1
        ;;
      *)
        command -v "$override" 2>/dev/null && return 0
        for c in "$HERE/assets/$override" "$HERE/ci/rehearse/bin/$override"; do
          [ -x "$c" ] && { printf '%s\n' "$c"; return 0; }
        done
        return 1
        ;;
    esac
  fi
  for c in "$@"; do
    [ -x "$HERE/$c" ] && { printf '%s\n' "$HERE/$c"; return 0; }
  done
  command -v "$name" 2>/dev/null
}

if [ -n "${LPM:-}" ]; then
  LPM_BIN=$(choose_tool "$LPM" lpmake || true)
else
  LPM_BIN=$(command -v lpmake 2>/dev/null || true)
  if [ -z "${LPM_BIN:-}" ] && [ -x "$HERE/assets/lpmake" ]; then
    LPM_BIN="$HERE/assets/lpmake"
  fi
  if [ -z "${LPM_BIN:-}" ] && [ -x "$HERE/ci/rehearse/bin/lpmake" ]; then
    LPM_BIN="$HERE/ci/rehearse/bin/lpmake"
  fi
fi
LPD_BIN=$(choose_tool "${LPD:-}" lpdumps ci/rehearse/bin/lpdumps ci/rehearse/bin/lpdump assets/lpdumps assets/lpdump || true)
if [ -z "${LPD_BIN:-}" ]; then
  LPD_BIN=$(choose_tool "" lpdump ci/rehearse/bin/lpdump assets/lpdump || true)
fi

[ -d "$O" ] || die 4 "no out/ folder: nothing to pack"
if [ "$DRY_RUN" = 0 ]; then
  mkdir -p "$W/super" || die 4 "cannot create $W/super"
fi

# system_ext.img: always rebuilt from the OTA tree, never copied from the stock
# image. The stock image of the OTA is 5.4-format EROFS (feature_incompat 0x1,
# 701 inodes in data layout 3) and the 4.19 kernel of the boot image cannot
# mount it: the EROFS guard of ci/images-fit.sh refused it on run 49445983454
# (docs/IMAGES.md section 10). The tree is extracted by ci/build2.sh.
if [ ! -f "$O/system_ext.img" ] && [ "$DRY_RUN" = 0 ]; then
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
  src="$f"
  if [ "$DRY_RUN" = 0 ] && [ "$sz" -lt "$part" ]; then
    cp -f "$f" "$W/super/$p.img" || die 4 "cannot copy $p.img to $W/super"
    truncate -s "$part" "$W/super/$p.img" || die 4 "cannot pad $p.img to $part bytes"
    src="$W/super/$p.img"
  fi
  if [ "$DRY_RUN" = 0 ]; then
    ARGS="$ARGS --partition $p:readonly:$part:$GROUP_NAME --image $p=$src"
  fi
  IMGS="$IMGS $p.img"
  EXPECT="$EXPECT $p=$part"
  note "- $p: image $sz bytes, partition $part bytes (rounded up to 1 MiB)"
done

if [ "$DRY_RUN" = 1 ]; then
  say "DRY-RUN: no file written, no lpmake call"
  say "device super $DEVICE bytes"
  say "group $GROUP_NAME maximum $GROUP_MAX bytes"
  say "partitions 5"
  for e in $EXPECT; do
    p=${e%%=*}; v=${e#*=}
    say "  $p $v bytes group $GROUP_NAME"
  done
  say "sum $SUM bytes, limit $LIMIT bytes, free $(( LIMIT - SUM )) bytes"
  [ "$SUM" -le "$LIMIT" ] \
    || die 7 "the five partitions need $SUM bytes, the image limit is $LIMIT bytes ($(( SUM - LIMIT )) too many)"
  [ "$SUM" -le "$GROUP_MAX" ] \
    || die 7 "the five partitions need $SUM bytes, the group $GROUP_NAME maximum is $GROUP_MAX bytes ($(( SUM - GROUP_MAX )) too many)"
  exit 0
fi

[ -n "${LPM_BIN:-}" ] \
  || die 3 "no lpmake tool: checked PATH, assets/lpmake and ci/rehearse/bin/lpmake. Set LPM to a path, or run bash ci/super-selftest.sh for the bench."

note "- sum of the five partitions: $SUM bytes"
if [ "$SUM" -gt "$LIMIT" ]; then
  die 7 "the five partitions need $SUM bytes, the image limit is $LIMIT bytes ($(( SUM - LIMIT )) too many)"
fi
if [ "$SUM" -gt "$GROUP_MAX" ]; then
  die 7 "the five partitions need $SUM bytes, the group $GROUP_NAME maximum is $GROUP_MAX bytes ($(( SUM - GROUP_MAX )) too many)"
fi
note "- image limit: $LIMIT bytes (device $DEVICE less margin $MARGIN), $(( LIMIT - SUM )) bytes stay free"
note "- lpmake tool: $LPM_BIN"

rm -f "$O/super.img"
say "lpmake tool: $LPM_BIN"
say "lpmake: device $DEVICE, group $GROUP_NAME, 5 partitions, $SUM bytes of data"
# shellcheck disable=SC2086
"$LPM_BIN" --device "super:$DEVICE" --metadata-size 65536 --super-name super \
  --metadata-slots 2 --group "$GROUP_NAME:$GROUP_MAX" \
  $ARGS --output "$O/super.img" >>"$R" 2>&1 \
  || die 5 "$LPM_BIN failed, see $R"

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

# The table, read back. lpdumps/lpdump when one is present, and always the
# reader of this repository, which computes each partition size from its
# extents and compares it with the size lpmake was asked for.
: > "$W/super/table.txt"
if [ -n "${LPD_BIN:-}" ]; then
  "$LPD_BIN" "$O/super.img" >> "$W/super/table.txt" 2>&1 \
    || die 6 "$LPD_BIN cannot read the table of super.img"
  say "table read with $LPD_BIN"
  note "- table read with $LPD_BIN"
else
  say "table reader: no lpdump tool in ci/rehearse/bin, assets/ or PATH; using tools/super/lp-read.py"
  note "- table reader: tools/super/lp-read.py (no lpdump tool found)"
fi
python3 "$HERE/tools/super/lp-read.py" "$O/super.img" $EXPECT > "$W/super/sizes.txt" 2>&1 \
  || { cat "$W/super/sizes.txt" >&2; die 6 "the table does not list the five partitions at the expected sizes"; }
say "table checked with tools/super/lp-read.py"
cat "$W/super/sizes.txt" >> "$W/super/table.txt"
grep -q "^group $GROUP_NAME: flags [0-9]*, maximum $GROUP_MAX$" "$W/super/sizes.txt" \
  || die 6 "the table has no group $GROUP_NAME with maximum $GROUP_MAX bytes"
grep -q "^block device super: $DEVICE bytes" "$W/super/sizes.txt" \
  || die 6 "the table device super is not $DEVICE bytes"
COUNT=$(awk '$1 == "partition" { n++ } END { print n + 0 }' "$W/super/sizes.txt")
[ "$COUNT" = 5 ] || die 6 "the table lists $COUNT partitions, want 5"
for p in $PARTS; do
  want=""
  for e in $EXPECT; do [ "${e%%=*}" = "$p" ] && want=${e#*=}; done
  got=$(awk -v n="$p" '$1 == "partition" && $2 == n { print $3 }' "$W/super/sizes.txt")
  [ "$got" = "$want" ] || die 6 "$p is '${got:-absent}' in the table, lpmake was asked for $want bytes"
  note "- in the table: $p $got bytes group $GROUP_NAME"
done
{ echo ""; sed 's/^/  /' "$W/super/table.txt"; echo ""; } >> "$R"

rm -rf "$W/super"
SHA=$(sha256sum "$O/super.img" | cut -d' ' -f1)
note "- super.img: $SSZ bytes, sha256 $SHA, device $DEVICE, margin $(( DEVICE - SSZ )) bytes"
say "SUPER $SSZ $SHA"
say "device $DEVICE bytes, image $SSZ bytes, $(( (DEVICE - SSZ) / 1048576 )) MiB free"
exit 0
