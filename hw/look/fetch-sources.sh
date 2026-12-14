#!/usr/bin/env bash
# fetch-sources.sh - download the third-party files of the look pack.
#
# The list is hw/look/sources.tsv: one pinned URL, SHA-256 and size per file.
# Every file is checked before it is used. A mismatch, a missing hash, a
# license that forbids redistribution, or a file that is not what it claims to
# be stops the run: nothing is copied to work/sources/.
#
# Usage:
#   bash hw/look/fetch-sources.sh            # download what is missing
#   bash hw/look/fetch-sources.sh --check    # verify the cache, no network
#   bash hw/look/fetch-sources.sh --list     # print the list, do nothing
#   bash hw/look/fetch-sources.sh --force    # download again
#
# Files land in hw/look/work/sources/, which git ignores. No binary file of a
# third party is stored in this repository.

set -uo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
LIST=$HERE/sources.tsv
DEST=${DEST:-$HERE/work/sources}
TMP=$HERE/work/tmp
CHECK=0
LISTONLY=0
FORCE=0

while [ $# -gt 0 ]; do
    case "$1" in
        --check) CHECK=1; shift ;;
        --list) LISTONLY=1; shift ;;
        --force) FORCE=1; shift ;;
        --dest) DEST=${2:-}; shift 2 ;;
        -h|--help) sed -n '2,20p' "$0"; exit 0 ;;
        *) echo "unknown option: $1" >&2; exit 2 ;;
    esac
done

[ -s "$LIST" ] || { echo "error: $LIST is missing" >&2; exit 2; }
command -v sha256sum >/dev/null 2>&1 || { echo "error: sha256sum is required" >&2; exit 2; }

TAB=$(printf '\t')
rows=$(grep -v -e '^#' -e '^$' "$LIST" | wc -l)
echo "list: $LIST ($rows file rows)"
echo "dest: $DEST"

if [ "$LISTONLY" = 1 ]; then
    printf '%-12s %-24s %-12s %-6s %s\n' id file license redist size
    while IFS="$TAB" read -r id file url sha size lic redist check; do
        case "${id:-}" in ''|'#'*) continue ;; esac
        printf '%-12s %-24s %-12s %-6s %s\n' "$id" "$file" "$lic" "$redist" "$size"
    done < "$LIST"
    exit 0
fi

if [ "$CHECK" = 0 ]; then
    command -v curl >/dev/null 2>&1 || { echo "error: curl is required (or use --check)" >&2; exit 2; }
    mkdir -p "$TMP" || exit 2
fi

BAD=0
GOT=0
HAVE=0

verify() { # file id sha size check
    local f=$1 id=$2 sha=$3 size=$4 chk=$5 rs rh
    [ -s "$f" ] || { echo "   MISSING $id"; return 1; }
    rs=$(stat -c%s "$f")
    if [ "$rs" != "$size" ]; then
        echo "   SIZE    $id: $rs bytes, sources.tsv says $size"
        return 1
    fi
    rh=$(sha256sum "$f" | cut -d' ' -f1)
    if [ "$rh" != "$sha" ]; then
        echo "   HASH    $id: $rh, sources.tsv says $sha"
        return 1
    fi
    case "$f" in
        *.apk)
            # The manifest is binary XML with UTF-16 strings: drop the NUL
            # bytes and the package name becomes readable as plain text.
            # No `grep -q` here: it would close the pipe early, and pipefail
            # would then read that as a failure.
            zn=$(unzip -p "$f" AndroidManifest.xml 2>/dev/null | tr -d '\0' \
                 | grep -ac "$chk")
            if [ "${zn:-0}" = 0 ]; then
                echo "   CONTENT $id: the manifest does not name '$chk'"
                return 1
            fi
            ;;
        *)
            fm=$(file "$f" 2>/dev/null)
            case "$fm" in
                *"$chk"*) ;;
                *) echo "   CONTENT $id: file(1) does not say '$chk'"; return 1 ;;
            esac
            ;;
    esac
    echo "   ok      $id  $rs bytes  sha256 $rh"
    return 0
}

while IFS="$TAB" read -r id file url sha size lic redist check; do
    case "${id:-}" in ''|'#'*) continue ;; esac
    case "${redist:-}" in
        no) echo "   REFUS   $id: its license does not allow redistribution, it stays out of the zip"; BAD=1; continue ;;
        yes) ;;
        *) echo "   REFUS   $id: the redist column is '${redist:-empty}', not yes"; BAD=1; continue ;;
    esac
    if [ "${#sha}" -ne 64 ]; then
        echo "   REFUS   $id: no pinned sha256"; BAD=1; continue
    fi
    out=$DEST/$file
    mkdir -p "$(dirname "$out")" || { BAD=1; continue; }

    if [ "$CHECK" = 0 ] && { [ "$FORCE" = 1 ] || [ ! -s "$out" ]; }; then
        echo " get     $id"
        if ! curl -fsSL --retry 2 -o "$TMP/$id.part" "$url"; then
            echo "   FETCH   $id: download failed"; BAD=1; rm -f "$TMP/$id.part"; continue
        fi
        mv -f "$TMP/$id.part" "$out"
        GOT=$((GOT + 1))
    else
        HAVE=$((HAVE + 1))
    fi

    verify "$out" "$id" "$sha" "$size" "$check" || BAD=1
done < "$LIST"

echo
if [ "$BAD" != 0 ]; then
    echo "RESULT: REFUS - at least one file is not the pinned one. Nothing is built."
    exit 1
fi
echo "RESULT: OK - ${GOT} downloaded, ${HAVE} already there, every hash matches."
echo "License of each file, and where its source lives: hw/look/licenses/README.md"
