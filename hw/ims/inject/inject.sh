#!/usr/bin/env bash
# Put the radio kit into an extracted ROM tree.
#
# This does NOT build the zip and does NOT touch ci/. It writes into a tree the
# build chat already extracted, for example out/ with system/ and product/.
#
# Usage:
#   ./inject.sh --tree <dir> [--overlay <apk>] [--apns] [--apply]
#
# Default is a dry run. Nothing is written without --apply.
#
# Steps:
#   1. append the active lines of ../props/10-ims-port.prop to vendor/build.prop
#   2. patch system/etc/vintf/compatibility_matrix.xml (AIDL -> HIDL radio)
#   3. copy the CarrierConfig overlay APK to product/overlay/
#   4. merge the French data APNs into product/etc/apns-conf.xml
#   5. print where the SELinux files must go
#
# Every step is skipped cleanly when its input is missing.

set -euo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
ROOT=$(cd "$HERE/.." && pwd)
TREE=""
OVERLAY=""
APNS=0
APPLY=0

while [ $# -gt 0 ]; do
    case "$1" in
        --tree) TREE=$2; shift 2 ;;
        --overlay) OVERLAY=$2; shift 2 ;;
        --apns) APNS=1; shift ;;
        --apply) APPLY=1; shift ;;
        -h|--help) sed -n '2,20p' "$0"; exit 0 ;;
        *) echo "unknown option: $1" >&2; exit 2 ;;
    esac
done

if [ -z "$TREE" ]; then
    echo "error: --tree is required" >&2
    exit 2
fi
if [ ! -d "$TREE" ]; then
    echo "error: $TREE is not a directory" >&2
    exit 2
fi

say() { printf '%s\n' "$*"; }
do_it() {
    if [ "$APPLY" = "1" ]; then
        "$@"
    else
        printf '   would run: %s\n' "$*"
    fi
}

say "tree: $TREE"
say "mode: $([ "$APPLY" = 1 ] && echo apply || echo dry-run)"
say

# ------------------------------------------------------------------- 1. props
say "[1] radio properties"
PROP="$TREE/vendor/build.prop"
if [ ! -f "$PROP" ]; then
    say "    error: $PROP not found"
elif grep -q '^# originos7-ims' "$PROP"; then
    say "    already present"
elif ! grep -qvE '^\s*(#|$)' "$ROOT/props/10-ims-port.prop"; then
    say "    no active property in props/10-ims-port.prop"
    say "    nothing appended. Activate a line only after probe.sh proves it is read."
else
    say "    append the active lines to $PROP"
    if [ "$APPLY" = "1" ]; then
        {
            echo ""
            echo "# originos7-ims"
            grep -vE '^\s*(#|$)' "$ROOT/props/10-ims-port.prop" || true
        } >>"$PROP"
        say "    written"
    else
        say "   would append"
    fi
fi
say

# ------------------------------------------------------------------ 2. VINTF
say "[2] VINTF matrix"
MATRIX="$TREE/system/etc/vintf/compatibility_matrix.xml"
if [ ! -f "$MATRIX" ]; then
    say "    error: $MATRIX not found"
else
    if grep -q '<name>android.hardware.radio</name>' "$MATRIX"; then
        say "    a HIDL radio entry is already present, skipping"
    else
        say "    remove AIDL radio requirements, add HIDL 1.4/1.2"
        if [ "$APPLY" = "1" ]; then
            python3 "$ROOT/vintf/patch_fcm_radio.py" --matrix "$MATRIX" --apply
        else
            python3 "$ROOT/vintf/patch_fcm_radio.py" --matrix "$MATRIX"
        fi
    fi
fi
say

# ---------------------------------------------------------- 3. carrierconfig
if [ -n "$OVERLAY" ]; then
    say "[3] CarrierConfig overlay"
    if [ ! -f "$OVERLAY" ]; then
        say "    error: $OVERLAY not found"
    else
        DEST="$TREE/product/overlay"
        say "    target: $DEST/$(basename "$OVERLAY")"
        say "    it must be signed with the vivo platform key, or it is ignored"
        do_it mkdir -p "$DEST"
        do_it cp -f "$OVERLAY" "$DEST/"
        do_it chmod 0644 "$DEST/$(basename "$OVERLAY")"
    fi
else
    say "[3] CarrierConfig overlay: skipped (no --overlay)"
fi
say

# ---------------------------------------------------------------- 4. APNs
if [ "$APNS" = "1" ]; then
    say "[4] APNs"
    SRC="$ROOT/apns/apns-conf-fr.xml"
    DEST="$TREE/product/etc/apns-conf.xml"
    if [ ! -f "$DEST" ]; then
        say "    $DEST not found, looking for system/etc/apns-conf.xml"
        DEST="$TREE/system/etc/apns-conf.xml"
    fi
    if [ ! -f "$DEST" ]; then
        say "    error: no apns-conf.xml in the tree"
    else
        say "    merge the data APNs of $SRC into $DEST"
        say "    backup: $DEST.orig"
        say "    this step is manual on purpose: a blind replace loses roaming APNs"
        if [ "$APPLY" = "1" ] && [ ! -f "$DEST.orig" ]; then
            cp -f "$DEST" "$DEST.orig"
            say "    backup written"
        fi
    fi
else
    say "[4] APNs: skipped (no --apns)"
fi
say

# -------------------------------------------------------------- 5. SELinux
say "[5] SELinux"
say "    Source files, not images. Give them to the build that compiles vendor policy:"
say "      $ROOT/sepolicy/radio_vendor.te"
say "      $ROOT/sepolicy/file_contexts.add"
say "    Add a rule only after an 'avc: denied' names it. Do not copy a .te into"
    say "    an image: it does nothing there."
say

say "done"
if [ "$APPLY" = "0" ]; then
    say "Nothing was written. Add --apply to write."
fi
