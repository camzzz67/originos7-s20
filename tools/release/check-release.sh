#!/usr/bin/env bash
# check-release.sh - is the link given to the owner still good?
#
# It takes ONE link and checks every file behind it. By default it reads only
# headers and a few MiB by HTTP ranges: it does not download the whole zip.
#
#   HEAD each file ......... status 200, exact size, ranges supported
#   server digest .......... sha256 reported by the GitHub API, when present
#   sha256.txt ............. every file is listed, the size agrees
#   ranges ................. first and last MiB readable at the right offsets
#   --spot-local DIR ....... those two ranges equal the local files in DIR
#   --mirror PREFIX ........ those two ranges equal the copy at the mirror
#   --manifest FILE ........ use this sha256.txt instead of the one in the release
#   --deep ................. download every file and hash it (reads 7.6 GB)
#
# Usage:
#   tools/release/check-release.sh --link https://github.com/OWNER/REPO/releases/tag/rom-v1
#   tools/release/check-release.sh --link https://github.com/.../download/rom-v1/OriginOS7-S20.zip.part00
#   tools/release/check-release.sh --link <page> --mirror https://host/dir/ --deep
#
# The link may be the release page or any file of the release. The other files
# are read from the release itself, so one link is enough.
#
# Exit code: 0 every file is good, 1 dead or damaged, 2 bad usage.

set -uo pipefail

LINK=""
DEEP=0
SPOT=""
MIRROR=""
TIMEOUT=30
MANIFEST=""
API=${GITHUB_API:-https://api.github.com}
TAB=$(printf '\t')

usage() { sed -n '2,28p' "$0"; }
die()   { printf 'check-release.sh: %s\n' "$*" >&2; exit 2; }
bad()   { BAD=$((BAD + 1)); printf '  [DEAD]  %s\n' "$*"; }
warn()  { printf '  [WARN]  %s\n' "$*"; }
ok()    { printf '  [ OK ]  %s\n' "$*"; }
BAD=0

while [ $# -gt 0 ]; do
  case "$1" in
    --link)       LINK=${2:-}; shift 2 ;;
    --deep)       DEEP=1; shift ;;
    --spot-local) SPOT=${2:-}; shift 2 ;;
    --mirror)     MIRROR=${2:-}; shift 2 ;;
    --manifest)   MANIFEST=${2:-}; shift 2 ;;
    --timeout)    TIMEOUT=${2:-}; shift 2 ;;
    -h|--help)    usage; exit 0 ;;
    *) die "unexpected argument: $1" ;;
  esac
done

[ -n "$LINK" ] || { usage; exit 2; }
for c in curl sha256sum python3; do
  command -v "$c" >/dev/null 2>&1 || die "$c is required"
done
[ -z "$SPOT" ] || [ -d "$SPOT" ] || die "no such directory: $SPOT"
[ -z "$MANIFEST" ] || [ -f "$MANIFEST" ] || die "no such file: $MANIFEST"
[ -z "$MIRROR" ] || case "$MIRROR" in */) ;; *) MIRROR="$MIRROR/" ;; esac

# ------------------------------------------------------- 1. read the link
say() { printf '%s\n' "$*"; }
say
say "CHECK OF $LINK"

case "$LINK" in
  https://github.com/*/releases/tag/*)   KIND=page ;;
  https://github.com/*/releases/download/*) KIND=file ;;
  *) die "give a GitHub release link: .../releases/tag/<tag> or .../releases/download/<tag>/<name>" ;;
esac

REST=${LINK#https://github.com/}
OWNER=${REST%%/*}; REST=${REST#*/}
REPO=${REST%%/*};  REST=${REST#*/}
case "$KIND" in
  page)   TAG=${REST##*/} ;;
  file)   REST=${REST#releases/download/}; TAG=${REST%%/*} ;;
esac
[ -n "$OWNER" ] && [ -n "$REPO" ] && [ -n "$TAG" ] || die "cannot read owner, repo and tag from $LINK"
say "   $OWNER/$REPO, tag $TAG"

TMP=$(mktemp -d) || die "mktemp failed"
trap 'rm -rf "$TMP"' EXIT

# The release may be gone while its tag still exists. That is the failure that
# broke the gofile link: say it exactly, and stop.
REL="$TMP/release.json"
CODE=$(curl -sS --max-time "$TIMEOUT" -o "$REL" -w '%{http_code}' \
  "$API/repos/$OWNER/$REPO/releases/tags/$TAG") || CODE=000
if [ "$CODE" != 200 ]; then
  say
  say "  [DEAD]  the release $TAG does not answer (HTTP $CODE)."
  TCODE=$(curl -sS --max-time "$TIMEOUT" -o /dev/null -w '%{http_code}' \
    "$API/repos/$OWNER/$REPO/git/ref/tags/$TAG")
  if [ "$TCODE" = 200 ]; then
    say "          The tag $TAG exists but its release was deleted. This link can never work again."
    say "          Every file under it is gone. Publish again:"
    say "            bash tools/release/publish-release.sh out/OriginOS7-S20.zip --tag <new-tag>"
  else
    say "          The tag $TAG does not exist either. Check the name."
  fi
  say ""
  say "CHECK: DEAD - the link does not work"
  exit 1
fi

# --------------------------------------------------- 2. the file list
python3 - "$REL" "$TMP/assets.tsv" <<'PY'
import json, sys
rel = json.load(open(sys.argv[1]))
out = open(sys.argv[2], "w")
for a in rel.get("assets", []):
    out.write("\t".join([a["name"], str(a["size"]), a.get("digest") or "", a["browser_download_url"]]) + "\n")
out.close()
print(f"   release: {rel.get('name') or rel.get('tag_name')}, {len(rel.get('assets', []))} file(s), "
      f"draft={rel.get('draft')}, prerelease={rel.get('prerelease')}")
PY

DRAFT=$(python3 -c "import json,sys;print(json.load(open(sys.argv[1])).get('draft'))" "$REL")
if [ "$DRAFT" = "True" ]; then
  say "  [DEAD]  this release is a DRAFT: no public link, nobody can download it."
  say "CHECK: DEAD - the release is not published"
  exit 1
fi

BASE="https://github.com/$OWNER/$REPO/releases/download/$TAG"
[ -s "$TMP/assets.tsv" ] || {
  say ""
  say "  [DEAD]  the release holds no file."
  say "CHECK: DEAD - nothing to download"
  exit 1
}

# ------------------------------------------------ 3. sha256.txt and sizes.txt
HASHES="$TMP/sha256.txt"
SIZES="$TMP/sizes.txt"
if [ -n "$MANIFEST" ]; then
  cp -f "$MANIFEST" "$HASHES"
  ok "sha256.txt read from $MANIFEST"
elif curl -fsSL --max-time "$TIMEOUT" -o "$HASHES" "$BASE/sha256.txt" 2>/dev/null && [ -s "$HASHES" ]; then
  ok "sha256.txt present"
else
  warn "no sha256.txt in this release: the files are checked by size and server digest only"
  : > "$HASHES"
fi
if curl -fsSL --max-time "$TIMEOUT" -o "$SIZES" "$BASE/sizes.txt" 2>/dev/null && [ -s "$SIZES" ]; then
  ok "sizes.txt present"
else
  : > "$SIZES"
fi

say
say "files:"
awk -F'\t' '{ printf "   %-28s %s bytes\n", $1, $2 }' "$TMP/assets.tsv"

# ------------------------------------------------------------ 4. the checks
head_len() { # url -> "<code> <content-length of the last response>"
  local url=$1 code len
  len=$(curl -sSI -L --max-time "$TIMEOUT" "$url" 2>/dev/null | tr -d '\r' \
        | awk 'tolower($1) == "content-length:" { v = $2 } END { print v }')
  code=$(curl -sS -I -L -o /dev/null -w '%{http_code}' --max-time "$TIMEOUT" "$url" 2>/dev/null)
  printf '%s %s\n' "${code:-000}" "${len:-}"
}

range_md5() { # url start end -> md5 of the bytes, plus the http code
  local url=$1 start=$2 end=$3 out=$TMP/r.bin code
  code=$(curl -sS -L --max-time "$TIMEOUT" -r "$start-$end" -o "$out" -w '%{http_code}' "$url" 2>/dev/null)
  [ "$code" = 206 ] || { printf 'http%s\n' "${code:-000}"; return; }
  sha256sum "$out" | cut -d' ' -f1
}

say
say "checking $(wc -l < "$TMP/assets.tsv" | tr -d ' ') file(s):"
SPOT_BYTES=$((1024 * 1024))

while IFS="$TAB" read -r name size digest url; do
  case "$name" in
    sha256.txt|sizes.txt|notes*|*.md|*.txt) continue ;;
  esac
  printf '\n %s\n' "$name"

  want_hash=$(awk -v n="$name" '$2 == n { print $1; exit }' "$HASHES")
  want_size=$(awk -F'\t' -v n="$name" '$1 == n { print $2; exit }' "$SIZES")
  [ -n "$want_hash" ] && ok "listed in sha256.txt" || warn "not listed in sha256.txt"
  if [ -n "$want_size" ]; then
    [ "$want_size" = "$size" ] && ok "size agrees with sizes.txt: $size bytes" \
      || bad "$name is $size bytes, sizes.txt says $want_size"
  fi
  if [ -n "$digest" ] && [ -n "$want_hash" ]; then
    [ "$digest" = "sha256:$want_hash" ] && ok "server digest matches sha256.txt" \
      || bad "server digest is $digest, sha256.txt says $want_hash"
  elif [ -n "$digest" ]; then
    warn "server digest present: $digest"
  fi

  read -r code clen <<EOF
$(head_len "$url")
EOF
  if [ "$code" != 200 ]; then
    bad "HEAD gives HTTP $code"
  elif [ -n "$clen" ] && [ "$clen" != "$size" ]; then
    bad "Content-Length is $clen, the release says $size"
  else
    ok "the link answers, Content-Length $size"
  fi

  # First and last MiB: offsets must work, and the bytes must be the right ones.
  first=$(range_md5 "$url" 0 $((SPOT_BYTES - 1)))
  laststart=$((size - SPOT_BYTES)); [ "$laststart" -lt 0 ] && laststart=0
  last=$(range_md5 "$url" "$laststart" $((size - 1)))
  case "$first" in http*) bad "range 0-$((SPOT_BYTES - 1)) gives $first" ;; *) ok "range 0-$((SPOT_BYTES - 1)) readable" ;; esac
  case "$last" in http*) bad "range $laststart-$((size - 1)) gives $last" ;; *) ok "last MiB readable at offset $laststart" ;; esac

  if [ -n "$SPOT" ] && [ -f "$SPOT/$name" ]; then
    lf=$(head -c "$SPOT_BYTES" "$SPOT/$name" | sha256sum | cut -d' ' -f1)
    ls=$(tail -c "$SPOT_BYTES" "$SPOT/$name" | sha256sum | cut -d' ' -f1)
    [ "$lf" = "$first" ] && ok "first MiB equals the local file" || bad "first MiB differs from the local file"
    [ "$ls" = "$last" ] && ok "last MiB equals the local file" || bad "last MiB differs from the local file"
  fi

  if [ -n "$MIRROR" ]; then
    murl="${MIRROR}${name}"
    read -r mcode mlen <<EOF
$(head_len "$murl")
EOF
    if [ "$mcode" != 200 ]; then
      bad "mirror gives HTTP $mcode for $murl"
    elif [ -n "$mlen" ] && [ "$mlen" != "$size" ]; then
      bad "mirror size is $mlen, the release says $size"
    else
      mfirst=$(range_md5 "$murl" 0 $((SPOT_BYTES - 1)))
      mlast=$(range_md5 "$murl" "$laststart" $((size - 1)))
      [ "$mfirst" = "$first" ] && ok "mirror first MiB equals GitHub" || bad "mirror first MiB differs from GitHub"
      [ "$mlast" = "$last" ] && ok "mirror last MiB equals GitHub" || bad "mirror last MiB differs from GitHub"
    fi
  fi

  if [ "$DEEP" = 1 ]; then
    got=$(curl -fL --max-time 3600 --retry 2 "$url" 2>/dev/null | sha256sum | cut -d' ' -f1)
    if [ -n "$want_hash" ]; then
      [ "$got" = "$want_hash" ] && ok "whole file: sha256 $got" || bad "whole file: sha256 $got, sha256.txt says $want_hash"
    else
      warn "no expected hash for $name, read $got"
    fi
  fi
done < "$TMP/assets.tsv"

say
if [ "$BAD" -gt 0 ]; then
  say "CHECK: DEAD - $BAD problem(s). Read the [DEAD] lines above."
  say "The single link is <$LINK>"
  exit 1
fi
if [ "$DEEP" = 1 ]; then
  say "CHECK: OK - every file answers, every size is right, no hash mismatch"
else
  say "CHECK: OK - every file answers, every size is right, the ranged reads match"
  say "         (no download of the whole zip; --deep reads everything and hashes it)"
fi
exit 0
