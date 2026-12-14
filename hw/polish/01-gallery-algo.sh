#!/usr/bin/env bash
# Defect 1: the vivo algorithm service that freezes the gallery.
#
# Vivo3rdAlgoService binds vivo ISP algorithm libraries. They do not exist on the
# S20, so the service loops on start and the gallery waits on it.
#
# Method chosen: REMOVE the package directory from the image. The reasons, and
# why a property or an overlay is not used, are in docs/POLISH.md section 1.3.
# Short version: no property reader is known (an invented key is a dead line),
# an RRO cannot stop a service, and a disabled package stays on disk and can be
# re-enabled. Removal is the method named by a published port of this system.
#
# Usage:
#   bash 01-gallery-algo.sh --tree <extracted ROM> [--apply | --revert]
#                           [--list] [--path <rel>]
#
# Default is a dry run. --apply moves the directory into <tree>/.polish/backup/.
# --revert moves it back. Both are recorded with their SHA-256.
#
# If hw/boot/02-vivo-services.sh already removed the package, this script says
# so and does nothing: one removal, one state, no double move.

set -euo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=lib/polish-kit.sh
. "$HERE/lib/polish-kit.sh"

SCRIPT=01-gallery-algo
PKG=Vivo3rdAlgoService
PATHS=(
    "system/system/app/$PKG"
    "system/app/$PKG"
    "product/app/$PKG"
)

TREE=""
APPLY=0
REVERT=0
LIST=0
ONLY=""

usage() { sed -n '2,24p' "$0"; }

while [ $# -gt 0 ]; do
    case "$1" in
        --tree) TREE=${2:-}; shift 2 ;;
        --apply) APPLY=1; shift ;;
        --revert) REVERT=1; shift ;;
        --list) LIST=1; shift ;;
        --path) ONLY=${2:-}; shift 2 ;;
        -h|--help) usage; exit 0 ;;
        *) pdie "unknown option: $1 (try --help)" ;;
    esac
done

if [ "$LIST" = "1" ]; then
    say "package: $PKG"
    say "candidate paths, relative to the tree:"
    for rel in "${PATHS[@]}"; do say "  $rel"; done
    say
    say "Removal is the chosen method. See docs/POLISH.md section 1.3."
    exit 0
fi

[ -n "$TREE" ] || pdie "--tree is required"
[ -d "$TREE" ] || pdie "$TREE is not a directory"

# ---------------------------------------------------------------- revert
if [ "$REVERT" = "1" ]; then
    p_init "$TREE"
    say "revert $SCRIPT in $TREE"
    rows=$(p_rows "$TREE" "$SCRIPT")
    if [ -z "$rows" ]; then
        say "  no record for this script: nothing to revert."
        exit 0
    fi
    restored=0
    while IFS=$'\t' read -r _ action rel before _after backup mode _detail; do
        [ -n "$rel" ] || continue
        [ "$action" = "remove" ] || continue
        if [ ! -e "$TREE/$backup" ]; then
            warn "backup missing for $rel; left as is"
            continue
        fi
        if [ -e "$TREE/$rel" ]; then
            warn "$rel is present again; not overwriting it"
            continue
        fi
        mkdir -p "$(dirname "$TREE/$rel")" || pdie "cannot create the parent of $rel"
        mv "$TREE/$backup" "$TREE/$rel" || pdie "cannot restore $rel"
        [ "$mode" = "-" ] || chmod "$mode" "$TREE/$rel"
        now=$(p_dirsha "$TREE/$rel")
        [ "$before" = "-" ] && before=""
        if [ "$now" = "$before" ]; then
            say "  restored $rel (hash matches the record)"
        else
            warn "$rel restored, but its hash differs from the record"
        fi
        restored=$((restored + 1))
    done <<< "$rows"
    p_drop_rows "$TREE" "$SCRIPT"
    say "  $restored restored; records removed."
    exit 0
fi

# ----------------------------------------------------------------- apply
p_init "$TREE"
say "tree: $TREE"
say "package: $PKG"
say "mode: $([ "$APPLY" = "1" ] && echo apply || echo dry-run)"
say

found=0
for rel in "${PATHS[@]}"; do
    [ -z "$ONLY" ] || [ "$ONLY" = "$rel" ] || continue

    if [ ! -d "$TREE/$rel" ] && [ -n "$(p_last "$TREE" "$SCRIPT" "$rel")" ]; then
        say "[$rel]"
        say "  already removed by this kit, nothing to do"
        say
        found=$((found + 1))
        continue
    fi

    # Do not fight the boot kit, which owns the same removal. Its record is
    # enough: the directory is gone because 02-vivo-services.sh moved it.
    if [ -f "$TREE/.boot-kit/applied.tsv" ] && \
       awk -F'\t' -v p="$rel" '$3 == p { found = 1 } END { exit(found ? 0 : 1) }' \
           "$TREE/.boot-kit/applied.tsv"; then
        say "[$rel]"
        say "  already removed by hw/boot/02-vivo-services.sh; nothing to do"
        say
        found=$((found + 1))
        continue
    fi

    [ -d "$TREE/$rel" ] || continue
    found=$((found + 1))

    say "[$rel]"
    say "  present"

    if [ "$APPLY" = "0" ]; then
        say "  would move it to $POLISH_DIR/backup/$rel"
        say
        continue
    fi

    before=$(p_dirsha "$TREE/$rel")
    bits=$(p_mode "$TREE/$rel")
    backup="$POLISH_DIR/backup/$rel"
    mkdir -p "$(dirname "$TREE/$backup")" || pdie "cannot create the backup parent"
    mv "$TREE/$rel" "$TREE/$backup" || pdie "cannot move $rel to the backup"
    p_record "$TREE" "$SCRIPT" remove "$rel" "$before" "-" "$backup" "$bits" "$PKG"
    say "  moved to $backup"
    say "  sha256 (tree listing before the move): $before"
    say
done

if [ "$found" = "0" ]; then
    if [ -n "$ONLY" ]; then
        pdie "$ONLY is not in this tree (wrong --path, or the tree is not the ROM)"
    fi
    pdie "$PKG is not in this tree at any known path, and this kit did not remove it. Check --tree."
fi

if [ "$APPLY" = "0" ]; then
    say "Dry run. Add --apply to move the package out of the image."
else
    say "done."
    say "Next: rebuild the image in ci/ (this folder does not build), then flash."
    say "Check on the phone: bash hw/polish/check/check-device.sh gallery"
fi
