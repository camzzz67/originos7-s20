#!/bin/sh
# analyze.sh - read a pc-test folder and print the French verdict.
#
# Usage:
#   ./analyze.sh runs/run-20261212-2100
#   ./analyze.sh runs
#   ./analyze.sh                     dernier dossier de ./runs
#
# Reads meta.txt and every *.txt of the folder, applies verdict.rules, and
# writes VERDICT-fr.txt in the folder. analyze.ps1 reads the same rules file:
# Windows and Linux give the same verdict.
#
# POSIX sh only. No network, no root, nothing changed on the phone.

set -u

VERSION="1.0"
HERE=$(CDPATH= cd -- "$(dirname -- "$0")" 2>/dev/null && pwd) || HERE="."
RULES="${PC_TEST_RULES:-$HERE/verdict.rules}"
OUT="VERDICT-fr.txt"

say() { printf '%s\n' "$*"; }

case "${1:-}" in
  -h|--help)
    sed -n '2,13p' "$0" | sed 's/^# \{0,1\}//'
    exit 0
    ;;
esac

# --- locate the run folder -------------------------------------------------

DIR="${1:-}"
if [ -n "$DIR" ] && [ -d "$DIR" ] && [ -f "$DIR/latest.txt" ] && [ ! -f "$DIR/meta.txt" ]; then
  cand=$(head -n 1 "$DIR/latest.txt" 2>/dev/null | tr -d '\r')
  [ -n "${cand:-}" ] && [ -d "$cand" ] && DIR="$cand"
fi
if [ -z "$DIR" ] || [ ! -d "$DIR" ]; then
  DIR=""
  for base in "$HERE/runs" "./runs"; do
    [ -f "$base/latest.txt" ] || continue
    cand=$(head -n 1 "$base/latest.txt" 2>/dev/null | tr -d '\r')
    [ -n "${cand:-}" ] && [ -d "$cand" ] && DIR="$cand" && break
  done
  if [ -z "$DIR" ]; then
    for base in "$HERE/runs" "./runs"; do
      for d in "$base"/run-*; do
        [ -d "$d" ] && DIR="$d"
      done
    done
  fi
fi
if [ -z "$DIR" ] || [ ! -d "$DIR" ]; then
  say "Aucun dossier de collecte trouve."
  say "Lance d'abord le test : ./test-boot.sh"
  exit 2
fi

if [ ! -s "$RULES" ]; then
  say "Fichier de regles absent ou vide : $RULES"
  say "Les scripts doivent rester dans le meme dossier."
  exit 2
fi

REPORT="$DIR/$OUT"
TMPD=$(mktemp -d 2>/dev/null || echo "/tmp/pc-test-$$")
mkdir -p "$TMPD" 2>/dev/null || true
TEXT="$TMPD/text"
FIND="$TMPD/findings"
ALL="$TMPD/all"
: > "$TEXT" || exit 1
: > "$FIND"
: > "$ALL"
cleanup() { rm -rf "$TMPD" 2>/dev/null; }
trap cleanup 0 1 2 15

# --- meta ------------------------------------------------------------------

meta_get() {
  [ -f "$DIR/meta.txt" ] || return 0
  sed -n "s/^$1: *//p" "$DIR/meta.txt" 2>/dev/null | head -n 1 | tr -d '\r'
}

MODE=$(meta_get mode)
[ -n "${MODE:-}" ] || MODE="inconnu"
BOOT=$(meta_get sys.boot_completed)
RESTART=$(meta_get restart)
INTERRUPT=$(meta_get interruption)
SELINUX=$(meta_get est_selinux)
[ -n "${SELINUX:-}" ] || SELINUX=$(meta_get selinux)
SERIAL=$(meta_get serial)
MODEL=$(meta_get ro.product.model)

if [ "$BOOT" = "1" ]; then
  BOOT_TXT="oui"
else
  BOOT_TXT="non (sys.boot_completed=${BOOT:-vide})"
fi

# --- gather the text -------------------------------------------------------

NFILES=0
for f in "$DIR"/*.txt; do
  [ -f "$f" ] || continue
  case "${f##*/}" in
    VERDICT*) continue ;;
  esac
  NFILES=$((NFILES + 1))
  grep -v '^#' "$f" 2>/dev/null >> "$TEXT"
done

TEXT_BYTES=$(wc -c < "$TEXT" 2>/dev/null | tr -d ' ')
case "${TEXT_BYTES:-}" in ''|*[!0-9]*) TEXT_BYTES=0 ;; esac

# --- rule engine (shared with analyze.ps1) --------------------------------

awk 'BEGIN { FS = "@@" }
FNR == NR {
  if ($0 ~ /^#/ || NF < 6) next
  n++; lvl[n] = $1; min[n] = $2 + 0; ttl[n] = $3; cau[n] = $4; act[n] = $5; pat[n] = tolower($6)
  next
}
{ low = tolower($0); L++; line[L] = low }
END {
  for (r = 1; r <= n; r++) {
    c = 0
    for (i = 1; i <= L; i++) if (line[i] ~ pat[r]) c++
    if (c > 0 && c >= min[r]) printf "%s\t%d\t%s\t%s\t%s\t%s\n", lvl[r], c, ttl[r], cau[r], act[r], pat[r]
  }
}' "$RULES" "$TEXT" > "$FIND" 2>/dev/null

# --- code findings: service loop and SELinux ------------------------------

: > "$ALL"

LOOP_COUNT=0
LOOP_NAME=""
LOOP_TOP=$(grep -o -E "Service '[^']+'" "$TEXT" 2>/dev/null | sed -e "s/^Service '//" -e "s/'$//" | sort | uniq -c | sort -rn | head -n 1)
if [ -n "${LOOP_TOP:-}" ]; then
  LOOP_COUNT=$(printf '%s\n' "$LOOP_TOP" | sed 's/^ *//' | cut -d' ' -f1)
  LOOP_NAME=$(printf '%s\n' "$LOOP_TOP" | sed 's/^ *//' | cut -d' ' -f2-)
fi
case "${LOOP_COUNT:-0}" in ''|*[!0-9]*) LOOP_COUNT=0 ;; esac

if [ "$LOOP_COUNT" -ge 3 ] && [ -n "${LOOP_NAME:-}" ]; then
  LOOP_PAT=$(printf '%s' "$LOOP_NAME" | sed 's/\./\\./g')
  printf 'BLOQUANT\t%s\tBoucle sur le service %s\tinit relance ce service et il meurt a chaque demarrage : le systeme n atteint jamais sys.boot_completed=1.\tOuvre logcat.txt aux lignes de %s. Cherche juste avant un CANNOT LINK EXECUTABLE, une .so manquante ou un refus avc: denied. Corrige cette dependance, pas le service.\t%s\n' \
    "$LOOP_COUNT" "$LOOP_NAME" "$LOOP_NAME" "$LOOP_PAT" >> "$ALL"
fi

AVC=$(grep -c -i -E 'avc: *denied|type=1400' "$TEXT" 2>/dev/null)
case "${AVC:-}" in ''|*[!0-9]*) AVC=0 ;; esac

if [ "$AVC" -ge 5 ]; then
  printf 'BLOQUANT\t%s\tRefus SELinux bloquants (%s lignes)\tUn service du framework demande un fichier, un service ou une propriete que la policy Samsung n autorise pas. Plusieurs refus bloquent le demarrage.\tPour ce port, le noyau doit demarrer avec androidboot.selinux=permissive (docs/FEASIBILITY.md). Si le telephone reste en enforcing, ajoute les regles listees dans selinux.txt a hw/core/sepolicy/core_vendor.te et recompile la policy.\tavc: *denied\n' \
    "$AVC" "$AVC" >> "$ALL"
elif [ "$AVC" -gt 0 ]; then
  printf 'A VERIFIER\t%s\tRefus SELinux isoles (%s lignes)\tDes refus existent mais ils sont peu nombreux : ils peuvent bloquer un service precis, pas le demarrage entier.\tLis les lignes avc: denied dans selinux.txt. Si un domaine correspond au service qui boucle, ajoute la regle dans hw/core/sepolicy/core_vendor.te.\tavc: *denied\n' \
    "$AVC" "$AVC" >> "$ALL"
fi

cat "$FIND" >> "$ALL"
if [ -n "${LOOP_NAME:-}" ]; then
  awk -F'\t' 'NF && $3 != "Un service ne demarre pas"' "$ALL" > "$ALL.tmp" 2>/dev/null && mv "$ALL.tmp" "$ALL"
fi
FINDN=$(awk 'NF' "$ALL" | wc -l | tr -d ' ')

# --- headline --------------------------------------------------------------

HEAD=""
ACTION=""
NOTE=""

case "$MODE" in
  download)
    HEAD="MODE DOWNLOAD : le telephone n'a pas demarre."
    ACTION="1. Maintenir Volume Bas + Power pendant 7 secondes pour quitter le mode download. 2. Attendre 60 secondes. 3. Rebrancher le cable et relancer test-boot. Si l'ecran revient au mode download, le bootloader s'arrete avant le noyau : reflashe boot et dtbo du pack ArtisanROM x1s avec Odin."
    ;;
  aucun)
    HEAD="AUCUN APPAREIL DETECTE : le telephone ne repond pas a adb."
    ACTION="1. Verifier le cable et le port USB, puis 'adb kill-server' et relancer. 2. Sur le telephone : Options pour les developpeurs > Debogage USB. 3. Si l'ecran montre l'avertissement download, suis la section download de docs/PC-TEST.md."
    ;;
  unauthorized)
    HEAD="DEBOGAGE USB NON AUTORISE."
    ACTION="Debrancher, rebrancher, puis accepter la fenetre 'Autoriser le debogage USB ?' sur l'ecran du telephone. Cocher 'Toujours autoriser'. Relancer test-boot."
    ;;
  offline)
    HEAD="APPAREIL HORS LIGNE."
    ACTION="Debrancher, rebrancher, 'adb kill-server', puis relancer test-boot. Si le telephone redemarre en boucle, attends 60 secondes avant de relancer."
    ;;
  sideload)
    HEAD="MODE SIDELOAD (TWRP) : Android n'a pas demarre."
    ACTION="Dans TWRP : Reboot > System. Attendre 60 secondes, puis relancer test-boot. Si le telephone revient sur TWRP, lance la collecte TWRP de docs/BOOT-DIAG.md."
    ;;
  recovery)
    if [ "$TEXT_BYTES" -lt 120 ]; then
      HEAD="AUCUNE TRACE : le telephone est en recovery mais les journaux sont vides."
      ACTION="Dans TWRP : Advanced > Copy Log, puis relancer test-boot. Si le dossier reste vide, reflashe boot et dtbo depuis le pack ArtisanROM x1s."
    else
      HEAD="RECOVERY : Android n'a pas demarre, le telephone est dans TWRP."
      ACTION="Pour revenir a un etat qui demarre : Restore de la sauvegarde Boot + Dtbo, Wipe > Format Data, puis Reboot > System. La cause probable est nommee ci-dessous."
    fi
    ;;
  systeme)
    if [ "$BOOT" = "1" ]; then
      HEAD="DEMARRE CORRECTEMENT : sys.boot_completed=1."
      ACTION="Fais les 14 controles de docs/TESTING.md et note les resultats. Si un defaut est liste ci-dessous, corrige-le avant de conclure."
    elif [ "$TEXT_BYTES" -lt 120 ]; then
      HEAD="AUCUNE TRACE : Android n'a pas fini de demarrer et les fichiers sont vides."
      ACTION="Redemarrer normalement, attendre 60 secondes, puis relancer test-boot. Si le telephone redemarre en boucle, entre dans TWRP et lance la collecte de docs/BOOT-DIAG.md."
    else
      HEAD="PLANTAGE AU DEMARRAGE : Android n'a pas fini de demarrer (sys.boot_completed vide ou 0)."
      ACTION="La cause probable est nommee ci-dessous, avec la prochaine action."
    fi
    ;;
  *)
    HEAD="MODE INCONNU."
    ACTION="Rebrancher le telephone, le redemarrer, puis relancer test-boot."
    ;;
esac

TOP_TITLE=""
TOP_ACTION=""
if [ "${FINDN:-0}" -gt 0 ]; then
  TOP_TITLE=$(awk -F'\t' 'NF && $1 == "BLOQUANT" { print $3; exit }' "$ALL")
  TOP_ACTION=$(awk -F'\t' 'NF && $1 == "BLOQUANT" { print $5; exit }' "$ALL")
  if [ -z "$TOP_TITLE" ]; then
    TOP_TITLE=$(awk -F'\t' 'NF && ($1 == "PROBABLE" || $1 == "A VERIFIER") { print $3; exit }' "$ALL")
    TOP_ACTION=$(awk -F'\t' 'NF && ($1 == "PROBABLE" || $1 == "A VERIFIER") { print $5; exit }' "$ALL")
  fi
fi

if [ -n "$TOP_TITLE" ]; then
  case "$MODE" in
    recovery)
      ACTION="$TOP_ACTION"
      ;;
    systeme)
      if [ "$BOOT" != "1" ]; then
        ACTION="$TOP_ACTION"
      else
        NOTE="Des defauts ont ete detectes malgre le demarrage : lis le detail ci-dessous."
      fi
      ;;
  esac
fi

# --- write the report ------------------------------------------------------

{
  printf 'ORIGINOS7 - VERDICT DE TEST USB\n'
  printf '===============================\n'
  printf 'Dossier           : %s\n' "$DIR"
  printf 'Mode detecte      : %s\n' "$MODE"
  printf 'Android demarre   : %s\n' "$BOOT_TXT"
  printf 'Modele            : %s\n' "${MODEL:-inconnu}"
  printf 'Numero de serie   : %s\n' "${SERIAL:-inconnu}"
  printf 'SELinux           : %s\n' "${SELINUX:-inconnu}"
  printf 'Redemarrage       : %s\n' "${RESTART:-inconnu}"
  printf 'Interruption      : %s\n' "${INTERRUPT:-non}"
  printf 'Fichiers lus      : %s fichiers, %s octets de texte\n' "$NFILES" "$TEXT_BYTES"
  printf 'Date de l analyse : %s\n' "$(date 2>/dev/null)"
  printf '\nVERDICT\n-------\n'
  printf '%s\n' "$HEAD"
  if [ -n "$NOTE" ]; then printf '%s\n' "$NOTE"; fi
  if [ -n "$TOP_TITLE" ]; then
    printf 'Cause la plus probable : %s\n' "$TOP_TITLE"
  elif [ "$MODE" = "systeme" ] && [ "$BOOT" != "1" ]; then
    printf 'Cause la plus probable : aucun motif connu dans ces fichiers.\n'
  fi
  printf 'Prochaine action      : %s\n' "$ACTION"
  printf 'Constats              : %s\n' "${FINDN:-0}"
  printf '\nDETAIL\n------\n'
  if [ "${FINDN:-0}" -eq 0 ]; then
    printf '   Aucun motif connu dans ces fichiers.\n'
  else
    NUM=0
    while IFS='	' read -r level count title cause action pat; do
      [ -n "${level:-}" ] || continue
      NUM=$((NUM + 1))
      printf '\n%d. [%s] %s (%s ligne(s))\n' "$NUM" "$level" "$title" "$count"
      printf '   Cause probable : %s\n' "$cause"
      printf '   Preuves :\n'
      shown=0
      for f in "$DIR"/*.txt; do
        [ -f "$f" ] || continue
        case "${f##*/}" in VERDICT*) continue ;; esac
        [ "$shown" -ge 4 ] && break
        left=$((4 - shown))
        block=$(grep -v '^#' "$f" 2>/dev/null | grep -i -E -- "$pat" 2>/dev/null | head -n "$left" | cut -c1-160)
        [ -n "$block" ] || continue
        printf '%s\n' "$block" | sed "s|^|     ${f##*/} : |"
        k=$(printf '%s\n' "$block" | wc -l | tr -d ' ')
        shown=$((shown + k))
      done
      [ "$shown" -eq 0 ] && printf '     (motif lu dans le texte, lignes non conservees)\n'
      printf '   Prochaine action : %s\n' "$action"
    done < "$ALL"
  fi
  printf '\nCE QUE J ENVOIE\n---------------\n'
  for f in "$DIR"/*.txt; do
    [ -f "$f" ] || continue
    case "${f##*/}" in VERDICT*) continue ;; esac
    printf '   %-24s %s octets\n' "${f##*/}" "$(wc -c < "$f" 2>/dev/null | tr -d ' ')"
  done
  if [ -d "$DIR/pulled" ]; then
    printf '   pulled/                  %s fichiers\n' "$(find "$DIR/pulled" -type f 2>/dev/null | wc -l | tr -d ' ')"
  fi
  printf '\nEnvoie le dossier complet, pas une capture d ecran.\n'
} > "$REPORT" 2>&1

cat "$REPORT" 2>/dev/null
say ""
say "Verdict ecrit : $REPORT"
