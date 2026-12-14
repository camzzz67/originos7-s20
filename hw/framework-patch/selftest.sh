#!/usr/bin/env bash
# Self-test of this folder, on a DEX built for the test. No jar of the ROM, no
# Java, no network: python3, unzip and zip are enough.
#
# Usage:
#   bash selftest.sh
#
# The test DEX (lib/mkdex.py) holds the two target classes and three overloads
# of updateLogicalDisplaysLocked: ()V, (I)V and (IZ)V. It is a real DEX 035,
# small enough to read in a text editor, not a vivo jar.
#
# Each test jar also carries a classes.dex that only REFERENCES the class, with
# no class_def (mkdex.py --refs). The patch must land in classes2.dex and skip
# that decoy: a real services.jar is the same, one DEX defines the class and
# the others only name it.
#
# What the test proves:
#   1. 04-verify.sh refuses the unpatched jars: exit 1;
#   2. 02 and 03 apply the two patches: exit 0, and each run writes once;
#   3. 04-verify.sh accepts the patched jars: exit 0;
#   4. the overloads ()V is patched, (I)V and (IZ)V are byte for byte equal to
#      the original, and so is the control method getEffectStrength()I;
#   5. a second --apply says "déjà patché" and changes nothing;
#   6. the jar keeps its entry count, and the entry that is not a DEX is
#      unchanged;
#   7. --revert restores the original sha256 of both jars.
#
# Exit codes: 0 every check passed, 1 at least one failed.

set -euo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=lib/common.sh
. "$HERE/lib/common.sh"

PASS=0
FAIL=0

ok() { PASS=$((PASS + 1)); say "ok    $*"; }
ko() { FAIL=$((FAIL + 1)); say "ÉCHEC $*"; }

check_rc() {  # expected, got, text
    if [ "$1" = "$2" ]; then ok "$3 (code $2)"; else ko "$3 (code $2, attendu $1)"; fi
}

W=$(mktemp -d "${TMPDIR:-/tmp}/fp-selftest.XXXXXX") || die "mktemp a échoué"
trap 'rm -rf "$W"' EXIT

fp_require unzip zip python3
say "dossier de travail: $W"
say

# ---------------------------------------------------------------- the fixture
mkdir -p "$W/jars" "$W/build/services" "$W/build/framework" "$W/pristine" "$W/state" \
    "$W/tree/system/framework" "$W/out"
python3 "$FP_MKDEX" --out "$W/build/classes2.dex" || die "mkdex.py a échoué"
python3 "$FP_MKDEX" --refs --class "$FP_SERVICES_CLASS" \
    --out "$W/build/decoy-services.dex" || die "mkdex.py --refs a échoué"
python3 "$FP_MKDEX" --refs --class "$FP_FRAMEWORK_CLASS" \
    --out "$W/build/decoy-framework.dex" || die "mkdex.py --refs a échoué"
printf 'Manifest-Version: 1.0\n\n' > "$W/build/tampon.txt"
cp "$W/build/classes2.dex" "$W/build/decoy-services.dex" "$W/build/tampon.txt" "$W/build/services/"
cp "$W/build/classes2.dex" "$W/build/decoy-framework.dex" "$W/build/tampon.txt" "$W/build/framework/"
mv "$W/build/services/decoy-services.dex" "$W/build/services/classes.dex"
mv "$W/build/framework/decoy-framework.dex" "$W/build/framework/classes.dex"
( cd "$W/build/services" && zip -q -X "$W/jars/services.jar" \
      classes.dex classes2.dex tampon.txt ) || die "création de services.jar impossible"
( cd "$W/build/framework" && zip -q -X "$W/jars/framework.jar" \
      classes.dex classes2.dex tampon.txt ) || die "création de framework.jar impossible"
cp -a "$W/jars/services.jar" "$W/pristine/services.jar"
cp -a "$W/jars/framework.jar" "$W/pristine/framework.jar"
say "fixture: $(stat -c '%s' "$W/jars/services.jar") o par jarre, 3 entrées, classes2.dex pour la classe"
say

# ------------------------------------------------- 0. 01 on an extracted tree
cp -a "$W/jars/services.jar" "$W/jars/framework.jar" "$W/tree/system/framework/"
set +e
OUT=$(bash "$HERE/01-extract-jars.sh" --tree "$W/tree" --out "$W/out" 2>&1)
RC=$?
set -e
printf '%s\n' "$OUT" | sed 's/^/      /'
check_rc 0 "$RC" "01-extract-jars copie les jarres d'un arbre extrait"
if cmp -s "$W/tree/system/framework/framework.jar" "$W/out/framework.jar"; then
    ok "01 a copié framework.jar dans --out"
else
    ko "01 n'a pas copié framework.jar"
fi
set +e
OUT=$(bash "$HERE/01-extract-jars.sh" --tree "$W/tree" --out "$W/out" --strict 2>&1)
RC=$?
set -e
check_rc 1 "$RC" "01 --strict refuse une taille qui n'est pas celle de l'OTA mesurée"
case "$OUT" in
    *"FAUX: taille"*) ok "01 --strict nomme la taille fausse" ;;
    *) ko "01 --strict ne dit pas quelle taille est fausse" ;;
esac

ENTRIES_BEFORE=$(unzip -Z1 "$W/jars/services.jar" | wc -l)
TAMPON_BEFORE=$(sha256sum "$W/build/services/tampon.txt" | cut -d' ' -f1)

# --------------------------------------------------- 1. refusal before patching
set +e
OUT=$(bash "$HERE/04-verify.sh" --services "$W/jars/services.jar" \
      --framework "$W/jars/framework.jar" --state "$W/state" 2>&1)
RC=$?
set -e
printf '%s\n' "$OUT" | sed 's/^/      /'
check_rc 1 "$RC" "04-verify refuse un arbre non patché"
case "$OUT" in
    *"NON PATCHÉ"*) ok "04-verify nomme la méthode non patchée" ;;
    *) ko "04-verify ne dit pas NON PATCHÉ" ;;
esac

# ------------------------------------------------------------- 2. apply patch
set +e
OUT=$(bash "$HERE/02-patch-services.sh" --jar "$W/jars/services.jar" \
      --state "$W/state" --apply 2>&1)
RC=$?
set -e
printf '%s\n' "$OUT" | sed 's/^/      /'
check_rc 0 "$RC" "02-patch-services --apply"
case "$OUT" in
    *"dex:    classes2.dex"*) ok "02 saute le DEX qui ne fait que nommer la classe" ;;
    *) ko "02 n'a pas choisi classes2.dex" ;;
esac

set +e
OUT=$(bash "$HERE/03-patch-framework.sh" --jar "$W/jars/framework.jar" \
      --state "$W/state" --apply 2>&1)
RC=$?
set -e
printf '%s\n' "$OUT" | sed 's/^/      /'
check_rc 0 "$RC" "03-patch-framework --apply"
case "$OUT" in
    *"dex:    classes2.dex"*) ok "03 saute le DEX qui ne fait que nommer la classe" ;;
    *) ko "03 n'a pas choisi classes2.dex" ;;
esac

# --------------------------------------------------------- 3. accepted patched
set +e
OUT=$(bash "$HERE/04-verify.sh" --services "$W/jars/services.jar" \
      --framework "$W/jars/framework.jar" --state "$W/state" 2>&1)
RC=$?
set -e
printf '%s\n' "$OUT" | sed 's/^/      /'
check_rc 0 "$RC" "04-verify accepte les jarres patchés"
case "$OUT" in
    *"FRAMEWORK-PATCH: OK"*) ok "04-verify écrit FRAMEWORK-PATCH: OK" ;;
    *) ko "04-verify n'écrit pas la ligne OK" ;;
esac

# ------------------------------------------------- 4. overloads and control
unzip -p "$W/pristine/services.jar" classes2.dex > "$W/before.dex"
unzip -p "$W/jars/services.jar" classes2.dex > "$W/after.dex"
unzip -p "$W/pristine/framework.jar" classes2.dex > "$W/before-fw.dex"
unzip -p "$W/jars/framework.jar" classes2.dex > "$W/after-fw.dex"
unzip -p "$W/jars/services.jar" classes.dex > "$W/decoy.dex"
if python3 "$FP_DEXPATCH" defines "$W/decoy.dex" --class "$FP_SERVICES_CLASS" >/dev/null 2>&1; then
    ko "le DEX factice définit la classe : le test ne prouve rien"
else
    ok "classes.dex ne définit pas la classe, il la nomme seulement"
fi
if cmp -s "$W/build/services/classes.dex" "$W/decoy.dex"; then
    ok "le DEX factice est intact après le patch"
else
    ko "le DEX factice a changé"
fi
for proto in '(I)V' '(IZ)V'; do
    A=$(python3 "$FP_DEXPATCH" codehash "$W/before.dex" --class "$FP_SERVICES_CLASS" \
        --method "$FP_SERVICES_METHOD" --proto "$proto")
    B=$(python3 "$FP_DEXPATCH" codehash "$W/after.dex" --class "$FP_SERVICES_CLASS" \
        --method "$FP_SERVICES_METHOD" --proto "$proto")
    if [ "$A" = "$B" ]; then ok "surcharge $proto intacte ($A)"; else ko "surcharge $proto modifiée"; fi
done
A=$(python3 "$FP_DEXPATCH" codehash "$W/before-fw.dex" --class "$FP_FRAMEWORK_CLASS" \
    --method getEffectStrength --proto '()I')
B=$(python3 "$FP_DEXPATCH" codehash "$W/after-fw.dex" --class "$FP_FRAMEWORK_CLASS" \
    --method getEffectStrength --proto '()I')
if [ "$A" = "$B" ]; then ok "méthode témoin getEffectStrength()I intacte"; else ko "méthode témoin modifiée"; fi

# One line per target: dex, class, method, proto, body, label.
check_body() {  # dex, class, method, proto, body, label
    if python3 "$FP_DEXPATCH" check "$1" --class "$2" --method "$3" \
            --proto "$4" --body "$5" >/dev/null 2>&1; then
        ok "corps $5 présent pour $6"
    else
        ko "corps $5 absent pour $6"
    fi
}
check_body "$W/after.dex" "$FP_SERVICES_CLASS" "$FP_SERVICES_METHOD" \
    "$FP_SERVICES_PROTO" "$FP_SERVICES_BODY" "$FP_SERVICES_LABEL"
check_body "$W/after-fw.dex" "$FP_FRAMEWORK_CLASS" "$FP_FRAMEWORK_METHOD" \
    "$FP_FRAMEWORK_PROTO" "$FP_FRAMEWORK_BODY" "$FP_FRAMEWORK_LABEL"

# ------------------------------------------------------------- 5. idempotence
SHA=$(sha256sum "$W/jars/services.jar" | cut -d' ' -f1)
set +e
OUT=$(bash "$HERE/02-patch-services.sh" --jar "$W/jars/services.jar" \
      --state "$W/state" --apply 2>&1)
RC=$?
set -e
printf '%s\n' "$OUT" | sed 's/^/      /'
check_rc 0 "$RC" "second --apply ne casse rien"
case "$OUT" in
    *"déjà patché"*) ok "second --apply dit déjà patché" ;;
    *) ko "second --apply ne dit pas déjà patché" ;;
esac
SHA2=$(sha256sum "$W/jars/services.jar" | cut -d' ' -f1)
if [ "$SHA" = "$SHA2" ]; then ok "second --apply ne change pas le fichier"; else ko "le fichier a changé"; fi

# --------------------------------------------------------- 6. jar structure
ENTRIES_AFTER=$(unzip -Z1 "$W/jars/services.jar" | wc -l)
if [ "$ENTRIES_BEFORE" = "$ENTRIES_AFTER" ]; then
    ok "même nombre d'entrées ($ENTRIES_AFTER)"
else
    ko "nombre d'entrées: $ENTRIES_BEFORE -> $ENTRIES_AFTER"
fi
unzip -tq "$W/jars/services.jar" >/dev/null 2>&1 && \
    ok "le jarre patché passe unzip -t" || ko "le jarre patché est un zip cassé"
TAMPON_AFTER=$(unzip -p "$W/jars/services.jar" tampon.txt | sha256sum | cut -d' ' -f1)
if [ "$TAMPON_BEFORE" = "$TAMPON_AFTER" ]; then
    ok "l'entrée qui n'est pas un DEX est intacte"
else
    ko "l'entrée tampon.txt a changé"
fi

# ----------------------------------------------------------------- 7. revert
set +e
OUT=$(bash "$HERE/02-patch-services.sh" --jar "$W/jars/services.jar" \
      --state "$W/state" --revert 2>&1)
RC=$?
set -e
printf '%s\n' "$OUT" | sed 's/^/      /'
check_rc 0 "$RC" "02-patch-services --revert"
if cmp -s "$W/jars/services.jar" "$W/pristine/services.jar"; then
    ok "revert rend le services.jar d'origine, octet pour octet"
else
    ko "revert ne rend pas le services.jar d'origine"
fi

set +e
bash "$HERE/03-patch-framework.sh" --jar "$W/jars/framework.jar" \
    --state "$W/state" --revert >/dev/null 2>&1
RC=$?
set -e
check_rc 0 "$RC" "03-patch-framework --revert"
if cmp -s "$W/jars/framework.jar" "$W/pristine/framework.jar"; then
    ok "revert rend le framework.jar d'origine, octet pour octet"
else
    ko "revert ne rend pas le framework.jar d'origine"
fi

set +e
bash "$HERE/04-verify.sh" --services "$W/jars/services.jar" \
    --framework "$W/jars/framework.jar" --state "$W/state" >/dev/null 2>&1
RC=$?
set -e
check_rc 1 "$RC" "04-verify refuse de nouveau après revert"

# ------------------------------------------------------------------ verdict
say
say "réussis: $PASS, échecs: $FAIL"
if [ "$FAIL" != "0" ]; then
    say "SELFTEST: ÉCHEC"
    exit 1
fi
say "SELFTEST: OK - $PASS contrôles passés"
