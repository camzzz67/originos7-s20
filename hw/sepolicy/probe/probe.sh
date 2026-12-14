#!/usr/bin/env bash
# probe.sh - can init build a SELinux policy on this image, or not?
#
# One line out:
#   OK
#   MANQUE: <file>
#
# It follows system/core/init/selinux.cpp, in the same order:
#
#   1. /odm/etc/selinux/precompiled_sepolicy, else /vendor/etc/selinux/precompiled_sepolicy.
#      init uses it only when every "<part>_sepolicy_and_mapping.sha256" of the
#      system equals the copy stored next to the precompiled policy. Nothing is
#      compiled then, so the answer is OK without the rest.
#   2. otherwise init compiles. The version is the first line of
#      /vendor/etc/selinux/plat_sepolicy_vers.txt (the vendor's file, not the
#      system's). /system/etc/selinux/mapping/<version>.cil is given to secilc
#      with no test of its own: when it is absent, secilc fails and init stops.
#   3. /vendor/etc/selinux/vendor_sepolicy.cil and
#      /vendor/etc/selinux/plat_pub_versioned.cil are tested by init, and their
#      absence is fatal.
#
# Usage:
#   sh hw/sepolicy/probe/probe.sh --root work/vivo/root
#   sh hw/sepolicy/probe/probe.sh --img work/vivo --tmp work/vivo/x
#   sh hw/sepolicy/probe/probe.sh --root work/vivo/root -v
#
# --root: a tree that holds system/, vendor/ and odm/ (odm/ when there is one).
# --img : a directory that holds system.img and vendor.img (odm.img optional).
#         fsck.erofs and dump.erofs (erofs-utils) must be in PATH. Only
#         etc/selinux of each image is read.
#
# Exit code: 0 OK, 1 MANQUE, 2 the tool could not look (usage, missing image,
# missing erofs-utils). A 2 is not a verdict about the phone.
#
# Read docs/SEPOLICY-PROBE.md before you trust the line.

set -u

MODE=""
ROOT=""
IMGDIR=""
TMP=""
VERBOSE=0

say() { [ "$VERBOSE" -eq 1 ] && printf '%s\n' "$*" >&2; return 0; }

usage() {
    awk 'NR > 1 && /^#/ { sub(/^# ?/, ""); print; next } NR > 1 { exit }' "$0"
    exit 2
}

while [ $# -gt 0 ]; do
    case "$1" in
        --root) MODE=root; ROOT=${2:-}; shift 2 ;;
        --img)  MODE=img;  IMGDIR=${2:-}; shift 2 ;;
        --tmp)  TMP=${2:-}; shift 2 ;;
        -v|--verbose) VERBOSE=1; shift ;;
        -h|--help) usage ;;
        *) printf 'probe: unknown argument: %s\n' "$1" >&2; exit 2 ;;
    esac
done

[ -n "$MODE" ] || usage

# ---------------------------------------------------------------- one check
# The first missing required file wins.
first_missing() {
    for rel in "$@"; do
        if [ ! -f "$ROOT/$rel" ]; then
            printf '%s\n' "$rel"
            return 0
        fi
    done
    return 1
}

# ------------------------------------------------------- precompiled policy
# init takes /odm/... before /vendor/..., and only when every hash matches.
# Returns 0 when a precompiled policy can be used as it is.
precompiled_usable() {
    pre=""
    have=0
    bad=0
    if [ -f "$ROOT/odm/etc/selinux/precompiled_sepolicy" ]; then
        pre="$ROOT/odm/etc/selinux/precompiled_sepolicy"
        say "precompiled policy: odm/etc/selinux/precompiled_sepolicy"
    elif [ -f "$ROOT/vendor/etc/selinux/precompiled_sepolicy" ]; then
        pre="$ROOT/vendor/etc/selinux/precompiled_sepolicy"
        say "precompiled policy: vendor/etc/selinux/precompiled_sepolicy"
    else
        say "precompiled policy: none"
        return 1
    fi
    for part in plat system_ext product; do
        case "$part" in
            plat)       sys="$ROOT/system/etc/selinux/plat_sepolicy_and_mapping.sha256" ;;
            system_ext) sys="$ROOT/system_ext/etc/selinux/system_ext_sepolicy_and_mapping.sha256" ;;
            product)    sys="$ROOT/product/etc/selinux/product_sepolicy_and_mapping.sha256" ;;
        esac
        side="$pre.${part}_sepolicy_and_mapping.sha256"
        if [ ! -f "$sys" ]; then
            if [ -f "$side" ]; then
                say "hash: $side exists but $sys does not -> init compiles"
                bad=1
            fi
            continue
        fi
        if [ ! -f "$side" ]; then
            say "hash: $sys exists but $side does not -> init compiles"
            bad=1
            continue
        fi
        have=$((have + 1))
        if [ "$(head -n1 "$sys")" != "$(head -n1 "$side")" ]; then
            say "hash: $part differs -> init compiles"
            bad=1
        else
            say "hash: $part matches"
        fi
    done
    if [ "$bad" -eq 0 ] && [ "$have" -gt 0 ]; then
        return 0
    fi
    return 1
}

# ------------------------------------------------------------ verdict, tree
verdict_tree() {
    if precompiled_usable; then
        printf 'OK\n'
        return 0
    fi

    vers_file="vendor/etc/selinux/plat_sepolicy_vers.txt"
    if [ ! -f "$ROOT/$vers_file" ]; then
        printf 'MANQUE: %s\n' "$vers_file"
        return 1
    fi
    vers=$(head -n1 "$ROOT/$vers_file" | tr -d '[:space:]')
    say "vendor plat_sepolicy_vers.txt: '$vers'"
    if [ -z "$vers" ]; then
        printf 'MANQUE: %s (empty)\n' "$vers_file"
        return 1
    fi

    miss=$(first_missing \
        "system/etc/selinux/plat_sepolicy.cil" \
        "system/etc/selinux/mapping/$vers.cil" \
        "vendor/etc/selinux/vendor_sepolicy.cil" \
        "vendor/etc/selinux/plat_pub_versioned.cil") || true
    if [ -n "${miss:-}" ]; then
        printf 'MANQUE: %s\n' "$miss"
        return 1
    fi

    # secilc itself. init runs /system/bin/secilc; the policy version it passes
    # with -c is a constant of its own build, so it cannot be read from here.
    if [ ! -f "$ROOT/system/bin/secilc" ]; then
        printf 'MANQUE: system/bin/secilc\n'
        return 1
    fi

    printf 'OK\n'
    return 0
}

# ----------------------------------------------------------- verdict, image
# Files land at <dest>/ because fsck.erofs copies the contents of --path.
extract_from() {
    "$FSCK_EROFS" --extract="$2" --path="$3" "$1" >/dev/null 2>&1
}

verdict_img() {
    [ -f "$IMGDIR/system.img" ] || { printf 'probe: no %s/system.img\n' "$IMGDIR" >&2; exit 2; }
    [ -f "$IMGDIR/vendor.img" ] || { printf 'probe: no %s/vendor.img\n' "$IMGDIR" >&2; exit 2; }

    if [ -z "$TMP" ]; then
        TMP=$(mktemp -d "${TMPDIR:-/tmp}/probe.XXXXXX") || exit 2
        trap 'rm -rf "$TMP"' EXIT
    fi
    mkdir -p "$TMP/system/etc/selinux" "$TMP/system/bin" "$TMP/vendor/etc/selinux" || exit 2

    # /etc is a symlink to /system/etc on a system-as-root image: the path has
    # to be the real one.
    if ! extract_from "$IMGDIR/system.img" "$TMP/system/etc/selinux" "/system/etc/selinux"; then
        printf 'probe: cannot read etc/selinux from %s/system.img\n' "$IMGDIR" >&2
        exit 2
    fi
    if ! extract_from "$IMGDIR/vendor.img" "$TMP/vendor/etc/selinux" "/etc/selinux"; then
        printf 'probe: cannot read etc/selinux from %s/vendor.img\n' "$IMGDIR" >&2
        exit 2
    fi
    if [ -f "$IMGDIR/odm.img" ]; then
        mkdir -p "$TMP/odm/etc/selinux"
        extract_from "$IMGDIR/odm.img" "$TMP/odm/etc/selinux" "/etc/selinux"
    fi
    # system_ext and product only matter for the precompiled hash comparison.
    for part in system_ext product; do
        if [ -f "$IMGDIR/$part.img" ]; then
            mkdir -p "$TMP/$part/etc/selinux"
            extract_from "$IMGDIR/$part.img" "$TMP/$part/etc/selinux" "/etc/selinux"
        fi
    done

    # secilc is only needed for its existence: read the inode, do not copy it.
    if "$DUMP_EROFS" --path=/system/bin/secilc "$IMGDIR/system.img" 2>/dev/null | grep -q "regular file"; then
        : > "$TMP/system/bin/secilc"
    fi

    ROOT="$TMP"
    verdict_tree
}

case "$MODE" in
    root)
        [ -d "${ROOT:-}" ] || { printf 'probe: no such directory: %s\n' "${ROOT:-}" >&2; exit 2; }
        ROOT=${ROOT%/}
        verdict_tree
        ;;
    img)
        [ -d "${IMGDIR:-}" ] || { printf 'probe: no such directory: %s\n' "${IMGDIR:-}" >&2; exit 2; }
        FSCK_EROFS=$(command -v fsck.erofs || true)
        DUMP_EROFS=$(command -v dump.erofs || true)
        [ -n "$FSCK_EROFS" ] || { printf 'probe: fsck.erofs is not in PATH (erofs-utils)\n' >&2; exit 2; }
        [ -n "$DUMP_EROFS" ] || { printf 'probe: dump.erofs is not in PATH (erofs-utils)\n' >&2; exit 2; }
        IMGDIR=${IMGDIR%/}
        verdict_img
        ;;
esac
