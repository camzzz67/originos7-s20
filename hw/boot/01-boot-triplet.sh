#!/usr/bin/env bash
# Replace the boot files of the vivo system with the copies that match the
# Samsung mapped-boot layout: init, libfs_mgr.so, libfs_mgr_binder.so.
#
# Usage:
#   ./01-boot-triplet.sh --tree <extracted ROM> --source <tree with the files>
#                        [--only init|libfs_mgr|libfs_mgr_binder]
#                        [--apply | --revert] [--accept-risky] [--force]
#
# --tree    extracted ROM tree, with system/bin/init, system/lib64/...
# --source  a tree with the same paths, holding the adapted files.
# --only    handle one file only. Use it to test one change at a time.
#
# Default is a dry run: nothing is written. Every candidate is inspected first:
# ELF class and machine, static or dynamic linkage, SONAME, needed libraries,
# Android version markers, and the SDK of both build.prop files. Each file gets
# a verdict:
#   COMPATIBLE   installed
#   DOUTEUX      not installed unless --accept-risky is given
#   INCOMPATIBLE never installed
# If no file is COMPATIBLE, the script stops and writes nothing.
#
# --revert restores the files this script replaced. With --only it restores
# just that file.

set -euo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=lib/boot-kit.sh
. "$HERE/lib/boot-kit.sh"

SCRIPT=01-boot-triplet
TREE=""
SOURCE=""
ONLY=""
APPLY=0
REVERT=0
FORCE=0
ACCEPT_RISKY=0

usage() { awk 'NR>1 && /^#/ {sub(/^# ?/, ""); print; next} NR>1 {exit}' "$0"; }

while [ $# -gt 0 ]; do
    case "$1" in
        --tree) TREE=${2:-}; shift 2 ;;
        --source) SOURCE=${2:-}; shift 2 ;;
        --only) ONLY=${2:-}; shift 2 ;;
        --apply) APPLY=1; shift ;;
        --revert) REVERT=1; shift ;;
        --accept-risky) ACCEPT_RISKY=1; shift ;;
        --force) FORCE=1; shift ;;
        -h|--help) usage; exit 0 ;;
        *) kit_die "unknown option: $1 (try --help)" ;;
    esac
done

[ -n "$TREE" ] || kit_die "--tree is required"
[ -d "$TREE" ] || kit_die "$TREE is not a directory"

case "$ONLY" in
    "") ;;
    init) ONLY=system/bin/init ;;
    libfs_mgr) ONLY=system/lib64/libfs_mgr.so ;;
    libfs_mgr_binder) ONLY=system/lib64/libfs_mgr_binder.so ;;
    *) kit_die "--only takes init, libfs_mgr or libfs_mgr_binder" ;;
esac

if [ "$REVERT" = "1" ]; then
    kit_init "$TREE"
    say "revert $SCRIPT in $TREE"
    if [ -n "$ONLY" ]; then
        kit_revert_path "$TREE" "$SCRIPT" "$ONLY"
    else
        kit_revert "$TREE" "$SCRIPT"
    fi
    exit 0
fi

[ -n "$SOURCE" ] || kit_die "--source is required"
[ -d "$SOURCE" ] || kit_die "$SOURCE is not a directory"

# Two libs exist on 64-bit systems; the 32-bit pair is optional and only
# touched when both trees have it.
REQUIRED="system/bin/init
system/lib64/libfs_mgr.so
system/lib64/libfs_mgr_binder.so"
OPTIONAL="system/lib/libfs_mgr.so
system/lib/libfs_mgr_binder.so"

kit_require_tools "$SCRIPT" od sha256sum stat cp readelf grep

say "tree:   $TREE"
say "source: $SOURCE"
say "only:   ${ONLY:-(all files)}"
say "mode:   $([ "$APPLY" = 1 ] && echo apply || echo dry-run)"
say

# ------------------------------------------------------------------ plan
plan=""
missing=0
while IFS= read -r rel; do
    [ -n "$rel" ] || continue
    [ -z "$ONLY" ] || [ "$rel" = "$ONLY" ] || continue
    if [ ! -f "$TREE/$rel" ]; then
        warn "target missing: $rel (the tree is not a full system image?)"
        missing=$((missing + 1))
        continue
    fi
    if [ ! -f "$SOURCE/$rel" ]; then
        warn "source missing: $rel"
        missing=$((missing + 1))
        continue
    fi
    plan="$plan$rel"$'\n'
done <<< "$REQUIRED"

[ "$missing" = "0" ] || kit_die "$missing required file(s) missing. Nothing was written."
[ -n "$plan" ] || kit_die "no file selected"

while IFS= read -r rel; do
    [ -n "$rel" ] || continue
    [ -z "$ONLY" ] || [ "$rel" = "$ONLY" ] || continue
    if [ -f "$TREE/$rel" ] && [ -f "$SOURCE/$rel" ]; then
        plan="$plan$rel"$'\n'
    elif [ -f "$TREE/$rel" ]; then
        warn "32-bit $rel exists in the tree but not in the source: left as is"
    fi
done <<< "$OPTIONAL"

# ------------------------------------------------------------- inspection
# The SDK of the source tells the Android version of the images the candidates
# come from. It is the only reliable version signal: stripped binaries do not
# carry a version number.
prop_value() {
    local file=$1 key=$2
    [ -f "$file" ] || return 0
    awk -F= -v k="$key" '$1==k {print substr($0, length(k)+2); exit}' "$file" | tr -d '\r'
}

find_prop() {
    local base=$1 p
    for p in "$base/system/build.prop" "$base/system/system/build.prop" "$base/build.prop"; do
        [ -f "$p" ] && { printf '%s' "$p"; return 0; }
    done
    return 0
}

TREE_PROP=$(find_prop "$TREE")
SOURCE_PROP=$(find_prop "$SOURCE")
TREE_SDK=""
SOURCE_SDK=""
if [ -n "$TREE_PROP" ]; then
    TREE_SDK=$(prop_value "$TREE_PROP" ro.build.version.sdk)
fi
if [ -n "$SOURCE_PROP" ]; then
    SOURCE_SDK=$(prop_value "$SOURCE_PROP" ro.build.version.sdk)
fi

elf_field() {
    readelf -h "$1" 2>/dev/null | awk -F: -v k="$2" '$1 ~ k {gsub(/^ +| +$/, "", $2); print $2; exit}'
}

# Prints one NEEDED or SONAME value per line; empty when there is no dynamic
# section (a static binary).
dynamic_values() {
    local file=$1 what=$2
    readelf -d "$file" 2>/dev/null \
        | grep -F "($what)" \
        | sed 's/.*\[//; s/\].*//' || true
}

has_interp() {
    readelf -l "$1" 2>/dev/null | grep -q 'INTERP'
}

# Resolves a NEEDED name against the library folders of the tree.
lib_in_tree() {
    local name=$1 d
    for d in system/lib64 system/system/lib64 system_ext/lib64 product/lib64 \
             vendor/lib64 odm/lib64 vendor/odm/lib64; do
        [ -f "$TREE/$d/$name" ] && return 0
    done
    return 1
}

VERDICT=""
NOTE=""

# inspect <rel>
# Sets VERDICT (COMPATIBLE, DOUTEUX, INCOMPATIBLE) and NOTE (one paragraph).
inspect() {
    local rel=$1 src=$2 dst=$3
    local reasons=() hard=0 soft=0
    local kind class machine type tclass tmachine ttype

    if ! kit_is_elf "$src"; then
        VERDICT=INCOMPATIBLE
        NOTE="not an ELF file"
        return 0
    fi

    class=$(elf_field "$src" Class)
    machine=$(elf_field "$src" Machine)
    type=$(elf_field "$src" Type)
    tclass=$(elf_field "$dst" Class)
    tmachine=$(elf_field "$dst" Machine)
    ttype=$(elf_field "$dst" Type)

    [ "$class" = "ELF64" ] || { reasons+=("candidate is $class, not 64-bit"); hard=1; }
    [ "$machine" = "AArch64" ] || { reasons+=("candidate is $machine, not AArch64"); hard=1; }
    if [ -n "$tclass" ] && [ "$class" != "$tclass" ]; then
        reasons+=("class differs from the file in the tree ($tclass)"); hard=1
    fi
    if [ -n "$tmachine" ] && [ "$machine" != "$tmachine" ]; then
        reasons+=("machine differs from the file in the tree ($tmachine)"); hard=1
    fi

    local needed=() soname="" n
    mapfile -t needed < <(dynamic_values "$src" NEEDED)
    soname=$(dynamic_values "$src" SONAME | head -1)

    # glibc-built files cannot run on Android: bionic has no libc.so.6.
    for n in "${needed[@]}"; do
        [ -n "$n" ] || continue
        case "$n" in
            libc.so.6|libpthread.so.0|libdl.so.2|librt.so.1|libm.so.6|ld-linux*)
                reasons+=("needs $n: built for glibc, not for Android bionic"); hard=1 ;;
        esac
        if ! lib_in_tree "$n"; then
            reasons+=("needs $n, which is not in the tree's lib64 folders"); hard=1
        fi
    done

    case "$rel" in
        system/bin/init)
            if [ -n "$(elf_field "$src" Type)" ]; then
                case "$type" in
                    EXEC*|'DYN (Position-Independent Executable file)'|DYN*) ;;
                    *) reasons+=("type $type is not an executable"); hard=1 ;;
                esac
            fi
            if has_interp "$src"; then
                reasons+=("has a program interpreter (not a standalone init)"); soft=1
            fi
            if [ "${#needed[@]}" -gt 0 ]; then
                reasons+=("links ${#needed[@]} shared library(ies); AOSP init is static"); soft=1
            fi
            if [ -n "$ttype" ] && [ "$ttype" != "$type" ]; then
                reasons+=("type $type differs from the tree's init ($ttype)"); soft=1
            fi
            # Android markers. They give a lower bound only.
            if grep -a -q 'ro.vendor.api_level' "$src"; then
                reasons+=("marker: reads ro.vendor.api_level (Android 12 or later)")
            elif grep -a -q 'ro.build.version.sdk' "$src"; then
                reasons+=("marker: reads ro.build.version.sdk (version unknown)")
            else
                reasons+=("no Android property marker found in the binary"); soft=1
            fi
            ;;
        *libfs_mgr*)
            case "$type" in
                DYN*) ;;
                *) reasons+=("type $type is not a shared library"); hard=1 ;;
            esac
            if [ -z "$soname" ]; then
                reasons+=("no SONAME: cannot prove it is $(basename "$rel")"); soft=1
            elif [ "$soname" != "$(basename "$rel")" ]; then
                reasons+=("SONAME is $soname, not $(basename "$rel")"); hard=1
            fi
            if [ "${#needed[@]}" -eq 0 ]; then
                reasons+=("no NEEDED entry: cannot be a working libfs_mgr"); soft=1
            fi
            ;;
    esac

    # Version. An older or newer Android is a risk, not a proof of failure.
    if [ -z "$SOURCE_SDK" ]; then
        reasons+=("source build.prop not found or has no ro.build.version.sdk: source version unknown"); soft=1
    elif [ -z "$TREE_SDK" ]; then
        reasons+=("tree build.prop not found or has no ro.build.version.sdk: target version unknown"); soft=1
    elif [ "$SOURCE_SDK" != "$TREE_SDK" ]; then
        reasons+=("source SDK $SOURCE_SDK differs from the tree SDK $TREE_SDK"); soft=1
    else
        reasons+=("source and tree both declare SDK $SOURCE_SDK")
    fi

    if [ "$hard" = "1" ]; then
        VERDICT=INCOMPATIBLE
    elif [ "$soft" = "1" ]; then
        VERDICT=DOUTEUX
    else
        VERDICT=COMPATIBLE
    fi
    NOTE=$(printf '%s; ' "${reasons[@]}")
    NOTE=${NOTE%; }
}

say "source SDK: ${SOURCE_SDK:-unknown}  (${SOURCE_PROP:-no build.prop})"
say "tree SDK:   ${TREE_SDK:-unknown}  (${TREE_PROP:-no build.prop})"
say

declare -A VERDICTS=()
declare -A NOTES=()
order=()

while IFS= read -r rel; do
    [ -n "$rel" ] || continue
    inspect "$rel" "$SOURCE/$rel" "$TREE/$rel"
    VERDICTS[$rel]=$VERDICT
    NOTES[$rel]=$NOTE
    order+=("$rel")
done <<< "$plan"

# --------------------------------------------------------------- report
say "inspection"
for rel in "${order[@]}"; do
    src="$SOURCE/$rel"
    son=$(dynamic_values "$src" SONAME | head -1)
    [ "$rel" = "system/bin/init" ] && son="-"
    [ -n "$son" ] || son="(none)"
    say "  $rel  [${VERDICTS[$rel]}]"
    say "    class:   $(elf_field "$src" Class) / $(elf_field "$src" Machine)"
    say "    type:    $(elf_field "$src" Type)"
    say "    soname:  $son"
    say "    needs:   $(dynamic_values "$src" NEEDED | paste -sd, - | sed 's/^$/(none)/')"
    say "    reason:  ${NOTES[$rel]}"
done
say

# -------------------------------------------------------------- gating
installable=()
for rel in "${order[@]}"; do
    case "${VERDICTS[$rel]}" in
        COMPATIBLE) installable+=("$rel") ;;
        DOUTEUX)
            if [ "$ACCEPT_RISKY" = "1" ]; then
                installable+=("$rel")
            else
                warn "$rel is DOUTEUX and is skipped. Add --accept-risky to install it anyway."
            fi
            ;;
        INCOMPATIBLE) warn "$rel is INCOMPATIBLE and is never installed." ;;
    esac
done

if [ "${#installable[@]}" -eq 0 ]; then
    kit_die "no file can be installed. The tree was not changed."
fi

say "to install:"
for rel in "${installable[@]}"; do
    say "  $rel  [${VERDICTS[$rel]}]"
    say "    before: $(kit_sha "$TREE/$rel") ($(stat -c '%s' "$TREE/$rel") bytes)"
    say "    after:  $(kit_sha "$SOURCE/$rel") ($(stat -c '%s' "$SOURCE/$rel") bytes)"
done
say

if [ "$APPLY" = "0" ]; then
    say "Dry run. Add --apply to write."
    exit 0
fi

kit_init "$TREE"
changed=0

for rel in "${installable[@]}"; do
    before=$(kit_sha "$TREE/$rel")
    after=$(kit_sha "$SOURCE/$rel")
    prev=$(kit_last_record "$TREE" "$SCRIPT" "$rel" || true)

    if [ -n "$prev" ]; then
        prev_after=$(printf '%s' "$prev" | cut -f5)
        if [ "$before" = "$after" ] && [ "$before" = "$prev_after" ]; then
            say "  $rel: already applied"
            continue
        fi
        kit_die "$rel changed after this kit applied it. Run --revert first, or check the tree."
    fi

    # Same content already there, but not by this kit. Backing up now would
    # save the wrong original, so leave it alone.
    if [ "$before" = "$after" ] && [ "$FORCE" != "1" ]; then
        warn "$rel already has the source content, but this kit did not write it."
        warn "Nothing done. Use --force only if you know the original is gone."
        continue
    fi

    backup=$(kit_backup "$TREE" "$rel")
    mode=$(kit_mode "$TREE/$rel")
    cp -f "$SOURCE/$rel" "$TREE/$rel"
    if [ "$rel" = "system/bin/init" ]; then
        chmod 0755 "$TREE/$rel"
    else
        chmod 0644 "$TREE/$rel"
    fi
    kit_record "$TREE" "$SCRIPT" replace "$rel" "$before" "$after" "$backup" "$mode" ""
    say "  $rel: replaced"
    changed=$((changed + 1))
done

say
say "done: $changed file(s) replaced."

# ------------------------------------------------------- next test steps
# A one-file install is the only way to see which file a failure comes from.
# init and libfs_mgr are a pair: init loads libfs_mgr at start, so a mismatch
# in either one stops the boot. The step below says what to look at, not what
# will happen.
say
say "test on the phone, then:"
say "  adb shell getprop sys.boot_completed      # want: 1"
say "  adb shell dmesg | grep -i -E 'fs_mgr|init'"
say "  adb shell logcat -d -b all | grep -i -E 'init:|libfs_mgr'"
if [ -n "$ONLY" ]; then
    case "$ONLY" in
        system/bin/init) only_name=init ;;
        system/lib64/libfs_mgr.so) only_name=libfs_mgr ;;
        *) only_name=libfs_mgr_binder ;;
    esac
    say
    say "if it does not boot, revert this one file:"
    say "  bash hw/boot/01-boot-triplet.sh --tree $TREE --only $only_name --revert"
fi
say
say "The tree is not an image. Labels and owners are set at build time."
