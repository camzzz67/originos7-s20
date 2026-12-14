#!/bin/sh
# Copy the automatic fingerprint files into an extracted product tree.
#
# The build chat calls this once, after the product tree is in place and before
# the image is packed:
#
#     sh hw/fingerprint/coloros-fod/install-product.sh "$TREE"
#
# $TREE is the folder that contains product/, system/, vendor/, ...
# Dry run by default; add --apply to write.
#
# It prints the two label lines to add to the product file_contexts, then the
# exact `start` line to check after the first boot.

set -u

HERE=$(cd "$(dirname "$0")" && pwd)
TREE=""
APPLY=0

for a in "$@"; do
    case "$a" in
        --apply) APPLY=1 ;;
        -h|--help) sed -n '2,16p' "$0"; exit 0 ;;
        *) TREE=$a ;;
    esac
done

if [ -z "$TREE" ] || [ ! -d "$TREE" ]; then
    echo "usage: sh $0 <tree> [--apply]" >&2
    echo "  <tree> contains product/, system/, vendor/" >&2
    exit 2
fi

say() { printf '%s\n' "$*"; }
do_it() {
    if [ "$APPLY" = "1" ]; then "$@"; else printf '   would run: %s\n' "$*"; fi
}

say "tree: $TREE"
say "mode: $([ "$APPLY" = 1 ] && echo apply || echo dry-run)"
say ""

say "[1] product/bin/originos-fod.sh"
do_it mkdir -p "$TREE/product/bin"
do_it cp -f "$HERE/product/bin/originos-fod.sh" "$TREE/product/bin/originos-fod.sh"
do_it chmod 0755 "$TREE/product/bin/originos-fod.sh"
do_it chown 0:0 "$TREE/product/bin/originos-fod.sh" 2>/dev/null || true
say ""

say "[2] product/etc/init/originos-fod.rc"
do_it mkdir -p "$TREE/product/etc/init"
do_it cp -f "$HERE/product/etc/init/originos-fod.rc" "$TREE/product/etc/init/originos-fod.rc"
do_it chmod 0644 "$TREE/product/etc/init/originos-fod.rc"
do_it chown 0:0 "$TREE/product/etc/init/originos-fod.rc" 2>/dev/null || true
say ""

say "[3] file_contexts"
say "    Add these lines to the product file_contexts of the build:"
say "      /product/bin/originos-fod\\.sh    u:object_r:product_file:s0"
say "      /product/etc/init/originos-fod\\.rc u:object_r:product_file:s0"
say ""
say "    Before you use them, read the real type on the image:"
say "      ls -Z $TREE/product/bin | head"
say "      ls -Z $TREE/product/etc/init | head"
say "    If those files use another type, copy that type instead. The service"
say "    label and the script must stay readable by init."
say ""

say "[4] policy"
say "    Compile $HERE/sepolicy/origin_fod_service.te into the vendor policy."
say "    It declares the originos_fod domain used by the .rc. Without it, the"
say "    service does not start; the init commands in the .rc still run."
say ""

say "[5] after the first boot"
say "    adb logcat -s OriginFOD"
say "    adb shell dmesg | grep -E 'originos-fod|avc: denied'"
say "    adb shell getprop | grep -i fingerprint"
say ""

if [ "$APPLY" = "0" ]; then
    say "Nothing was written. Add --apply to write."
fi
