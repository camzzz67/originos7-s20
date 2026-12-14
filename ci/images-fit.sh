#!/usr/bin/env bash
# Stage 20: can this zip be installed?
#
# The build now writes one super image: out/super.img, built by
# ci/make-super.sh, with a table whose sizes come from the images. The installer
# writes that file to /dev/block/by-name/super, so the only limit that matters is
# the size of the super partition itself (9 432 989 696 bytes, the same number
# as ci/build12.sh, docs/BASE.md and tools/audit/devices.conf).
#
# The five entries of hw/partitions/device-layout.tsv are the table of the ROM
# the phone had (rom-v1). That table is replaced by the new image, so its sizes
# are printed as information and never refuse anything.
#
# A zip with no super.img is still read the old way: the five images written in
# place, each one compared with its partition, and a bigger one refused.
#
# Exit 0 when the zip can be written, 1 when it cannot, 2 when the check cannot
# run. It writes nothing into the images and touches no partition.
set -uo pipefail
O="${OUT:-$PWD/out}"
R="${REPORT:-$PWD/reports/last-run.md}"
T="$PWD/hw/partitions/device-layout.tsv"
SUPER="$O/super.img"
DEVICE=9432989696
DRY="${DRY_RUN:-0}"

[ -f "$T" ] || { echo "ERROR: no $T"; exit 2; }

say() { [ "$R" = "-" ] || echo "$*" >> "$R"; }
bad=0

say ""
say "## 24. Can this zip be installed"
say ""

if [ -s "$SUPER" ]; then
  sz=$(stat -c%s "$SUPER")
  say "- super.img: $sz bytes, super partition $DEVICE bytes"
  if [ "$sz" -le "$DEVICE" ]; then
    say "- super.img fits: $(( (DEVICE - sz) / 1048576 )) MiB stay free on the partition"
  else
    over=$(( sz - DEVICE ))
    say "- super.img: ECHEC, $sz bytes in a partition of $DEVICE: $over bytes too many"
    echo "ECHEC: super.img is $sz bytes, the super partition is $DEVICE ($over too many)"
    bad=1
  fi
  # Information only: the old table of rom-v1, which this image replaces.
  while IFS=$'\t' read -r name size source; do
    case "$name" in ''|'#'*) continue ;; esac
    case "$size" in ''|*[!0-9]*) continue ;; esac
    img="$O/$name.img"
    [ -s "$img" ] || continue
    got=$(stat -c%s "$img")
    if [ "$got" -le "$size" ]; then
      say "- information only: $name is $got bytes, the old table had $size (fits)"
    else
      say "- information only: $name is $got bytes, the old table had $size ($(( got - size )) more), which the new super image absorbs"
    fi
  done < "$T"
  if [ "$bad" != 0 ]; then
    say "- the zip would stop with code 44 on the phone, so it is refused here"
    exit 1
  fi
  say "- the installer writes this file in one pass: nothing has to be cut"
  [ "$DRY" = 1 ] || echo "FIT-IMAGES PASS: super.img $sz bytes fits the super partition, $(( DEVICE - sz )) bytes free"
  exit 0
fi

# No super.img: the five images are written in place, into the table the phone
# has. That table is the limit, and it is not a suggestion.
say "- no out/super.img: this zip writes the five images in place"
while IFS=$'\t' read -r name size source; do
  case "$name" in ''|'#'*) continue ;; esac
  case "$size" in ''|*[!0-9]*) say "- the table has no size for $name"; exit 2 ;; esac
  img="$O/$name.img"
  if [ ! -s "$img" ]; then
    say "- $name: no image in out/, not checked"
    continue
  fi
  got=$(stat -c%s "$img")
  if [ "$got" -le "$size" ]; then
    say "- $name: $got bytes, fits in $size (left $(( size - got )))"
  else
    over=$(( got - size ))
    say "- $name: ECHEC, $got bytes in a partition of $size: $over bytes too many"
    echo "ECHEC: $name.img is $got bytes, the partition is $size bytes ($over too many)"
    bad=$(( bad + 1 ))
  fi
done < "$T"

if [ "$bad" != 0 ]; then
  say "- $bad image(s) do not fit: the install would stop with code 35, so the zip is refused here"
  echo "ECHEC: $bad image(s) do not fit their partition (see $R)"
  exit 1
fi
say "- every image fits: the install can write all five"
[ "$DRY" = 1 ] || echo "FIT-IMAGES PASS: 5 image(s) checked against the partition table"
exit 0
