#!/usr/bin/env bash
# from-artisan.sh - rebuild the four images of hw/base from the ArtisanROM zip.
#
# The images of hw/base/base-images.sha256 are not stored in this repository.
# They come from the ArtisanROM Aether 4.0.2 zip for x1s:
#   https://pixeldrain.com/u/rdFK8ZWq
#   ArtisanROM_OFFICIAL_4.0.2_20261017_x1s-sign.zip
#   6 686 271 094 bytes
#   sha256 2acf62dcc3fcc32dc01186d455015b24c3af9ffb4a085696abbd841447e1d0c4
#
# boot.img and dtbo.img are files of that zip. vendor and odm are sparse data
# (vendor.new.dat.br + vendor.transfer.list, odm.new.dat.br +
# odm.transfer.list): brotli decompresses them, third_party/sdat2img turns
# them into raw images. All four are checked against
# hw/base/base-images.sha256.
#
#   bash hw/base/from-artisan.sh                # work/base, then out/OriginOS7-base-x1s.zip
#   bash hw/base/from-artisan.sh --zip FILE     # a local ArtisanROM zip
#   bash hw/base/from-artisan.sh --images-only  # images only, no zip
#
# Needs curl (unless --zip), unzip, python3, brotli (the CLI or the python
# module), zip and sha256sum.

set -uo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
ROOT=$(cd "$HERE/../.." && pwd)
OUT=${OUT:-$ROOT/work/base}
DL=${DL:-$ROOT/work/artisan}
ZIPFILE=""
ZIP_URL="https://pixeldrain.com/api/file/rdFK8ZWq?download"
ZIP_NAME="ArtisanROM_OFFICIAL_4.0.2_20261017_x1s-sign.zip"
ZIP_SIZE=6686271094
ZIP_SHA="2acf62dcc3fcc32dc01186d455015b24c3af9ffb4a085696abbd841447e1d0c4"
IMAGES_ONLY=0
BUILD_OUT=""

while [ $# -gt 0 ]; do
  case "$1" in
    --zip) ZIPFILE=${2:-}; shift 2 ;;
    --url) ZIP_URL=${2:-}; shift 2 ;;
    --images) OUT=${2:-}; shift 2 ;;
    --out) BUILD_OUT=${2:-}; shift 2 ;;
    --images-only) IMAGES_ONLY=1; shift ;;
    -h|--help) sed -n '2,24p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "unknown option: $1"; exit 2 ;;
  esac
done

die() { echo "ERROR: $*"; exit 1; }

command -v unzip >/dev/null 2>&1 || die "unzip is required"
command -v python3 >/dev/null 2>&1 || die "python3 is required"
command -v sha256sum >/dev/null 2>&1 || die "sha256sum is required"

mkdir -p "$OUT" "$DL" || exit 1

echo "1. ArtisanROM zip"
if [ -z "$ZIPFILE" ]; then
  ZIPFILE=$DL/$ZIP_NAME
  if [ -s "$ZIPFILE" ] && [ "$(stat -c%s "$ZIPFILE")" = "$ZIP_SIZE" ]; then
    echo "   already there: $ZIPFILE"
  else
    command -v curl >/dev/null 2>&1 || die "curl is required to download $ZIP_NAME"
    echo "   downloading $ZIP_URL (6.69 GB)"
    curl -fL --retry 5 --retry-delay 5 -C - -o "$ZIPFILE" "$ZIP_URL" \
      || die "the ArtisanROM zip did not download. Check the link https://pixeldrain.com/u/rdFK8ZWq, then give a local copy with --zip FILE."
  fi
fi
[ -s "$ZIPFILE" ] || die "no zip at $ZIPFILE"
SZ=$(stat -c%s "$ZIPFILE")
SH=$(sha256sum "$ZIPFILE" | cut -d' ' -f1)
if [ "$SZ" != "$ZIP_SIZE" ] || [ "$SH" != "$ZIP_SHA" ]; then
  echo "ERROR: source zip mismatch"
  echo "       got      $SZ bytes, sha256 $SH"
  echo "       expected $ZIP_SIZE bytes, sha256 $ZIP_SHA"
  exit 1
fi
echo "   ok $ZIP_NAME  $SZ bytes  sha256 $SH"

echo "2. entries (boot, dtbo, vendor and odm sparse data)"
W=$DL/.work
rm -rf "$W"; mkdir -p "$W" || exit 1
( cd "$W" && unzip -o -q "$ZIPFILE" boot.img dtbo.img vendor.transfer.list odm.transfer.list \
    vendor.new.dat.br odm.new.dat.br ) \
  || die "the zip has no boot.img, dtbo.img, vendor/odm transfer.list or new.dat.br"

echo "3. decompress (brotli)"
if command -v brotli >/dev/null 2>&1; then
  brotli -d -f -o "$W/vendor.new.dat" "$W/vendor.new.dat.br" || exit 1
  brotli -d -f -o "$W/odm.new.dat" "$W/odm.new.dat.br" || exit 1
elif python3 -c "import brotli" 2>/dev/null; then
  python3 - "$W" <<'EOF' || exit 1
import brotli, os, sys
w = sys.argv[1]
for p in ("vendor", "odm"):
    src = os.path.join(w, p + ".new.dat.br")
    dst = os.path.join(w, p + ".new.dat")
    with open(src, "rb") as f, open(dst, "wb") as o:
        d = brotli.Decompressor()
        while True:
            b = f.read(4 << 20)
            if not b:
                break
            o.write(d.process(b))
    print("   %s.new.dat  %d bytes" % (p, os.path.getsize(dst)))
EOF
else
  die "brotli is missing. Install it (apt install brotli, or pip install brotli)."
fi

echo "4. expand (sdat2img)"
SDAT=$ROOT/third_party/sdat2img/sdat2img.py
[ -s "$SDAT" ] || die "$SDAT is missing"
for p in vendor odm; do
  python3 "$SDAT" "$W/$p.transfer.list" "$W/$p.new.dat" "$OUT/$p.img" || exit 1
done
cp "$W/boot.img" "$W/dtbo.img" "$OUT/" || exit 1
rm -rf "$W"

echo "5. check against hw/base/base-images.sha256"
BAD=0
while read -r SHA SIZE NAME_IMG; do
  [ -n "${NAME_IMG:-}" ] || continue
  F=$OUT/$NAME_IMG
  RS=$(stat -c%s "$F" 2>/dev/null || echo missing)
  RH=$(sha256sum "$F" 2>/dev/null | cut -d' ' -f1)
  if [ "$RS" != "$SIZE" ] || [ "$RH" != "$SHA" ]; then
    echo "   MISMATCH $NAME_IMG: $RS bytes, sha256 ${RH:-?} (want $SIZE bytes, sha256 $SHA)"
    BAD=1
  else
    echo "   ok $NAME_IMG  $RS bytes  sha256 $RH"
  fi
done < "$HERE/base-images.sha256"
[ "$BAD" = 0 ] || die "the images do not match hw/base/base-images.sha256"

if [ "$IMAGES_ONLY" = 1 ]; then
  echo "IMAGES $OUT"
  exit 0
fi

echo "6. zip"
if [ -n "$BUILD_OUT" ]; then
  bash "$HERE/build-base-zip.sh" --images "$OUT" --out "$BUILD_OUT" || exit 1
else
  bash "$HERE/build-base-zip.sh" --images "$OUT" || exit 1
fi
exit 0
