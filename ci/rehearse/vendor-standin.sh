#!/usr/bin/env bash
# vendor-standin.sh - the one place ci/rehearse.sh substitutes an artifact.
#
# ci/build15.sh needs the real base zip (938 658 219 bytes, fixed sha256 for
# vendor.img and odm.img), so it skips itself when REHEARSE=1. Without it
# out/vendor.img and out/odm.img do not exist and ci/build12.sh stops.
#
# This script runs build15 first (which skips and says so), then writes the two
# images from the fake tree with the rehearsal mkfs.erofs. The report and the
# log say SUBSTITUTE, so nothing here can be mistaken for a real vendor.
set -uo pipefail
W="${WORK:-$PWD/work}"; O="$PWD/out"; R="$PWD/reports/last-run.md"
bash ci/build15.sh || exit 1
mkdir -p "$O"
for p in vendor odm; do
  # The real vendor comes from the base zip; in the rehearsal it comes from the
  # fake tree ci/rehearse/fakeroot.sh wrote.
  src="$W/vivo/root/$p"
  [ -d "$src/$p" ] && src="$src/$p"
  [ -d "$src" ] || src="${REHEARSE_DATA:-$PWD/rehearse-data}/tree/$p"
  [ -d "$src" ] || { echo "SUBSTITUTE ECHEC: no tree for $p at $src"; exit 1; }
  rm -f "$O/$p.img"
  mkfs.erofs -zlz4hc -E legacy-compress --mount-point=/$p "$O/$p.img" "$src" || exit 1
  echo "SUBSTITUTE $p.img $(stat -c%s "$O/$p.img") bytes from ${src#$W/} (not the factory image)"
  echo "- SUBSTITUTE: $p.img built from ${src#$W/} with the rehearsal mkfs, not from the base zip" >> "$R"
done
exit 0
