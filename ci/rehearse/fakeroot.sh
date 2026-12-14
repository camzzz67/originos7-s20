#!/usr/bin/env bash
# fakeroot.sh - build a small, realistic OriginOS tree for a dry run.
#
#   bash ci/rehearse/fakeroot.sh <outdir>
#
# Writes, under <outdir>:
#   tree/system/            thin flat system root (bin/init, build.prop)
#   tree/system/system/     the real system partition root, as the OTA nests it
#   tree/product/ tree/system_ext/ tree/vendor/ tree/odm/
#   tree/system_ext.img     a 1 MiB image stand-in
#   ota.zip                 payload.bin + system/product/system_ext .img entries
#   artisan.zip             vendor/odm transfer lists, boot.img, dtbo.img, ...
#   base.zip                vendor.img, odm.img, boot.img, dtbo.img
#   boot.img                Android boot image v2, page 2048, gzip newc ramdisk
#                           with fstab.exynos990 (stock f2fs rows) and a
#                           prop.default at 480 dpi, plus a kernel carrying an
#                           IKCFG_ST/IKCFG_ED config block with EROFS on.
#
# The .img entries of ota.zip and base.zip are plain tar archives of the tree,
# so a stand-in payload-dumper-go or fsck.erofs can read them with tar. The
# build stages themselves never look inside those; they read the extracted tree.
#
# Nothing here is random: two runs give the same bytes.
set -eu
OUT=${1:-}
[ -n "${OUT:-}" ] || { echo "usage: $0 <outdir>" >&2; exit 2; }
HERE=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$HERE/../.." && pwd)
exec python3 "$HERE/root/build_fakeroot.py" --out "$OUT" --repo "$REPO"
