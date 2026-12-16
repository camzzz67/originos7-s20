#!/bin/sh
# originos-preflight.sh - decide before a flash whether an OriginOS 7 S20 zip
# can boot, and refuse the false ones.
#
#   sh tools/audit/originos-preflight.sh ROM.zip images-dir
#
# Arguments:
#   ROM.zip      flashable zip (contains super.img, boot.img, dtbo.img, ...)
#   images-dir   fallback staging directory of the images.  The preflight reads
#                the five logical partitions directly from super.img inside
#                ROM.zip and extracts their EROFS trees into a temporary
#                directory (fsck.erofs from PATH, or work/bin/fsck.erofs).
#                images-dir is used only when the zip has no readable super.img
#                or fsck.erofs is absent; it may contain extracted partition
#                trees and packed <part>.img files.
#
# Environment:
#   ORIGINOS_PREFLIGHT_MANIFEST  alternative manifest (tests only); default is
#                                assets/hidl-libs.manifest.tsv (48 rows).
#   ORIGINOS_PREFLIGHT_CLOSURE_REPORT  alternative HIDL closure report path;
#                                default is reports/hidl-closure.md.  The HIDL
#                                closure audit runs when that report is present.
#
# Output: one line per control, PASS / FAIL / SKIP with a reason, then
#   RESULT: N PASS, N FAIL, N SKIP
#   VERDICT: PASS | FAIL
# Exit codes: 0 no FAIL, 1 at least one FAIL, 2 bad usage.
#
# Dependencies: POSIX sh, python3, fsck.erofs (to read the images of the zip).
# file, sha256sum and lpdump are optional helpers (lpdump is used when it is
# installed; the liblp parser in python3 is the fallback and gives the same
# numbers).  The HIDL closure audit runs only when reports/hidl-closure.md is
# present; it needs tools/audit/hidl-closure.sh and readelf.  Nothing is
# written to a device; the zip is never modified.  Temporary files are removed
# on exit.
#
# Real liblp rules measured on lpmake (android-15.0.0_r25):
#   - a partition size is rounded up to the logical block size (4096 B), not
#     to 1 MiB: a size of 10 502 144 B (10 MiB + 16 KiB) is accepted unchanged;
#   - extents start at a 1 MiB boundary (lpmake default alignment) and their
#     length is a multiple of 4096 B;
#   - a group maximum is not required to be 1 MiB aligned;
#   - the safety margin of 64 MiB is the free tail of the super partition
#     after the last extent, not the difference between group maximum and the
#     partition capacities.  The shipped table has a 64 MiB zero tail and a
#     positive 61.98 MiB margin under group_basic.
set -u

usage() {
    echo "usage: sh tools/audit/originos-preflight.sh ROM.zip IMAGES_DIR" >&2
    exit 2
}

[ "$#" -eq 2 ] || usage
ZIP=$1
IMAGES=$2

[ -f "$ZIP" ] || { echo "originos-preflight: zip not found: $ZIP" >&2; exit 2; }
[ -d "$IMAGES" ] || echo "originos-preflight: note: images directory not found: $IMAGES; reading partitions from $ZIP" >&2
command -v python3 >/dev/null 2>&1 || { echo "originos-preflight: python3 is required" >&2; exit 2; }

HERE=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd) || exit 2
REPO=$(CDPATH= cd -- "$HERE/../.." && pwd) || exit 2

cat "$HERE/preflight_lib.py" "$HERE/preflight_checks.py" "$HERE/preflight_main.py" | python3 - "$ZIP" "$IMAGES" "$REPO"
