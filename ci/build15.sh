#!/usr/bin/env bash
# Stage 15: the factory vendor and odm of the x1s, from the base zip.
#
# Why not a vendor from another ROM: a published OriginOS 7 port for the S20+
# boots with the factory Samsung Android 11 vendor (manifest target-level 4,
# 12 HAL all optional, no precompiled policy). Our factory vendor has the same
# profile, and the same manifest and matrix sha256, as that one: the model name
# and two version fields differ (docs/STOCK-VENDOR-X1S.md 3).
#
# So the vendor is NOT replaced and NOT modified. It is the image of the base
# zip, byte for byte. The build stops when a byte differs: a vendor that is not
# the factory one is not something this port knows how to boot.
#
# The base zip is the asset OriginOS7-base-x1s.zip of the release base-v1.0.0
# of this repository. It is rebuilt from the ArtisanROM Aether 4.0.2 zip by
# hw/base/from-artisan.sh and .github/workflows/publish-base.yml; see
# docs/SOURCES.md section 4. A copy already at work/dl/base.zip is used as it
# is and checked the same way.
set -uo pipefail
W="${WORK:-$PWD/work}"; R="$PWD/reports/last-run.md"; O="$PWD/out"
{ echo ""; echo "## 21. Factory vendor and odm (base-v1.0.0)"; echo ""; } >> "$R"
mkdir -p "$O" "$W/dl" "$W/base"

TAG="base-v1.0.0"
NAME="OriginOS7-base-x1s.zip"
URL="${BASE_URL:-https://github.com/camzzz67/originos7-s20/releases/download/$TAG/$NAME}"
ZIP_BYTES=938658370
ZIP_SHA=6e8dd54c7eb9ad2e8906f0b5829e42f892f9a88b6303f0485e917f305b249f22

# name bytes sha256, measured on the base zip (docs/STOCK-VENDOR-X1S.md 2).
WANT_VENDOR_BYTES=1072431104
WANT_VENDOR_SHA=1c08aef3b437d3b0356b958285d6960f85aa331015ad7a425d754dea48c321a2
WANT_ODM_BYTES=540672
WANT_ODM_SHA=3036ebe2d5265e24296e4b05bdcd043ae3372d85490efe3be1755d3263c8fdad

die() {
  echo "- ECHEC: $*" >> "$R"
  echo "ERROR: $*"
  exit 1
}

# REHEARSE=1 skips the download: the base zip is 938 658 370 bytes with a
# fixed sha256, and ci/rehearse.sh cannot invent it. Never set in CI.
if [ "${REHEARSE:-0}" = 1 ]; then
  echo "- REHEARSE: skipped, the base zip ($ZIP_BYTES bytes) is not downloadable in a dry run" >> "$R"
  echo "- REHEARSE: vendor.img and odm.img are NOT produced by this stage" >> "$R"
  echo "SKIP build15 (REHEARSE)"
  exit 0
fi

Z="$W/dl/base.zip"
if [ ! -s "$Z" ]; then
  echo "- download: $URL" >> "$R"
  # A missing asset must fail in seconds with its own name, not after a long
  # download timeout with a bare curl error. The head request costs one second.
  code=$(curl -sIL -o /dev/null -w '%{http_code}' --connect-timeout 15 --max-time 30 "$URL" 2>/dev/null || true)
  case "${code:-000}" in
    200) ;;
    404|410)
      die "the base zip is not at $URL (HTTP $code). Rebuild and publish it with the workflow publish-base.yml (or hw/base/from-artisan.sh, then upload the zip to the release $TAG), or put the file at $Z. See docs/SOURCES.md section 4." ;;
    *)
      die "cannot reach $URL (HTTP ${code:-000}). Check the network, or put the base zip at $Z. See docs/SOURCES.md section 4." ;;
  esac
  curl -fL --retry 3 --retry-delay 5 --connect-timeout 20 --max-time 1200 -o "$Z" "$URL" \
    >> "$R" 2>&1 || { rm -f "$Z"; die "the base zip download stopped at $URL. Try again, or put the file at $Z. See docs/SOURCES.md section 4."; }
fi
got=$(stat -c%s "$Z")
[ "$got" = "$ZIP_BYTES" ] || die "$NAME is $got bytes, expected $ZIP_BYTES ($URL)"
sha=$(sha256sum "$Z" | cut -d' ' -f1)
[ "$sha" = "$ZIP_SHA" ] || die "$NAME sha256 is $sha, expected $ZIP_SHA ($URL)"
echo "- base zip: $got bytes, sha256 $sha" >> "$R"

# The zip holds the images in clear. Take the entry that ends in vendor.img or
# odm.img, whatever the folder.
take() { # name wanted_bytes wanted_sha
  local n=$1 want=$2 sha=$3 entry
  entry=$(unzip -Z1 "$Z" 2>/dev/null | grep -E "(^|/)$n\.img\$" | head -1)
  [ -n "${entry:-}" ] || die "no $n.img in $NAME"
  unzip -o -j -q "$Z" "$entry" -d "$W/base" >> "$R" 2>&1 \
    || die "cannot extract $entry"
  local f="$W/base/$n.img" b s
  b=$(stat -c%s "$f"); s=$(sha256sum "$f" | cut -d' ' -f1)
  echo "- $entry: $b bytes, sha256 $s" >> "$R"
  [ "$b" = "$want" ] || die "$n.img is $b bytes, the factory image is $want bytes"
  [ "$s" = "$sha" ] || die "$n.img sha256 is $s, the factory image is $sha"
  cp -f "$f" "$O/$n.img" || die "cannot copy $n.img to out/"
  echo "- $n.img: factory image, unchanged" >> "$R"
}

take vendor "$WANT_VENDOR_BYTES" "$WANT_VENDOR_SHA"
take odm "$WANT_ODM_BYTES" "$WANT_ODM_SHA"

echo "- vendor.img: $(stat -c%s "$O/vendor.img") bytes, sha256 $(sha256sum "$O/vendor.img" | cut -d' ' -f1)" >> "$R"
echo "- odm.img: $(stat -c%s "$O/odm.img") bytes, sha256 $(sha256sum "$O/odm.img" | cut -d' ' -f1)" >> "$R"
echo "VENDOR $(stat -c%s "$O/vendor.img") $(sha256sum "$O/vendor.img" | cut -d' ' -f1)"
echo "ODM $(stat -c%s "$O/odm.img") $(sha256sum "$O/odm.img" | cut -d' ' -f1)"
echo "- date: $(date -Iseconds)" >> "$R"
exit 0
