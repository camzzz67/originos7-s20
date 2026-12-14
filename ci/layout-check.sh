#!/usr/bin/env bash
# Read the inode data layouts of an EROFS image, from the image itself.
#
# Every inode carries its data layout in i_format: 0 flat, 1 legacy compression,
# 2 inline, 3 compact compression. A 4.19 kernel that still ships
# drivers/staging/erofs reads 0..2 but not 3, so one layout 3 in system.img is a
# first-stage mount that fails.
#
# The check asks dump.erofs for the layout of the largest files of the source
# tree. mkfs.erofs compresses the files it can win on, so the largest file is the
# one that shows the compression layout of the image, and it is the one that
# answers the question.
#
# Usage: bash ci/layout-check.sh <image> <source-tree>
#
# Output: one line per file read: "<path> layout <n>".
# Exit:   0 no layout 3, 3 a layout 3 is present, 2 no layout could be read
#         (dump.erofs missing, or no file of the tree is in the image), 1 bad
#         arguments.

set -uo pipefail

IMG="${1:-}"
TREE="${2:-}"
FILES="${LAYOUT_FILES:-5}"

[ -n "$IMG" ] && [ -n "$TREE" ] || { echo "usage: layout-check.sh <image> <tree>" >&2; exit 1; }
[ -s "$IMG" ] || { echo "layout-check: no such image: $IMG" >&2; exit 1; }
[ -d "$TREE" ] || { echo "layout-check: no such tree: $TREE" >&2; exit 1; }

if ! command -v dump.erofs >/dev/null 2>&1; then
  echo "layout-check: dump.erofs not installed, layout not read"
  exit 2
fi

# The largest files first, on one tab-separated line each, so a path with a
# space goes through the loop unchanged.
LIST=$(find "$TREE" -type f -printf '%s\t%P\n' 2>/dev/null | sort -rn -k1,1 | head -"$FILES")

READ=0
LAY3=0
while IFS=$'\t' read -r size rel; do
  [ -n "${rel:-}" ] || continue
  line=$(dump.erofs --path="/$rel" "$IMG" 2>/dev/null |
         sed -n 's/.*Layout: *\([0-9][0-9]*\).*/\1/p' | head -1)
  [ -n "$line" ] || continue
  READ=$((READ + 1))
  echo "$rel layout $line"
  [ "$line" = "3" ] && LAY3=1
done <<< "$LIST"

if [ "$READ" -eq 0 ]; then
  echo "layout-check: no inode of the image was read"
  exit 2
fi

[ "$LAY3" -eq 1 ] && exit 3
exit 0
