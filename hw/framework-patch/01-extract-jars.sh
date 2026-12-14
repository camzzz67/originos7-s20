#!/usr/bin/env bash
# Extract services.jar and framework.jar from the vivo /system/framework.
#
# Usage:
#   bash 01-extract-jars.sh --tree <extracted ROM tree>
#   bash 01-extract-jars.sh --image <system.img> [--out DIR] [--offset N]
#   bash 01-extract-jars.sh --tree <tree> --check
#
# --tree   the root of the extracted ROM: <tree>/system, <tree>/vendor.
#          The jars are written to <tree>/system/framework/, which is where the
#          rebuild takes them. If they are already there and valid, nothing is
#          written. If only <tree>/system.img is there, the jars come from it.
# --image  an EROFS system image (raw, as payload-dumper-go writes it, or as
#          the build makes it). The jars go to --out, default out/framework.
# --offset the byte offset of the EROFS superblock inside the file, for an
#          image taken from a super.img. 0 by default. dump.erofs is then the
#          only way in: fsck.erofs has no --offset.
# --force  extract again even when the destination file already looks right.
# --check  read only: say what would be extracted, write nothing.
# --strict a size that differs from the measured one is an error, not a warning.
#
# The files inside this EROFS image are compressed with lz4hc, per file. A
# plain `unzip -p system.img` cannot read them: the file content is a
# compressed cluster. dump.erofs decompresses it while it copies the file out
# (`--cat`), so no separate lz4 step is needed. fsck.erofs is the fallback.
#
# Measured on the vivo OriginOS 7 image of 2026-09-19 (PD2609, SDK 37):
#   services.jar   38 433 461 bytes, sha256 92b12446…f05cf57a
#   framework.jar  55 040 417 bytes
# A different value means a different OTA. The script says so and stops only
# with --strict.
#
# Exit codes: 0 done, 1 a jar failed its checks, 2 bad usage or missing file.

set -euo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=lib/common.sh
. "$HERE/lib/common.sh"

TREE=""
IMAGE=""
OUT=""
OFFSET="0"
FORCE=0
CHECK=0
STRICT=0

usage() { awk 'NR>1 && /^#/ {sub(/^# ?/, ""); print; next} NR>1 {exit}' "$0"; }

while [ $# -gt 0 ]; do
    case "$1" in
        --tree) TREE=${2:-}; shift 2 ;;
        --image) IMAGE=${2:-}; shift 2 ;;
        --out) OUT=${2:-}; shift 2 ;;
        --offset) OFFSET=${2:-}; shift 2 ;;
        --force) FORCE=1; shift ;;
        --check) CHECK=1; shift ;;
        --strict) STRICT=1; shift ;;
        -h|--help) usage; exit 0 ;;
        *) die "option inconnue: $1 (essayer --help)" ;;
    esac
done

[ -n "$TREE" ] || [ -n "$IMAGE" ] || die "--tree ou --image est obligatoire"

if [ -n "$TREE" ]; then
    [ -d "$TREE" ] || die "$TREE n'est pas un dossier"
    TREE=${TREE%/}
    OUT=${OUT:-$TREE/system/framework}
    if [ -z "$IMAGE" ] && [ -f "$TREE/system.img" ]; then
        IMAGE=$TREE/system.img
    fi
fi
OUT=${OUT:-out/framework}

fp_require unzip zip python3

# ---------------------------------------------------------------- image check
if [ -n "$IMAGE" ]; then
    [ -f "$IMAGE" ] || die "image absente: $IMAGE"
    # EROFS superblock magic is 0xE0F5E1E2 at offset 1024 of the superblock.
    magic=$(dd if="$IMAGE" bs=1 skip=$((OFFSET + 1024)) count=4 status=none 2>/dev/null \
            | od -An -tx1 | tr -d ' \n')
    if [ "$magic" != "e2e1f5e0" ]; then
        die "$IMAGE n'est pas une image EROFS (magic $magic à +$((OFFSET + 1024))).
  Une image de super doit être donnée avec --offset. Extraire avec
  payload-dumper-go, ou hw/vivo/extract-ota.py."
    fi
fi

# ------------------------------------------------------------------ extraction
# One file out of the image, decompressed, to DEST.
extract_one() {
    local img=$1 inner=$2 dest=$3 off=$4 tmp rc
    if command -v dump.erofs >/dev/null 2>&1; then
        local args=(--cat --path="/$inner")
        [ "$off" != "0" ] && args+=(--offset="$off")
        if dump.erofs "${args[@]}" "$img" > "$dest" 2>/dev/null && [ -s "$dest" ]; then
            return 0
        fi
        rm -f "$dest"
    fi
    # fsck.erofs has no --offset, so it is only a fallback for a plain image.
    if [ "$off" = "0" ] && command -v fsck.erofs >/dev/null 2>&1; then
        tmp=$(mktemp -d "${TMPDIR:-/tmp}/erofs.XXXXXX") || return 1
        set +e
        fsck.erofs --extract="$tmp" --path="/${inner%/*}" "$img" >/dev/null 2>&1
        rc=$?
        set -e
        found=$(find "$tmp" -type f -name "$(basename "$inner")" -print -quit 2>/dev/null)
        if [ -n "$found" ]; then
            cp "$found" "$dest" && rm -rf "$tmp" && return 0
        fi
        rm -rf "$tmp"
        [ "$rc" = 0 ] && return 1
    fi
    return 1
}

# ---------------------------------------------------------------------- report
FAILED=0

check_jar() {  # file, class, expected size, expected sha, label
    local file=$1 class=$2 size=$3 sha=$4 label=$5
    local got_size got_sha dex note=""
    got_size=$(stat -c '%s' "$file")
    got_sha=$(fp_sha256 "$file")

    unzip -tq "$file" >/dev/null 2>&1 || {
        say "$label  FAUX: ce n'est pas un zip lisible"
        FAILED=1
        return 1
    }
    if [ "$got_size" != "$size" ]; then
        note="taille ${got_size} o au lieu de ${size} o"
        if [ "$STRICT" = "1" ]; then
            say "$label  FAUX: $note"
            FAILED=1
            return 1
        fi
        warn "$label: $note (autre version de l'OTA ?)"
    fi
    if [ -n "$sha" ] && [ "$got_sha" != "$sha" ]; then
        note="sha256 ${got_sha} au lieu de ${sha}"
        if [ "$STRICT" = "1" ]; then
            say "$label  FAUX: $note"
            FAILED=1
            return 1
        fi
        warn "$label: $note (autre version de l'OTA ?)"
    fi
    dex=$(fp_find_dex "$file" "$class") || {
        say "$label  FAUX: classe $class absente"
        FAILED=1
        return 1
    }
    say "$label  ${got_size} o  sha256 ${got_sha:0:16}…${got_sha: -8}  ${dex}  ${class}"
    return 0
}

# ------------------------------------------------------------------- main loop
if [ "$CHECK" = "0" ]; then
    mkdir -p "$OUT" || die "impossible de créer $OUT"
fi
# The erofs tools are only needed when the jars come out of an image. A tree
# that already holds them needs none.
if [ -n "$IMAGE" ]; then
    command -v dump.erofs >/dev/null 2>&1 || command -v fsck.erofs >/dev/null 2>&1 || \
        die "dump.erofs et fsck.erofs sont absents (paquet erofs-utils). Sans eux,
  extraire /system/framework avec fsck.erofs, puis passer --tree."
fi

[ -n "$IMAGE" ] && say "image:   $IMAGE (EROFS, offset $OFFSET)"
say "sortie:  $OUT"

extract_jar() {  # inner path, class, size, sha, label
    local inner=$1 class=$2 size=$3 sha=$4 label=$5
    local name dest
    name=$(basename "$inner")
    dest="$OUT/$name"

    if [ "$CHECK" = "1" ]; then
        if [ -f "$dest" ]; then
            say "$name  présent dans $OUT"
        else
            say "$name  à extraire depuis ${IMAGE:-$TREE}"
        fi
        return 0
    fi

    if [ -f "$dest" ] && [ "$FORCE" = "0" ]; then
        if unzip -tq "$dest" >/dev/null 2>&1 && fp_find_dex "$dest" "$class" >/dev/null 2>&1; then
            say "$name  déjà extrait et lisible. Rien à faire."
            check_jar "$dest" "$class" "$size" "$sha" "$label"
            return 0
        fi
        warn "$name existe mais ne contient pas $class: extraction de nouveau"
    fi

    if [ -n "$IMAGE" ]; then
        say "extraction: $inner -> $dest"
        extract_one "$IMAGE" "$inner" "$dest" "$OFFSET" || {
            say "$label  ÉCHEC: dump.erofs et fsck.erofs n'ont pas rendu $inner"
            FAILED=1
            return 1
        }
    else
        if [ ! -f "$TREE/$inner" ]; then
            say "$label  ÉCHEC: ni $dest ni $TREE/$inner"
            FAILED=1
            return 1
        fi
        say "copie: $TREE/$inner -> $dest"
        cp -f "$TREE/$inner" "$dest" || {
            say "$label  ÉCHEC: copie impossible"
            FAILED=1
            return 1
        }
    fi
    check_jar "$dest" "$class" "$size" "$sha" "$label"
}

extract_jar "system/framework/services.jar" \
    "$FP_SERVICES_CLASS" "$FP_SERVICES_SIZE" "$FP_SERVICES_SHA" "$FP_SERVICES_NAME" || :
extract_jar "system/framework/framework.jar" \
    "$FP_FRAMEWORK_CLASS" "$FP_FRAMEWORK_SIZE" "$FP_FRAMEWORK_SHA" "$FP_FRAMEWORK_NAME" || :

if [ "$CHECK" = "0" ]; then
    ( cd "$OUT" && sha256sum services.jar framework.jar > jars.sha256 ) 2>/dev/null || {
        warn "impossible d'écrire $OUT/jars.sha256"
    }
fi

say
if [ "$FAILED" != "0" ]; then
    say "FRAMEWORK-PATCH: ÉCHEC - au moins un jarre n'est pas lisible."
    exit 1
fi
say "Extraction prête. Ensuite :"
say "  bash $HERE/02-patch-services.sh --tree <arbre> --apply"
say "  bash $HERE/03-patch-framework.sh --tree <arbre> --apply"
