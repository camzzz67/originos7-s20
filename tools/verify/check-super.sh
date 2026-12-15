#!/usr/bin/env bash
# check-super.sh - read a super.img and print what it holds, without a phone.
#
# super.img is the one write of the ROM install and the one thing nobody reads
# before the flash. This script reads its liblp metadata and says which logical
# partitions are inside, at which size, in which group, and whether a mount
# would find them. It reads only the metadata area: a 9 GiB image is opened,
# not loaded.
#
# Usage:
#   bash tools/verify/check-super.sh SUPER.IMG [--expect a,b,c] [--head BYTES]
#
#   SUPER.IMG     the image to read. Never written, never flashed.
#   --expect      the partitions that must be there. The default is the six of
#                 this device: system, vendor, product, system_ext, odm,
#                 vendor_dlkm. Use an empty list to check the table only.
#   --head        the file is only the first BYTES of the image (a prefix read
#                 from a zip). The device-size comparison is then skipped, and
#                 the script says so.
#
# What it reads: the geometry (two copies), the metadata slots and their backup
# copies, then the partition, extent, group and block-device tables, with the
# geometry, header and tables checksums. A sparse image is read through its
# chunk map, so it is not expanded on disk.
#
# Exit codes:
#   0  the table is consistent and every expected partition is there
#   1  bad usage
#   2  the header or the metadata cannot be read
#   3  an expected partition is absent
#   4  a size goes past its group or the device, or two partitions overlap
#   5  the sparse format is not one this reader supports
#
# Environment: PYTHON (default python3). Only used to pick another interpreter.

set -uo pipefail

HERE=$(CDPATH= cd -- "$(dirname -- "$0")" 2>/dev/null && pwd) || HERE=.
PY=${PYTHON:-python3}
READER="$HERE/lp-super.py"

usage() { sed -n '2,32p' "$0" | sed 's/^# \{0,1\}//'; }

if [ $# -eq 0 ]; then usage >&2; exit 1; fi
case "${1:-}" in
  -h|--help) usage; exit 0 ;;
esac

# The image is the first argument that is not an option value. The reader parses
# the options itself, so this wrapper only rejects what it can see is wrong.
img=""
want_value=0
for a in "$@"; do
  if [ "$want_value" = 1 ]; then want_value=0; continue; fi
  case "$a" in
    --expect|--head) want_value=1 ;;
    -*) ;;
    *)  [ -n "$img" ] || img=$a ;;
  esac
done
if [ -z "$img" ]; then usage >&2; exit 1; fi
if [ ! -f "$img" ]; then
  echo "check-super.sh: no such file: $img" >&2
  exit 1
fi
if [ ! -s "$img" ]; then
  echo "check-super.sh: $img is empty" >&2
  exit 2
fi
if [ ! -f "$READER" ]; then
  echo "check-super.sh: the reader is missing: $READER" >&2
  exit 2
fi
if ! command -v "$PY" >/dev/null 2>&1; then
  echo "check-super.sh: $PY is not in PATH" >&2
  exit 2
fi

"$PY" "$READER" "$@"
rc=$?
case "$rc" in
  0) printf 'SUPER: OK - %s can be mounted as it is\n' "$(basename -- "$img")" ;;
  2) printf 'SUPER: REFUSED - the metadata cannot be read\n' ;;
  3) printf 'SUPER: REFUSED - a logical partition is absent\n' ;;
  4) printf 'SUPER: REFUSED - a size or a sector range does not fit\n' ;;
  5) printf 'SUPER: REFUSED - the sparse format is not supported\n' ;;
  *) printf 'SUPER: REFUSED - bad usage\n' ;;
esac
exit "$rc"
