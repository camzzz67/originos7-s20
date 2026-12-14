#!/system/bin/sh
# diag-avant-flash.sh - etat du telephone AVANT le flash, depuis TWRP.
#
# Usage, dans le terminal TWRP :
#   sh diag-avant-flash.sh [/external_sd | /tmp | <dossier>]
#   sh diag-avant-flash.sh --zip /external_sd/OriginOS7-S20.zip
#   sh diag-avant-flash.sh --manifest /external_sd/images.sha256
#
# Ecrit UN SEUL fichier texte : <dossier>/ORIGINOS7-DIAG.txt
# Le script d'apres flash ajoute sa section au meme fichier.
#
# Lecture seule : aucun flash, aucun formatage, aucun reboot, aucun envoi.
# POSIX sh (toybox). Chaque outil est teste avant usage.

set -u

VERSION="2.0"
MODE="avant"
DEV="${DIAG_DEV:-/dev}"
SYS="${DIAG_SYS:-/sys}"
SUPER_BUDGET=9432989696
OUT=""
OUTDIR=""
ZIP="${DIAG_ZIP:-}"
MAN="${DIAG_MANIFEST:-}"

say() { printf '%s\n' "$*"; }
have() { command -v "$1" >/dev/null 2>&1; }

case "${1:-}" in
  -h|--help)
    sed -n '2,15p' "$0" | sed 's/^# \{0,1\}//'
    exit 0
    ;;
esac

while [ $# -gt 0 ]; do
  case "$1" in
    --zip)
      [ $# -ge 2 ] || { say "ERREUR : --zip sans valeur"; exit 2; }
      ZIP=$2; shift 2 ;;
    --manifest)
      [ $# -ge 2 ] || { say "ERREUR : --manifest sans valeur"; exit 2; }
      MAN=$2; shift 2 ;;
    -h|--help)
      sed -n '2,15p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *)
      OUTDIR=$1; shift ;;
  esac
done

# --- choose the output folder ---------------------------------------------

pick_out() {
  for d in "$1" /external_sd /sdcard1 /usb-otg /tmp; do
    [ -n "$d" ] || continue
    [ -d "$d" ] || continue
    if ( : >> "$d/.originos7-write-test" ) 2>/dev/null; then
      rm -f "$d/.originos7-write-test" 2>/dev/null || true
      OUT="$d/ORIGINOS7-DIAG.txt"
      return 0
    fi
  done
  return 1
}

if ! pick_out "$OUTDIR"; then
  say "ERREUR : aucun dossier accessible en ecriture."
  say "Monte la carte SD (TWRP > Mount > Micro SD card) ou utilise /tmp."
  say "Exemple : sh diag-avant-flash.sh /tmp"
  exit 1
fi

put() { printf '%s\n' "$*" >> "$OUT"; printf '%s\n' "$*"; }
sec() { put ""; put "----------------------------------------------------------------"; put "== $* =="; put "----------------------------------------------------------------"; }

# --- helpers ---------------------------------------------------------------

# dev_size <path> -> bytes, 0 when unknown
dev_size() {
  p=$1
  [ -e "$p" ] || { printf '0'; return; }
  t=$(readlink "$p" 2>/dev/null || true)
  b=$(basename "${t:-$p}")
  for s in "$SYS/class/block/$b/size" "$SYS/block/$b/size"; do
    if [ -r "$s" ]; then
      v=$(cat "$s" 2>/dev/null | tr -d ' \n')
      case "${v:-}" in
        ''|*[!0-9]*) : ;;
        *) printf '%s' "$((v * 512))"; return ;;
      esac
    fi
  done
  printf '0'
}

# by_name <name> -> path or empty
by_name() {
  [ -n "$BY" ] || return 0
  [ -e "$BY/$1" ] && printf '%s' "$BY/$1"
}

# lpdump_try <args...> : run lpdump, start lpdumpd once if the service is down
LPD_STARTED=0
lpdump_try() {
  $LPD "$@" 2>&1
  rc=$?
  if [ $rc -ne 0 ] && [ "$LPD_STARTED" -eq 0 ]; then
    LPD_STARTED=1
    if [ -x /system/bin/lpdumpd ]; then
      if have pgrep; then
        pgrep lpdumpd >/dev/null 2>&1 || /system/bin/lpdumpd >/dev/null 2>&1 &
      else
        ps 2>/dev/null | grep -q '[l]pdumpd' || /system/bin/lpdumpd >/dev/null 2>&1 &
      fi
      sleep 2
      say "  (lpdumpd lance, nouvel essai)"
      $LPD "$@" 2>&1
      rc=$?
    fi
  fi
  return $rc
}

# --- identify the phone ----------------------------------------------------

MODEL=$(getprop ro.boot.em.model 2>/dev/null || true)
if [ -z "${MODEL:-}" ] && [ -r /proc/cmdline ]; then
  MODEL=$(tr ' ' '\n' < /proc/cmdline 2>/dev/null | sed -n 's/^androidboot\.em\.model=//p' | head -n 1)
fi
if [ -z "${MODEL:-}" ] && [ -r /proc/bootconfig ]; then
  MODEL=$(grep -m1 'em\.model' /proc/bootconfig 2>/dev/null | sed 's/.*= *//;s/"//g')
fi

put "ORIGINOS7 - DIAGNOSTIC DE FLASH"
put "outil: diag-avant-flash.sh v$VERSION"
put "mode: avant flash"
put "date: $(date 2>/dev/null || echo inconnue)"
put "dossier: $OUT"

sec "IDENTITE"
put "modele: ${MODEL:-inconnu}"
put "device: $(getprop ro.product.device 2>/dev/null || echo inconnu)"
put "fingerprint: $(getprop ro.build.fingerprint 2>/dev/null || echo inconnu)"
put "twrp: $(getprop ro.twrp.version 2>/dev/null || echo inconnu)"
put "verifiedbootstate: $(getprop ro.boot.verifiedbootstate 2>/dev/null || echo inconnu)"
put "selinux: $(cat /sys/fs/selinux/enforce 2>/dev/null || echo inconnu)"
put "uptime: $(cat /proc/uptime 2>/dev/null || echo inconnu)"
put "noyau_twrp: $(cat /proc/version 2>/dev/null || echo inconnu)"

# --- super table -----------------------------------------------------------

BY=""
for d in "$DEV/block/by-name" "$DEV/block/bootdevice/by-name" \
         "$DEV"/block/platform/*/by-name "$DEV"/block/platform/*/*/by-name; do
  if [ -d "$d" ]; then BY=$d; break; fi
done

LPD=""
if have lpdump; then LPD=lpdump
elif [ -x /system/bin/lpdump ]; then LPD=/system/bin/lpdump
fi

sec "TABLE SUPER - lpdump"
if [ -n "$LPD" ]; then
  put "[lpdump]"
  lpdump_try >> "$OUT"
  put "code_lpdump=$?"
  put ""
  put "[lpdump -s]"
  lpdump_try -s >> "$OUT"
  put "code_lpdump_s=$?"
else
  put "lpdump: absent de ce TWRP"
fi

sec "TABLE SUPER - mappers"
put "[ls -l $DEV/block/mapper]"
if [ -d "$DEV/block/mapper" ]; then
  ls -l "$DEV/block/mapper" >> "$OUT" 2>&1
else
  put "dossier $DEV/block/mapper absent"
fi
put ""
put "[nom|octets|mio]"
SUM=0
MN=0
for m in "$DEV"/block/mapper/*; do
  [ -e "$m" ] || continue
  n=$(basename "$m")
  b=$(dev_size "$m")
  case "${b:-}" in ''|*[!0-9]*) b=0 ;; esac
  put "$n|$b|$((b / 1048576))"
  SUM=$((SUM + b))
  MN=$((MN + 1))
done
put "mappers|$MN"
put "somme_logique|$SUM|$((SUM / 1048576))"
put "budget_super|$SUPER_BUDGET|$((SUPER_BUDGET / 1048576))"
if [ "$SUM" -gt "$SUPER_BUDGET" ]; then
  put "ETAT_SUPER: DEPASSEMENT"
elif [ "$SUM" -gt 0 ]; then
  put "ETAT_SUPER: dans le budget"
else
  put "ETAT_SUPER: aucun mapper (normal avant le premier flash)"
fi

# --- partition sizes -------------------------------------------------------

sec "TAILLES PHYSIQUES"
put "by_name: ${BY:-aucun}"
put "nom|octets|mio|chemin"
for p in boot dtbo vbmeta super userdata metadata persist misc; do
  path=$(by_name "$p")
  if [ -n "$path" ]; then
    b=$(dev_size "$path")
    case "${b:-}" in ''|*[!0-9]*) b=0 ;; esac
    put "$p|$b|$((b / 1048576))|$path"
  else
    put "$p|absent|0|-"
  fi
done
put ""
put "[/proc/partitions]"
cat /proc/partitions >> "$OUT" 2>/dev/null || put "absent"
put ""
put "[montages]"
cat /proc/mounts >> "$OUT" 2>/dev/null || put "absent"

# --- expected hashes -------------------------------------------------------

sec "EMPREINTES ATTENDUES"
put "zip: ${ZIP:-non fourni}"
if [ -n "$ZIP" ]; then
  if [ -r "$ZIP" ]; then
    put "zip_octets: $(wc -c < "$ZIP" 2>/dev/null | tr -d ' ')"
    if have unzip; then
      if unzip -p "$ZIP" FLASH-INFO.txt > /tmp/originos7-flash-info.txt 2>/dev/null; then
        put ""
        put "[FLASH-INFO.txt du zip]"
        cat /tmp/originos7-flash-info.txt >> "$OUT" 2>/dev/null
      fi
      if unzip -p "$ZIP" images.sha256 > /tmp/originos7-images.sha256 2>/dev/null; then
        MAN=/tmp/originos7-images.sha256
      fi
    else
      put "unzip absent : FLASH-INFO.txt non lu"
    fi
  else
    put "zip illisible : $ZIP"
  fi
fi

if [ -n "$MAN" ] && [ -r "$MAN" ]; then
  put ""
  put "manifeste: $MAN"
  put "[sha256  octets  nom]"
  cat "$MAN" >> "$OUT" 2>/dev/null
else
  put ""
  put "manifeste: absent"
  put "Sans images.sha256, le script d'apres flash hache les partitions"
  put "mais ne peut pas comparer aux empreintes du zip."
fi

# --- previous flash, if any ------------------------------------------------

sec "DERNIER FLASH CONNU"
if [ -r /tmp/recovery.log ]; then
  put "recovery.log: present"
  grep -E 'OriginOS7|Flashing|Installing|E1001|E3004|E500|Done\.' /tmp/recovery.log 2>/dev/null \
    | tail -n 60 >> "$OUT"
else
  put "recovery.log: absent"
fi

sec "RESULTAT"
put "flash: pas encore execute dans cette session"
put "etat: reference enregistree"
put "sortie: $OUT"

say ""
say "Fichier pret : $OUT"
say "Apres le flash, lance : sh diag-apres-flash.sh $OUTDIR"
say "Il ajoute la section APRES au meme fichier. Envoie ce seul fichier."
