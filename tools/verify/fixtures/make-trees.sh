#!/usr/bin/env bash
# make-trees.sh - build the fake trees the cases give to the real scripts.
#
# Every tree carries FIXTURE-MARKER. The scripts that read a tree only accept
# it when tools/verify/all.sh set ORIGINOS_FIXTURE=1, and only in a read-only
# mode.
#
# Usage: bash tools/verify/fixtures/make-trees.sh <kind> <dest>
#   gcam-product     product tree for hw/camera/gcam/install.sh
#   gapps-product    product tree for hw/gapps/gapps-inject.sh
#   vivo-system      mounted vivo system tree for hw/vivo/neutralize-boot-services.sh
#   sepolicy-vendor  vendor tree with a vendor CIL for hw/sepolicy/02-vendor-permissive.sh
#   polish-rom       ROM tree with services.jar for hw/polish/02-vibration.sh
#   look-module      Magisk module tree for hw/look/profile/look-profile.sh

set -euo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
KIND=${1:?usage: make-trees.sh KIND DEST}
DEST=${2:?usage: make-trees.sh KIND DEST}

marker() {
    {
        printf 'FAKE INPUT - verification fixture\n'
        printf 'This is not a phone, a ROM image or an extracted system.\n'
        printf 'tools/verify/all.sh made it; a real run must refuse it.\n'
    } > "$1/FIXTURE-MARKER"
}

rm -rf "$DEST"
mkdir -p "$DEST"
marker "$DEST"

case "$KIND" in
    gcam-product)
        mkdir -p "$DEST/app" "$DEST/etc"
        ;;

    gapps-product)
        mkdir -p "$DEST/app" "$DEST/etc/permissions"
        {
            printf 'ro.build.version.sdk=37\n'
            printf 'ro.product.cpu.abilist=arm64-v8a,armeabi-v7a,armeabi\n'
            printf 'ro.control_privapp_permissions=enforce\n'
        } > "$DEST/etc/build.prop"
        ;;

    vivo-system)
        mkdir -p "$DEST/system/etc/init/hw" "$DEST/system/priv-app/VivoBrowser"
        {
            printf 'ro.build.version.sdk=37\n'
            printf 'ro.system.build.fingerprint=vivo/x1s/x1s:17/PD2609/20260919:user/release-keys\n'
        } > "$DEST/system/build.prop"
        printf '# fake init.rc of the vivo image\n' > "$DEST/system/etc/init/hw/init.rc"
        printf '# vdfs.rc: a vivo file the tool never touches\n' > "$DEST/system/etc/init/vdfs.rc"
        printf 'service aisealhostservice /vendor/bin/hw/aiseal\n' \
            > "$DEST/system/etc/init/aisealhostservice.rc"
        printf 'service hidservice /vendor/bin/hw/hid\n' \
            > "$DEST/system/etc/init/hidservice.rc"
        printf '# already neutralised in this fake tree\n' \
            > "$DEST/system/etc/init/roundphone.rc.off"
        printf 'FAKE APK - verification fixture\n' \
            > "$DEST/system/priv-app/VivoBrowser/VivoBrowser.apk"
        ;;

    sepolicy-vendor)
        mkdir -p "$DEST/etc/selinux"
        {
            printf '; FAKE vendor CIL - verification fixture\n'
            printf '; The domain below does not exist on a phone.\n'
            printf '(type vivofixturedomain)\n'
            printf '(typeattributeset domain (vivofixturedomain))\n'
            printf '(allow vivofixturedomain self (process (fork)))\n'
        } > "$DEST/etc/selinux/vendor_sepolicy.cil"
        printf '# FAKE vendor_file_contexts - verification fixture\n' \
            > "$DEST/etc/selinux/vendor_file_contexts"
        ;;

    polish-rom)
        mkdir -p "$DEST/system/framework"
        W="$DEST/.jarwork"
        mkdir -p "$W"
        printf 'FAKE classes.dex - verification fixture, not a DEX\n' > "$W/classes.dex"
        ( cd "$W" && zip -X -q "$DEST/system/framework/services.jar" classes.dex )
        rm -rf "$W"
        ;;

    look-module)
        printf 'FAKE Magisk module tree - verification fixture\n' > "$DEST/README-fix"
        ;;

    *)
        printf 'make-trees.sh: unknown kind: %s\n' "$KIND" >&2
        exit 2
        ;;
esac

printf '%s\n' "$DEST"
