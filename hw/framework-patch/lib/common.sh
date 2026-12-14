#!/usr/bin/env bash
# Shared helpers for hw/framework-patch/*.sh. Sourced, never run.
#
# The two patches of this folder, and every value needed to check them, are
# defined here once:
#
#   services.jar   Lcom/android/server/display/LogicalDisplayMapper;
#                  updateLogicalDisplaysLocked()V -> return-void.
#                  The overloads (I)V and (IZ)V must stay byte for byte.
#   framework.jar  Landroid/os/vibrator/PrebakedSegment;
#                  getEffectId()I -> const/4 v0, 0x0 ; return v0.
#
# The numbers behind these choices are in docs/FRAMEWORK-PATCH.md. They were
# measured on the vivo OriginOS 7 image of 2026-09-19 (PD2609, SDK 37); the
# repository does not hold the jars, the build extracts them again.

FP_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
FP_DEXPATCH="$FP_DIR/lib/dexpatch.py"
FP_MKDEX="$FP_DIR/lib/mkdex.py"

FP_SERVICES_NAME=services.jar
FP_SERVICES_CLASS='Lcom/android/server/display/LogicalDisplayMapper;'
FP_SERVICES_METHOD=updateLogicalDisplaysLocked
FP_SERVICES_PROTO='()V'
FP_SERVICES_BODY=void
FP_SERVICES_LABEL='LogicalDisplayMapper.updateLogicalDisplaysLocked()V'
FP_SERVICES_EXTRA='(I)V (IZ)V'

FP_FRAMEWORK_NAME=framework.jar
FP_FRAMEWORK_CLASS='Landroid/os/vibrator/PrebakedSegment;'
FP_FRAMEWORK_METHOD=getEffectId
FP_FRAMEWORK_PROTO='()I'
FP_FRAMEWORK_BODY=zero
FP_FRAMEWORK_LABEL='PrebakedSegment.getEffectId()I'
FP_FRAMEWORK_EXTRA=''

# Measured sizes. The SHA-256 of services.jar is known; the one of
# framework.jar was not measured, so its line stays empty and the check only
# looks at the size. --strict turns a size mismatch into an error.
FP_SERVICES_SIZE=38433461
FP_SERVICES_SHA=92b124462bc0a177dda7e87ebcb400d2d87f64688b4a0efeb1ca1f48f05cf57a
# framework.jar: 55 040 417 bytes, sha256 measured in BOOT-PATCHES §4.5 (the
# same image, before and after a --revert there).
FP_FRAMEWORK_SIZE=55040417
FP_FRAMEWORK_SHA=ed41413d7ec4b8e43bfc9424a451dfc6d8922e4b5a4e35745129224ae600c29a

say() { printf '%s\n' "$*"; }
warn() { printf 'AVERTISSEMENT: %s\n' "$*" >&2; }
die() { printf 'ERREUR: %s\n' "$*" >&2; exit 2; }

usage() { sed -n "$2,$3p" "$1"; }

fp_require() {
    local tool
    for tool in "$@"; do
        command -v "$tool" >/dev/null 2>&1 || die "$tool est absent. Installer $tool, puis relancer."
    done
}

fp_sha256() { sha256sum "$1" | cut -d' ' -f1; }

# Print the name of the classes*.dex that DEFINES DESC. One line, no output
# when the class is absent.
#
# The string of a descriptor is also present in every DEX that only references
# the class. A grep alone would pick the first such DEX and the patch would
# then fail on a DEX that has no class_def for it, so each candidate is read
# again by dexpatch.py defines, which looks at the class_defs table.
fp_find_dex() {
    local jar=$1 class=$2 dex
    while IFS= read -r dex; do
        unzip -p "$jar" "$dex" 2>/dev/null | grep -a -q -F "$class" || continue
        if unzip -p "$jar" "$dex" 2>/dev/null \
                | python3 "$FP_DEXPATCH" defines - --class "$class" >/dev/null 2>&1; then
            printf '%s\n' "$dex"
            return 0
        fi
    done < <(unzip -Z1 "$jar" | grep -E '^classes[0-9]*\.dex$' | LC_ALL=C sort)
    return 1
}

fp_state_default() {
    local tree=$1 jar=$2
    if [ -n "$tree" ]; then
        printf '%s/.framework-patch\n' "${tree%/}"
    else
        printf '%s\n' "$PWD/work/framework-patch"
    fi
}

# Records: jar<TAB>label<TAB>before<TAB>after<TAB>backup
fp_record() {
    local state=$1 jar=$2 label=$3 before=$4 after=$5 backup=$6 file="$state/applied.tsv"
    mkdir -p "$state" || die "impossible de créer $state"
    [ -f "$file" ] && grep -v -F "$jar	" "$file" > "$file.tmp" || : > "$file.tmp"
    printf '%s\t%s\t%s\t%s\t%s\n' "$jar" "$label" "$before" "$after" "$backup" >> "$file.tmp"
    mv "$file.tmp" "$file"
}

fp_record_field() {
    local state=$1 jar=$2 field=$3 file="$state/applied.tsv"
    [ -f "$file" ] || return 0
    awk -F'\t' -v j="$jar" -v f="$field" '$1==j {print $f}' "$file"
}

# Check one method body in a jar. Prints one line, returns 0 when patched.
# EXTRAS holds prototypes that must be intact; the check compares them with the
# backup when there is one.
fp_check_jar() {
    local jar=$1 class=$2 method=$3 proto=$4 body=$5 extras=$6 label=$7 state=$8
    local dex work p now was dirty=0
    [ -f "$jar" ] || { say "ABSENT   $label ($jar)"; return 1; }
    unzip -tq "$jar" >/dev/null 2>&1 || { say "CASSE    $label: $jar n'est pas un zip valide"; return 1; }
    dex=$(fp_find_dex "$jar" "$class") || {
        say "NON PATCHÉ $label: classe $class absente de $jar"
        return 1
    }
    work="$state/work/check"
    rm -rf "$work"
    mkdir -p "$work" || die "impossible de créer $work"
    unzip -p "$jar" "$dex" > "$work/live.dex" || die "impossible de lire $dex dans $jar"

    if ! python3 "$FP_DEXPATCH" check "$work/live.dex" --class "$class" --method "$method" \
            --proto "$proto" --body "$body" > "$work/check.txt" 2>&1; then
        sed 's/^/         /' "$work/check.txt"
        say "NON PATCHÉ $label ($dex)"
        rm -rf "$work"
        return 1
    fi

    # Overloads: compare with the backup jar when this folder made one.
    local backup
    backup=$(fp_record_field "$state" "$(cd "$(dirname "$jar")" && pwd)/$(basename "$jar")" 5)
    [ -n "$backup" ] || backup=$(fp_record_field "$state" "$jar" 5)
    if [ -n "$extras" ] && [ -n "$backup" ] && [ -f "$backup" ]; then
        local bdex
        bdex=$(fp_find_dex "$backup" "$class") || die "classe $class absente de la sauvegarde $backup"
        unzip -p "$backup" "$bdex" > "$work/backup.dex" || die "impossible de lire la sauvegarde"
        for p in $extras; do
            was=$(python3 "$FP_DEXPATCH" codehash "$work/backup.dex" --class "$class" \
                  --method "$method" --proto "$p" 2>/dev/null || echo missing)
            now=$(python3 "$FP_DEXPATCH" codehash "$work/live.dex" --class "$class" \
                  --method "$method" --proto "$p" 2>/dev/null || echo missing)
            if [ "$was" != "$now" ]; then
                say "SURCHARGE MODIFIÉE $method$p dans $jar"
                dirty=1
            fi
        done
    fi
    say "PATCHÉ   $label ($dex)"
    rm -rf "$work"
    [ "$dirty" = 0 ] || return 1
    return 0
}

# Patch one jar.
#   fp_patch_jar JAR CLASS METHOD PROTO BODY EXTRAS MODE STATE LABEL
# MODE: dry (report), apply (write), revert (restore the backup).
fp_patch_jar() {
    local jar=$1 class=$2 method=$3 proto=$4 body=$5 extras=$6 mode=$7 state=$8 label=$9
    local dex work name backup before after entry_before entry_after rc out p
    local was now

    [ -f "$jar" ] || die "jarre absent: $jar. Lancer 01-extract-jars.sh avant."
    unzip -tq "$jar" >/dev/null 2>&1 || die "$jar n'est pas un zip valide"
    dex=$(fp_find_dex "$jar" "$class") || die "classe $class absente de $jar"

    name=$(basename "$jar")
    backup="$state/backup/$name"
    jar=$(cd "$(dirname "$jar")" && pwd)/$name

    if [ "$mode" = revert ]; then
        if [ -f "$backup" ]; then
            cp -a "$backup" "$jar" || die "impossible de restaurer $jar"
            rm -f "$backup"
            if [ -f "$state/applied.tsv" ]; then
                grep -v -F "$jar	" "$state/applied.tsv" > "$state/applied.tsv.tmp" || :
                mv "$state/applied.tsv.tmp" "$state/applied.tsv"
            fi
            say "restauré: $jar"
        else
            say "aucune sauvegarde pour $jar: rien à annuler"
        fi
        return 0
    fi

    work="$state/work/$name"
    rm -rf "$work"
    mkdir -p "$work" || die "impossible de créer $work"
    unzip -p "$jar" "$dex" > "$work/orig.dex" || die "impossible de lire $dex dans $jar"
    cp "$work/orig.dex" "$work/new.dex"

    say "jarre:  $jar"
    say "dex:    $dex"
    say "cible:  $label"
    say "patch:  $body"

    if python3 "$FP_DEXPATCH" check "$work/orig.dex" --class "$class" --method "$method" \
            --proto "$proto" --body "$body" >/dev/null 2>&1; then
        if [ "$mode" = apply ]; then
            say "  déjà patché. Rien à faire."
        else
            say "  déjà patché."
        fi
        rm -rf "$work"
        return 0
    fi

    if [ "$mode" = dry ]; then
        say "  à patcher. Relancer avec --apply."
        rm -rf "$work"
        return 0
    fi

    before=$(fp_sha256 "$jar")
    local prev
    prev=$(fp_record_field "$state" "$jar" 4)
    if [ -n "$prev" ] && [ "$prev" != "$before" ]; then
        die "$jar a changé depuis son patch ($before au lieu de $prev). Lancer --revert d'abord."
    fi
    mkdir -p "$state/backup" || die "impossible de créer $state/backup"
    [ -f "$backup" ] || cp -a "$jar" "$backup" || die "sauvegarde impossible: $backup"

    # Hashes of the methods that must not move (the overloads).
    : > "$work/extras.before"
    for p in $extras; do
        was=$(python3 "$FP_DEXPATCH" codehash "$work/new.dex" --class "$class" \
              --method "$method" --proto "$p" 2>/dev/null) || \
            die "la surcharge $method$p est absente de $jar: le patch refuserait de couvrir la mauvaise méthode"
        printf '%s %s\n' "$p" "$was" >> "$work/extras.before"
    done

    set +e
    out=$(python3 "$FP_DEXPATCH" patch "$work/new.dex" --class "$class" --method "$method" \
          --proto "$proto" --body "$body" 2>&1)
    rc=$?
    set -e
    printf '%s\n' "$out" | sed 's/^/  /'
    if [ "$rc" = 5 ]; then
        say "  déjà patché."
        rm -rf "$work"
        return 0
    fi
    [ "$rc" = 0 ] || die "le patch a échoué (code $rc). Aucun fichier écrit."

    python3 "$FP_DEXPATCH" check "$work/new.dex" --class "$class" --method "$method" \
        --proto "$proto" --body "$body" >/dev/null || die "l'instruction n'est pas dans le DEX patché"

    while read -r p was; do
        now=$(python3 "$FP_DEXPATCH" codehash "$work/new.dex" --class "$class" \
              --method "$method" --proto "$p" 2>/dev/null || echo missing)
        [ "$was" = "$now" ] || die "la surcharge $method$p a changé: le patch est refusé"
    done < "$work/extras.before"

    # Rebuild the jar: the DEX is replaced, every other entry is kept.
    entry_before=$(unzip -Z1 "$jar" | wc -l)
    cp -f "$jar" "$work/new.jar" || die "copie du jarre impossible"
    zip -q -d "$work/new.jar" "$dex" || die "impossible de retirer $dex du jarre"
    cp "$work/new.dex" "$work/$dex" || die "impossible de préparer $dex"
    ( cd "$work" && zip -q -X "new.jar" "$dex" ) || die "impossible de remettre $dex dans le jarre"
    unzip -tq "$work/new.jar" >/dev/null || die "le jarre reconstruit échoue unzip -t"
    entry_after=$(unzip -Z1 "$work/new.jar" | wc -l)
    [ "$entry_before" = "$entry_after" ] || \
        die "le nombre d'entrées du jarre a changé: $entry_before -> $entry_after"

    # Final check on the file that will be installed, read back from the jar.
    unzip -p "$work/new.jar" "$dex" > "$work/final.dex" || die "impossible de relire $dex"
    python3 "$FP_DEXPATCH" check "$work/final.dex" --class "$class" --method "$method" \
        --proto "$proto" --body "$body" >/dev/null || die "l'instruction a disparu du jarre reconstruit"
    while read -r p was; do
        now=$(python3 "$FP_DEXPATCH" codehash "$work/final.dex" --class "$class" \
              --method "$method" --proto "$p" 2>/dev/null || echo missing)
        [ "$was" = "$now" ] || die "la surcharge $method$p a changé dans le jarre reconstruit"
    done < "$work/extras.before"

    cp -f "$work/new.jar" "$jar" || die "impossible d'installer $jar"
    after=$(fp_sha256 "$jar")
    fp_record "$state" "$jar" "$label" "$before" "$after" "$backup"
    say "  avant: $before"
    say "  après: $after"
    say "  installé: $jar"
    rm -rf "$work"
}
