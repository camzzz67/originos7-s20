#!/usr/bin/env bash
# Remove the vivo packages that loop or block on non-vivo hardware.
#
# Usage:
#   ./02-vivo-services.sh --tree <extracted ROM> [--apply | --revert]
#                         [--only <package>] [--list]
#
# The list is targets/vivo-services.tsv. Every entry needs a source.
# Default is a dry run. --revert moves the backed-up packages back.
#
# If a path is absent and this kit never removed it, the script stops with an
# error: a wrong tree or a wrong list entry must not pass as "already done".

set -euo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=lib/boot-kit.sh
. "$HERE/lib/boot-kit.sh"

SCRIPT=02-vivo-services
TREE=""
APPLY=0
REVERT=0
ONLY=""
LIST=0

usage() { sed -n '2,14p' "$0"; }

while [ $# -gt 0 ]; do
    case "$1" in
        --tree) TREE=${2:-}; shift 2 ;;
        --apply) APPLY=1; shift ;;
        --revert) REVERT=1; shift ;;
        --only) ONLY=${2:-}; shift 2 ;;
        --list) LIST=1; shift ;;
        -h|--help) usage; exit 0 ;;
        *) kit_die "unknown option: $1 (try --help)" ;;
    esac
done

LISTFILE="$HERE/targets/vivo-services.tsv"
[ -f "$LISTFILE" ] || kit_die "list missing: $LISTFILE"

if [ "$LIST" = "1" ]; then
    say "package	path	reason"
    while IFS=$'\t' read -r pkg path alt reason source; do
        case "$pkg" in ''|\#*) continue ;; esac
        say "$pkg	$path	$reason"
    done < "$LISTFILE"
    exit 0
fi

[ -n "$TREE" ] || kit_die "--tree is required"
[ -d "$TREE" ] || kit_die "$TREE is not a directory"

if [ "$REVERT" = "1" ]; then
    kit_init "$TREE"
    say "revert $SCRIPT in $TREE"
    kit_revert "$TREE" "$SCRIPT"
    exit 0
fi

# Print the relative path that exists for an entry, or nothing.
resolve_path() {
    local p=$1 alt=$2
    if [ -e "$TREE/$p" ]; then printf '%s' "$p"; return 0; fi
    if [ -n "$alt" ] && [ -e "$TREE/$alt" ]; then printf '%s' "$alt"; return 0; fi
    printf ''
}

tree_sha() {
    # A directory has no single hash. Hash the sorted file list and sizes.
    local d=$1
    find "$d" -type f -printf '%P %s\n' 2>/dev/null | LC_ALL=C sort | sha256sum | cut -d' ' -f1
}

say "tree: $TREE"
say "list: $LISTFILE"
say "mode: $([ "$APPLY" = 1 ] && echo apply || echo dry-run)"
say

found=0
while IFS=$'\t' read -r pkg path alt reason source; do
    case "$pkg" in ''|\#*) continue ;; esac
    [ -z "$ONLY" ] || [ "$ONLY" = "$pkg" ] || continue
    found=$((found + 1))

    rel=$(resolve_path "$path" "$alt")
    say "[$pkg]"
    if [ -n "$rel" ]; then
        say "  present: $rel"
        say "  reason:  $reason"
        say "  source:  $source"
    else
        say "  not present"
    fi

    if [ "$APPLY" = "0" ]; then
        if [ -n "$rel" ]; then
            say "  would move it to $KIT_DIR/backup/$rel"
        fi
        say
        continue
    fi

    kit_init "$TREE"

    if [ -z "$rel" ]; then
        if [ -n "$(kit_last_record "$TREE" "$SCRIPT" "$path")" ] || \
           [ -n "$(kit_last_record "$TREE" "$SCRIPT" "$alt")" ]; then
            say "  already removed"
        else
            kit_die "$pkg is not in this tree at $path or $alt, and this kit did not remove it. Check the tree."
        fi
        say
        continue
    fi

    if [ -n "$(kit_last_record "$TREE" "$SCRIPT" "$rel")" ]; then
        say "  already recorded, nothing to do"
        say
        continue
    fi

    before=$(tree_sha "$TREE/$rel")
    mode=$(kit_mode "$TREE/$rel")
    backup="$TREE/$KIT_DIR/backup/$rel"
    mkdir -p "$(dirname "$backup")" || kit_die "cannot create backup dir for $rel"
    mv "$TREE/$rel" "$backup" || kit_die "cannot move $rel to the backup"
    kit_record "$TREE" "$SCRIPT" remove "$rel" "$before" "" "$KIT_DIR/backup/$rel" "$mode" "$pkg"
    say "  moved to $KIT_DIR/backup/$rel"
    say
done < "$LISTFILE"

[ "$found" != "0" ] || kit_die "no entry matched (--only $ONLY?)"

if [ "$APPLY" = "0" ]; then
    say "Dry run. Add --apply to move the packages."
else
    say "done."
fi
