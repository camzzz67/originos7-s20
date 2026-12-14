#!/bin/sh
# Install the FHD 120 Hz boot service into an extracted product tree, and print
# everything the image needs.
#
# The build chat calls this once, after the product tree is in place and before
# the image is packed:
#
#     sh hw/display/force/install.sh "$W/vivo/root" --apply
#
# $W/vivo/root is the same tree ci/brand.sh works on: it contains product/,
# system/, vendor/. Dry run by default; --apply writes.
#
# What it does:
#   1. copies the init service and the script into product/, with the exact
#      mode and owner init needs;
#   2. checks both after the copy (stat: mode and owner) and says FAIL when a
#      value is wrong, instead of printing a success it did not verify;
#   3. prints the recap of what the image must contain: source, destination,
#      mode, owner, SELinux label;
#   4. prints the SELinux steps for the vendor policy, with the exact commands.
#
# Why the .te does not go into the image: vendor/etc/selinux/precompiled_sepolicy
# is a compiled binary. A .te file dropped into an image changes nothing. The
# domain must be compiled by the vendor policy build; see step 4 below and
# docs/DISPLAY.md 8.2.

set -u

HERE=$(cd "$(dirname "$0")" && pwd)
TREE=""
APPLY=0

for a in "$@"; do
    case "$a" in
        --apply) APPLY=1 ;;
        -h|--help) sed -n '2,26p' "$0"; exit 0 ;;
        *) TREE=$a ;;
    esac
done

if [ -z "$TREE" ] || [ ! -d "$TREE" ]; then
    echo "usage: sh $0 <tree> [--apply]" >&2
    echo "  <tree> contains product/, system/, vendor/  (same tree as ci/brand.sh)" >&2
    exit 2
fi

say() { printf '%s\n' "$*"; }
ok()  { printf '    OK    %s\n' "$*"; }
bad() { printf '    FAIL  %s\n' "$*"; }

FAIL=0

# install_file <source> <destination> <mode> : copy, set mode and owner, verify.
install_file() {
    src=$1
    dst=$2
    mode=$3

    say "  $src"
    say "    -> $dst"

    if [ "$APPLY" != "1" ]; then
        say "    would: mkdir -p $(dirname "$dst")"
        say "    would: cp -f $src $dst"
        say "    would: chmod $mode $dst"
        say "    would: chown 0:0 $dst"
        return 0
    fi

    mkdir -p "$(dirname "$dst")" || { bad "cannot create $(dirname "$dst")"; FAIL=1; return 1; }
    cp -f "$src" "$dst" || { bad "cannot copy to $dst"; FAIL=1; return 1; }
    chmod "$mode" "$dst" 2>/dev/null
    chown 0:0 "$dst" 2>/dev/null || sudo -n chown 0:0 "$dst" 2>/dev/null || true

    # Verify what is really on disk. An unreadable .rc, or a script without the
    # executable bit, is a service that does not start.
    # stat prints 644, the table says 0644: compare without the leading zero.
    got_mode=$(stat -c '%a' "$dst" 2>/dev/null)
    got_mode=${got_mode#0}
    want_mode=${mode#0}
    got_owner=$(stat -c '%u:%g' "$dst" 2>/dev/null)
    if [ "$got_mode" = "$want_mode" ]; then
        ok "mode 0$got_mode"
    else
        bad "mode is ${got_mode:-unknown}, wanted 0$want_mode (run: chmod $mode $dst)"
        FAIL=1
    fi
    if [ "$got_owner" = "0:0" ]; then
        ok "owner root:root"
    else
        bad "owner is ${got_owner:-unknown}, wanted 0:0 (run: sudo chown 0:0 $dst)"
        FAIL=1
    fi
    return 0
}

say "tree: $TREE"
say "mode: $([ "$APPLY" = 1 ] && echo apply || echo dry-run)"
say ""

say "[1] init service"
install_file "$HERE/originos-display.rc" \
    "$TREE/product/etc/init/originos-display.rc" 0644
say ""

say "[2] boot script"
install_file "$HERE/originos-display.sh" \
    "$TREE/product/bin/originos-display.sh" 0755
say ""

say "[3] file labels"
say "  Merge these two lines into the product file_contexts of the image"
say "  (the file is the one the build already feeds to \`make selinux_policy\` /
  \`secilc\` for product; it lives next to the product tree, not in it):"
say ""
sed 's/^/    /' "$HERE/file_contexts.add" | grep -v '^    #' | grep -v '^    $'
say ""
say "  Without them the files get the label of their directory (usually"
say "  product_file). If \`adb shell ls -Z /product/bin/originos-display.sh\`"
say "  already prints u:object_r:product_file:s0, nothing is needed."
say ""

say "[4] SELinux domain, compiled into the vendor policy"
say "  The domain must exist before the service starts. A .te copied into an"
say "  image does nothing: vendor/etc/selinux/precompiled_sepolicy is compiled."
say ""
say "  4a. Put the rule file in the vendor policy sources of the device tree:"
say "      cp $HERE/sepolicy/originos_display.te \\"
say "         device/samsung/exynos990/sepolicy/originos_display.te"
say ""
say "  4b. Check that this exact line is present in"
say "      device/samsung/exynos990/BoardConfig.mk:"
say "         BOARD_VENDOR_SEPOLICY_DIRS += device/samsung/exynos990/sepolicy"
say ""
say "      If your device tree uses another folder, put the file in the folder"
say "      already listed there. Do not add a second policy directory."
say ""
say "  4c. Rebuild and repack the vendor image:"
say "         m vendor_sepolicy"
say ""
say "  Without 4a to 4c the phone still boots, but the service stops on"
say "  \"cannot setexeccon\". The mode can then be proven by hand, in the shell"
say "  domain, exactly what adb shell is allowed to do:"
say "      adb shell sh /product/bin/originos-display.sh"
say ""

say "== Recap: what the image must contain =="
say ""
say "  product/etc/init/originos-display.rc   0644 root:root  u:object_r:product_file:s0"
say "  product/bin/originos-display.sh        0755 root:root  u:object_r:product_file:s0"
say "  file_contexts                          the two lines of file_contexts.add"
say "  vendor policy (not in the image)       originos_display.te, compiled"
say ""
say "  init starts it on: on property:sys.boot_completed=1"
say "  service name: originos-display (oneshot, class late_start, user root)"
say ""

say "== After the first boot =="
say ""
say "  adb shell getprop persist.sys.originos_display.status   # ok, fallback_60, ..."
say "  adb logcat -s OriginDisplay"
say "  bash hw/display/verify/display-verify.sh --reboot"
say ""
say "  Rollback from the PC: bash hw/display/verify/rollback.sh --remove"
say ""

if [ "$APPLY" = "1" ] && [ "$FAIL" != "0" ]; then
    echo "One or more checks failed. Read the FAIL lines above." >&2
    exit 1
fi

exit 0
