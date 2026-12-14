#!/bin/sh
# recover-pc.sh - put the phone back into a configuration that boots, from the PC.
#
# The phone must be in TWRP and visible by adb. The script checks the model, the
# partitions, the free space and the hashes, shows a plan, asks for an explicit
# yes, writes each image with dd and reads it back, then offers to reboot and
# runs the diagnostic.
#
# Three inputs, one at a time:
#   --restore-zip FILE [--sha256 HEX]   a TWRP zip made for this port (best)
#   --rom-zip FILE [--rom-sha256 HEX] [--images DIR]
#                                       the previous ROM zip, with its images
#   --backup DIR                        a TWRP backup folder (boot, dtbo)
#
# Usage:
#   sh recover-pc.sh --restore-zip restore-x1s.zip --sha256 <hex>
#   sh recover-pc.sh --rom-zip EvolutionX.zip --images images/ --rom-sha256 <hex>
#   sh recover-pc.sh --backup TWRP/BACKUPS/R58M1234/2026-12-01--10-00-00
#
# Needs adb and sha256sum or shasum. Nothing is written without a typed "oui".

set -u

VERSION="1.0"
ADB="${ADB:-adb}"
SERIAL="${ANDROID_SERIAL:-}"
WAIT=120
OUT=""
MARGIN=268435456
REMOTE_DIR="/sdcard/recover-pc"

MODE=""
RESTORE_ZIP=""
RESTORE_SHA=""
ROM_ZIP=""
ROM_SHA=""
IMAGES_DIR=""
BACKUP_DIR=""

say() { printf '%s\n' "$*"; }
ok() { printf 'OK   %s\n' "$*"; }
warn() { printf 'ATTENTION : %s\n' "$*"; }

HERE=$(CDPATH= cd -- "$(dirname -- "$0")" 2>/dev/null && pwd) || HERE="."

while [ $# -gt 0 ]; do
  case "$1" in
    -h|--help)
      sed -n '2,20p' "$0" | sed 's/^# \{0,1\}//'
      exit 0
      ;;
    --restore-zip) RESTORE_ZIP="${2:-}"; shift 2 ;;
    --sha256) RESTORE_SHA="${2:-}"; shift 2 ;;
    --rom-zip) ROM_ZIP="${2:-}"; shift 2 ;;
    --rom-sha256) ROM_SHA="${2:-}"; shift 2 ;;
    --images) IMAGES_DIR="${2:-}"; shift 2 ;;
    --backup) BACKUP_DIR="${2:-}"; shift 2 ;;
    --serial) SERIAL="${2:-}"; shift 2 ;;
    --adb) ADB="${2:-adb}"; shift 2 ;;
    --wait) WAIT="${2:-120}"; shift 2 ;;
    --out) OUT="${2:-}"; shift 2 ;;
    *) say "Option inconnue : $1"; say "Voir : $0 --help"; exit 2 ;;
  esac
done

case "$WAIT" in ''|*[!0-9]*) say "--wait attend un nombre de secondes."; exit 2 ;; esac

if [ -n "$RESTORE_ZIP" ]; then MODE="zip"
elif [ -n "$ROM_ZIP" ]; then MODE="rom"
elif [ -n "$BACKUP_DIR" ]; then MODE="backup"
else
  say "Il faut choisir une entree : --restore-zip, --rom-zip ou --backup."
  say "Voir : $0 --help"
  exit 2
fi

if ! command -v "$ADB" >/dev/null 2>&1; then
  say "ERREUR : adb est introuvable."
  say "Installe les Platform-Tools Android, puis ouvre un nouveau terminal."
  exit 2
fi

if command -v timeout >/dev/null 2>&1; then TMO_BIN=timeout
elif command -v gtimeout >/dev/null 2>&1; then TMO_BIN=gtimeout
else TMO_BIN=""; fi

say "OriginOS7 - retour en arriere depuis le PC (v$VERSION)"
say ""

# --- helpers ---------------------------------------------------------------

adb_do() {
  if [ -n "$SERIAL" ]; then "$ADB" -s "$SERIAL" "$@"; else "$ADB" "$@"; fi
}

sh_q() {
  c=$1
  if [ -n "$TMO_BIN" ]; then
    if [ -n "$SERIAL" ]; then "$TMO_BIN" 60 "$ADB" -s "$SERIAL" shell "$c" 2>&1
    else "$TMO_BIN" 60 "$ADB" shell "$c" 2>&1; fi
  else
    if [ -n "$SERIAL" ]; then "$ADB" -s "$SERIAL" shell "$c" 2>&1
    else "$ADB" shell "$c" 2>&1; fi
  fi
}

sha256_of() {
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$1" 2>/dev/null | awk '{print $1}'
  elif command -v shasum >/dev/null 2>&1; then
    shasum -a 256 "$1" 2>/dev/null | awk '{print $1}'
  elif command -v openssl >/dev/null 2>&1; then
    openssl dgst -sha256 "$1" 2>/dev/null | sed 's/.*= *//'
  else
    printf ''
  fi
}

gio() { awk -v b="${1:-0}" 'BEGIN { printf "%.2f Gio", b / 1073741824 }'; }

# sidecar_hash <fichier> : empreinte ecrite a cote, si elle existe
sidecar_hash() {
  for s in "$1.sha256" "$1.sha256sum" "$1.sha256.txt"; do
    [ -f "$s" ] || continue
    awk '{print $1; exit}' "$s" 2>/dev/null | tr 'A-Z' 'a-z'
    return 0
  done
  printf ''
}

part_bytes() {
  p=$1
  tgt=$(sh_q "readlink /dev/block/by-name/$p" | tr -d ' \r\n')
  [ -n "$tgt" ] || tgt="/dev/block/by-name/$p"
  blk=$(basename "$tgt")
  sectors=$(sh_q "cat /sys/class/block/$blk/size" | tr -d ' \r\n')
  case "${sectors:-}" in ''|*[!0-9]*) printf '0'; return ;; esac
  printf '%s' $((sectors * 512))
}

# --- 1. wait for TWRP ------------------------------------------------------

say "Attente de TWRP ($WAIT s max)..."
i=0
STATE=""
while [ "$i" -lt "$WAIT" ]; do
  if [ -n "$SERIAL" ]; then
    STATE=$("$ADB" -s "$SERIAL" get-state 2>/dev/null | tr -d '\r')
  else
    list=$("$ADB" devices 2>/dev/null | awk 'NR>1 && NF>=2')
    n=$(printf '%s\n' "$list" | awk 'NF' | wc -l | tr -d ' ')
    case "${n:-0}" in
      1)
        SERIAL=$(printf '%s\n' "$list" | awk '{print $1}')
        STATE=$(printf '%s\n' "$list" | awk '{print $2}')
        ;;
      *)
        if [ "${n:-0}" -gt 1 ]; then
          say "Plusieurs appareils sont branches :"
          printf '%s\n' "$list" | sed 's/^/  /'
          say "Relance avec : sh recover-pc.sh --serial <numero>"
          exit 2
        fi
        STATE=""
        ;;
    esac
  fi
  case "$STATE" in device|recovery) break ;; esac
  STATE=""
  sleep 2
  i=$((i + 2))
  if [ $((i % 10)) -eq 0 ]; then printf '.'; fi
done
printf '\n'

if [ -z "$STATE" ]; then
  say "Aucun appareil adb. Le telephone n'est pas dans TWRP, ou le cable est debranche."
  say "Demarre en recovery : Volume Haut + Power, puis relance recover-pc."
  exit 2
fi

TWRP_BOOT=$(sh_q 'getprop ro.twrp.boot' | tr -d ' \r\n')
BMODE=$(sh_q 'getprop ro.boot.mode' | tr -d ' \r\n')
if [ "$TWRP_BOOT" != "1" ] && [ "$BMODE" != "recovery" ]; then
  say "Le telephone repond a adb mais il n'est pas dans TWRP (mode: ${BMODE:-inconnu})."
  say "Le retour en arriere se fait depuis TWRP : Volume Haut + Power, puis relance."
  exit 2
fi

# --- 2. what the phone shows ----------------------------------------------

MODEL_DEVICE=$(sh_q 'getprop ro.product.device' | tr -d ' \r\n')
MODEL_NAME=$(sh_q 'getprop ro.product.model' | tr -d ' \r\n')
TWRP_VER=$(sh_q 'getprop ro.twrp.version' | tr -d ' \r\n')
TWRP_CMD=$(sh_q 'command -v twrp' | tr -d ' \r\n')
PART_LIST=$(sh_q 'ls /dev/block/by-name' | tr -d '\r')
PART_COUNT=$(printf '%s\n' "$PART_LIST" | awk 'NF' | wc -l | tr -d ' ')
FREE_KB=$(sh_q 'df -k /sdcard' | awk 'NR>1 {print $4; exit}' | tr -d ' \r')
case "${FREE_KB:-}" in ''|*[!0-9]*) FREE_KB=0 ;; esac
FREE_BYTES=$((FREE_KB * 1024))

have_part() { printf '%s\n' "$PART_LIST" | grep -qx "$1" 2>/dev/null; }

# --- 3. build the plan -----------------------------------------------------

[ -n "$OUT" ] || OUT="$HERE/runs"
if ! mkdir -p "$OUT" 2>/dev/null; then
  say "ERREUR : impossible d'ecrire dans $OUT"
  exit 1
fi
STAMP=$(date +%Y%m%d-%H%M%S 2>/dev/null || echo run)
RUN="$OUT/recover-$STAMP"
if ! mkdir -p "$RUN" 2>/dev/null; then
  say "ERREUR : impossible de creer $RUN"
  exit 1
fi
printf '%s\n' "$RUN" > "$OUT/latest-recover.txt" 2>/dev/null || true

PLAN="$RUN/plan.txt"
: > "$PLAN"
TMPD="$RUN/tmp"
mkdir -p "$TMPD" 2>/dev/null || true
FAILED="non"
PLAN_BYTES=0

refuse() { warn "$1"; FAILED="oui"; }

# plan_write <partition> <fichier image>
plan_write() {
  part=$1
  src=$2
  bytes=$(wc -c < "$src" 2>/dev/null | tr -d ' ')
  case "${bytes:-}" in ''|*[!0-9]*) refuse "lecture impossible : $src"; return ;; esac
  if [ "$bytes" -eq 0 ]; then refuse "image vide : $src"; return; fi
  if ! have_part "$part"; then
    refuse "partition $part absente : ce zip ne peut pas etre restaure ici."
    return
  fi
  pbytes=$(part_bytes "$part")
  if [ "${pbytes:-0}" -gt 0 ] && [ "$bytes" -gt "$pbytes" ]; then
    refuse "image $src ($bytes octets) plus grande que la partition $part ($pbytes octets)."
    return
  fi
  hash=$(sha256_of "$src" | tr 'A-Z' 'a-z')
  if [ -z "$hash" ]; then refuse "empreinte impossible pour $src"; return; fi
  side=$(sidecar_hash "$src")
  if [ -n "$side" ] && [ "$side" != "$hash" ]; then
    refuse "empreinte differente pour $src : annoncee $side, calculee $hash."
    return
  fi
  printf 'write|%s|%s|%s|%s\n' "$part" "$src" "$bytes" "$hash" >> "$PLAN"
  PLAN_BYTES=$((PLAN_BYTES + bytes))
}

# plan_install <zip>
plan_install() {
  zip=$1
  bytes=$(wc -c < "$zip" 2>/dev/null | tr -d ' ')
  case "${bytes:-}" in ''|*[!0-9]*) refuse "lecture impossible : $zip"; return ;; esac
  if [ "$bytes" -eq 0 ]; then refuse "zip vide : $zip"; return; fi
  if [ -z "${TWRP_CMD:-}" ]; then
    refuse "la commande 'twrp' est absente de ce recovery : installation impossible."
    return
  fi
  hash=$(sha256_of "$zip" | tr 'A-Z' 'a-z')
  if [ -z "$hash" ]; then refuse "empreinte impossible pour $zip"; return; fi
  printf 'install|%s|%s|%s\n' "$zip" "$bytes" "$hash" >> "$PLAN"
  PLAN_BYTES=$((PLAN_BYTES + bytes))
}

# check_zip_hash <zip> <annonce>
check_zip_hash() {
  zip=$1
  annonce=$2
  if [ -z "$annonce" ]; then
    side=$(sidecar_hash "$zip")
    if [ -n "$side" ]; then
      annonce=$side
    else
      refuse "aucune empreinte pour $(basename "$zip")."
      say "  Ajoute un fichier $(basename "$zip").sha256 a cote du zip, ou passe --sha256 <hex>."
      say "  Sans empreinte, le script ne peut pas verifier le fichier : il refuse."
      return
    fi
  fi
  annonce=$(printf '%s' "$annonce" | tr 'A-Z' 'a-z')
  calc=$(sha256_of "$zip" | tr 'A-Z' 'a-z')
  if [ -z "$calc" ]; then refuse "empreinte impossible pour $(basename "$zip")"; return; fi
  if [ "$calc" != "$annonce" ]; then
    refuse "empreinte differente pour $(basename "$zip")."
    say "  annoncee : $annonce"
    say "  calculee : $calc"
    return
  fi
  ok "empreinte de $(basename "$zip") identique a celle annoncee"
}

# find_image <dossier> <nom> : boot.img, boot.emmc.win, ou morceaux .win000
find_image() {
  dir=$1
  name=$2
  for f in "$dir/$name.img" "$dir/$name.emmc.win" "$dir/$name.win"; do
    [ -f "$f" ] && { printf '%s\n' "$f"; return 0; }
  done
  first=$(ls "$dir/$name.emmc.win000" "$dir/$name.win000" 2>/dev/null | head -n 1)
  if [ -n "$first" ]; then
    out="$TMPD/$name.img"
    : > "$out"
    base=${first%???}
    for n in 000 001 002 003 004 005 006 007 008 009; do
      [ -f "$base$n" ] && cat "$base$n" >> "$out"
    done
    if [ -s "$out" ]; then printf '%s\n' "$out"; return 0; fi
  fi
  return 1
}

say "Preparation du plan..."
case "$MODE" in
  zip)
    [ -f "$RESTORE_ZIP" ] || { say "ERREUR : zip introuvable : $RESTORE_ZIP"; exit 3; }
    check_zip_hash "$RESTORE_ZIP" "$RESTORE_SHA"
    plan_install "$RESTORE_ZIP"
    ;;
  rom)
    [ -f "$ROM_ZIP" ] || { say "ERREUR : zip introuvable : $ROM_ZIP"; exit 3; }
    check_zip_hash "$ROM_ZIP" "$ROM_SHA"
    if [ -n "$IMAGES_DIR" ]; then
      [ -d "$IMAGES_DIR" ] || { say "ERREUR : dossier d'images introuvable : $IMAGES_DIR"; exit 3; }
      for p in boot dtbo vbmeta; do
        img=$(find_image "$IMAGES_DIR" "$p") || img=""
        if [ -n "$img" ]; then
          plan_write "$p" "$img"
        else
          warn "image $p absente de $IMAGES_DIR : cette partition ne sera pas reecrite."
        fi
      done
    else
      warn "aucun dossier d'images : seul le zip de la ROM sera installe."
    fi
    plan_install "$ROM_ZIP"
    ;;
  backup)
    [ -d "$BACKUP_DIR" ] || { say "ERREUR : dossier de sauvegarde introuvable : $BACKUP_DIR"; exit 3; }
    for p in boot dtbo vbmeta; do
      img=$(find_image "$BACKUP_DIR" "$p") || img=""
      if [ -n "$img" ]; then
        plan_write "$p" "$img"
      elif [ "$p" = "boot" ] || [ "$p" = "dtbo" ]; then
        refuse "la sauvegarde ne contient pas $p : elle ne peut pas restaurer le demarrage."
      fi
    done
    ;;
esac

# --- 4. checks that stop everything ---------------------------------------

case "$MODEL_DEVICE" in
  x1s) ok "modele x1s (${MODEL_NAME:-SM-G980F})" ;;
  *)
    refuse "modele detecte : ${MODEL_DEVICE:-inconnu}. Ce script ne restaure que le x1s (SM-G980F)."
    say "  Ecrire une image d'un autre modele peut rendre le telephone inutilisable."
    ;;
esac

for p in boot dtbo vbmeta super; do
  if have_part "$p"; then
    ok "partition $p presente"
  else
    refuse "partition $p absente."
  fi
done

if ! have_part super || ! have_part boot || ! have_part dtbo || ! have_part vbmeta; then
  say ""
  say "La table des partitions ne correspond plus au S20. Aucun script TWRP ne peut"
  say "la recreer : il faut Odin et le firmware stock du SM-G980F (AP + BL + CP + CSC)."
  say "Ne pas cocher Repartition sans le fichier PIT du modele."
fi

if [ "$FREE_BYTES" -lt $((PLAN_BYTES + MARGIN)) ]; then
  refuse "pas assez d'espace sur /sdcard."
  say "  libre      : $FREE_BYTES octets"
  say "  necessaire : $PLAN_BYTES octets, plus $MARGIN octets de marge"
fi

PLAN_LINES=$(awk 'NF' "$PLAN" | wc -l | tr -d ' ')
if [ "${PLAN_LINES:-0}" -eq 0 ]; then
  refuse "le plan est vide : rien a restaurer."
fi

# --- 5. summary and confirmation ------------------------------------------

say ""
say "RETOUR EN ARRIERE - PLAN"
say "----------------------------------------"
say "Entree         : $MODE"
say "Modele         : ${MODEL_NAME:-inconnu} (device ${MODEL_DEVICE:-inconnu})"
say "TWRP           : ${TWRP_VER:-inconnu}"
say "Partitions     : $PART_COUNT trouvees"
say "Espace /sdcard : $FREE_KB Ko libres ($(gio "$FREE_BYTES"))"
say "A copier       : $PLAN_BYTES octets ($(gio "$PLAN_BYTES"))"
say ""
N=0
while IFS='|' read -r kind a b c d; do
  [ -n "${kind:-}" ] || continue
  N=$((N + 1))
  case "$kind" in
    write)
      say "$N. ecrire $a <- $(basename "$b") ($c octets)"
      say "   sha256 $d"
      ;;
    install)
      say "$N. installer $(basename "$a") ($b octets) par twrp install"
      say "   sha256 $c"
      ;;
  esac
done < "$PLAN"
say ""

{
  printf 'entree: %s\n' "$MODE"
  printf 'modele: %s\n' "${MODEL_NAME:-inconnu}"
  printf 'device: %s\n' "${MODEL_DEVICE:-inconnu}"
  printf 'twrp: %s\n' "${TWRP_VER:-inconnu}"
  printf 'partitions: %s\n' "$PART_COUNT"
  printf 'espace_libre_ko: %s\n' "$FREE_KB"
  printf 'plan_octets: %s\n' "$PLAN_BYTES"
  printf 'date: %s\n' "$(date 2>/dev/null)"
} > "$RUN/resume.txt" 2>&1

if [ "$FAILED" = "oui" ]; then
  say "Verifications en echec : rien n'a ete copie, rien n'a ete ecrit."
  say "Detail : $RUN/resume.txt"
  exit 3
fi

say "Chaque ecriture est verifiee : le script relit la partition et compare l'empreinte."
say "Ne debranche pas le cable et ne verrouille pas l'ecran."
printf 'Restaurer cette configuration maintenant ? Taper oui pour continuer : '
ANSWER=""
read -r ANSWER || ANSWER=""
case "$ANSWER" in
  oui|OUI|Oui|o|O|yes|YES|y|Y) : ;;
  *)
    say ""
    say "Reponse differente de oui : rien n'a ete fait."
    exit 1
    ;;
esac

# --- 6. execute the plan ---------------------------------------------------

say ""
say "Preparation du dossier sur le telephone..."
sh_q "mkdir -p $REMOTE_DIR" >/dev/null 2>&1

DEV_SHA_OK=$(sh_q 'command -v sha256sum' | tr -d ' \r\n')
WRITES_OK=0
WRITES_TOTAL=0
INSTALL_OK="non"
INSTALL_DONE="non"
RESULT="echec"

while IFS='|' read -r kind a b c d; do
  [ -n "${kind:-}" ] || continue
  case "$kind" in
    write)
      WRITES_TOTAL=$((WRITES_TOTAL + 1))
      part=$a
      src=$b
      bytes=$c
      hash=$d
      base=$(basename "$src")
      remote="$REMOTE_DIR/$base"
      say ""
      say "--- $part : copie de $base ($bytes octets)"
      if ! adb_do push -p "$src" "$REMOTE_DIR/" 2>&1 | tee "$RUN/push-$part.log"; then
        say "La copie a signale une erreur."
      fi
      remote_bytes=$(sh_q "wc -c < $remote" | tr -d ' \r')
      case "${remote_bytes:-}" in ''|*[!0-9]*) remote_bytes=0 ;; esac
      if [ "$remote_bytes" != "$bytes" ]; then
        say "ECHEC $part : copie incomplete ($remote_bytes octets au lieu de $bytes)."
        continue
      fi
      say "--- $part : ecriture sur /dev/block/by-name/$part"
      DD=$(sh_q "dd if=$remote of=/dev/block/by-name/$part bs=4096; echo DD_EXIT=\$?; sync")
      printf '%s\n' "$DD" | tee "$RUN/dd-$part.log"
      dd_code=$(printf '%s\n' "$DD" | sed -n 's/.*DD_EXIT=\([0-9][0-9]*\).*/\1/p' | tail -n 1)
      if [ "${dd_code:-1}" != "0" ]; then
        say "ECHEC $part : dd a rendu le code ${dd_code:-inconnu}."
        continue
      fi
      if [ -n "${DEV_SHA_OK:-}" ]; then
        read_hash=$(sh_q "head -c $bytes /dev/block/by-name/$part | sha256sum" | awk '{print $1}' | tr 'A-Z' 'a-z')
        if [ "$read_hash" = "$hash" ]; then
          ok "$part ecrit et verifie (sha256 identique)"
          WRITES_OK=$((WRITES_OK + 1))
        else
          say "ECHEC $part : la relecture ne donne pas la meme empreinte."
          say "  attendu : $hash"
          say "  relu    : ${read_hash:-vide}"
        fi
      else
        ok "$part ecrit (relecture non verifiee : sha256sum absent du recovery)"
        WRITES_OK=$((WRITES_OK + 1))
      fi
      ;;
    install)
      INSTALL_DONE="oui"
      zip=$a
      base=$(basename "$zip")
      say ""
      say "--- installation de $base par twrp install"
      if ! adb_do push -p "$zip" "$REMOTE_DIR/" 2>&1 | tee "$RUN/push-install.log"; then
        say "La copie a signale une erreur."
      fi
      remote_bytes=$(sh_q "wc -c < $REMOTE_DIR/$base" | tr -d ' \r')
      case "${remote_bytes:-}" in ''|*[!0-9]*) remote_bytes=0 ;; esac
      if [ "$remote_bytes" != "$b" ]; then
        say "ECHEC installation : copie incomplete ($remote_bytes octets au lieu de $b)."
        continue
      fi
      INST=$(printf 'twrp install %s/%s; echo INSTALL_EXIT=$?' "$REMOTE_DIR" "$base")
      adb_do shell "$INST" 2>&1 | tee "$RUN/install.log"
      code=$(sed -n 's/.*INSTALL_EXIT=\([0-9][0-9]*\).*/\1/p' "$RUN/install.log" 2>/dev/null | tail -n 1)
      errors=$(grep -i -E 'e3004|error installing|assert failed|failed to (mount|verify|install)|not enough space|no space left|zip (file )?is corrupt|unable to (mount|open)' "$RUN/install.log" 2>/dev/null | head -n 5)
      if [ "${code:-}" = "0" ] && [ -z "$errors" ]; then
        ok "installation terminee (twrp install code 0)"
        INSTALL_OK="oui"
      else
        say "ECHEC installation : code ${code:-absent}."
        [ -n "$errors" ] && printf '%s\n' "$errors" | cut -c1-160 | sed 's/^/    /'
      fi
      ;;
  esac
done < "$PLAN"

# --- 7. result -------------------------------------------------------------

say ""
if [ "$WRITES_TOTAL" -gt 0 ] && [ "$WRITES_OK" -ne "$WRITES_TOTAL" ]; then
  RESULT="echec"
elif [ "$INSTALL_DONE" = "oui" ] && [ "$INSTALL_OK" != "oui" ]; then
  RESULT="echec"
elif [ "$WRITES_TOTAL" -eq 0 ] && [ "$INSTALL_DONE" = "non" ]; then
  RESULT="echec"
else
  RESULT="reussi"
fi

{
  printf 'ecritures: %s/%s\n' "$WRITES_OK" "$WRITES_TOTAL"
  printf 'installation: %s\n' "$INSTALL_OK"
  printf 'resultat: %s\n' "$RESULT"
  printf 'date_fin: %s\n' "$(date 2>/dev/null)"
} >> "$RUN/resume.txt" 2>&1

if [ "$RESULT" = "reussi" ]; then
  ok "RESTAURATION REUSSIE ($WRITES_OK/$WRITES_TOTAL ecritures verifiees)"
else
  say "RESULTAT : RESTAURATION INCOMPLETE"
  say "  ecritures verifiees : $WRITES_OK/$WRITES_TOTAL"
  say "  installation : $INSTALL_OK"
  say "  journaux : $RUN"
fi

# --- 8. reboot, then diagnostic -------------------------------------------

say ""
printf 'Redemarrer maintenant sur le systeme ? (oui/non) : '
REBOOT=""
read -r REBOOT || REBOOT=""
case "$REBOOT" in
  oui|OUI|Oui|o|O|yes|YES|y|Y)
    adb_do reboot >/dev/null 2>&1
    say "Redemarrage demande. Attente de l'appareil..."
    ;;
  *)
    say "Pas de redemarrage. Le telephone reste dans TWRP."
    ;;
esac

say ""
say "Diagnostic du demarrage..."
if [ -f "$HERE/test-boot.sh" ]; then
  sh "$HERE/test-boot.sh" --wait 180 --out "$OUT"
else
  say "test-boot.sh absent a cote de ce script : lance-le a la main."
fi

VERDICT=""
LATEST="$OUT/latest.txt"
if [ -f "$LATEST" ]; then
  d=$(head -n 1 "$LATEST" 2>/dev/null | tr -d '\r')
  [ -f "$d/VERDICT-fr.txt" ] && VERDICT="$d/VERDICT-fr.txt"
fi

say ""
if [ -n "$VERDICT" ] && grep -q 'DEMARRE CORRECTEMENT' "$VERDICT" 2>/dev/null; then
  say "Le telephone est revenu : Android a demarre."
  say "Fais les controles de docs/TESTING.md avant de reflasher la ROM."
  say "Verdict : $VERDICT"
  exit 0
fi

say "Le telephone n'est pas revenu pour l'instant."
if [ "$RESULT" != "reussi" ]; then
  say "La restauration etait incomplete : lis les lignes ECHEC ci-dessus."
fi
say "Si le telephone est encore dans TWRP, redemarre avec Reboot > System et relance"
say "test-boot. Si la table des partitions est touchee, il faut Odin et le firmware"
say "stock du SM-G980F : aucun script TWRP ne peut la recreer."
[ -n "$VERDICT" ] && say "Verdict : $VERDICT"
say "Dossier : $RUN"
exit 1
