#!/bin/sh
# measure.sh - read-only inventory of fingerprint files in two images.
#
# Reports, for the factory vendor of x1s and for the vivo system image, every
# file, library and VINTF entry that concerns the fingerprint HAL: path, size,
# mode, sha256, and the libraries the service links against.
#
# It reads the images, it writes nothing. No root, no loop mount, no extraction:
# dump.erofs reads an EROFS image in place.
#
# Usage:
#   sh hw/fingerprint/measure.sh --vendor work/base/vendor.img \
#                                --system work/vivo/system.img [--odm work/base/odm.img]
#
# Options:
#   --vendor IMG   the vendor image of the phone (EROFS). Required.
#   --system IMG   the system image of the ROM (EROFS). Optional.
#   --odm IMG      the odm image. Optional.
#
# Environment:
#   DUMP_EROFS     dump.erofs binary. Default: dump.erofs on PATH.
#                  Needs erofs-utils 1.8 or later: --ls/--cat/--path.
#   READELF        readelf binary. Default: readelf on PATH.
#
# Needs: dump.erofs, readelf, sha256sum, stat, awk, grep, unzip, strings.
#
# Exit codes: 0 done, 2 bad usage or a missing tool.

set -u

VENDOR=""
SYSTEM=""
ODM=""
DUMP_EROFS=${DUMP_EROFS:-dump.erofs}
READELF=${READELF:-readelf}

while [ $# -gt 0 ]; do
    case "$1" in
        --vendor) VENDOR=${2:-}; shift 2 ;;
        --system) SYSTEM=${2:-}; shift 2 ;;
        --odm) ODM=${2:-}; shift 2 ;;
        -h|--help) sed -n '2,26p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) printf 'unknown option: %s\n' "$1" >&2; exit 2 ;;
    esac
done

die() { printf 'FAIL: %s\n' "$*" >&2; exit 2; }
say() { printf '%s\n' "$*"; }

[ -n "$VENDOR" ] || die "--vendor is required"
[ -f "$VENDOR" ] || die "no image at $VENDOR"
command -v "$DUMP_EROFS" >/dev/null 2>&1 || die "$DUMP_EROFS is missing"
command -v sha256sum >/dev/null 2>&1 || die "sha256sum is missing"

e() { "$DUMP_EROFS" "$@"; }

# size of one path, from the inode header of --path
size_of() {
    e --path="$2" "$1" 2>/dev/null | awk '/^Size:/ {print $2; exit}'
}

# mode, owner and label of one path
meta_of() {
    e --path="$2" "$1" 2>/dev/null \
        | awk '/^Uid:/ {printf "%s %s %s", $2, $4, $6}'
}

sha_of() {
    e --cat --path="$2" "$1" 2>/dev/null | sha256sum | cut -d' ' -f1
}

# names in one directory that match a pattern
ls_of() {
    e --ls --path="$2" "$1" 2>/dev/null \
        | awk -v pat="$3" '
            /NID TYPE/ {inside = 1; next}
            inside && NF >= 3 {
                name = $3
                if (name == "." || name == "..") next
                if (name ~ pat) print name
            }'
}

# one table of files: image, directory, pattern, human title
scan() {
    img=$1; dir=$2; pat=$3; title=$4
    say ""
    say "  $title"
    say "  $dir"
    found=0
    for name in $(ls_of "$img" "$dir" "$pat"); do
        found=1
        path="$dir/$name"
        size=$(size_of "$img" "$path")
        meta=$(meta_of "$img" "$path")
        sum=$(sha_of "$img" "$path")
        printf '    %-64s %10s  %-14s %s\n' "$name" "$size" "$meta" "$sum"
    done
    [ "$found" = "1" ] || say "    (none)"
}

# every VINTF block that names the fingerprint HAL, with its file
vintf_blocks() {
    img=$1; label=$2
    say ""
    say "  $label: VINTF entries for a fingerprint HAL"
    for dir in /etc/vintf /system/etc/vintf; do
        for name in $(ls_of "$img" "$dir" '\.xml$'); do
            path="$dir/$name"
            hit=$(e --cat --path="$path" "$img" 2>/dev/null | grep -c 'biometrics\.fingerprint')
            [ "$hit" = "0" ] && continue
            say "    --- $path ($hit lines name the HAL)"
            e --cat --path="$path" "$img" 2>/dev/null \
                | awk -v pat='biometrics\.fingerprint' '
                    /<hal format=/ {block = ""; keep = 0}
                    {block = block $0 "\n"}
                    $0 ~ pat {keep = 1}
                    /<\/hal>/ {
                        if (keep) printf "%s", block
                        block = ""; keep = 0
                    }'
        done
    done
}

# ------------------------------------------------------------------- identity
say "== fingerprint inventory =="
say ""
say "vendor: $VENDOR"
say "  size   $(stat -c%s "$VENDOR") bytes"
say "  sha256 $(sha256sum "$VENDOR" | cut -d' ' -f1)"
e -s "$VENDOR" 2>/dev/null | grep -E 'magic number|blocks:|inode count' | sed 's/^/  /'
[ -n "$ODM" ] && {
    say ""
    say "odm: $ODM"
    say "  size   $(stat -c%s "$ODM") bytes"
    say "  sha256 $(sha256sum "$ODM" | cut -d' ' -f1)"
}

# --------------------------------------------------------------- vendor files
say ""
say "== vendor: what the hardware layer offers =="
scan "$VENDOR" /bin/hw 'fingerprint|biometric' "service binaries"
scan "$VENDOR" /lib64/hw 'fingerprint|biometric' "HAL implementations, 64-bit"
scan "$VENDOR" /lib/hw 'fingerprint|biometric' "HAL implementations, 32-bit"
scan "$VENDOR" /lib64 'fingerprint|biometric|bauth' "interface and support libraries, 64-bit"
scan "$VENDOR" /lib 'fingerprint|biometric|bauth' "interface and support libraries, 32-bit"
scan "$VENDOR" /etc/init 'fingerprint|biometric' "init scripts"
scan "$VENDOR" /etc/permissions 'fingerprint|biometric' "permission XML"
vintf_blocks "$VENDOR" "vendor"

say ""
say "  init scripts that name the sensor node:"
for name in $(ls_of "$VENDOR" /etc/init 'fingerprint|biometric'); do
    say "    --- /etc/init/$name"
    e --cat --path="/etc/init/$name" "$VENDOR" 2>/dev/null | grep -E '^(service|on |    class|    user|    group|    chmod|    chown|    inext)' | sed 's/^/      /'
done

say ""
say "  SELinux labels and rules:"
for f in /etc/selinux/vendor_file_contexts /etc/selinux/vendor_hwservice_contexts; do
    e --cat --path="$f" "$VENDOR" 2>/dev/null | grep -iE 'fingerprint|esfp' | sed "s|^|    ${f##*/}: |"
done
e --cat --path=/etc/selinux/vendor_sepolicy.cil "$VENDOR" 2>/dev/null \
    | grep -E 'hal_fingerprint_default (fp_sensor_device|tee_device)' | sed 's/^/    cil: /'

# ------------------------------------------------- what each service links to
say ""
say "  libraries each service needs, and where they are:"
raw_dir=$(dirname "$0")/../../out/fp/raw
mkdir -p "$raw_dir" 2>/dev/null || raw_dir=/tmp
for name in $(ls_of "$VENDOR" /bin/hw 'fingerprint'); do
    path=/bin/hw/$name
    e --cat --path="$path" "$VENDOR" > "$raw_dir/$name" 2>/dev/null || continue
    say "    $name"
    "$READELF" -h "$raw_dir/$name" 2>/dev/null \
        | awk '/Machine:|Type:/ {printf "      %s\n", $0}' | sed 's/^      *//;s/^/      /'
    for need in $("$READELF" -d "$raw_dir/$name" 2>/dev/null \
            | sed -n 's/.*Shared library: \[\(.*\)\]/\1/p'); do
        in_vendor=no; in_system=no; in_lib=no
        [ -n "$(ls_of "$VENDOR" /lib64 "^$need\$")" ] && in_vendor=yes
        [ -n "$(ls_of "$VENDOR" /lib64/hw "^$need\$")" ] && in_vendor=yes
        if [ -n "$SYSTEM" ]; then
            [ -n "$(ls_of "$SYSTEM" /system/lib64 "^$need\$")" ] && in_system=yes
            [ -n "$(ls_of "$SYSTEM" /system/lib "^$need\$")" ] && in_lib=yes
        fi
        if [ "$in_vendor" = "yes" ]; then where="vendor"
        elif [ "$in_system" = "yes" ]; then where="system/lib64"
        elif [ "$in_lib" = "yes" ]; then where="system/lib"
        else where="MISSING"
        fi
        printf '      %-56s %s\n' "$need" "$where"
    done
done

# -------------------------------------------------------------- system files
if [ -n "$SYSTEM" ]; then
    say ""
    say "== system: what the ROM asks for and holds =="
    say ""
    say "system: $SYSTEM"
    say "  size   $(stat -c%s "$SYSTEM") bytes"
    say "  sha256 $(sha256sum "$SYSTEM" | cut -d' ' -f1)"
    scan "$SYSTEM" /system/lib64 'biometrics\.fingerprint|fingerprint' "libraries, 64-bit"
    scan "$SYSTEM" /system/lib 'biometrics\.fingerprint|fingerprint' "libraries, 32-bit"
    scan "$SYSTEM" /system/bin 'fingerprint|biometric' "binaries"
    scan "$SYSTEM" /system/framework 'fingerprint|biometric' "framework jars"
    scan "$SYSTEM" /system/etc/permissions 'fingerprint|biometric' "permission XML"
    vintf_blocks "$SYSTEM" "system"

    say ""
    say "  what services.jar names (dex strings):"
    for jar in services.jar framework.jar; do
        path=/system/framework/$jar
        [ -z "$(e --path="$path" "$SYSTEM" 2>/dev/null | grep '^Size:')" ] && continue
        say "    --- $jar, $(size_of "$SYSTEM" "$path") bytes, sha256 $(sha_of "$SYSTEM" "$path")"
        e --cat --path="$path" "$SYSTEM" 2>/dev/null > "$raw_dir/$jar" || continue
        unzip -p "$raw_dir/$jar" 'classes*.dex' 2>/dev/null | strings \
            | grep -oE 'android\.hardware\.biometrics\.fingerprint@[0-9.]+::|android/hardware/biometrics/fingerprint/(V[0-9_]+/)?I[A-Za-z]+|V2_[0-9]/IBiometricsFingerprint;|fingerprint/IFingerprint|IVivoFingerprint[A-Za-z]*' \
            | sort | uniq -c | sort -rn | sed 's/^/      /'
        rm -f "$raw_dir/$jar"
    done
fi

say ""
say "done"
