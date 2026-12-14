#!/usr/bin/env bash
# Shared helpers for hw/polish. This file is sourced, not run.
#
# State is kept inside the target tree, under .polish/:
#   applied.tsv   one line per action, tab separated
#   backup/       originals, at the same relative path
#   work/         scratch space, safe to delete
#
# applied.tsv columns:
#   script  action  path  sha_before  sha_after  backup  mode  detail
# action is replace, add or remove. All paths are relative to the tree.
#
# Conventions of the folder:
#   - default is a dry run; --apply writes; --revert undoes;
#   - every write is recorded with its SHA-256, so verify-polish.sh can check
#     that the tree still holds what this kit put in it.

POLISH_DIR=".polish"

pdie() { printf 'error: %s\n' "$*" >&2; exit 1; }
say() { printf '%s\n' "$*"; }
warn() { printf 'warning: %s\n' "$*" >&2; }

p_init() {
    local tree=$1
    mkdir -p "$tree/$POLISH_DIR/backup" "$tree/$POLISH_DIR/work" \
        || pdie "cannot create $tree/$POLISH_DIR"
    [ -f "$tree/$POLISH_DIR/applied.tsv" ] || : > "$tree/$POLISH_DIR/applied.tsv"
}

# SHA-256 of a file, or an empty string when it does not exist.
p_sha() {
    if [ -f "$1" ]; then sha256sum "$1" | cut -d' ' -f1; fi
}

# A directory has no single hash: hash the sorted file list and sizes.
p_dirsha() {
    find "$1" -type f -printf '%P %s\n' 2>/dev/null | LC_ALL=C sort \
        | sha256sum | cut -d' ' -f1
}

# Permission bits, as octal, or an empty string.
p_mode() {
    if [ -e "$1" ]; then stat -c '%a' "$1"; fi
}

# Records use "-" for an empty field: bash read collapses runs of tabs, so an
# empty column would shift every column after it.
p_record() {
    local tree=$1
    shift
    local out="" sep="" f
    for f in "$@"; do
        [ -n "$f" ] || f="-"
        out="$out$sep$f"
        sep=$'\t'
    done
    printf '%s\n' "$out" >> "$tree/$POLISH_DIR/applied.tsv"
}

# Last recorded line of one script for one path, or nothing.
p_last() {
    local tree=$1 script=$2 path=$3
    [ -f "$tree/$POLISH_DIR/applied.tsv" ] || return 0
    awk -F'\t' -v s="$script" -v p="$path" \
        '$1 == s && $3 == p { l = $0 } END { if (l != "") print l }' \
        "$tree/$POLISH_DIR/applied.tsv"
}

# Every recorded line of one script.
p_rows() {
    local tree=$1 script=$2
    [ -f "$tree/$POLISH_DIR/applied.tsv" ] || return 0
    awk -F'\t' -v s="$script" '$1 == s' "$tree/$POLISH_DIR/applied.tsv"
}

# Drop the records of one script. Used after a full --revert.
p_drop_rows() {
    local tree=$1 script=$2 file
    file="$tree/$POLISH_DIR/applied.tsv"
    [ -f "$file" ] || return 0
    awk -F'\t' -v s="$script" '$1 != s' "$file" > "$file.tmp"
    mv "$file.tmp" "$file"
}

p_require_cmds() {
    local c
    for c in "$@"; do
        command -v "$c" >/dev/null 2>&1 || pdie "missing command: $c"
    done
}
