#!/system/bin/sh
# analyze-diag.sh - read a boot-diag folder and print a French verdict.
#
# Usage:
#   sh analyze-diag.sh [/sdcard/OriginOS7-diag | <run folder>]
#
# Reads the .txt files written by twrp-collect.sh and system-collect.sh.
# Names the probable cause and the next action, one block per finding.
# Writes VERDICT-fr.txt in the run folder and in its parent.
#
# POSIX sh only. No network, no root, no change on the phone.

set -u

VERSION="1.0"
BASE="${1:-/sdcard/OriginOS7-diag}"
SUPER_BUDGET=9437184000
OUT="VERDICT-fr.txt"

say() { printf '%s\n' "$*"; }
have() { command -v "$1" >/dev/null 2>&1; }

case "${1:-}" in
  -h|--help)
    sed -n '2,13p' "$0" | sed 's/^# \{0,1\}//'
    exit 0
    ;;
esac

# --- locate the run folder -------------------------------------------------

DIR=""
if [ -d "$BASE" ] && { [ -f "$BASE/meta.txt" ] || [ -f "$BASE/getprop.txt" ] || [ -f "$BASE/logcat.txt" ]; }; then
  DIR="$BASE"
elif [ -d "$BASE" ] && [ -f "$BASE/latest.txt" ]; then
  cand=$(head -n 1 "$BASE/latest.txt" 2>/dev/null)
  [ -n "${cand:-}" ] && [ -d "$cand" ] && DIR="$cand"
fi
if [ -z "$DIR" ] && [ -d "$BASE" ]; then
  for d in "$BASE"/run-*; do
    [ -d "$d" ] && DIR="$d"
  done
fi
if [ -z "$DIR" ] || [ ! -d "$DIR" ]; then
  say "Aucun dossier de collecte trouve dans : $BASE"
  say "Lance d'abord la collecte :"
  say "  sh twrp-collect.sh"
  exit 2
fi

ROOT=$(dirname "$DIR")
REPORT="$DIR/$OUT"
DETAIL="$DIR/.verdict-detail.$$"
TMP="$DIR/.verdict-tmp.$$"
mkdir -p "$TMP" 2>/dev/null || TMP="/tmp/boot-diag.$$"
mkdir -p "$TMP" 2>/dev/null || true
: > "$DETAIL" || exit 1

cleanup() { rm -rf "$TMP" 2>/dev/null || true; rm -f "$DETAIL" 2>/dev/null || true; }
trap cleanup 0 1 2 15

# --- helpers ---------------------------------------------------------------

FIND=0
TOP=""
TOP_ACTION=""

finding() {
  FIND=$((FIND + 1))
  { printf '\n%d. [%s] %s\n' "$FIND" "$1" "$2"; } >> "$DETAIL"
  if [ -z "$TOP" ]; then
    TOP="$2"
    TOP_ACTION="$3"
  fi
}

add() { printf '   %s\n' "$*" >> "$DETAIL"; }

# count_hits <extended regex>
count_hits() {
  [ -f "$TMP/all.txt" ] || { printf '0'; return; }
  n=$(grep -c -i -E -- "$1" "$TMP/all.txt" 2>/dev/null)
  case "${n:-}" in ''|*[!0-9]*) n=0 ;; esac
  printf '%s' "$n"
}

# show_hits <extended regex> <max lines>
show_hits() {
  pat=$1
  lim=$2
  shown=0
  for f in "$DIR"/*.txt; do
    [ -f "$f" ] || continue
    case "${f##*/}" in
      VERDICT*) continue ;;
    esac
    [ "$shown" -ge "$lim" ] && break
    left=$((lim - shown))
    block=$(grep -i -E -- "$pat" "$f" 2>/dev/null | head -n "$left" | cut -c1-200 | sed "s|^|     ${f##*/} : |")
    [ -n "$block" ] || continue
    printf '%s\n' "$block" >> "$DETAIL"
    n=$(printf '%s\n' "$block" | wc -l | tr -d ' ')
    shown=$((shown + n))
  done
}

# show_count <label> <extended regex> <max lines>
show_count() {
  n=$(count_hits "$2")
  if [ "$n" -gt 0 ]; then
    add "$1 : $n ligne(s)"
    show_hits "$2" "$3"
  fi
}

# --- gather all text -------------------------------------------------------

for f in "$DIR"/*.txt; do
  [ -f "$f" ] || continue
  case "${f##*/}" in
    VERDICT*) continue ;;
  esac
  printf '### fichier : %s\n' "${f##*/}" >> "$TMP/all.txt"
  cat "$f" >> "$TMP/all.txt" 2>/dev/null
  printf '\n\n' >> "$TMP/all.txt"
done

TEXT_BYTES=0
[ -f "$TMP/all.txt" ] && TEXT_BYTES=$(wc -c < "$TMP/all.txt" 2>/dev/null | tr -d ' ')
case "${TEXT_BYTES:-}" in ''|*[!0-9]*) TEXT_BYTES=0 ;; esac

MODE="inconnu"
if [ -f "$DIR/meta.txt" ]; then
  MODE=$(grep -m1 '^mode:' "$DIR/meta.txt" 2>/dev/null | sed 's/^mode: *//')
fi
[ -n "${MODE:-}" ] || MODE="inconnu"

BOOT_DONE=$(grep -m1 '^boot_completed:' "$DIR/meta.txt" 2>/dev/null | sed 's/^boot_completed: *//')
[ -n "${BOOT_DONE:-}" ] || BOOT_DONE="inconnu"

if [ "$TEXT_BYTES" -lt 200 ]; then
  say "Les fichiers de $DIR sont vides ou presque."
  say "Relance la collecte, puis renvoie le dossier."
  exit 3
fi

# --- 1. verified boot (AVB) ------------------------------------------------

PAT_AVB='avb_slot_verify|avb_vbmeta|Error verifying|vbmeta.*(fail|error|invalid|refus|not signed|OK_NOT_SIGNED)|Verified Boot|verification failed|verifiedbootstate=green|androidboot.verifiedbootstate=green'
AVB_HITS=$(count_hits "$PAT_AVB")
AVB_OFF=""
AVB_SEEN=""
if ls "$DIR"/vbmeta-*.txt >/dev/null 2>&1; then
  if grep -q 'verification_disabled: oui' "$DIR"/vbmeta-*.txt 2>/dev/null; then
    AVB_OFF="oui"
  elif grep -q 'verification_disabled: non' "$DIR"/vbmeta-*.txt 2>/dev/null; then
    AVB_OFF="non"
  fi
  if grep -q 'verification_disabled: inconnu' "$DIR"/vbmeta-*.txt 2>/dev/null || grep -q 'etat: dump vide' "$DIR"/vbmeta-*.txt 2>/dev/null; then
    AVB_SEEN="illisible"
  fi
fi

if [ "$BOOT_DONE" != "1" ] && { [ "$AVB_OFF" = "non" ] || [ "$AVB_SEEN" = "illisible" ]; }; then
  finding "BLOQUANT" "Verification AVB activee ou vbmeta illisible" \
    "Reflashe le vbmeta fourni par ArtisanROM (odin/vbmeta.img, 9 936 octets, verification desactivee) sur la partition vbmeta, puis redemarre. Ne reverrouille pas le bootloader."
  add "Cause probable : le bootloader verifie boot, dtbo, super. Une image non signee, ou un vbmeta sans le drapeau de desactivation, arrete le demarrage avant que le noyau n'ecrive quoi que ce soit."
  add "C'est le cas classique de l'ecran noir total, sans journal noyau."
  if [ -n "$AVB_SEEN" ]; then
    add "Le dump vbmeta est vide ou ne commence pas par AVB0 : la partition est peut-etre mal ecrite."
  else
    add "Lu dans vbmeta-*.txt : verification_disabled=non."
  fi
  show_hits 'magic:|flags:|verification_disabled:|hashtree_disabled:|rollback_index:' 6
elif [ "$AVB_HITS" -gt 0 ] && [ "$BOOT_DONE" != "1" ]; then
  finding "BLOQUANT" "Verification AVB refusee au demarrage" \
    "Reflashe vbmeta (verification desactivee) puis, si le refus continue, reflashe boot et dtbo depuis le pack ArtisanROM x1s."
  add "Cause probable : la chaine de verification refuse une image (boot, dtbo ou vbmeta). Le noyau a pu demarrer puis s'arreter."
  show_hits "$PAT_AVB" 6
elif [ "$AVB_OFF" = "oui" ]; then
  add "vbmeta : verification desactivee, comme attendu pour ce port."
fi

# --- 2. dm-verity ----------------------------------------------------------

PAT_VERITY='dm-verity|dm_verity|verity_ctr|device-mapper: verity|EIO|Buffer I/O error|verity.*corrupt|corrupt.*verity'
VERITY_HITS=$(count_hits "$PAT_VERITY")
if [ "$VERITY_HITS" -gt 0 ]; then
  finding "PROBABLE" "Verity refuse une partition" \
    "Formate les partitions dynamiques et reflashe le zip. Si le message revient, le noyau doit avoir verity desactive : utilise le boot.img ArtisanROM x1s, pas un noyau stock."
  add "Cause probable : dm-verity compare un bloc a son arbre de hachage. Un system, vendor ou product ecrit a moitie, ou monte en lecture-ecriture, casse la chaine. Le montage echoue ensuite en EIO."
  show_hits "$PAT_VERITY" 6
fi

# --- 3. SELinux denials ----------------------------------------------------

AVC=$(count_hits 'avc: *denied|type=1400')
if [ "$AVC" -ge 5 ]; then
  finding "PROBABLE" "Refus SELinux repetes ($AVC lignes)" \
    "Pour ce port, le noyau doit demarrer avec androidboot.selinux=permissive (voir docs/FEASIBILITY.md). Si le telephone reste en enforcing, ajoute les regles listees a hw/core/sepolicy/core_vendor.te et recompile la policy."
  add "Cause probable : le framework vivo demande un fichier, un service ou une propriete que la policy Samsung n'autorise pas pour ce domaine. Un seul refus bloque un service ; plusieurs refus bloquent le boot."
  add "Domaines qui refusent le plus :"
  for f in "$DIR"/*.txt; do
    [ -f "$f" ] || continue
    case "${f##*/}" in VERDICT*) continue ;; esac
    cat "$f" 2>/dev/null
  done | grep -o 'scontext=[^ ]*' 2>/dev/null | sort | uniq -c | sort -rn | head -5 | sed 's/^/     /' >> "$DETAIL"
  show_hits 'avc: *denied' 5
elif [ "$AVC" -gt 0 ]; then
  add "SELinux : $AVC refus, sous le seuil de blocage. A garder sous surveillance."
  show_hits 'avc: *denied' 2
fi

# --- 4. loop on one service ------------------------------------------------

: > "$TMP/names"
for f in "$DIR"/*.txt; do
  [ -f "$f" ] || continue
  case "${f##*/}" in VERDICT*) continue ;; esac
  grep -h -o -E "Service '[^']+'|Process [A-Za-z0-9_.]+ .*(died|has died)" "$f" 2>/dev/null >> "$TMP/names"
done
sed -e "s/^Service '//" -e "s/'$//" -e 's/^Process //' -e 's/ .*//' "$TMP/names" 2>/dev/null \
  | grep -v '^$' | sort | uniq -c | sort -rn | head -5 > "$TMP/topnames" 2>/dev/null

LOOP_NAME=""
LOOP_COUNT=0
if [ -s "$TMP/topnames" ]; then
  LOOP_COUNT=$(head -n 1 "$TMP/topnames" | sed 's/^ *//' | cut -d' ' -f1)
  LOOP_NAME=$(head -n 1 "$TMP/topnames" | sed 's/^ *//' | cut -d' ' -f2-)
fi
case "${LOOP_COUNT:-0}" in ''|*[!0-9]*) LOOP_COUNT=0 ;; esac

if [ "$LOOP_COUNT" -ge 3 ] && [ -n "${LOOP_NAME:-}" ]; then
  finding "BLOQUANT" "Boucle sur le service $LOOP_NAME" \
    "Regarde les lignes de $LOOP_NAME dans logcat.txt et dmesg.txt. Le plus souvent : binaire absent de /vendor/bin/hw, bibliotheque .so manquante, ou refus SELinux. Corrige cette dependance, pas le service."
  add "Cause probable : $LOOP_NAME est relance par init et meurt a chaque fois ($LOOP_COUNT occurrences). Le systeme n'atteint jamais sys.boot_completed=1."
  show_hits "$LOOP_NAME" 6
  add "Services les plus relances :"
  sed 's/^/     /' "$TMP/topnames" >> "$DETAIL" 2>/dev/null
fi

# --- 5. a service cannot start --------------------------------------------

PAT_SVC='cannot execve|exited with status|Fatal signal|CANNOT LINK EXECUTABLE|cannot locate symbol|library "[^"]*" not found|\.so.*not found|system_server.*(crash|died)|WATCHDOG KILLING|zygote.*Fatal|has died|init: *Service .* (exited|failed)|init: *cannot'
SVC_HITS=$(count_hits "$PAT_SVC")
if [ "$SVC_HITS" -gt 0 ]; then
  finding "PROBABLE" "Un service ne demarre pas" \
    "Ouvre logcat.txt a la premiere ligne Fatal signal ou CANNOT LINK. Un binaire qui ne trouve pas sa bibliotheque se repare en copiant la .so dans /vendor/lib64 (ou /vendor/lib) depuis le vendor Samsung. Un service qui sort en status 1 a un refus SELinux ou un fichier de configuration absent."
  add "Cause probable : le processus existe mais meurt au lancement (binaire, bibliotheque ou permission). Le service Android qui en depend reste en attente."
  show_hits "$PAT_SVC" 6
fi

# --- 6. HAL missing from the manifest -------------------------------------

PAT_HAL='not declared in the VINTF manifest|is not declared|Waiting for service|Failed to get service|does not exist in the VINTF|not found in the manifest|incompatible.*(manifest|vintf)|(manifest|vintf).*incompatible|vintf.*(error|fail)|getService.*not found|Unable to (get|find) [a-z. ]*service|HAL [a-z. ]*not (found|available)|hwservicemanager.*(not found|error)|servicemanager.*(not found|could not)'
HAL_HITS=$(count_hits "$PAT_HAL")
if [ "$HAL_HITS" -gt 0 ]; then
  finding "PROBABLE" "HAL absent du manifeste VINTF ou du runtime" \
    "Verifie le nom exact du HAL dans lshal.txt, puis declare-le dans le fragment /vendor/etc/vintf/manifest.xml (voir hw/ims/vintf/device_manifest_radio.xml comme modele). Si le HAL est declare mais absent, son binaire dans /vendor/bin/hw ne demarre pas."
  add "Cause probable : le framework demande un HAL que le vendor ne declare pas, ou declare un HAL dont le binaire ne tourne pas. Sur un port cross-vendor, un manifeste incomplet suffit a bloquer le boot."
  show_hits "$PAT_HAL" 6
fi

# --- 7. a partition does not mount ----------------------------------------

PAT_MOUNT='Failed to mount|failed to mount|could not be mounted|mount.*(failed|error)|fsck.*fail|e2fsck.*(error|fail)|Invalid argument.*(system|vendor|product|userdata)|encrypt.*(fail|error)|decrypt.*(fail|error)|metadata.*(fail|error)'
MOUNT_HITS=$(count_hits "$PAT_MOUNT")
if [ "$MOUNT_HITS" -gt 0 ]; then
  finding "PROBABLE" "Une partition ne se monte pas" \
    "Fais Wipe > Format Data (taper yes), puis redemarre. Si le message parle de metadata ou de modifs, reflashe le zip. Une donnee chiffree d'une autre ROM empeche le montage de /data."
  add "Cause probable : /data ou /metadata garde un chiffrement d'une autre ROM, ou une partition du super est illisible. Le systeme redemarre avant l'interface."
  show_hits "$PAT_MOUNT" 6
fi

# --- 8. partitions: missing or wrong size ---------------------------------

PART_ROWS=0
ZERO=""
: > "$TMP/names2"
if [ -f "$DIR/partitions.txt" ]; then
  while IFS='|' read -r pname ppath pbytes pmib psrc; do
    case "${pname:-}" in ''|'#'*) continue ;; esac
    case "$pname" in *[!a-z0-9_]*) continue ;; esac
    printf '%s\n' "$pname" >> "$TMP/names2"
    PART_ROWS=$((PART_ROWS + 1))
    case "${pbytes:-}" in ''|*[!0-9]*) pbytes=0 ;; esac
    if [ "$pbytes" -eq 0 ]; then
      case "${psrc:-}" in
        *taille_inconnue*) add "Partition $pname : taille non lue (sysfs absent)." ;;
        *) ZERO="$ZERO $pname" ;;
      esac
    else
      case "$pname" in
        boot)
          if [ "$pbytes" -lt 33554432 ]; then
            add "Partition boot : $pmib Mio, attendu 61 865 984 octets (59 Mio)."
          fi
          ;;
        dtbo)
          if [ "$pbytes" -lt 1048576 ]; then
            add "Partition dtbo : $pmib Mio, attendu 8 Mio."
          fi
          ;;
        super)
          if [ "$pbytes" -lt "$SUPER_BUDGET" ]; then
            add "Partition super : $pmib Mio, budget du port 9 000 Mio."
          fi
          ;;
      esac
    fi
  done < "$DIR/partitions.txt"
fi

if [ "$PART_ROWS" -gt 0 ]; then
  MISSING=""
  for n in boot dtbo vbmeta super; do
    grep -qx "$n" "$TMP/names2" 2>/dev/null || MISSING="$MISSING $n"
  done
  if [ -n "$MISSING" ]; then
    finding "BLOQUANT" "Partition manquante :$MISSING" \
      "La table de partitions ne correspond pas au S20. Reflashe le zip TWRP complet ; s'il manque encore une partition, reviens au firmware stock avec Odin avant de reessayer."
    add "Cause probable : le flash n'a pas ecrit toutes les partitions, ou la table a ete modifiee. Un super absent ou un vbmeta absent arrete le bootloader."
  fi
  if [ -n "${ZERO:-}" ]; then
    finding "BLOQUANT" "Partition vide (taille 0) :$ZERO" \
      "Reflashe le zip TWRP. Le super doit faire 9 437 184 000 octets (9 000 Mio), boot 61 865 984 octets (59 Mio), dtbo 8 Mio."
    add "Cause probable : l'ecriture s'est arretee (zip incomplet, place insuffisante, ou batterie)."
  fi
else
  add "Tailles de partitions non lues : ce dossier vient du systeme, pas de TWRP. Pour les tailles, lance twrp-collect.sh depuis TWRP."
fi

# --- 9. kernel panic -------------------------------------------------------

PAT_PANIC='Kernel panic|Unable to handle kernel|Internal error|Oops \(|BUG: |SError|watchdog bite|VFS: Cannot open root|No filesystem could mount|Unable to mount (root|/system|/vendor)'
PANIC_HITS=$(count_hits "$PAT_PANIC")
if [ "$PANIC_HITS" -gt 0 ]; then
  finding "BLOQUANT" "Le noyau plante" \
    "Remets le boot.img ArtisanROM x1s et le dtbo.img x1s, puis redemarre. Un noyau d'un autre modele ou un dtbo incompatible provoque exactement ces lignes."
  add "Cause probable : panique du noyau, souvent un dtbo ou un boot d'un autre appareil, ou une option de noyau absente."
  show_hits "$PAT_PANIC" 6
fi

# --- 10. no kernel trace at all -------------------------------------------

KERNEL_REAL=$(grep -c -v -E '^###|^$' "$DIR/kernel.txt" 2>/dev/null || echo 0)
RAMOOPS_REAL=$(grep -c -v -E '^###|^$' "$DIR/ramoops.txt" 2>/dev/null || echo 0)
case "${KERNEL_REAL:-}" in ''|*[!0-9]*) KERNEL_REAL=0 ;; esac
case "${RAMOOPS_REAL:-}" in ''|*[!0-9]*) RAMOOPS_REAL=0 ;; esac
if [ "$FIND" -eq 0 ] && [ $((KERNEL_REAL + RAMOOPS_REAL)) -lt 20 ] && [ "$BOOT_DONE" != "1" ]; then
  finding "A VERIFIER" "Aucune trace du noyau" \
    "Redemarre normalement, attends 60 secondes, puis force TWRP (Volume Haut + Power) et relance twrp-collect.sh. Si le dossier reste vide, le noyau n'a pas demarre : reflashe boot et dtbo."
  add "Cause probable : le telephone s'arrete avant l'ecriture du journal (AVB, boot ou dtbo), ou le pstore est vide. Sans trace, on ne peut pas distinguer un refus AVB d'un noyau qui ne demarre pas."
fi

# --- report ----------------------------------------------------------------

if [ "$BOOT_DONE" = "1" ]; then
  add "sys.boot_completed=1 : Android a demarre. Les constats ci-dessus sont des defauts d'execution, pas des blocages de boot."
fi
VERIFIED=$(grep -m1 'verifiedbootstate:' "$DIR/meta.txt" 2>/dev/null | sed 's/.*: *//')
[ -n "${VERIFIED:-}" ] || VERIFIED=$(grep -o 'androidboot.verifiedbootstate=[a-z]*' "$DIR/kernel.txt" 2>/dev/null | head -1 | sed 's/.*=//')
[ -n "${VERIFIED:-}" ] && add "Etat verified boot lu : $VERIFIED (orange = bootloader deverrouille, green = verification active)."

{
  printf 'ORIGINOS7 - VERDICT DE DEMARRAGE\n'
  printf '================================\n'
  printf 'Dossier : %s\n' "$DIR"
  printf 'Mode de collecte : %s\n' "$MODE"
  printf 'Fichiers lus : %s octets de texte\n' "$TEXT_BYTES"
  printf 'Date de l analyse : %s\n' "$(date 2>/dev/null)"
  printf '\n'
  if [ -n "$TOP" ]; then
    printf 'Cause la plus probable : %s\n' "$TOP"
    printf 'Prochaine action      : %s\n' "$TOP_ACTION"
    printf 'Constats              : %s\n' "$FIND"
  else
    printf 'Aucun cas classique detecte dans ces fichiers.\n'
    printf 'Prochaine action : envoyer le dossier tel quel (voir plus bas).\n'
  fi
  printf '\nDETAIL\n------\n'
  if [ -s "$DETAIL" ]; then
    cat "$DETAIL"
  else
    printf '   Rien a signaler.\n'
  fi
  printf '\nCE QUE J ENVOIE\n---------------\n'
  for f in "$DIR"/*.txt "$DIR"/vbmeta-*.img; do
    [ -f "$f" ] || continue
    case "${f##*/}" in
      VERDICT*) continue ;;
    esac
    printf '   %-24s %s octets\n' "${f##*/}" "$(wc -c < "$f" 2>/dev/null | tr -d ' ')"
  done
  printf '\nPriorite : kernel.txt, ramoops.txt, recovery.txt, partitions.txt, vbmeta-*.txt,\n'
  printf 'puis logcat.txt, selinux.txt, lshal.txt, dmesg.txt si presents.\n'
} > "$REPORT" 2>&1

cp "$REPORT" "$ROOT/$OUT" 2>/dev/null || true

cat "$REPORT" 2>/dev/null
say ""
say "Rapport ecrit : $REPORT"
say "Copie simple : $ROOT/$OUT"
say "Envoie tout le dossier $DIR, pas une capture d'ecran."
