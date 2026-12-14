#!/usr/bin/env bash
# Put the Settings RRO into an extracted ROM tree.
#
# This does NOT build the zip and does NOT touch ci/. It writes into a tree the
# build chat already extracted, for example out/ with product/ and system_ext/.
#
# Usage:
#   ./inject.sh --tree <dir> [--apk <file>] [--dest product|system_ext] [--apply]
#
# Default is a dry run. Nothing is written without --apply.
#
# A static overlay is read at boot from /product/overlay or
# /system_ext/overlay. Root:root, mode 0644. It is not a priv-app and needs no
# permission file: the overlay system does not ask for one.

set -euo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
TREE=""
APK="$HERE/out/OriginOS7SettingsOverlay.apk"
DEST="product"
APPLY=0

while [ $# -gt 0 ]; do
    case "$1" in
        --tree) TREE=$2; shift 2 ;;
        --apk) APK=$2; shift 2 ;;
        --dest) DEST=$2; shift 2 ;;
        --apply) APPLY=1; shift ;;
        -h|--help) sed -n '2,13p' "$0"; exit 0 ;;
        *) echo "unknown option: $1" >&2; exit 2 ;;
    esac
done

[ -n "$TREE" ] || { echo "error: --tree is required" >&2; exit 2; }
[ -d "$TREE" ] || { echo "error: $TREE is not a directory" >&2; exit 2; }
case "$DEST" in product|system_ext) ;; *) echo "error: --dest must be product or system_ext" >&2; exit 2 ;; esac

say() { printf '%s\n' "$*"; }
do_it() {
    if [ "$APPLY" = "1" ]; then "$@"; else printf '   would run: %s\n' "$*"; fi
}

say "tree: $TREE"
say "apk:  $APK"
say "dest: $TREE/$DEST/overlay"
say "mode: $([ "$APPLY" = 1 ] && echo apply || echo dry-run)"
say

if [ ! -f "$APK" ]; then
    say "error: APK not found. Run ./build.sh first."
    exit 1
fi
if [ ! -d "$TREE/$DEST" ]; then
    say "warning: $TREE/$DEST not found. Is this the tree root, or the wrong --dest?"
fi

say "[1] copy"
do_it mkdir -p "$TREE/$DEST/overlay"
do_it cp -f "$APK" "$TREE/$DEST/overlay/"
do_it chmod 0644 "$TREE/$DEST/overlay/$(basename "$APK")"
do_it chmod 0755 "$TREE/$DEST/overlay"
if [ "$APPLY" = "1" ] && [ "$(id -u)" -eq 0 ]; then
    chown 0:0 "$TREE/$DEST/overlay" "$TREE/$DEST/overlay/$(basename "$APK")"
    say "   owner set to root:root"
elif [ "$APPLY" = "1" ]; then
    say "   warning: not root, ownership left as is; the image build must use 0:0"
fi
say

say "[2] SELinux label"
say "   The file needs the label of its partition, not a default:"
say "     $DEST/overlay/$(basename "$APK")  ->  product_file (or system_ext_file)"
say "   The build handles it with --file-contexts; do not copy a .te into the image."
say

say "[3] next build step, in ci/, not here"
say "   mkfs.erofs -zlz4hc --mount-point=/$DEST \\"
say "     --file-contexts=<tree>/etc/selinux/${DEST}_file_contexts out/$DEST.img <tree>"
say

say "[4] after the flash"
say "   adb shell cmd overlay list | grep -i originos7"
say "     enabled  -> the overlay is read; open About phone and look at the row"
say "     missing  -> the file is not in the overlay path or lost its label"
say "   adb logcat -b all | grep -iE 'overlay|OMS|not overlayable'"
say "     'not overlayable' -> vivo did not mark the resource; see README.md"
say "     'targetName'      -> add android:targetName to the manifest"

if [ "$APPLY" = "0" ]; then
    say
    say "Nothing was written. Add --apply to write."
fi
