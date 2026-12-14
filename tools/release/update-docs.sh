#!/usr/bin/env bash
# update-docs.sh - write the measured size, SHA256 and link, in one place.
#
# The numbers of a zip live in docs/ZIP.txt and in docs/DOWNLOAD.md, and
# nowhere else. docs/INSTALL.md and docs/TESTING.md point to that page: a number
# copied into four pages goes stale in three of them, which is what happened
# with the 2026-12 sizes.
#
# Each line it rewrites must exist exactly once. The script stops otherwise: a
# doc with two sizes can lie.
#
# Usage:
#   tools/release/update-docs.sh --size 7607892514 --sha256 <hex> --url <url>
#   tools/release/update-docs.sh ... --root /tmp/check    (other copy of docs/)
#
# Exit code: 0 the docs hold the new numbers, 1 a line is missing or doubled,
# 2 bad usage.

set -uo pipefail

SIZE=""; SHA=""; URL=""
ROOT=$(cd "$(dirname "$0")/../.." && pwd)

while [ $# -gt 0 ]; do
  case "$1" in
    --size)   SIZE=${2:-}; shift 2 ;;
    --sha256) SHA=${2:-};  shift 2 ;;
    --url)    URL=${2:-};  shift 2 ;;
    --root)   ROOT=${2:-}; shift 2 ;;
    -h|--help) sed -n '2,14p' "$0"; exit 0 ;;
    *) echo "update-docs.sh: unexpected argument: $1"; exit 2 ;;
  esac
done

case "$SIZE" in ''|*[!0-9]*) echo "update-docs.sh: --size must be a number of bytes"; exit 2 ;; esac
case "$SHA" in ''|*[!0-9a-f]*) echo "update-docs.sh: --sha256 must be hex"; exit 2 ;; esac
[ ${#SHA} = 64 ] || { echo "update-docs.sh: --sha256 must be 64 characters"; exit 2; }
case "$URL" in https://*) ;; *) echo "update-docs.sh: --url must start with https://"; exit 2 ;; esac

INSTALL=$ROOT/docs/INSTALL.md
TESTING=$ROOT/docs/TESTING.md
DOWNLOAD=$ROOT/docs/DOWNLOAD.md
ZIPTXT=$ROOT/docs/ZIP.txt
[ -f "$INSTALL" ] && [ -f "$TESTING" ] || { echo "update-docs.sh: no docs under $ROOT"; exit 2; }

fmt_size() {
  awk -v n="$1" 'BEGIN {
    s = sprintf("%d", n); o = "";
    while (length(s) > 3) { o = " " substr(s, length(s) - 2) o; s = substr(s, 1, length(s) - 3) }
    print s o }'
}
GIB=$(awk -v n="$SIZE" 'BEGIN { printf "%.2f", n / 1073741824 }')
SPACED=$(fmt_size "$SIZE")

set_line() { # file pattern new_line
  local f=$1 pat=$2 rep=$3 tmp
  tmp=$(mktemp) || return 1
  if awk -v pat="$pat" -v rep="$rep" '
       $0 ~ pat { print rep; n++; next }
       { print }
       END { if (n != 1) exit 3 }
     ' "$f" > "$tmp"; then
    mv "$tmp" "$f"
  else
    rm -f "$tmp"
    echo "update-docs.sh: $f must hold exactly one line that matches: $pat" >&2
    return 3
  fi
}

check_once() { # file pattern
  local n
  n=$(grep -Ec -- "$2" "$1")
  [ "$n" = 1 ] || { echo "update-docs.sh: $1 now holds $n lines that match: $2" >&2; return 3; }
}

# The two guides carry no size and no hash: one line, always the same.
set_line "$INSTALL" '^- Build numbers: .*$' \
  "- Build numbers: see [DOWNLOAD.md](DOWNLOAD.md), written by the build." || exit 1
set_line "$TESTING" '^- Chiffres du build : .*$' \
  "- Chiffres du build : voir [DOWNLOAD.md](DOWNLOAD.md), écrits par le build." || exit 1

# docs/ZIP.txt: the single machine-readable record of the last zip.
if [ -f "$ZIPTXT" ]; then
  tmp=$(mktemp) || exit 1
  {
    grep -v -E '^(size|sha256|url|date):' "$ZIPTXT" || true
    echo "size: $SIZE"
    echo "sha256: $SHA"
    echo "url: $URL"
    echo "date: $(date -Iseconds)"
  } > "$tmp" && mv "$tmp" "$ZIPTXT" || exit 1
fi

# docs/DOWNLOAD.md is the page the owner gives away. Its three lines are the
# single link, the total size and the SHA256.
if [ -f "$DOWNLOAD" ]; then
  set_line "$DOWNLOAD" '^- Link : .*$'          "- Link : <$URL>"                     || exit 1
  set_line "$DOWNLOAD" '^- Taille totale : .*$' "- Taille totale : $SPACED octets ($GIB GiB)" || exit 1
  set_line "$DOWNLOAD" '^- SHA256 : .*$'        "- SHA256 : \`$SHA\`"                 || exit 1
fi

check_once "$INSTALL" '^- Build numbers: '      || exit 1
check_once "$TESTING" '^- Chiffres du build : ' || exit 1
if [ -f "$ZIPTXT" ]; then
  check_once "$ZIPTXT" '^size: '   || exit 1
  check_once "$ZIPTXT" '^sha256: ' || exit 1
fi
if [ -f "$DOWNLOAD" ]; then
  check_once "$DOWNLOAD" '^- Link : '          || exit 1
  check_once "$DOWNLOAD" '^- Taille totale : ' || exit 1
  check_once "$DOWNLOAD" '^- SHA256 : '        || exit 1
fi

echo "update-docs.sh: docs/ZIP.txt and DOWNLOAD.md now say $SIZE bytes, $SHA"
echo "update-docs.sh: link <$URL>"
exit 0
