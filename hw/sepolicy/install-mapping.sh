#!/bin/sh
# install-mapping.sh - put mapping/<vers>.cil where init looks for it.
#
# init builds /system/etc/selinux/mapping/<vers>.cil before it calls secilc
# (system/core/init/selinux.cpp:279, :355). A vendor that declares 30.0 in
# vendor/etc/selinux/plat_sepolicy_vers.txt needs mapping/30.0.cil, and the
# vivo system has none. This script puts the two files kept in
# hw/sepolicy/mapping/ into a tree or into an ext4 image.
#
# The directory holds 30.0.compat.cil in the clear and 30.0.cil as a gzip
# stored in "30.0.cil.b64". When 30.0.cil is absent, the script runs
# mapping/unpack.sh into a temporary directory, and that script refuses a
# wrong sha256. Nothing is written into the target before both files are known.
#
# Usage:
#   sh hw/sepolicy/mapping/unpack.sh                  rebuild mapping/30.0.cil
#   sh hw/sepolicy/install-mapping.sh --check  --tree work/vivo/root
#   sh hw/sepolicy/install-mapping.sh --apply  --tree work/vivo/root
#   sh hw/sepolicy/install-mapping.sh --revert --tree work/vivo/root
#   sh hw/sepolicy/install-mapping.sh --check  --image vendor-system.img
#
# --check  writes nothing into the target. It unpacks the gzip into a
#          temporary directory, and the temporary directory goes away.
# --apply  copies a file that is absent or already identical. Idempotent.
# --revert removes a file only when it is byte-identical to ours. Idempotent.
#
# The rule is the same in both directions: the empty slot or our own file,
# nothing else. A different file with the same name is never touched, and the
# script stops with 2 before it writes anything.
#
# An image must be ext4: the mapping directory sits in a read-write
# filesystem. An EROFS image is refused (fsck.erofs cannot write); unpack it
# and use --tree instead.
#
# Exit code: 0 nothing to do or done, 1 a change is needed (--check) or the
# file is absent (--revert), 2 the script refused or could not look.

set -u

MODE=""
TARGET=""
KIND=""
SRC=$(dirname "$0")/mapping
REL="system/etc/selinux/mapping"
FILES="30.0.cil 30.0.compat.cil"
WANT_CIL=006abf977df336c7f53cce48d1a9fa076f8b73bb2e29334828132cc7732b58fd

say() { printf '%s\n' "$*" >&2; }

usage() {
    awk 'NR > 1 && /^#/ { sub(/^# ?/, ""); print; next } NR > 1 { exit }' "$0"
    exit 2
}

while [ $# -gt 0 ]; do
    case "$1" in
        --check)  MODE=check;  shift ;;
        --apply)  MODE=apply;  shift ;;
        --revert) MODE=revert; shift ;;
        --tree)   KIND=tree;  TARGET=${2:-}; shift 2 ;;
        --image)  KIND=image; TARGET=${2:-}; shift 2 ;;
        --src)    SRC=${2:-}; shift 2 ;;
        -h|--help) usage ;;
        *) say "unknown argument: $1"; usage ;;
    esac
done

[ -n "$MODE" ] && [ -n "$KIND" ] && [ -n "$TARGET" ] || usage

WORK=$(mktemp -d 2>/dev/null || mktemp -d -t install-mapping)
trap 'rm -rf "$WORK"' EXIT INT TERM
SRCDIR=""

stage() {   # both source files in one directory, 30.0.cil rebuilt if needed
    if [ -f "$SRC/30.0.cil" ]; then
        cp "$SRC/30.0.cil" "$WORK/30.0.cil" || return 1
    elif [ -f "$SRC/30.0.cil.b64" ] && [ -f "$SRC/unpack.sh" ]; then
        sh "$SRC/unpack.sh" "$WORK/30.0.cil" || return 1
    else
        say "missing $SRC/30.0.cil and $SRC/30.0.cil.b64"
        return 1
    fi
    cp "$SRC/30.0.compat.cil" "$WORK/30.0.compat.cil" || return 1
    SRCDIR=$WORK
}

stage || exit 2

want() { sha256sum "$SRCDIR/$1" 2>/dev/null | cut -d' ' -f1; }

[ "$(want 30.0.cil)" = "$WANT_CIL" ] || { say "bad source for 30.0.cil"; exit 2; }

# ---------------------------------------------------------------- tree mode

if [ "$KIND" = tree ]; then
    [ -d "$TARGET" ] || { say "not a directory: $TARGET"; exit 2; }
    if [ -d "$TARGET/system" ]; then DIR=$TARGET/$REL; else DIR=$TARGET/etc/selinux/mapping; fi
fi

# --------------------------------------------------------------- image mode

if [ "$KIND" = image ]; then
    [ -f "$TARGET" ] || { say "not a file: $TARGET"; exit 2; }
    command -v debugfs >/dev/null 2>&1 || { say "debugfs not found"; exit 2; }
    magic=$(od -An -tx1 -N4 -j1024 "$TARGET" 2>/dev/null | tr -d ' ')
    case "$magic" in
        e2e1f5e0) say "$TARGET is EROFS, read-only here: unpack it and use --tree"; exit 2 ;;
    esac
    magic=$(od -An -tx1 -N2 -j1080 "$TARGET" 2>/dev/null | tr -d ' ')
    [ "$magic" = "53ef" ] || { say "$TARGET has no ext4 superblock"; exit 2; }
    DIR=/$REL
fi

have() {   # prints the exact sha256 of the file in the target, or nothing
    if [ "$KIND" = tree ]; then
        [ -f "$DIR/$1" ] && sha256sum "$DIR/$1" | cut -d' ' -f1
    else
        [ -n "$(debugfs -R "stat $DIR/$1" "$TARGET" 2>/dev/null | sed -n 's/^Inode: \([0-9]*\).*/\1/p')" ] ||
            return 0
        debugfs -R "cat $DIR/$1" "$TARGET" 2>/dev/null | sha256sum | cut -d' ' -f1
    fi
}

make_dirs() {   # image mode: debugfs writes into existing directories only
    [ "$KIND" = image ] || return 0
    p=""
    for c in $(echo "$1" | tr '/' ' '); do
        p="$p/$c"
        debugfs -R "stat $p" "$TARGET" 2>/dev/null | grep -q '^Inode:' && continue
        debugfs -w -R "mkdir $p" "$TARGET" >/dev/null 2>&1 || return 1
        ino=$(debugfs -R "stat $p" "$TARGET" 2>/dev/null | sed -n 's/^Inode: \([0-9]*\).*/\1/p')
        [ -n "$ino" ] && debugfs -w -R "sif $ino mode 040755" "$TARGET" >/dev/null 2>&1
        [ -n "$ino" ] && debugfs -w -R "sif $ino uid 0" "$TARGET" >/dev/null 2>&1
        [ -n "$ino" ] && debugfs -w -R "sif $ino gid 0" "$TARGET" >/dev/null 2>&1
    done
}

place() {
    if [ "$KIND" = tree ]; then
        mkdir -p "$DIR" || return 1
        cp "$SRCDIR/$1" "$DIR/$1" || return 1
        chmod 0644 "$DIR/$1"
    else
        make_dirs "$DIR" || return 1
        debugfs -w -R "write $SRCDIR/$1 $DIR/$1" "$TARGET" >/dev/null 2>&1 || return 1
        ino=$(debugfs -R "stat $DIR/$1" "$TARGET" 2>/dev/null | sed -n 's/^Inode: \([0-9]*\).*/\1/p')
        [ -n "$ino" ] && debugfs -w -R "sif $ino mode 0100644" "$TARGET" >/dev/null 2>&1
        [ -n "$ino" ] && debugfs -w -R "sif $ino uid 0" "$TARGET" >/dev/null 2>&1
        [ -n "$ino" ] && debugfs -w -R "sif $ino gid 0" "$TARGET" >/dev/null 2>&1
    fi
}

drop() {
    if [ "$KIND" = tree ]; then
        rm -f "$DIR/$1"
    else
        debugfs -w -R "rm $DIR/$1" "$TARGET" >/dev/null 2>&1 || return 1
    fi
}

# ------------------------------------------------------------------- action

CHANGE=0
CONFLICT=0

# First pass: read every slot and stop before writing anything.
for f in $FILES; do
    mine=$(want "$f")
    [ -n "$mine" ] || { say "missing in the repository: $SRC/$f"; exit 2; }
    theirs=$(have "$f")
    if [ -n "$theirs" ] && [ "$theirs" != "$mine" ]; then
        say "$f: refused, the target holds a different file ($theirs)"
        CONFLICT=1
    fi
done
if [ "$CONFLICT" -eq 1 ]; then
    printf 'TARGET: refused, a file with a different content is in the way\n'
    exit 2
fi

for f in $FILES; do
    mine=$(want "$f")
    theirs=$(have "$f")

    if [ -z "$theirs" ]; then
        state=absent
    elif [ "$theirs" = "$mine" ]; then
        state=ours
    else
        state=other
    fi

    case "$MODE" in
        check)
            case "$state" in
                absent) printf '%s: absent          want %s\n' "$f" "$mine" ;;
                ours)   printf '%s: present, ours   %s\n' "$f" "$mine" ;;
                other)  printf '%s: DIFFERENT       %s\n' "$f" "$theirs"; CONFLICT=1 ;;
            esac
            [ "$state" = absent ] && CHANGE=1
            ;;
        apply)
            case "$state" in
                other)
                    say "$f: refused, the target holds a different file ($theirs)"
                    CONFLICT=1 ;;
                ours)
                    printf '%s: already in place\n' "$f" ;;
                absent)
                    if place "$f" && [ "$(have "$f")" = "$mine" ]; then
                        printf '%s: installed\n' "$f"
                    else
                        say "$f: could not write"; exit 2
                    fi ;;
            esac
            ;;
        revert)
            case "$state" in
                absent) printf '%s: already absent\n' "$f"; CHANGE=1 ;;
                other)  say "$f: refused, the target holds a different file ($theirs)"
                        CONFLICT=1 ;;
                ours)   if drop "$f"; then printf '%s: removed\n' "$f"; else
                            say "$f: could not remove"; exit 2; fi ;;
            esac
            ;;
    esac
done

if [ "$CONFLICT" -eq 1 ]; then
    printf 'TARGET: refused, a file with a different content is in the way\n'
    exit 2
fi

case "$MODE" in
    check) [ "$CHANGE" -eq 1 ] && printf 'TARGET: %s, mapping 30.0 absent\n' "$DIR" \
                               || printf 'TARGET: %s, mapping 30.0 in place\n' "$DIR" ;;
    apply) printf 'TARGET: %s, mapping 30.0 set\n' "$DIR" ;;
    revert) printf 'TARGET: %s, mapping 30.0 removed\n' "$DIR" ;;
esac

[ "$MODE" = check ] && [ "$CHANGE" -eq 1 ] && exit 1
[ "$MODE" = revert ] && [ "$CHANGE" -eq 1 ] && exit 1
exit 0
