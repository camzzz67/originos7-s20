#!/usr/bin/env bash
# fetch-vendor.sh - download the LineageOS 24.0 x1s vendor image.
#
# The source is the official LineageOS nightly for x1s, build 20261211:
#   lineage-24.0-20261211-nightly-x1s-signed.zip
#   1 222 111 228 bytes
#   sha256 e2ad35f2f789182b351649c0c3b017ef1c65eb2a5d485fd66f16749b02465480
#
# The zip carries vendor as block data, not as an image:
#   vendor.new.dat.br + vendor.transfer.list
# This script decompresses it (brotli), expands it (sdat2img) and writes
# work/vendor/vendor.img. The result is checked against
# hw/vendor/vendor-images.sha256:
#   253 452 288 bytes
#   sha256 6c2103a13647cba3166ba19744908745ea0db5bb876f116261b48d653195246a
#
#   bash hw/vendor/fetch-vendor.sh
#   bash hw/vendor/fetch-vendor.sh --zip ~/lineage-24.0-20261211-nightly-x1s-signed.zip
#
# Needs curl, unzip, python3, and brotli (the CLI, or the python module).
# sdat2img is downloaded to tools/bin/ when it is missing.

set -uo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
ROOT=$(cd "$HERE/../.." && pwd)
OUT=${OUT:-$ROOT/work/vendor}
SRC=${SRC:-$OUT/src}
ZIP=""
URL="https://mirrorbits.lineageos.org/full/x1s/20261211/lineage-24.0-20261211-nightly-x1s-signed.zip"
ZIP_NAME="lineage-24.0-20261211-nightly-x1s-signed.zip"
ZIP_SIZE=1222111228
ZIP_SHA="e2ad35f2f789182b351649c0c3b017ef1c65eb2a5d485fd66f16749b02465480"
IMG_SHA="6c2103a13647cba3166ba19744908745ea0db5bb876f116261b48d653195246a"
IMG_SIZE=253452288
SDAT2IMG_URL="https://raw.githubusercontent.com/xpirt/sdat2img/master/sdat2img.py"

while [ $# -gt 0 ]; do
  case "$1" in
    --zip) ZIP=${2:-}; shift 2 ;;
    --url) URL=${2:-}; shift 2 ;;
    --out) OUT=${2:-}; shift 2 ;;
    -h|--help) sed -n '2,22p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "unknown option: $1"; exit 2 ;;
  esac
done

command -v curl >/dev/null 2>&1 || { echo "curl is required"; exit 2; }
command -v unzip >/dev/null 2>&1 || { echo "unzip is required"; exit 2; }
command -v python3 >/dev/null 2>&1 || { echo "python3 is required"; exit 2; }

mkdir -p "$OUT" "$SRC" || exit 1

echo "1. source zip"
if [ -z "$ZIP" ]; then
  ZIP=$SRC/$ZIP_NAME
  if [ -s "$ZIP" ] && [ "$(stat -c%s "$ZIP")" = "$ZIP_SIZE" ]; then
    echo "   already there: $ZIP"
  else
    echo "   downloading $URL"
    curl -L --retry 3 -C - -o "$ZIP" "$URL" || { echo "ERROR: download failed"; exit 1; }
  fi
fi
[ -s "$ZIP" ] || { echo "ERROR: no zip at $ZIP"; exit 1; }
SZ=$(stat -c%s "$ZIP")
SH=$(sha256sum "$ZIP" | cut -d' ' -f1)
if [ "$SZ" != "$ZIP_SIZE" ] || [ "$SH" != "$ZIP_SHA" ]; then
  echo "ERROR: source zip mismatch"
  echo "       got      $SZ bytes, sha256 $SH"
  echo "       expected $ZIP_SIZE bytes, sha256 $ZIP_SHA"
  exit 1
fi
echo "   ok $ZIP_NAME  $SZ bytes  sha256 $SH"

echo "2. vendor block data"
W=$OUT/.work
rm -rf "$W"; mkdir -p "$W" || exit 1
( cd "$W" && unzip -o -q "$ZIP" vendor.new.dat.br vendor.transfer.list ) || {
  echo "ERROR: the zip has no vendor.new.dat.br / vendor.transfer.list"
  exit 1
}

echo "3. decompress (brotli)"
if command -v brotli >/dev/null 2>&1; then
  brotli -d -f -o "$W/vendor.new.dat" "$W/vendor.new.dat.br" || exit 1
elif python3 -c "import brotli" 2>/dev/null; then
  python3 - "$W/vendor.new.dat.br" "$W/vendor.new.dat" <<'EOF' || exit 1
import brotli, sys
src, dst = sys.argv[1], sys.argv[2]
with open(src, "rb") as f:
    data = brotli.decompress(f.read())
with open(dst, "wb") as f:
    f.write(data)
EOF
else
  echo "ERROR: brotli is missing. Install it (apt install brotli, or pip install brotli)."
  exit 1
fi

echo "4. expand (sdat2img)"
# The copy in third_party/ is MIT, shipped with the script and pinned by
# hash: the conversion runs the same code on every machine, no network.
SDAT_SHA=35c39baf6f7e700e4cbebf70b86d602e312e3146e58ec1e8b08c1baf046edeb9
SDAT=$ROOT/third_party/sdat2img/sdat2img.py
if [ -s "$SDAT" ]; then
  GOT=$(sha256sum "$SDAT" | cut -d' ' -f1)
  [ "$GOT" = "$SDAT_SHA" ] || {
    echo "ERROR: third_party/sdat2img/sdat2img.py is $GOT, the pinned file is $SDAT_SHA"
    exit 1
  }
else
  SDAT=$ROOT/tools/bin/sdat2img.py
  mkdir -p "$ROOT/tools/bin"
  curl -sfL -o "$SDAT" "$SDAT2IMG_URL" || { echo "ERROR: cannot fetch sdat2img.py"; exit 1; }
  GOT=$(sha256sum "$SDAT" | cut -d' ' -f1)
  [ "$GOT" = "$SDAT_SHA" ] || {
    echo "ERROR: sdat2img.py from $SDAT2IMG_URL is $GOT, the pinned file is $SDAT_SHA"
    exit 1
  }
fi
python3 "$SDAT" "$W/vendor.transfer.list" "$W/vendor.new.dat" "$OUT/vendor.img" || exit 1

echo "5. check"
SZ=$(stat -c%s "$OUT/vendor.img")
SH=$(sha256sum "$OUT/vendor.img" | cut -d' ' -f1)
if [ "$SZ" != "$IMG_SIZE" ] || [ "$SH" != "$IMG_SHA" ]; then
  echo "ERROR: vendor.img mismatch"
  echo "       got      $SZ bytes, sha256 $SH"
  echo "       expected $IMG_SIZE bytes, sha256 $IMG_SHA"
  exit 1
fi
rm -rf "$W"
echo "   ok vendor.img  $SZ bytes  sha256 $SH"
echo ""
echo "IMAGE  $OUT/vendor.img"
echo "NEXT   bash hw/vendor/build-vendor-zip.sh"
