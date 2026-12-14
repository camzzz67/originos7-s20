#!/bin/sh
# precompiled.sh - the precompiled SELinux policy of the vendor: keep it or drop it?
#
# init follows system/core/init/selinux.cpp (android17-release):
#
#   141  if (access(odm_precompiled_sepolicy, R_OK) == 0)   /odm first,
#   143  else if (access(vendor_precompiled_sepolicy, ...))  then /vendor.
#   147  sepolicy_hashes{ plat, system_ext, product }
#   180  return Error() << ... << " differ";   a mismatch ends the search
#   250  if (auto res = FindPrecompiledSplitPolicy(); res.ok())  use it
#   263  LOG(INFO) << "Compiling SELinux policy";  compile the .cil files
#   424  LOG(FATAL) << "Unable to open SELinux policy";  the real stop
#
# So a hash that does not match is not a stop: it is the fallback to a compile.
# The hashes are made by the build as
#   cat <part>_sepolicy.cil <part>/mapping/<version>.cil | sha256sum
# (system/sepolicy/Android.bp, "plat_sepolicy_and_mapping.sha256_gen").
#
# Usage:
#   sh hw/sepolicy/precompiled.sh --check  --tree work/vivo/root
#   sh hw/sepolicy/precompiled.sh --apply  --tree work/vivo/root
#   sh hw/sepolicy/precompiled.sh --revert --tree work/vivo/root
#   sh hw/sepolicy/precompiled.sh --check  --tree work/vivo/root -v
#
# --check  writes nothing. One line per candidate, then one "INIT:" line.
# --apply  moves the precompiled policy and its ".sha256" files to
#          <tree>/.sepolicy-precompiled-backup/<part>/, but only for a
#          candidate that the hashes reject. Idempotent.
# --revert moves them back. Idempotent.
#
# The tree holds system/, vendor/, system_ext/, product/ and odm/ (when there
# is one), as fsck.erofs or the build leaves them.
#
# Exit code: 0 the boot path is known and possible, 1 one file of that path is
# missing, 2 the tool could not look. A 2 is not a verdict about the phone.
#
# Read docs/SEPOLICY-VENDOR.md before you trust the line.

set -u

MODE=""
ROOT=""
VERBOSE=0
PARTS="plat system_ext product"
BACKUP=".sepolicy-precompiled-backup"

say() { [ "$VERBOSE" -eq 1 ] && printf '%s\n' "$*" >&2; return 0; }

usage() {
    awk 'NR > 1 && /^#/ { sub(/^# ?/, ""); print; next } NR > 1 { exit }' "$0"
    exit 2
}

while [ $# -gt 0 ]; do
    case "$1" in
        --check)  MODE=check;  shift ;;
        --apply)  MODE=apply;  shift ;;
        --revert) MODE=revert; shift ;;
        --tree)   ROOT=${2:-}; shift 2 ;;
        -v|--verbose) VERBOSE=1; shift ;;
        -h|--help) usage ;;
        *) printf 'precompiled: unknown argument: %s\n' "$1" >&2; exit 2 ;;
    esac
done

[ -n "$MODE" ] || usage
[ -n "$ROOT" ] || usage
ROOT=${ROOT%/}
[ -d "$ROOT" ] || { printf 'precompiled: no such directory: %s\n' "$ROOT" >&2; exit 2; }
if [ ! -d "$ROOT/system/etc/selinux" ] && [ ! -d "$ROOT/vendor/etc/selinux" ]; then
    printf 'precompiled: %s does not look like a tree (no system/etc/selinux)\n' "$ROOT" >&2
    exit 2
fi

SHA256SUM=$(command -v sha256sum || true)
[ -n "$SHA256SUM" ] || { printf 'precompiled: sha256sum is not in PATH\n' >&2; exit 2; }

# ---------------------------------------------------------------- the tree

# The hash file that /system, /system_ext or /product carries.
system_hash() {
    case "$1" in
        plat)       printf '%s\n' "system/etc/selinux/plat_sepolicy_and_mapping.sha256" ;;
        system_ext) printf '%s\n' "system_ext/etc/selinux/system_ext_sepolicy_and_mapping.sha256" ;;
        product)    printf '%s\n' "product/etc/selinux/product_sepolicy_and_mapping.sha256" ;;
    esac
}

# The two CIL files a part is hashed from, in the order of the build rule.
part_cils() {
    case "$1" in
        plat)       printf '%s\n%s\n' "system/etc/selinux/plat_sepolicy.cil" \
                                    "system/etc/selinux/mapping/$VERS.cil" ;;
        system_ext) printf '%s\n%s\n' "system_ext/etc/selinux/system_ext_sepolicy.cil" \
                                    "system_ext/etc/selinux/mapping/$VERS.cil" ;;
        product)    printf '%s\n%s\n' "product/etc/selinux/product_sepolicy.cil" \
                                    "product/etc/selinux/mapping/$VERS.cil" ;;
    esac
}

# init reads the vendor's version file, never a system one.
read_version() {
    VERS=""
    f="$ROOT/vendor/etc/selinux/plat_sepolicy_vers.txt"
    [ -f "$f" ] && VERS=$(head -n1 "$f" | tr -d '[:space:]')
    return 0
}

# The candidate init would look at, in init's order. Empty when there is none.
first_candidate() {
    local part
    for part in odm vendor; do
        if [ -f "$ROOT/$part/etc/selinux/precompiled_sepolicy" ]; then
            printf '%s\n' "$part"
            return 0
        fi
    done
    return 1
}

# match | skip | differ, exactly as the loop of init decides.
part_state() {
    local part=$1 pre=$2 sys side a b
    sys="$ROOT/$(system_hash "$part")"
    side="$pre.${part}_sepolicy_and_mapping.sha256"
    if [ ! -f "$sys" ]; then
        if [ -f "$side" ]; then
            say "$part: $side exists but $(system_hash "$part") does not"
            printf 'differ\n'
        else
            say "$part: neither side exists, init skips it"
            printf 'skip\n'
        fi
        return 0
    fi
    if [ ! -f "$side" ]; then
        say "$part: $(system_hash "$part") exists but $side does not"
        printf 'differ\n'
        return 0
    fi
    a=$(head -n1 "$sys")
    b=$(head -n1 "$side")
    if [ "$a" = "$b" ]; then
        say "$part: $a matches"
        printf 'match\n'
    else
        say "$part: system $a, precompiled $b"
        printf 'differ\n'
    fi
}

# 0 when init can load this precompiled policy as it is.
candidate_usable() {
    local pre=$1 part st seen=0
    for part in $PARTS; do
        st=$(part_state "$part" "$pre")
        [ "$st" = match ] && seen=1
        [ "$st" = differ ] && return 1
    done
    [ "$seen" -eq 1 ]
}

# ------------------------------------------------------------- the verdict

# What the compile needs, in the order init tests it.
compile_ok() {
    local rel n=0 genfs
    read_version
    if [ -z "$VERS" ]; then
        printf 'MANQUE: vendor/etc/selinux/plat_sepolicy_vers.txt\n'
        return 1
    fi
    for rel in \
        "system/etc/selinux/plat_sepolicy.cil" \
        "system/etc/selinux/mapping/$VERS.cil" \
        "vendor/etc/selinux/vendor_sepolicy.cil" \
        "vendor/etc/selinux/plat_pub_versioned.cil" \
        "system/bin/secilc" ; do
        if [ ! -f "$ROOT/$rel" ]; then
            printf 'MANQUE: %s\n' "$rel"
            return 1
        fi
        n=$((n + 1))
    done
    genfs="$ROOT/system/etc/selinux/plat_sepolicy_genfs_$VERS.cil"
    [ -f "$genfs" ] && n=$((n + 1))
    printf 'OK: the compile has its %s files, mapping %s\n' "$n" "$VERS"
    return 0
}

# Print "INIT: ..." and return 0 when the boot can go on, 1 when it cannot.
init_line() {
    local part pre
    part=$(first_candidate) || {
        printf 'INIT: compile (no precompiled policy)\n'
        compile_ok
        return $?
    }
    pre="$ROOT/$part/etc/selinux/precompiled_sepolicy"
    if candidate_usable "$pre"; then
        printf 'INIT: precompiled %s/etc/selinux/precompiled_sepolicy\n' "$part"
        return 0
    fi
    printf 'INIT: compile (%s/etc/selinux/precompiled_sepolicy rejected)\n' "$part"
    compile_ok
}

# Recompute the hash of the tree, as the build does, and compare it with the
# file the tree ships. This is what proves the formula on this system.
recompute() {
    local part sys rel miss stored got h p
    read_version
    [ -n "$VERS" ] || return 0
    for part in plat system_ext; do
        sys="$ROOT/$(system_hash "$part")"
        [ -f "$sys" ] || continue
        miss=""
        for rel in $(part_cils "$part"); do
            [ -f "$ROOT/$rel" ] || miss=$rel
        done
        if [ -n "$miss" ]; then
            printf '%s: not recomputed, %s is absent\n' "$part" "$miss"
            continue
        fi
        stored=$(head -n1 "$sys")
        h=""
        for rel in $(part_cils "$part"); do
            h="$h $ROOT/$rel"
        done
        # shellcheck disable=SC2086
        got=$(cat $h | "$SHA256SUM" | cut -d' ' -f1)
        if [ "$got" = "$stored" ]; then
            printf '%s: hash %s, recomputed from the CIL: same\n' "$part" "$stored"
        else
            printf '%s: hash %s, recomputed from the CIL: %s (DIFFERS)\n' \
                "$part" "$stored" "$got"
        fi
    done
}

check() {
    local part pre p st line bad found=0
    for part in odm vendor; do
        pre="$ROOT/$part/etc/selinux/precompiled_sepolicy"
        [ -f "$pre" ] || continue
        found=1
        line="$part  precompiled_sepolicy"
        bad=0
        for p in $PARTS; do
            st=$(part_state "$p" "$pre")
            line="$line  $p=$st"
            [ "$st" = differ ] && bad=1
        done
        if [ "$bad" -eq 0 ]; then
            printf '%s  -> init keeps it\n' "$line"
        else
            printf '%s  -> init rejects it (selinux.cpp:180)\n' "$line"
        fi
    done
    [ "$found" -eq 1 ] || printf 'no precompiled policy in odm/ or vendor/\n'
    recompute
    init_line
}

# ------------------------------------------------------------------ apply

# Move the precompiled policy and its sidecars of one partition aside.
drop_one() {
    local part=$1 seldir pre dst f n=0
    seldir="$ROOT/$part/etc/selinux"
    pre="$seldir/precompiled_sepolicy"
    [ -f "$pre" ] || return 0
    if candidate_usable "$pre"; then
        printf '%s: hashes match, kept\n' "$part"
        return 0
    fi
    dst="$ROOT/$BACKUP/$part"
    mkdir -p "$dst" || return 1
    for f in "$pre" "$pre".*.sha256; do
        [ -f "$f" ] || continue
        mv "$f" "$dst/" || return 1
        n=$((n + 1))
    done
    printf '%s: dropped %s file(s) -> %s/%s\n' "$part" "$n" "$BACKUP" "$part"
}

apply() {
    local part seldir f n=0
    for part in odm vendor; do
        seldir="$ROOT/$part/etc/selinux"
        for f in "$seldir/precompiled_sepolicy" "$seldir/precompiled_sepolicy".*.sha256; do
            [ -f "$f" ] && n=$((n + 1))
        done
        drop_one "$part" || exit 2
    done
    [ "$n" -eq 0 ] && printf 'nothing to drop, already applied\n'
    init_line
}

# ----------------------------------------------------------------- revert

restore_one() {
    local part=$1 src dst f n=0
    src="$ROOT/$BACKUP/$part"
    dst="$ROOT/$part/etc/selinux"
    [ -d "$src" ] || return 0
    mkdir -p "$dst" || return 1
    for f in "$src"/*; do
        [ -f "$f" ] || continue
        mv "$f" "$dst/" || return 1
        n=$((n + 1))
    done
    rmdir "$src" 2>/dev/null
    printf '%s: restored %s file(s)\n' "$part" "$n"
}

revert() {
    local part
    for part in odm vendor; do
        restore_one "$part" || exit 2
    done
    rmdir "$ROOT/$BACKUP" 2>/dev/null
    init_line
}

case "$MODE" in
    check)  check ;;
    apply)  apply ;;
    revert) revert ;;
esac
