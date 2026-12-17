#!/usr/bin/env bash
# Neutralise the two vivo display services on a Samsung x1s system tree.
#
#   bash hw/vivo/display-services-off.sh --tree <tree> --check
#   bash hw/vivo/display-services-off.sh --tree <tree> --apply
#   bash hw/vivo/display-services-off.sh --tree <tree> --revert
#
# <tree> is either the build root holding system/ or the system partition
# itself holding etc/init. The action is a rename:
#   vspflinger.rc -> vspflinger.rc.off   (second vivo display flinger, no gate)
#   vspr.rc       -> vspr.rc.off         (vivo VSP renderer, gated by property)
# init ignores *.off, so the tree stays bootable and --revert is exact.
# An absent rc is reported and does not stop the run (some ports already
# removed vspflinger.rc; see docs/REFERENCE-IMAGE.md section 5).
#
# Measured on the vivo OriginOS 7 system (SDK 37): both rc exist in
# /system/etc/init; see docs/VIVO-SERVICES.md.

set -euo pipefail

MODE=check
TREE=""
TARGETS="vspflinger.rc vspr.rc"

say() { printf '%s\n' "$*"; }
die() { printf 'ERROR: %s\n' "$*" >&2; exit 2; }
usage() { sed -n '2,18p' "$0"; }

while [ $# -gt 0 ]; do
    case "$1" in
        --tree) TREE=${2:-}; shift 2 ;;
        --check) MODE=check; shift ;;
        --apply) MODE=apply; shift ;;
        --revert) MODE=revert; shift ;;
        -h|--help) usage; exit 0 ;;
        *) die "unknown option: $1 (try --help)" ;;
    esac
done

[ -n "$TREE" ] || die "--tree is required"
[ -d "$TREE" ] || die "$TREE is not a directory"
TREE=${TREE%/}
[ -n "$TREE" ] || TREE=/

if [ -d "$TREE/system/etc/init" ]; then
    SYS="$TREE/system"
elif [ -d "$TREE/etc/init" ]; then
    SYS="$TREE"
else
    die "$TREE has neither system/etc/init nor etc/init"
fi
INIT="$SYS/etc/init"

# Same identity guard as hw/vivo/neutralize-boot-services.sh.
BP="$SYS/build.prop"
[ -f "$BP" ] || die "missing $BP"
grep -q '^ro.build.version.sdk=37' "$BP" || {
    say "not a vivo SDK 37 tree: $BP"; exit 3; }
grep -q '^ro.system.build.fingerprint=vivo/' "$BP" || {
    say "not a vivo fingerprint: $BP"; exit 3; }
[ -f "$INIT/hw/init.rc" ] || die "missing $INIT/hw/init.rc"

say "tree: $SYS"
say ""

if [ "$MODE" = "check" ]; then
    active=0; off=0; absent=0
    for rc in $TARGETS; do
        if [ -f "$INIT/$rc" ]; then
            say "  actif       $rc"; active=$((active + 1))
        elif [ -f "$INIT/$rc.off" ]; then
            say "  neutralise  $rc"; off=$((off + 1))
        else
            say "  absent      $rc"; absent=$((absent + 1))
        fi
    done
    say ""
    say "active: $active, neutralised: $off, absent: $absent"
    say "nothing written (--check). Use --apply to rename active rc files."
    exit 0
fi

if [ "$MODE" = "revert" ]; then
    [ -w "$INIT" ] || die "$INIT is not writable"
    restored=0
    for rc in $TARGETS; do
        if [ -f "$INIT/$rc.off" ]; then
            if [ -f "$INIT/$rc" ]; then
                say "  skip (both exist): $rc"
                continue
            fi
            mv "$INIT/$rc.off" "$INIT/$rc"
            say "  restored: $rc"
            restored=$((restored + 1))
        elif [ ! -f "$INIT/$rc" ]; then
            say "  absent: $rc"
        fi
    done
    say ""
    say "revert done, $restored file(s) restored."
    exit 0
fi

[ -w "$INIT" ] || die "$INIT is not writable"
changed=0
for rc in $TARGETS; do
    if [ -f "$INIT/$rc" ]; then
        mv "$INIT/$rc" "$INIT/$rc.off"
        say "  neutralised: $rc"
        changed=$((changed + 1))
    elif [ -f "$INIT/$rc.off" ]; then
        say "  already neutralised: $rc"
    else
        say "  absent, nothing to do: $rc"
    fi
done
say ""
say "apply done, $changed change(s). Revert with --revert."
