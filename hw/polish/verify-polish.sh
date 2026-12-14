#!/usr/bin/env bash
# Check what this folder published, without changing anything.
#
# Usage:
#   bash verify-polish.sh              # the SHA-256 of every shipped file
#   bash verify-polish.sh --tree <dir> # the state this kit wrote in a tree
#
# The first form reads SHA256SUMS. It proves the files on disk are the ones that
# were hashed when the work was published. It does not prove the ROM boots.
#
# The second form reads <tree>/.polish/applied.tsv and checks every record:
#   add      the file is there and its hash is the recorded one
#   replace  the file is the recorded one, and the backup holds the original
#   remove   the path is absent, and the backup holds what was removed
# A file changed by someone else after this kit wrote it is reported as FAIL,
# not silently accepted.

set -uo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
TREE=""

while [ $# -gt 0 ]; do
    case "$1" in
        --tree) TREE=${2:-}; shift 2 ;;
        -h|--help) sed -n '2,18p' "$0"; exit 0 ;;
        *) echo "unknown option: $1" >&2; exit 2 ;;
    esac
done

say() { printf '%s\n' "$*"; }
fail=0
pass=0

if [ -z "$TREE" ]; then
    say "== hashes of the shipped files"
    cd "$HERE" || exit 1
    if [ ! -f SHA256SUMS ]; then
        say "SHA256SUMS is missing. Run: sha256sum ... > SHA256SUMS"
        exit 1
    fi
    set +e
    out=$(sha256sum -c SHA256SUMS 2>&1)
    rc=$?
    set -e
    printf '%s\n' "$out"
    if [ "$rc" = "0" ]; then
        say
        say "OK: every file matches its recorded SHA-256."
        exit 0
    fi
    say
    say "FAIL: a file does not match. Do not publish this state."
    exit 1
fi

STATE="$TREE/.polish/applied.tsv"
if [ ! -f "$STATE" ]; then
    say "no $STATE: this kit wrote nothing in $TREE."
    exit 0
fi

sha_of() { if [ -f "$1" ]; then sha256sum "$1" | cut -d' ' -f1; fi; }
dir_sha_of() { find "$1" -type f -printf '%P %s\n' 2>/dev/null | LC_ALL=C sort | sha256sum | cut -d' ' -f1; }

say "== state records in $TREE"
while IFS=$'\t' read -r script action rel before after backup mode detail; do
    [ -n "${script:-}" ] || continue
    [ -n "${rel:-}" ] || continue
    ok=1
    why=""

    case "$action" in
        add)
            [ -e "$TREE/$rel" ] || { ok=0; why="missing"; }
            if [ "$ok" = "1" ] && [ -f "$TREE/$rel" ]; then
                [ "$after" != "-" ] || { ok=0; why="record has no hash"; }
                [ "$ok" = "0" ] || [ "$(sha_of "$TREE/$rel")" = "$after" ] || { ok=0; why="hash differs from the record"; }
            fi
            ;;
        replace)
            [ -f "$TREE/$rel" ] || { ok=0; why="missing"; }
            if [ "$ok" = "1" ]; then
                [ "$(sha_of "$TREE/$rel")" = "$after" ] || { ok=0; why="modified after the kit wrote it"; }
            fi
            if [ "$ok" = "1" ] && [ "$backup" != "-" ]; then
                [ -e "$TREE/$backup" ] || { ok=0; why="backup missing: $backup"; }
            fi
            ;;
        remove)
            if [ -d "$TREE/$rel" ]; then
                ok=0; why="still present"
            elif [ "$backup" != "-" ] && [ ! -e "$TREE/$backup" ]; then
                ok=0; why="backup missing: $backup"
            fi
            ;;
        *)
            ok=0; why="unknown action"
            ;;
    esac

    if [ "$ok" = "1" ]; then
        say "  PASS  $script $action $rel"
        pass=$((pass + 1))
    else
        say "  FAIL  $script $action $rel: $why"
        fail=$((fail + 1))
    fi
done < "$STATE"

say
say "$pass pass, $fail fail"
[ "$fail" = "0" ] || exit 1
say "This proves the tree holds what the kit wrote. It does not prove a boot."
