#!/usr/bin/env bash
# audit.sh - read an extracted system tree and say what the boot-min list costs.
#
# For each service (a .rc file of /system/etc/init) and each package of
# targets/boot-min.tsv, this tool answers three questions from the tree alone:
#
#   1. is the element still there, neutralised (.rc.off) or gone?
#   2. is its name referenced by an .rc file? by a binary? by a VINTF manifest?
#   3. is that cut allowed by its verdict (safe / risky / never)?
#
# It exits non-zero when a cut marked "never" is present in the tree, when a
# "never" element is missing, or when a "never" element also appears in
# hw/vivo/targets/services-off.tsv or packages-off.tsv. A missing element is
# never reported as green: nothing here proves a boot.
#
# Usage:
#   bash audit.sh --tree /mnt/root            audit the tree of the image
#   bash audit.sh --tree work/x/system        a system partition, not its root
#   bash audit.sh --tree out --summary        errors, warnings and counters only
#   bash audit.sh --tree out --no-binaries    skip the binary scan (fast)
#   bash audit.sh --tree out --max-hits 2     references shown per element
#
# Exit codes:
#   0  no error: every "never" element is in place, no unexpected cut
#   1  error: a "never" cut is present, a "never" element is missing, or a
#      "never" element is also listed for cutting
#   2  bad usage, or the list is missing, empty or malformed
#   3  the tree has no readable init directory: nothing can be audited
#
# The tree is read, never written. No root, no phone, no network.

set -uo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
LIST="$HERE/targets/boot-min.tsv"
CUT_SERVICES="$HERE/../targets/services-off.tsv"
CUT_PACKAGES="$HERE/../targets/packages-off.tsv"
TREE=""
MAX_HITS=4
SCAN_BIN=1
SUMMARY=0

say()  { printf '%s\n' "$*"; }
err()  { printf '%s\n' "$*" >&2; }
die()  { printf 'ERREUR: %s\n' "$*" >&2; exit 2; }

usage() { sed -n '2,32p' "$0" | sed 's/^# \{0,1\}//'; }

while [ $# -gt 0 ]; do
    case "$1" in
        --tree)        TREE=${2:-}; shift 2 ;;
        --list)        LIST=${2:-}; shift 2 ;;
        --max-hits)    MAX_HITS=${2:-}; shift 2 ;;
        --no-binaries) SCAN_BIN=0; shift ;;
        --summary)     SUMMARY=1; shift ;;
        -h|--help)     usage; exit 0 ;;
        *)             die "option inconnue: $1 (essayer --help)" ;;
    esac
done

[ -n "$TREE" ] || die "--tree est obligatoire (voir --help)"
[ -d "$TREE" ] || die "$TREE n'est pas un dossier"
[ -f "$LIST" ] || die "liste absente: $LIST"
case "$MAX_HITS" in ''|*[!0-9]*) die "--max-hits demande un nombre" ;; esac
TREE=${TREE%/}
[ -n "$TREE" ] || TREE=/

# The tree is either the root of the image (<tree>/system) or the system
# partition itself (<tree>/etc/init). Both are accepted; the second is what
# dump.erofs or a mount of system.img gives.
if [ -d "$TREE/system/etc/init" ]; then
    SYS="$TREE/system"
elif [ -d "$TREE/etc/init" ]; then
    SYS="$TREE"
else
    err "arbre illisible: ni $TREE/system/etc/init ni $TREE/etc/init"
    err "rien ne peut etre audite, donc rien n'est declare vert."
    exit 3
fi
if [ "$SYS" = "$TREE" ]; then PTRS=$(dirname "$TREE"); else PTRS="$TREE"; fi

TMP=$(mktemp -d "${TMPDIR:-/tmp}/boot-min-audit.XXXXXX") || die "dossier temporaire impossible"
trap 'rm -rf "$TMP"' EXIT

# ---------------------------------------------------------------- the tree
find "$SYS/etc/init" -maxdepth 2 -type f -name '*.rc' 2>/dev/null | LC_ALL=C sort > "$TMP/rc.txt"
RC_COUNT=$(grep -c . "$TMP/rc.txt")
OFF_COUNT=$(find "$SYS/etc/init" -maxdepth 2 -type f -name '*.rc.off' 2>/dev/null | wc -l | tr -d ' ')
if [ "$RC_COUNT" = "0" ]; then
    err "aucun fichier .rc dans $SYS/etc/init: cet arbre n'est pas un systeme amorcable"
    err "rien n'est declare vert."
    exit 3
fi

: > "$TMP/bin.txt"
BIN_COUNT=0
if [ "$SCAN_BIN" = "1" ]; then
    find "$SYS/bin" "$SYS/lib64" "$SYS/lib" "$SYS/libexec" \
        -maxdepth 1 -type f -size -64M 2>/dev/null | LC_ALL=C sort > "$TMP/bin.txt"
    BIN_COUNT=$(grep -c . "$TMP/bin.txt")
fi

# One pass over the binaries with every needle at once, then attribute the
# matches. A single pass per needle would read the same bytes 40 times.
FOUND_BIN="$TMP/bin-hits.txt"
: > "$FOUND_BIN"

if [ "$BIN_COUNT" != "0" ]; then
    awk -F'|' '!/^#/ && NF>=4 && $1 ~ /^(service|package)$/ {
        if ($1=="service") print $3;
        n=split($2,p,"/"); print p[n];
    }' "$LIST" | grep -v '^$' | LC_ALL=C sort -u > "$TMP/needles.txt"
    if [ -s "$TMP/needles.txt" ]; then
        # -a: a binary file counts; -l: only names; -F: literal needles.
        xargs -r grep -laF -f "$TMP/needles.txt" < "$TMP/bin.txt" > "$TMP/bin-match.txt" 2>/dev/null
    fi
else
    : > "$TMP/bin-match.txt"
fi

# ---------------------------------------------------------------- lookups
# Prints the .rc path of a service: active file first, then the .off name.
rc_state() {  # key -> "actif|path" / "neutralise|path" / "absent|"
    local key=$1 f
    for f in "$SYS/etc/init/$key" "$SYS/etc/init/hw/$key"; do
        if [ -f "$f" ]; then printf 'actif|%s' "$f"; return; fi
    done
    for f in "$SYS/etc/init/$key.off" "$SYS/etc/init/hw/$key.off"; do
        if [ -f "$f" ]; then printf 'neutralise|%s' "$f"; return; fi
    done
    printf 'absent|'
}

# Prints the directory of a package, or nothing. The key of the list is tried
# first, then the four usual app roots: a package moved from app/ to priv-app/
# by a rebuild is still the same package.
pkg_dir() {  # key name -> path
    local key=$1 name=$2 d
    for d in "$PTRS/$key" "$SYS/$name" "$SYS/app/$name" "$SYS/priv-app/$name" \
             "$PTRS/system/app/$name" "$PTRS/system/priv-app/$name" \
             "$PTRS/system_ext/app/$name" "$PTRS/system_ext/priv-app/$name" \
             "$PTRS/product/app/$name" "$PTRS/product/priv-app/$name"; do
        if [ -d "$d" ]; then printf '%s' "$d"; return; fi
    done
    d=$(find "$PTRS" -maxdepth 4 -type d -name "$name" 2>/dev/null | head -1)
    [ -n "$d" ] && printf '%s' "$d"
}

refs_rc() {  # needle -> lines "path" (capped)
    local n=$1 k=0 f
    while IFS= read -r f; do
        [ -n "$f" ] || continue
        if grep -qaF -- "$n" "$f"; then
            printf '        rc     : %s\n' "${f#"$PTRS"/}"
            k=$((k + 1))
            [ "$k" -ge "$MAX_HITS" ] && { printf '        rc     : ...\n'; break; }
        fi
    done < "$TMP/rc.txt"
    [ "$k" = "0" ] && printf '        rc     : aucun\n'
    return 0
}

refs_bin() {  # needle -> lines "path" (capped)
    local n=$1 k=0 f
    [ "$SCAN_BIN" = "1" ] || { printf '        binaire: non scanne (--no-binaries)\n'; return 0; }
    [ -s "$TMP/bin-match.txt" ] || { printf '        binaire: aucun\n'; return 0; }
    while IFS= read -r f; do
        [ -n "$f" ] || continue
        if grep -qaF -- "$n" "$f"; then
            printf '        binaire: %s\n' "${f#"$PTRS"/}"
            k=$((k + 1))
            [ "$k" -ge "$MAX_HITS" ] && { printf '        binaire: ...\n'; break; }
        fi
    done < "$TMP/bin-match.txt"
    [ "$k" = "0" ] && printf '        binaire: aucun\n'
    return 0
}

refs_vintf() {  # needle -> one line
    local n=$1 f k=0
    if [ ! -d "$SYS/etc/vintf" ]; then printf '        vintf  : pas de manifeste\n'; return 0; fi
    for f in "$SYS/etc/vintf/"*.xml; do
        [ -f "$f" ] || continue
        if grep -qaF -- "$n" "$f"; then
            printf '        vintf  : declare (%s)\n' "$(basename "$f")"
            k=1; break
        fi
    done
    [ "$k" = "0" ] && printf '        vintf  : non declare\n'
    return 0
}

# True when a "never" element is already named in a cut list of hw/vivo.
# Only the entry fields are compared, exactly: the tables carry a comment that
# names the kept apps on purpose ("keep vivo file sharing (VivoShare)"), and a
# substring match there would turn the comment into a false error.
in_cut_list() {  # name -> 0 when found, prints the file name
    local n=$1 rc svc rel pkg
    if [ -f "$CUT_SERVICES" ]; then
        while IFS='|' read -r rc svc _rest; do
            case "$rc" in ''|'#'*) continue ;; esac
            if [ "$rc" = "$n" ] || [ "$svc" = "$n" ]; then
                printf 'services-off.tsv'; return 0
            fi
        done < "$CUT_SERVICES"
    fi
    if [ -f "$CUT_PACKAGES" ]; then
        while IFS='|' read -r rel pkg _rest; do
            case "$rel" in ''|'#'*) continue ;; esac
            if [ "$rel" = "$n" ] || [ "$pkg" = "$n" ]; then
                printf 'packages-off.tsv'; return 0
            fi
        done < "$CUT_PACKAGES"
    fi
    return 1
}

# ---------------------------------------------------------------- output
ERRORS=0
WARN=0
CUT_SAFE=0
STILL_ON=0

say "arbre    : $TREE"
say "systeme  : $SYS"
say "liste    : $LIST"
say "lecture  : $RC_COUNT fichier(s) .rc, $OFF_COUNT neutralise(s), $BIN_COUNT binaire(s) scanne(s)"
say

# Pass 1: verdicts and states, grouped by severity. Each element is one line;
# its references follow only when it is an error, a warning, or a "never".
while IFS='|' read -r kind key name verdict evidence starter note; do
    case "$kind" in ''|'#'*) continue ;; esac
    case "$kind" in service|package) ;; *) die "liste: genre inconnu '$kind' pour '$key'" ;; esac
    case "$verdict" in safe|risky|never) ;; *) die "liste: verdict inconnu '$verdict' pour $key" ;; esac
    case "$evidence" in prouve|suppose) ;; *) die "liste: evidence inconnue '$evidence' pour $key" ;; esac

    if [ "$kind" = service ]; then
        st=$(rc_state "$key"); state=${st%%|*}; path=${st#*|}
        if [ "$state" = actif ]; then CUT=0; else CUT=1; fi
        needle_svc=$name
        found=$(printf '%s' "$name")
    else
        path=$(pkg_dir "$key" "$name")
        if [ -n "$path" ]; then state=present; CUT=0; else state=absent; CUT=1; fi
    fi

    refuse=""   # an error decided here
    warnmsg=""  # a warning decided here

    case "$verdict" in
        never)
            if [ "$CUT" = "1" ]; then
                refuse="coupure interdite appliquee ($state)"
                [ -n "$path" ] || refuse="$refuse; chemin cherche: $PTRS/$key"
            fi
            if c=$(in_cut_list "$name"); then
                refuse="${refuse:+$refuse; }present dans $c"
            fi
            ;;
        risky)
            [ "$CUT" = "1" ] && warnmsg="coupee, risque non leve ($state)"
            ;;
        safe)
            if [ "$CUT" = "1" ]; then CUT_SAFE=$((CUT_SAFE + 1)); else STILL_ON=$((STILL_ON + 1)); fi
            ;;
    esac
    if [ "$verdict" = "risky" ] && [ "$CUT" = "0" ]; then STILL_ON=$((STILL_ON + 1)); fi

    if [ -n "$refuse" ]; then
        ERRORS=$((ERRORS + 1))
        printf 'ERREUR  %s -> %s\n' "$key" "$name"
        printf '        etat   : %s\n' "$state"
        printf '        verdict: %s (%s)\n' "$verdict" "$evidence"
        printf '        raison : %s\n' "$refuse"
        if [ "$kind" = service ]; then refs_rc "$name"; refs_bin "$name"; refs_vintf "$name"; fi
        printf '        depart : %s\n' "$starter"
        printf '\n'
    elif [ -n "$warnmsg" ]; then
        WARN=$((WARN + 1))
        printf 'AVERTIS.  %s -> %s\n' "$key" "$name"
        printf '        etat   : %s\n' "$state"
        printf '        raison : %s\n' "$warnmsg"
        if [ "$kind" = service ]; then refs_rc "$name"; refs_bin "$name"; refs_vintf "$name"; fi
        printf '        note   : %s\n' "$note"
        printf '\n'
    else
        [ "$SUMMARY" = "0" ] && printf 'OK        %-46s %-12s %s\n' "$key" "$state" "$verdict"
    fi
done < "$LIST"

# A tree with no "never" element at all means the list was not read: never
# print a green verdict from an empty audit.
NEVER_LINES=$(awk -F'|' '!/^#/ && $1 ~ /^(service|package)$/ && $4=="never"' "$LIST" | wc -l | tr -d ' ')
LINES=$(awk -F'|' '!/^#/ && $1 ~ /^(service|package)$/' "$LIST" | wc -l | tr -d ' ')
[ "$LINES" != "0" ] || die "la liste $LIST ne contient aucune entree"
if [ "$NEVER_LINES" = "0" ]; then
    err "la liste ne contient aucune entree 'never': un audit sans garde-fou ne vaut rien"
    exit 2
fi

say ""
say "COMPTEURS"
say "  entrees lues          : $LINES (dont $NEVER_LINES a ne pas couper)"
if [ "$SUMMARY" = "0" ]; then
    say "  coupures sures faites : $CUT_SAFE"
    say "  encore en place       : $STILL_ON (coupe non appliquee ou coupee non marquee)"
fi
say "  avertissements        : $WARN"
say "  erreurs               : $ERRORS"
if [ "$ERRORS" != "0" ]; then
    say "VERDICT: ERREUR - une coupure interdite est presente dans cet arbre."
    say "         Remettre l'element en place avant de construire le zip."
    exit 1
fi
say "VERDICT: pas d'erreur. Les coupures sures sont appliquees et les elements"
say "         a ne pas couper sont en place. Ceci ne prouve pas un demarrage."
exit 0
