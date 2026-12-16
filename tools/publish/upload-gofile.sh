#!/usr/bin/env bash
# upload-gofile.sh - upload one file to gofile.io and verify its size and MD5.
#
# The file is uploaded as one file through the public upload endpoint. With no
# account parameter, gofile creates a guest account and returns the download
# page, the size and the MD5 of the copy it received.
#
# Usage:
#   bash tools/publish/upload-gofile.sh FILE [--out JSON]
#
# Output:
#   url=<download page>
#   size=<bytes>
#   md5=<md5>
#   sha256=<local sha256>
#   fileId=<id>
#
# Exit status: 0 the upload was verified, 1 upload or verification failed,
# 2 bad usage or missing file.
#
# The local file is never modified. An MD5 or size mismatch stops with exit 1.
set -uo pipefail

FILE=""
OUT=""
while [ $# -gt 0 ]; do
  case "$1" in
    --out) OUT=${2:-}; shift 2 ;;
    -h|--help) sed -n '2,20p' "$0"; exit 0 ;;
    -*) echo "upload-gofile.sh: unknown option: $1" >&2; exit 2 ;;
    *) if [ -z "$FILE" ]; then FILE=$1; shift; else echo "upload-gofile.sh: unexpected argument: $1" >&2; exit 2; fi ;;
  esac
done

[ -n "$FILE" ] || { echo "upload-gofile.sh: give one file" >&2; exit 2; }
[ -f "$FILE" ] || { echo "upload-gofile.sh: no such file: $FILE" >&2; exit 2; }
for c in curl python3 md5sum sha256sum stat; do
  command -v "$c" >/dev/null 2>&1 || { echo "upload-gofile.sh: $c is required" >&2; exit 2; }
done

SIZE=$(stat -c%s "$FILE" 2>/dev/null || stat -f%z "$FILE")
MD5=$(md5sum "$FILE" | cut -d' ' -f1)
SHA=$(sha256sum "$FILE" | cut -d' ' -f1)
echo "upload-gofile.sh: sending $FILE ($SIZE bytes, md5 $MD5, sha256 $SHA)" >&2

RESP=$(mktemp) || exit 2
trap 'rm -f "$RESP"' EXIT
HTTP=""
try=0
while [ "$try" -lt 3 ]; do
  try=$((try + 1))
  HTTP=$(curl -sS --retry 2 --retry-delay 10 --max-time 3300 \
    -o "$RESP" -w '%{http_code}' \
    -F "file=@$FILE" https://upload.gofile.io/uploadfile 2>/dev/null) || HTTP="000"
  if [ "$HTTP" = "200" ] && [ -s "$RESP" ] && \
     python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); sys.exit(0 if d.get("status")=="ok" and d.get("data",{}).get("downloadPage") else 1)' "$RESP" 2>/dev/null; then
    break
  fi
  echo "upload-gofile.sh: attempt $try failed (HTTP $HTTP); response: $(head -c 300 "$RESP")" >&2
  sleep 20
done

if [ "$HTTP" != "200" ] || ! python3 -c 'import json,sys; d=json.load(open(sys.argv[1])); sys.exit(0 if d.get("status")=="ok" and d.get("data",{}).get("downloadPage") else 1)' "$RESP" 2>/dev/null; then
  echo "upload-gofile.sh: upload failed: HTTP $HTTP, response: $(head -c 500 "$RESP")" >&2
  exit 1
fi

URL=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["data"]["downloadPage"])' "$RESP")
GSIZE=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["data"].get("size",""))' "$RESP")
GMD5=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["data"].get("md5",""))' "$RESP")
FID=$(python3 -c 'import json,sys; d=json.load(open(sys.argv[1]))["data"]; print(d.get("fileId") or d.get("id",""))' "$RESP")

if [ -n "$OUT" ]; then
  mkdir -p "$(dirname -- "$OUT")"
  cp -f "$RESP" "$OUT"
fi

echo "url=$URL"
echo "size=$GSIZE"
echo "md5=$GMD5"
echo "sha256=$SHA"
echo "fileId=$FID"

[ "$GSIZE" = "$SIZE" ] || { echo "upload-gofile.sh: size mismatch: uploaded $GSIZE, local $SIZE" >&2; exit 1; }
[ "$GMD5" = "$MD5" ] || { echo "upload-gofile.sh: md5 mismatch: uploaded $GMD5, local $MD5" >&2; exit 1; }
echo "upload-gofile.sh: OK size and md5 match the local file" >&2
exit 0
