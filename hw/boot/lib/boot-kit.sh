#!/usr/bin/env bash
# Shared helpers for the boot-kit scripts. This file is sourced, not run.
#
# State is kept inside the target tree, under .boot-kit/:
#   applied.tsv   one line per action, tab separated
#   backup/       original files, same relative path as in the tree
#   work/         scratch space for the smali patch, safe to delete
#
# applied.tsv columns:
#   script  action  path  sha_before  sha_after  backup  mode  detail
# action is replace, add or remove. All paths are relative to the tree.

KIT_DIR=".boot-kit"

kit_die() {
    printf 'error: %s\n' "$*" >&2
    exit 1
}

say() { printf '%s\n' "$*"; }
warn() { printf 'warning: %s\n' "$*" >&2; }

kit_state() { printf '%s/%s' "$1" "$KIT_DIR"; }

kit_init() {
    local tree=$1
    mkdir -p "$tree/$KIT_DIR/backup" "$tree/$KIT_DIR/work" "$tree/$KIT_DIR/log" \
        || kit_die "cannot create $tree/$KIT_DIR"
    [ -f "$tree/$KIT_DIR/applied.tsv" ] || : > "$tree/$KIT_DIR/applied.tsv"
}

kit_sha() {
    [ -f "$1" ] || { printf ''; return 0; }
    sha256sum "$1" | cut -d' ' -f1
}

kit_is_elf() {
    [ -f "$1" ] || return 1
    [ "$(head -c 4 "$1" | od -An -tx1 | tr -d ' \n')" = "7f454c46" ]
}

# kit_elf_class <file> -> "64", "32" or "?"
kit_elf_class() {
    local b
    b=$(head -c 5 "$1" | tail -c 1 | od -An -tx1 | tr -d ' \n')
    case "$b" in
        02) printf '64' ;;
        01) printf '32' ;;
        *)  printf '?' ;;
    esac
}

kit_mode() {
    stat -c '%a' "$1" 2>/dev/null || printf ''
}

# kit_record <tree> <script> <action> <relpath> <sha_before> <sha_after> <backup> <mode> <detail>
# Empty fields are written as "-". Bash treats a tab as IFS whitespace, so
# two tabs in a row would collapse and shift every later field.
kit_record() {
    local tree=$1 script=$2 action=$3 rel=$4 before=$5 after=$6 backup=$7 mode=$8 detail=${9:-}
    [ -n "$before" ] || before=-
    [ -n "$after" ] || after=-
    [ -n "$backup" ] || backup=-
    [ -n "$mode" ] || mode=-
    [ -n "$detail" ] || detail=-
    printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n' \
        "$script" "$action" "$rel" "$before" "$after" "$backup" "$mode" "$detail" \
        >> "$tree/$KIT_DIR/applied.tsv"
}

# kit_backup <tree> <relpath> -> prints backup path relative to the tree
kit_backup() {
    local tree=$1 rel=$2 dst
    dst="$tree/$KIT_DIR/backup/$rel"
    mkdir -p "$(dirname "$dst")" || kit_die "cannot create backup dir for $rel"
    cp -a "$tree/$rel" "$dst" || kit_die "cannot back up $rel"
    printf '%s/%s' "$KIT_DIR" "backup/$rel"
}

# kit_last_record <tree> <script> <relpath>
# Prints the last matching line, or nothing.
kit_last_record() {
    local tree=$1 script=$2 rel=$3 line found=""
    [ -f "$tree/$KIT_DIR/applied.tsv" ] || return 0
    while IFS= read -r line; do
        case "$line" in
            "$script"$'\t'*$'\t'"$rel"$'\t'*) found=$line ;;
        esac
    done < "$tree/$KIT_DIR/applied.tsv"
    [ -n "$found" ] && printf '%s\n' "$found"
    return 0
}

# kit_revert <tree> <script>
# Restores every action this script recorded, newest first. Prints each step.
kit_revert() {
    local tree=$1 script=$2 file line s action rel before after backup mode detail
    local -a lines kept
    local n=0
    file="$tree/$KIT_DIR/applied.tsv"

    if [ ! -f "$file" ]; then
        say "  no state file in this tree: nothing to revert."
        return 0
    fi

    mapfile -t lines < "$file"
    for line in "${lines[@]}"; do
        [ -n "$line" ] || continue
        IFS=$'\t' read -r s action rel before after backup mode detail <<< "$line"
        [ "$backup" = "-" ] && backup=""
        [ "$mode" = "-" ] && mode=""
        if [ "$s" != "$script" ]; then
            kept+=("$line")
            continue
        fi
        n=$((n + 1))
        case "$action" in
            replace|remove)
                if [ -z "$backup" ] || [ ! -e "$tree/$backup" ]; then
                    warn "no backup for $rel, cannot restore it"
                    kept+=("$line")
                    continue
                fi
                mkdir -p "$(dirname "$tree/$rel")"
                rm -rf "$tree/$rel"
                mv "$tree/$backup" "$tree/$rel" || kit_die "cannot restore $rel"
                [ -n "$mode" ] && chmod "$mode" "$tree/$rel" 2>/dev/null
                say "  restored $rel"
                ;;
            add)
                if [ -e "$tree/$rel" ]; then
                    rm -rf "$tree/$rel"
                    say "  removed $rel (it was added by this kit)"
                fi
                ;;
            *)
                warn "unknown action '$action' for $rel, line kept"
                kept+=("$line")
                ;;
        esac
    done

    : > "$file"
    for line in "${kept[@]}"; do
        printf '%s\n' "$line" >> "$file"
    done

    if [ "$n" = "0" ]; then
        say "  nothing recorded by $script."
    fi
}

# kit_revert_path <tree> <script> <relpath>
# Restores the last record of one file and leaves the other records alone.
kit_revert_path() {
    local tree=$1 script=$2 want=$3 file line s action rel before after backup mode detail
    local -a kept
    local n=0
    file="$tree/$KIT_DIR/applied.tsv"

    if [ ! -f "$file" ]; then
        say "  no state file in this tree: nothing to revert."
        return 0
    fi

    while IFS= read -r line; do
        [ -n "$line" ] || continue
        IFS=$'\t' read -r s action rel before after backup mode detail <<< "$line"
        [ "$backup" = "-" ] && backup=""
        [ "$mode" = "-" ] && mode=""
        if [ "$s" != "$script" ] || [ "$rel" != "$want" ]; then
            kept+=("$line")
            continue
        fi
        n=$((n + 1))
        case "$action" in
            replace|remove)
                if [ -z "$backup" ] || [ ! -e "$tree/$backup" ]; then
                    warn "no backup for $rel, cannot restore it"
                    kept+=("$line")
                    continue
                fi
                mkdir -p "$(dirname "$tree/$rel")"
                rm -rf "$tree/$rel"
                mv "$tree/$backup" "$tree/$rel" || kit_die "cannot restore $rel"
                [ -n "$mode" ] && chmod "$mode" "$tree/$rel" 2>/dev/null
                say "  restored $rel"
                ;;
            add)
                if [ -e "$tree/$rel" ]; then
                    rm -rf "$tree/$rel"
                    say "  removed $rel (it was added by this kit)"
                fi
                ;;
            *)
                warn "unknown action '$action' for $rel, line kept"
                kept+=("$line")
                ;;
        esac
    done < "$file"

    : > "$file"
    for line in "${kept[@]}"; do
        printf '%s\n' "$line" >> "$file"
    done

    if [ "$n" = "0" ]; then
        say "  nothing recorded for $want."
    fi
}

# kit_require_tools <script> <tool>...
kit_require_tools() {
    local script=$1 t
    shift
    for t in "$@"; do
        command -v "$t" >/dev/null 2>&1 || kit_die "$t is missing. $script needs it."
    done
}
