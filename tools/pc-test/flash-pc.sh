#!/bin/sh
# flash-pc.sh - flash the ROM zip from the PC, through adb, in TWRP.
#
# The phone must be in TWRP and visible by adb. The script checks the zip and
# its SHA256, shows a summary, asks for an explicit yes, pushes the zip to
# /sdcard/, runs "twrp install" with the full output on screen and in a file,
# reads the result, and offers to reboot.
#
# Usage:
#   sh flash-pc.sh                     zip found next to the script or in Downloads
#   sh flash-pc.sh --check-only        every check, nothing installed
#   sh flash-pc.sh --zip /path/x.zip
#   sh flash-pc.sh --sha256 <hex>      expected value from the release notes
#   sh flash-pc.sh --serial R58M1234
#
# Needs adb and sha256sum or shasum. Nothing is done without a typed "oui".

set -u

VERSION="1.0"
ADB="${ADB:-adb}"
SERIAL="${ANDROID_SERIAL:-}"
WAIT=120
ZIP=""
EXPECTED_SHA="48314c2209ccaf2589ed8e84330846f6ce283d58bb801a00eeafe5eab5f7a569"
CHECK_ONLY="non"
OUT=""
MARGIN=268435456
REMOTE_DIR="/sdcard"

say() { printf '%s\n' "$*"; }
ok() { printf 'OK   %s\n' "$*"; }
warn() { printf 'ATTENTION : %s\n' "$*"; }

HERE=$(CDPATH= cd -- "$(dirname -- "$0")" 2>/dev/null && pwd) || HERE="."

while [ $# -gt 0 ]; do
  case "$1" in
    -h|--help)
      sed -n '2,16p' "$0" | sed 's/^# \{0,1\}//'
      exit 0
      ;;
    --check-only) CHECK_ONLY="oui"; shift ;;
    --zip) ZIP="${2:-}"; shift 2 ;;
    --sha256) EXPECTED_SHA="${2:-}"; shift 2 ;;
    --serial) SERIAL="${2:-}"; shift 2 ;;
    --adb) ADB="${2:-adb}"; shift 2 ;;
    --wait) WAIT="${2:-120}"; shift 2 ;;
    --out) OUT="${2:-}"; shift 2 ;;
    --margin) MARGIN="${2:-268435456}"; shift 2 ;;
    *) say "Option inconnue : $1"; say "Voir : $0 --help"; exit 2 ;;
  esac
done

case "$WAIT" in ''|*[!0-9]*) say "--wait attend un nombre de secondes."; exit 2 ;; esac
case "$MARGIN" in ''|*[!0-9]*) say "--margin attend un nombre d'octets."; exit 2 ;; esac

if ! command -v "$ADB" >/dev/null 2>&1; then
  say "ERREUR : adb est introuvable."
  say "Installe les Platform-Tools Android, puis ouvre un nouveau terminal."
  exit 2
fi

if command -v timeout >/dev/null 2>&1; then TMO_BIN=timeout
elif command -v gtimeout >/dev/null 2>&1; then TMO_BIN=gtimeout
else TMO_BIN=""; fi

say "OriginOS7 - flash depuis le PC (v$VERSION)"
say ""

# --- helpers ---------------------------------------------------------------

adb_do() {
  if [ -n "$SERIAL" ]; then "$ADB" -s "$SERIAL" "$@"; else "$ADB" "$@"; fi
}

# sh_q <commande> : commande courte sur le telephone, avec delai maximum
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

find_zip() {
  for c in \
    "$HERE/OriginOS7-S20.zip" \
    "./OriginOS7-S20.zip" \
    "$HERE/../OriginOS7-S20.zip" \
    "$HOME/Downloads/OriginOS7-S20.zip" \
    "$HOME/Téléchargements/OriginOS7-S20.zip" \
    "$HOME/Desktop/OriginOS7-S20.zip"; do
    [ -f "$c" ] && { printf '%s\n' "$c"; return 0; }
  done
  for d in "$HOME/Downloads" "$HOME/Desktop" "$PWD" "$HERE"; do
    [ -d "$d" ] || continue
    f=$(ls "$d"/OriginOS*.zip 2>/dev/null | head -n 1)
    [ -n "$f" ] && { printf '%s\n' "$f"; return 0; }
  done
  return 1
}

# --- 1. wait for TWRP ------------------------------------------------------

say "Attente de TWRP ($WAIT s max)..."
i=0
STATE=""
SEEN=""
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
          say "Relance avec : sh flash-pc.sh --serial <numero>"
          exit 2
        fi
        STATE=""
        ;;
    esac
  fi
  case "$STATE" in device|recovery) break ;; esac
  # Keep what adb did report, so the message below can name it.
  case "$STATE" in
    unauthorized|offline|sideload|bootloader|host) SEEN="$STATE" ;;
  esac
  STATE=""
  sleep 2
  i=$((i + 2))
  if [ $((i % 10)) -eq 0 ]; then printf '.'; fi
done
printf '\n'

if [ -z "$STATE" ]; then
  case "${SEEN:-}" in
    unauthorized)
      say "Le telephone repond a adb, mais la session n'est pas autorisee (unauthorized)."
      say "Sur l'ecran du telephone : accepte 'Autoriser le debogage USB', coche"
      say "'Toujours autoriser'. Ensuite, sur le PC : adb kill-server, puis relance."
      say "Rien n'a ete fait."
      exit 2
      ;;
    offline)
      say "adb voit un appareil, mais il est hors ligne (offline)."
      say "Debranche et rebranche le cable, puis lance : adb kill-server"
      say "Relance flash-pc ensuite. Rien n'a ete fait."
      exit 2
      ;;
    sideload)
      say "Le telephone est en mode sideload, pas en recovery normal."
      say "Dans TWRP : Advanced > ADB Sideload > Stop, puis relance flash-pc."
      say "Rien n'a ete fait."
      exit 2
      ;;
  esac
  say "Aucun appareil adb. Le telephone n'est pas dans TWRP, ou le cable est debranche."
  say "Demarre en recovery : Volume Haut + Power, puis relance flash-pc."
  exit 2
fi

TWRP_BOOT=$(sh_q 'getprop ro.twrp.boot' | tr -d ' \r\n')
BMODE=$(sh_q 'getprop ro.boot.mode' | tr -d ' \r\n')
if [ "$TWRP_BOOT" != "1" ] && [ "$BMODE" != "recovery" ]; then
  say "Le telephone repond a adb mais il n'est pas dans TWRP (mode: ${BMODE:-inconnu})."
  say "Tu peux flasher seulement depuis TWRP : Volume Haut + Power, puis relance."
  say "Pour tester un demarrage depuis Android, utilise test-boot."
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

HAVE_BOOT="absent"; HAVE_DTBO="absent"; HAVE_VBMETA="absent"; HAVE_SUPER="absent"; HAVE_DATA="absent"
for p in boot dtbo vbmeta super userdata; do
  printf '%s\n' "$PART_LIST" | grep -qx "$p" 2>/dev/null || continue
  case "$p" in
    boot) HAVE_BOOT="present" ;;
    dtbo) HAVE_DTBO="present" ;;
    vbmeta) HAVE_VBMETA="present" ;;
    super) HAVE_SUPER="present" ;;
    userdata) HAVE_DATA="present" ;;
  esac
done

# --- 3. the zip on the PC --------------------------------------------------

if [ -z "$ZIP" ]; then
  ZIP=$(find_zip) || ZIP=""
fi
if [ -z "$ZIP" ] || [ ! -f "$ZIP" ]; then
  say "ERREUR : zip introuvable."
  say "Place OriginOS7-S20.zip a cote du script, ou passe --zip <chemin>."
  exit 3
fi

ZIP_BYTES=$(wc -c < "$ZIP" 2>/dev/null | tr -d ' ')
case "${ZIP_BYTES:-}" in ''|*[!0-9]*) say "ERREUR : lecture du zip impossible."; exit 3 ;; esac
ZIP_NAME=$(basename "$ZIP")

say "Calcul du SHA256 (quelques secondes)..."
LOCAL_SHA=$(sha256_of "$ZIP" | tr 'A-Z' 'a-z')
if [ -z "$LOCAL_SHA" ]; then
  say "ERREUR : ni sha256sum, ni shasum, ni openssl sur ce PC."
  say "Installe-en un, ou verifie l'empreinte a la main avant de flasher."
  exit 3
fi
EXPECTED_LOW=$(printf '%s' "$EXPECTED_SHA" | tr 'A-Z' 'a-z')

# --- 4. run folder and summary --------------------------------------------

[ -n "$OUT" ] || OUT="$HERE/runs"
if ! mkdir -p "$OUT" 2>/dev/null; then
  say "ERREUR : impossible d'ecrire dans $OUT"
  exit 1
fi
STAMP=$(date +%Y%m%d-%H%M%S 2>/dev/null || echo run)
RUN="$OUT/flash-$STAMP"
if ! mkdir -p "$RUN" 2>/dev/null; then
  say "ERREUR : impossible de creer $RUN"
  exit 1
fi
printf '%s\n' "$RUN" > "$OUT/latest-flash.txt" 2>/dev/null || true

{
  printf 'zip: %s\n' "$ZIP"
  printf 'zip_octets: %s\n' "$ZIP_BYTES"
  printf 'sha256_calcule: %s\n' "$LOCAL_SHA"
  printf 'sha256_annonce: %s\n' "$EXPECTED_LOW"
  printf 'modele: %s\n' "${MODEL_NAME:-inconnu}"
  printf 'device: %s\n' "${MODEL_DEVICE:-inconnu}"
  printf 'twrp: %s\n' "${TWRP_VER:-inconnu}"
  printf 'commande_twrp: %s\n' "${TWRP_CMD:-absente}"
  printf 'partitions: %s\n' "$PART_COUNT"
  printf 'espace_libre_ko: %s\n' "$FREE_KB"
  printf 'date: %s\n' "$(date 2>/dev/null)"
  printf 'check_only: %s\n' "$CHECK_ONLY"
} > "$RUN/resume.txt" 2>&1

say ""
say "FLASH DEPUIS LE PC - RESUME"
say "----------------------------------------"
say "Zip            : $ZIP_NAME"
say "Taille         : $ZIP_BYTES octets ($(gio "$ZIP_BYTES"))"
say "SHA256 calcule : $LOCAL_SHA"
say "SHA256 annonce : $EXPECTED_LOW"
say "Modele         : ${MODEL_NAME:-inconnu} (device ${MODEL_DEVICE:-inconnu})"
say "TWRP           : ${TWRP_VER:-inconnu}"
say "Partitions     : $PART_COUNT trouvees"
say "                 boot:$HAVE_BOOT dtbo:$HAVE_DTBO vbmeta:$HAVE_VBMETA super:$HAVE_SUPER userdata:$HAVE_DATA"
say "Espace /sdcard : $FREE_KB Ko libres ($(gio "$FREE_BYTES"))"
say "Cible          : $REMOTE_DIR/$ZIP_NAME"
say ""

FAILED="non"

if [ "$LOCAL_SHA" != "$EXPECTED_LOW" ]; then
  warn "le SHA256 ne correspond pas a la valeur annoncee."
  say "  attendu : $EXPECTED_LOW"
  say "  calcule : $LOCAL_SHA"
  say "Un zip incomplet s'installe a moitie et laisse le telephone sans systeme."
  say "Telecharge-le a nouveau. Si la version a change, passe la nouvelle valeur :"
  say "  sh flash-pc.sh --sha256 <empreinte>"
  FAILED="oui"
fi

case "$MODEL_DEVICE" in
  x1s) : ;;
  *)
    warn "le modele detecte n'est pas x1s (device ${MODEL_DEVICE:-inconnu})."
    say "Ce port est prevu pour le Galaxy S20 SM-G980F. Un autre modele peut etre abime."
    ;;
esac

if [ "$HAVE_BOOT" != "present" ] || [ "$HAVE_DTBO" != "present" ] ||
   [ "$HAVE_VBMETA" != "present" ] || [ "$HAVE_SUPER" != "present" ]; then
  warn "une partition attendue manque (boot, dtbo, vbmeta ou super)."
  say "Le flash de ce zip ne peut pas reussir dans cet etat."
  FAILED="oui"
fi

if [ "$FREE_BYTES" -lt $((ZIP_BYTES + MARGIN)) ]; then
  warn "pas assez d'espace sur /sdcard."
  say "  libre   : $FREE_BYTES octets"
  say "  necessaire : $ZIP_BYTES octets pour le zip, plus $MARGIN octets de marge"
  say "Libere de la place, ou utilise une carte SD : dans TWRP, change la cible."
  FAILED="oui"
fi

if [ -z "${TWRP_CMD:-}" ]; then
  warn "la commande 'twrp' est absente de ce recovery."
  say "Le flash automatique ne peut pas demarrer. Fais Install dans TWRP,"
  say "choisis le zip, puis lance test-boot apres le redemarrage."
  FAILED="oui"
fi

if [ "$FAILED" = "oui" ]; then
  say ""
  say "Verifications en echec : rien n'a ete copie, rien n'a ete installe."
  say "Detail : $RUN/resume.txt"
  exit 3
fi

ok "zip present et conforme"
ok "empreinte SHA256 identique a celle annoncee"
ok "espace suffisant sur /sdcard"
ok "partitions attendues presentes"
ok "commande twrp disponible"
say ""

if [ "$CHECK_ONLY" = "oui" ]; then
  say "Mode --check-only : tout est pret. Rien n'a ete installe."
  say "Pour flasher : sh flash-pc.sh --zip \"$ZIP\" --sha256 $EXPECTED_LOW"
  exit 0
fi

# --- 5. explicit confirmation ---------------------------------------------

say "Cette operation ecrit boot, dtbo et les partitions dynamiques."
say "Ne debranche pas le cable et ne verrouille pas l'ecran."
printf 'Installer ce zip maintenant ? Taper oui pour continuer : '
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

say ""
say "Copie de $ZIP_NAME vers $REMOTE_DIR (plusieurs minutes)..."
PUSH_START=$(date +%s 2>/dev/null || echo 0)
PUSH_LOG="$RUN/push.log"
if ! adb_do push -p "$ZIP" "$REMOTE_DIR/" 2>&1 | tee "$PUSH_LOG"; then
  say "La copie a signale une erreur. Verification de la taille sur le telephone..."
fi
PUSH_END=$(date +%s 2>/dev/null || echo 0)
PUSH_SECS=$((PUSH_END - PUSH_START))
[ "$PUSH_SECS" -gt 0 ] || PUSH_SECS=0

REMOTE_BYTES=$(sh_q "wc -c < $REMOTE_DIR/$ZIP_NAME" | tr -d ' \r')
case "${REMOTE_BYTES:-}" in ''|*[!0-9]*) REMOTE_BYTES=0 ;; esac
say "Taille sur le telephone : $REMOTE_BYTES octets"
if [ "$REMOTE_BYTES" != "$ZIP_BYTES" ]; then
  say ""
  say "ECHEC DE LA COPIE : $REMOTE_BYTES octets au lieu de $ZIP_BYTES."
  say "Le zip sur le telephone est incomplet. Rien n'a ete installe."
  say "Rebranche le cable et relance. Journal : $PUSH_LOG"
  exit 4
fi
ok "copie terminee et verifiee ($REMOTE_BYTES octets en ${PUSH_SECS}s)"
say ""

# --- 6. install ------------------------------------------------------------

INSTALL_LOG="$RUN/install.log"
say "Installation par twrp install. La sortie complete s'affiche et va dans :"
say "  $INSTALL_LOG"
say ""
INST=$(printf 'twrp install %s/%s; echo INSTALL_EXIT=$?' "$REMOTE_DIR" "$ZIP_NAME")
adb_do shell "$INST" 2>&1 | tee "$INSTALL_LOG"
say ""

# --- 7. result -------------------------------------------------------------

CODE=$(sed -n 's/.*INSTALL_EXIT=\([0-9][0-9]*\).*/\1/p' "$INSTALL_LOG" 2>/dev/null | tail -n 1)
ERRORS=$(grep -i -E 'e3004|error installing|assert failed|failed to (mount|verify|install)|not enough space|no space left|zip (file )?is corrupt|sha256.*(mismatch|fail)|unable to (mount|open)' "$INSTALL_LOG" 2>/dev/null | head -n 5)
sh_q 'tail -n 50 /tmp/recovery.log' > "$RUN/recovery-tail.txt" 2>&1

{
  printf 'code_installation: %s\n' "${CODE:-absent}"
  printf 'date_fin: %s\n' "$(date 2>/dev/null)"
} >> "$RUN/resume.txt" 2>&1

RESULT="echec"
if [ -n "${CODE:-}" ] && [ "$CODE" = "0" ] && [ -z "$ERRORS" ]; then
  RESULT="reussi"
elif [ -z "${CODE:-}" ] && [ -z "$ERRORS" ]; then
  RESULT="incertain"
fi

case "$RESULT" in
  reussi)
    ok "INSTALLATION REUSSIE (twrp install code 0, aucune erreur dans la sortie)"
    say "Sortie complete : $INSTALL_LOG"
    ;;
  *)
    say "RESULTAT : ECHEC DE L'INSTALLATION"
    if [ -n "${CODE:-}" ]; then
      say "  code twrp install : $CODE"
    else
      say "  code twrp install : absent de la sortie"
    fi
    if [ -n "$ERRORS" ]; then
      say "  lignes d'erreur :"
      printf '%s\n' "$ERRORS" | cut -c1-160 | sed 's/^/    /'
    fi
    say "  sortie complete : $INSTALL_LOG"
    say "  fin de recovery.log : $RUN/recovery-tail.txt"
    ;;
esac

# --- 8. failure: collect the evidence automatically -----------------------

if [ "$RESULT" != "reussi" ]; then
  say ""
  say "Collecte du diagnostic (le telephone est encore dans TWRP)..."
  if [ -f "$HERE/test-boot.sh" ]; then
    sh "$HERE/test-boot.sh" --wait 20 --out "$OUT"
  else
    say "test-boot.sh absent a cote de ce script : lance-le a la main."
  fi
  say ""
  say "Le verdict ci-dessus vient du dossier de collecte. Envoie ce dossier complet."
fi

# --- 9. reboot -------------------------------------------------------------

printf 'Redemarrer maintenant sur le systeme ? (oui/non) : '
REBOOT=""
read -r REBOOT || REBOOT=""
case "$REBOOT" in
  oui|OUI|Oui|o|O|yes|YES|y|Y)
    adb_do reboot >/dev/null 2>&1
    say "Redemarrage demande."
    say "Attends 60 secondes, puis lance test-boot (test-boot.bat ou sh test-boot.sh)."
    ;;
  *)
    say "Pas de redemarrage. Dans TWRP : Reboot > System."
    ;;
esac

say ""
say "Dossier du flash : $RUN"
[ "$RESULT" = "reussi" ] && exit 0
exit 1
