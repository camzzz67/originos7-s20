#!/usr/bin/env bash
# Neutralise the vivo services that cannot work on a Samsung S20 (x1s).
#
# Usage:
#   neutralize-boot-services.sh --tree <mounted system tree> --check
#   neutralize-boot-services.sh --tree <mounted system tree> --apply
#   neutralize-boot-services.sh --tree <mounted system tree> --revert
#   neutralize-boot-services.sh --tree <tree> --check --with-packages
#
# The tree is the root of the image once mounted: <tree>/system, <tree>/vendor.
#
# --check   report only. Writes nothing. Exit 3 if the tree is not the vivo one.
# --apply   rename each listed .rc file to .rc.off (init ignores it) and move
#           each listed package to the backup directory.
# --revert  put every file and package back, from the .off names and the
#           backup directory.
#
# The lists are targets/services-off.tsv and targets/packages-off.tsv, fields
# separated by a pipe. Each line needs a reason and a source. A target that is
# absent is an error, not a success, unless this script already moved it.
#
# Measured on the vivo OTA of 2026-09-19 (system, SDK 37, build PD2609).

set -euo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
SERVICES="$HERE/targets/services-off.tsv"
PACKAGES="$HERE/targets/packages-off.tsv"

MODE=check
TREE=""
BACKUP=""
WITH_PACKAGES=0
ONLY=""

say() { printf '%s\n' "$*"; }
die() { printf 'ERREUR: %s\n' "$*" >&2; exit 2; }

usage() { sed -n '2,24p' "$0"; }

while [ $# -gt 0 ]; do
    case "$1" in
        --tree) TREE=${2:-}; shift 2 ;;
        --backup) BACKUP=${2:-}; shift 2 ;;
        --check) MODE=check; shift ;;
        --apply) MODE=apply; shift ;;
        --revert) MODE=revert; shift ;;
        --with-packages) WITH_PACKAGES=1; shift ;;
        --only) ONLY=${2:-}; shift 2 ;;
        -h|--help) usage; exit 0 ;;
        *) die "option inconnue: $1 (essayer --help)" ;;
    esac
done

[ -n "$TREE" ] || die "--tree est obligatoire"
[ -d "$TREE" ] || die "$TREE n'est pas un dossier"
[ -f "$SERVICES" ] || die "liste absente: $SERVICES"
[ -f "$PACKAGES" ] || die "liste absente: $PACKAGES"

# A tree made by tools/verify carries FIXTURE-MARKER. Only --check, run by the
# verification, may read it: a real run must never rename files in a fake tree.
if [ -e "$TREE/FIXTURE-MARKER" ]; then
    if [ "${ORIGINOS_FIXTURE:-0}" != "1" ] || [ "$MODE" != "check" ]; then
        die "refus: $TREE est une fausse entree de verification (FIXTURE-MARKER)"
    fi
fi
TREE=${TREE%/}
[ -n "$TREE" ] || TREE=/
if [ "$TREE" = "/" ]; then TREENAME=root; else TREENAME=$(basename "$TREE"); fi

# ---------------------------------------------------------------- guard
# Independent facts must name the vivo system. One missing fact stops every
# mode, --check included: a wrong tree must never look "already done".
recognise() {
    local bp="$TREE/system/build.prop"
    [ -f "$bp" ] || return 1
    grep -q '^ro.build.version.sdk=37' "$bp" || return 1
    grep -q '^ro.system.build.fingerprint=vivo/' "$bp" || return 1
    [ -f "$TREE/system/etc/init/hw/init.rc" ] || return 1
    # vdfs.rc is a vivo file this script never touches: it proves the tree is
    # still the same after an --apply, so --check and --revert keep working.
    [ -f "$TREE/system/etc/init/vdfs.rc" ] || return 1
    return 0
}

if ! recognise; then
    say "systeme non reconnu: $TREE"
    say "il faut system/build.prop avec ro.build.version.sdk=37 et"
    say "ro.system.build.fingerprint=vivo/, puis system/etc/init/hw/init.rc."
    exit 3
fi

if [ -z "$BACKUP" ]; then
    if [ "$TREE" = "/" ]; then
        BACKUP="$PWD/vivo-off-root"
    else
        BACKUP="$(dirname "$TREE")/vivo-off-$TREENAME"
    fi
fi
case "$BACKUP/" in
    "$TREE"/*) die "le dossier de sauvegarde $BACKUP est dans l'arbre; en choisir un autre avec --backup" ;;
esac

# ---------------------------------------------------------------- helpers
want() {
    [ -z "$ONLY" ] || [ "$ONLY" = "$1" ]
}

rows_services() {
    while IFS='|' read -r rc svc reason source; do
        case "$rc" in ''|'#'*) continue ;; esac
        [ -n "${svc:-}" ] || continue
        printf '%s|%s|%s\n' "$rc" "$svc" "$reason"
    done < "$SERVICES"
}

rows_packages() {
    while IFS='|' read -r rel pkg reason source; do
        case "$rel" in ''|'#'*) continue ;; esac
        [ -n "${pkg:-}" ] || continue
        printf '%s|%s|%s\n' "$rel" "$pkg" "$reason"
    done < "$PACKAGES"
}

count_rc() {
    find "$TREE/system/etc/init" -maxdepth 1 -type f -name '*.rc' 2>/dev/null | wc -l
}

count_rc_off() {
    find "$TREE/system/etc/init" -maxdepth 1 -type f -name '*.rc.off' 2>/dev/null | wc -l
}

count_services_on() {
    local n=0 rc
    while IFS='|' read -r rc _svc _reason; do
        want "$rc" || continue
        [ -f "$TREE/system/etc/init/$rc" ] && n=$((n + 1))
    done < <(rows_services)
    printf '%s' "$n"
}

count_services_off() {
    local n=0 rc
    while IFS='|' read -r rc _svc _reason; do
        want "$rc" || continue
        [ -f "$TREE/system/etc/init/$rc.off" ] && n=$((n + 1))
    done < <(rows_services)
    printf '%s' "$n"
}

count_pkgs_present() {
    local n=0 rel
    while IFS='|' read -r rel _pkg _reason; do
        want "$rel" || continue
        [ -e "$TREE/$rel" ] && n=$((n + 1))
    done < <(rows_packages)
    printf '%s' "$n"
}

bytes_present() {
    local total=0 rel
    while IFS='|' read -r rel _pkg _reason; do
        want "$rel" || continue
        [ -e "$TREE/$rel" ] || continue
        total=$((total + $(du -sb "$TREE/$rel" | cut -f1)))
    done < <(rows_packages)
    printf '%s' "$total"
}

bytes_backed_up() {
    local total=0 rel b
    [ -f "$BACKUP/packages.tsv" ] || { printf '0'; return; }
    while IFS='|' read -r rel b; do
        case "$rel" in ''|'#'*) continue ;; esac
        [ -e "$BACKUP/pkgs/$rel" ] && total=$((total + b))
    done < "$BACKUP/packages.tsv"
    printf '%s' "$total"
}

to_mib() { awk -v b="$1" 'BEGIN{printf "%.1f", b/1048576}'; }

# ---------------------------------------------------------------- check
if [ "$MODE" = "check" ]; then
    say "arbre      : $TREE"
    say "sauvegarde : $BACKUP"
    say
    say "SERVICES (fichier .rc de /system/etc/init)"
    while IFS='|' read -r rc svc reason; do
        want "$rc" || continue
        if [ -f "$TREE/system/etc/init/$rc" ]; then st=actif
        elif [ -f "$TREE/system/etc/init/$rc.off" ]; then st=neutralise
        else st=absent; fi
        say "  $st  $rc  ->  $svc"
        say "          $reason"
    done < <(rows_services)
    say
    if [ "$WITH_PACKAGES" = "1" ]; then
        say "PAQUETS"
        while IFS='|' read -r rel pkg reason; do
            want "$rel" || continue
            if [ -e "$TREE/$rel" ]; then st=present
            elif [ -e "$BACKUP/pkgs/$rel" ]; then st=retire
            else st=absent; fi
            say "  $st  $rel  ($pkg)"
            say "          $reason"
        done < <(rows_packages)
        say
    fi
    say "COMPTEURS"
    say "  fichiers .rc dans /system/etc/init : $(count_rc)"
    say "  dont neutralises (.rc.off)         : $(count_rc_off)"
    say "  services de la liste actifs        : $(count_services_on)"
    say "  services de la liste neutralises   : $(count_services_off)"
    if [ "$WITH_PACKAGES" = "1" ]; then
        say "  paquets de la liste presents       : $(count_pkgs_present)"
        say "  octets presents (du -sb)           : $(bytes_present)"
        say "  octets en sauvegarde               : $(bytes_backed_up)"
    fi
    say
    say "Rien n'a ete ecrit. --apply pour appliquer."
    exit 0
fi

# ---------------------------------------------------------------- revert
if [ "$MODE" = "revert" ]; then
    [ -w "$TREE/system/etc/init" ] || die "$TREE/system/etc/init n'est pas inscriptible"
    restored=0
    if [ -f "$BACKUP/packages.tsv" ]; then
        while IFS='|' read -r rel b; do
            case "$rel" in ''|'#'*) continue ;; esac
            want "$rel" || continue
            if [ -e "$TREE/$rel" ]; then
                say "  deja present: $rel"
            elif [ -d "$BACKUP/pkgs/$rel" ]; then
                mkdir -p "$(dirname "$TREE/$rel")"
                mv "$BACKUP/pkgs/$rel" "$TREE/$rel"
                say "  restaure: $rel"
                restored=$((restored + 1))
            else
                say "  absent de la sauvegarde: $rel"
            fi
        done < "$BACKUP/packages.tsv"
        : > "$BACKUP/packages.tsv"
    fi
    while IFS='|' read -r rc _svc _reason; do
        want "$rc" || continue
        if [ -f "$TREE/system/etc/init/$rc.off" ]; then
            mv "$TREE/system/etc/init/$rc.off" "$TREE/system/etc/init/$rc"
            say "  restaure: $rc"
            restored=$((restored + 1))
        fi
    done < <(rows_services)
    say
    say "revert termine, $restored element(s) remis."
    say "  fichiers .rc actifs: $(count_rc)"
    exit 0
fi

# ---------------------------------------------------------------- apply
[ -w "$TREE/system/etc/init" ] || die "$TREE/system/etc/init n'est pas inscriptible"

changed=0
while IFS='|' read -r rc svc reason; do
    want "$rc" || continue
    f="$TREE/system/etc/init/$rc"
    if [ -f "$f" ]; then
        mv "$f" "$f.off"
        say "neutralise: $rc ($svc)"
        changed=$((changed + 1))
    elif [ -f "$f.off" ]; then
        say "deja neutralise: $rc"
    else
        die "$rc absent de l'arbre et non neutralise par ce script: verifier l'arbre"
    fi
done < <(rows_services)

if [ "$WITH_PACKAGES" = "1" ]; then
    mkdir -p "$BACKUP/pkgs"
    [ -f "$BACKUP/packages.tsv" ] || : > "$BACKUP/packages.tsv"
    while IFS='|' read -r rel pkg reason; do
        want "$rel" || continue
        if [ -e "$TREE/$rel" ]; then
            b=$(du -sb "$TREE/$rel" | cut -f1)
            mkdir -p "$BACKUP/pkgs/$(dirname "$rel")"
            mv "$TREE/$rel" "$BACKUP/pkgs/$rel"
            printf '%s|%s\n' "$rel" "$b" >> "$BACKUP/packages.tsv"
            say "retire: $rel ($pkg, $b octets)"
            changed=$((changed + 1))
        elif [ -e "$BACKUP/pkgs/$rel" ]; then
            say "deja retire: $rel"
        else
            die "$rel absent de l'arbre et absent de la sauvegarde: verifier l'arbre"
        fi
    done < <(rows_packages)
fi

say
say "services actifs de la liste: $(count_services_on), neutralises: $(count_services_off)"
say "fichiers .rc actifs: $(count_rc) (dont $(count_rc_off) en .rc.off)"
if [ "$WITH_PACKAGES" = "1" ]; then
    say "paquets retires, octets en sauvegarde: $(bytes_backed_up) soit $(to_mib "$(bytes_backed_up)") MiB"
fi
say "applique: $changed changement(s). Sauvegarde: $BACKUP"
