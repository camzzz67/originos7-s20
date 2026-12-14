#!/usr/bin/env bash
# check-audit.sh - prove that audit.sh says the truth on trees built here.
#
# Every tree is made by this script in a temporary directory, from
# targets/boot-min.tsv, so the test cannot drift from the list it audits.
# Nothing outside the temporary directory is written. Nothing is downloaded.
#
# Usage:
#   bash hw/vivo/boot-min/check-audit.sh
#   KEEP=1 bash hw/vivo/boot-min/check-audit.sh     keep the trees, for reading
#
# Exit codes: 0 every point passed, 1 one point failed, 2 bad setup.
#
# This file is not named *test* and does not parse --check, so
# tools/verify/all.sh does not pick it up: the running build is not touched.

set -uo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
AUDIT="$HERE/audit.sh"
LIST="$HERE/targets/boot-min.tsv"
[ -f "$AUDIT" ] || { echo "audit.sh absent" >&2; exit 2; }
[ -f "$LIST" ]  || { echo "liste absente" >&2; exit 2; }

T=$(mktemp -d "${TMPDIR:-/tmp}/boot-min-check.XXXXXX") || exit 2
if [ "${KEEP:-0}" = 1 ]; then
    trap 'echo "arbres gardes dans $T"' EXIT
else
    trap 'rm -rf "$T"' EXIT
fi

PASS=0
FAIL=0
ok()  { PASS=$((PASS + 1)); printf 'ok    %s\n' "$1"; }
bad() { FAIL=$((FAIL + 1)); printf 'ECHEC %s\n' "$1"; }

# has <file> <text> <label>
has() {
    if grep -qaF -- "$2" "$1"; then ok "$3"; else bad "$3 (motif absent: $2)"; fi
}
hasnt() {
    if grep -qaF -- "$2" "$1"; then bad "$3 (motif present: $2)"; else ok "$3"; fi
}
rc_is() {  # actual expected label
    if [ "$1" = "$2" ]; then ok "$3 (code $1)"; else bad "$3 (code $1, attendu $2)"; fi
}

# ---------------------------------------------------------------- a full tree
# The tree of a built image: the never elements in place, every other service
# neutralised (.rc.off), every removable package gone.
make_tree() {  # dest
    local d=$1 kind key name verdict rest
    mkdir -p "$d/system/etc/init/hw" "$d/system/etc/vintf" "$d/system/bin" \
             "$d/system/lib64" "$d/system/framework"
    printf 'ro.build.version.sdk=37\nro.system.build.fingerprint=vivo/x1s/x1s:17/PD2609:20260919:user/release-keys\n' \
        > "$d/system/build.prop"
    printf 'on property:sys.boot_completed=1\n    start aisealhostservice\n' \
        > "$d/system/etc/init/hw/init.rc"
    printf '<manifest version="2.0" type="device"><hal format="aidl"><name>android.frameworks.vivocameraservice</name></hal>' \
        > "$d/system/etc/vintf/manifest.xml"

    while IFS='|' read -r kind key name verdict rest; do
        case "$kind" in ''|'#'*) continue ;; esac
        case "$verdict" in safe|risky|never) ;; *) continue ;; esac
        if [ "$kind" = service ]; then
            if [ "$verdict" = never ]; then
                printf 'service %s /system/bin/%s\n    class core\n' "$name" "$name" \
                    > "$d/system/etc/init/$key"
            else
                printf 'service %s /system/bin/%s\n    class main\n' "$name" "$name" \
                    > "$d/system/etc/init/$key.off"
            fi
        else
            [ "$verdict" = never ] || continue
            mkdir -p "$d/$key"
            printf 'FAKE APK - test fixture, not an APK\n' > "$d/$key/$name.apk"
        fi
    done < "$LIST"

    # A copy of a binary that names a cut service: this is what the reference
    # scan must find. Written as text, so the test needs no toolchain.
    printf 'ELF fake\nvspflinger\n' > "$d/system/bin/vspflinger"
    printf 'ELF fake\n%s\n' $(printf 'vspflinger') > "$d/system/bin/surfaceflinger"
    printf 'ELF fake\nvspflinger\ndcdiming\n' > "$d/system/lib64/libvivo_display.so"
    return 0
}

hash_tree() {  # dir -> sha256 of names and contents, sorted
    ( cd "$1" && find . -type f -print0 | LC_ALL=C sort -z | xargs -0 sha256sum ) | sha256sum
}

# ---------------------------------------------------------------- 1. good tree
make_tree "$T/good"
before=$(hash_tree "$T/good")
bash "$AUDIT" --tree "$T/good" > "$T/good.log" 2>&1
rc_is "$?" 0 "arbre complet: pas d'erreur"
has   "$T/good.log" "VERDICT: pas d'erreur"            "arbre complet: verdict vert"
has   "$T/good.log" "erreurs               : 0"        "arbre complet: zero erreur"
has   "$T/good.log" "entrees lues          : 42"       "arbre complet: 42 entrees lues"
has   "$T/good.log" "dont 9 a ne pas couper"           "arbre complet: 9 entrees never"
has   "$T/good.log" "AVERTIS.  vspflinger.rc"          "arbre complet: vspflinger coupee = avertissement"
has   "$T/good.log" "binaire: system/bin/vspflinger"   "reference lue dans un binaire"
has   "$T/good.log" "vintf  : non declare"                "vspflinger n'est pas declaree au VINTF"
after=$(hash_tree "$T/good")
if [ "$before" = "$after" ]; then ok "l'audit n'a rien ecrit dans l'arbre"; else bad "l'audit a modifie l'arbre"; fi

# The VINTF branch that says "declare" is proven on a manifest written for it:
# it is a test of the code path, not a claim about the vivo image.
printf '<manifest><hal format="aidl"><name>vspflinger</name></hal></manifest>' \
    > "$T/good/system/etc/vintf/manifest.xml"
bash "$AUDIT" --tree "$T/good" > "$T/vintf.log" 2>&1
has "$T/vintf.log" "vintf  : declare (manifest.xml)" "manifeste de test: la declaration est lue"
printf '<manifest><hal format="aidl"><name>android.frameworks.vivocameraservice</name></hal></manifest>' \
    > "$T/good/system/etc/vintf/manifest.xml"

# ---------------------------------------------------------------- 2. slow scan off
bash "$AUDIT" --tree "$T/good" --no-binaries > "$T/nobin.log" 2>&1
rc_is "$?" 0 "--no-binaries: pas d'erreur"
has "$T/nobin.log" "binaire: non scanne (--no-binaries)" "--no-binaries: le scan est dit non fait"
hasnt "$T/nobin.log" "binaire: system/bin/vspflinger"    "--no-binaries: aucun binaire cite"

# ---------------------------------------------------------------- 3. never cut applied
make_tree "$T/bad1"
rm -f "$T/bad1/system/etc/init/vdfs.rc"
printf 'service vdfs /system/bin/vdfs\n' > "$T/bad1/system/etc/init/vdfs.rc.off"
# Another .rc that names the cut service: the report must show it.
printf 'on property:sys.boot_completed=1\n    start vdfs\n' \
    > "$T/bad1/system/etc/init/vivo-share.rc"
bash "$AUDIT" --tree "$T/bad1" > "$T/bad1.log" 2>&1
rc_is "$?" 1 "vdfs neutralise: erreur"
has "$T/bad1.log" "ERREUR  vdfs.rc -> vdfs"                 "l'erreur nomme vdfs.rc"
has "$T/bad1.log" "coupure interdite appliquee (neutralise)" "l'erreur dit pourquoi"
has "$T/bad1.log" "rc     : system/etc/init/vivo-share.rc" "le .rc qui appelle vdfs est cite"
has "$T/bad1.log" "VERDICT: ERREUR"                          "le verdict est rouge"

# ---------------------------------------------------------------- 4. never package gone
make_tree "$T/bad2"
rm -rf "$T/bad2/system/priv-app/JoviIme"
bash "$AUDIT" --tree "$T/bad2" > "$T/bad2.log" 2>&1
rc_is "$?" 1 "JoviIme absent: erreur"
has "$T/bad2.log" "ERREUR  system/priv-app/JoviIme -> JoviIme" "l'erreur nomme le clavier"
has "$T/bad2.log" "coupure interdite appliquee (absent)"       "l'absence est une erreur, pas un vert"

# ---------------------------------------------------------------- 5. contradiction with a cut list
# A list that wants to cut something hw/vivo/targets already lists: the tool
# must refuse, even when the file is still in the tree.
make_tree "$T/bad3"
awk -F'|' 'BEGIN{OFS="|"} !/^#/ && $1=="package" && $3=="VivoBrowser" {$4="never"} {print}' \
    "$LIST" > "$T/list-conflict.tsv"
bash "$AUDIT" --tree "$T/good" --list "$T/list-conflict.tsv" > "$T/bad3.log" 2>&1
rc_is "$?" 1 "un 'never' present dans packages-off.tsv: erreur"
has "$T/bad3.log" "present dans packages-off.tsv" "l'erreur nomme la liste fautive"

# ---------------------------------------------------------------- 6. no init: no green
mkdir -p "$T/empty/system"
bash "$AUDIT" --tree "$T/empty" > "$T/empty.log" 2>&1
rc_is "$?" 3 "arbre sans etc/init: code 3"
has "$T/empty.log" "rien n'est declare vert" "arbre illisible: dit qu'aucun vert n'est donne"

# An init directory with no .rc is the same: nothing to audit.
mkdir -p "$T/norc/system/etc/init"
bash "$AUDIT" --tree "$T/norc" > "$T/norc.log" 2>&1
rc_is "$?" 3 "init sans .rc: code 3"

# ---------------------------------------------------------------- 7. usage and guards
bash "$AUDIT" --tree "$T/good" --faux > "$T/usage.log" 2>&1
rc_is "$?" 2 "option inconnue: code 2"
bash "$AUDIT" > "$T/notree.log" 2>&1
rc_is "$?" 2 "sans --tree: code 2"
bash "$AUDIT" --tree "$T/good" --list "$T/absent.tsv" > "$T/nolist.log" 2>&1
rc_is "$?" 2 "liste absente: code 2"
: > "$T/empty.tsv"
bash "$AUDIT" --tree "$T/good" --list "$T/empty.tsv" > "$T/emptylist.log" 2>&1
rc_is "$?" 2 "liste vide: code 2"
awk -F'|' 'BEGIN{OFS="|"} !/^#/ && $4=="never" {$4="safe"} {print}' "$LIST" > "$T/noguard.tsv"
bash "$AUDIT" --tree "$T/good" --list "$T/noguard.tsv" > "$T/noguard.log" 2>&1
rc_is "$?" 2 "liste sans 'never': code 2"
has "$T/noguard.log" "sans garde-fou" "liste sans 'never': le refus est explique"

# ---------------------------------------------------------------- 8. a system partition
# --tree may point at the system partition itself, not at the image root.
make_tree "$T/parts"
mkdir -p "$T/partsonly"
mv "$T/parts/system" "$T/partsonly/system"
bash "$AUDIT" --tree "$T/partsonly/system" > "$T/parts.log" 2>&1
rc_is "$?" 0 "arbre = partition system: pas d'erreur"
has "$T/parts.log" "VERDICT: pas d'erreur" "partition system: verdict vert"

# ---------------------------------------------------------------- summary
printf '\n%d point(s) ok, %d echec(s)\n' "$PASS" "$FAIL"
if [ "$FAIL" -gt 0 ]; then
    printf 'VERDICT: ECHEC - audit.sh ne tient pas ce que le test verifie\n'
    exit 1
fi
printf 'VERDICT: PASS - ces arbres sont des arbres de test, pas l image vivo\n'
exit 0
