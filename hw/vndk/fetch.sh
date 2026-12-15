#!/bin/sh
# fetch.sh - get com.android.vndk.v30.apex at build time, without a binary in
# the repository.
#
# The file lives in the reference y2s system image, which is itself the stored
# member images/system.img.gz of a zip served by pixeldrain. So: download that
# member with parallel Range requests, gunzip it once, extract the one file
# with debugfs, check the pinned sha256, drop the images.
#
# Usage: sh hw/vndk/fetch.sh OUTDIR
#
# Exit code: 0 the file is in OUTDIR and its sha256 matches, 1 anything else.
# The images are removed even on failure, so a bad run leaves no 7.6 GiB behind.
#
# Costs, measured on 2026-12-13: 1660 s of download (pixeldrain throttles after
# a burst), 63 s of gunzip, under 1 s of debugfs. Disk: 12.2 GiB for the two
# images, then nothing.
#
# Expected result: 114 761 728 o, sha256 af0c5575...6eb97b. See
# docs/VNDK-APEX.md §9.

set -eu

ZIP=https://pixeldrain.com/api/file/Ue82KWZf
DATA=971401169            # first byte of images/system.img.gz inside the zip
CSIZE=4486410610
SHA=af0c5575e50d067e46bf40a732dc27abbed87c57728d761d08e0c8e9bc6eb97b
NAME=com.android.vndk.v30.apex

OUT=${1:-out}
mkdir -p "$OUT"
HERE=$(cd "$(dirname "$0")" && pwd)

cleanup() { rm -f "$OUT/system.img" "$OUT/system.img.gz" "$OUT/system.img.gz.part" "$OUT/system.img.gz.state"; }
trap cleanup EXIT INT TERM

# pixeldrain answers 403 after a burst. pdl.py keeps every finished slice in
# $OUT/system.img.gz.state; calling it again resumes on the same files, so the
# download is tried four times before the stage gives up.
k=0
while :; do
  k=$((k + 1))
  if python3 "$HERE/pdl.py" "$OUT/system.img.gz" "$ZIP" "$DATA" "$CSIZE" 8; then
    break
  fi
  if [ "$k" -ge 4 ]; then
    echo "ECHEC: pixeldrain download incomplete after $k calls" >&2
    exit 1
  fi
  echo "pdl.py incomplete, call $k of 4 failed, retry in 90 s" >&2
  sleep 90
done

gzip -dc "$OUT/system.img.gz" > "$OUT/system.img"

debugfs -R "dump /system/apex/$NAME $OUT/$NAME" "$OUT/system.img"

if ! echo "$SHA  $OUT/$NAME" | sha256sum -c -; then
    echo "REFUSED: $NAME does not match the pinned sha256" >&2
    exit 1
fi

echo "ok: $OUT/$NAME $(wc -c < "$OUT/$NAME") bytes"
