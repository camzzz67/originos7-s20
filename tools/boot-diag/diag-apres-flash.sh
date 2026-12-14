#!/system/bin/sh
# diag-apres-flash.sh - etat du telephone APRES le flash, depuis TWRP.
#
# Usage, dans le terminal TWRP, sans quitter le recovery :
#   sh diag-apres-flash.sh [/external_sd | /tmp | <dossier>]
#   sh diag-apres-flash.sh --zip /external_sd/OriginOS7-S20.zip
#   sh diag-apres-flash.sh --manifest /external_sd/images.sha256
#
# Ajoute une section au MEME fichier que le script d'avant flash :
#   <dossier>/ORIGINOS7-DIAG.txt
#
# Il lit la table super, les tailles, le journal du flash, puis calcule le
# SHA256 des sept images ecrites et le compare a images.sha256 du zip.
#
# Lecture seule sur les partitions. Le calcul des empreintes lit environ
# 8,6 Gio : compte 1 a 4 minutes. Aucun formatage, aucun reboot.

set -u

VERSION="2.0"
MODE="apres"
DEV="${DIAG_DEV:-/dev}"
SYS="${DIAG_SYS:-/sys}"
SUPER_BUDGET=9432989696
OUT=""
OUTDIR=""
ZIP="${DIAG_ZIP:-}"
MAN="${DIAG_MANIFEST:-}"

# Nouvel installeur : E1100, puis codes internes 30..41 (E1030..E1041).
# La forme souple couvre aussi "install-logical: code 30" ou "exit 36".
BOOT_SHA="df86ef85803f3baabf005d69143351b1aa046e8086b79748a0165b06f7f7f243"
DTBO_SHA="fe86294dc505eacafa5d5a8d372f7c68853c965ab91a48896e7da2b4f3ac4699"
INSTALL_LOG="/tmp/install-logical.log"
INSTALL_PAT='E1100|E103[0-9]|E104[01]'
INSTALL_SOFT_PAT='(install-logical|install_logical):[[:space:]]*(3[0-9]|4[01])([^0-9]|$)|(install-logical|install_logical).*(code|exit|erreur|error|\[)[^0-9]*(3[0-9]|4[01])([^0-9]|$)'

say() { printf '%s\n' "$*"; }
have() { command -v "$1" >/dev/null 2>&1; }

case "${1:-}" in
  -h|--help)
    sed -n '2,19p' "$0" | sed 's/^# \{0,1\}//'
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
    --no-hash)
      NOHASH=1; shift ;;
    -h|--help)
      sed -n '2,19p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *)
      OUTDIR=$1; shift ;;
  esac
done
NOHASH="${NOHASH:-0}"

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
  exit 1
fi

put() { printf '%s\n' "$*" >> "$OUT"; printf '%s\n' "$*"; }
sec() { put ""; put "----------------------------------------------------------------"; put "== $* =="; put "----------------------------------------------------------------"; }

# --- helpers ---------------------------------------------------------------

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

by_name() {
  [ -n "$BY" ] || return 0
  [ -e "$BY/$1" ] && printf '%s' "$BY/$1"
}

# ref_for <partition> -> "hash size" from the manifest, empty when absent
ref_for() {
  [ -n "$MAN" ] && [ -r "$MAN" ] || return 0
  want=$1
  while read -r h s n; do
    [ -n "${h:-}" ] || continue
    b=${n##*/}
    b=${b%.img}
    if [ "$b" = "$want" ]; then
      printf '%s %s\n' "$h" "$s"
      return 0
    fi
  done < "$MAN"
}

# sha_dev <device> <bytes> : SHA256 of exactly <bytes>, or of the whole device
sha_dev() {
  dev=$1
  size=${2:-0}
  case "${size:-}" in ''|*[!0-9]*) size=0 ;; esac
  if [ "$size" -gt 0 ] && [ $((size % 4096)) -eq 0 ]; then
    full=$((size / 1048576))
    rem4=$(((size % 1048576) / 4096))
    {
      dd if="$dev" bs=1048576 count="$full" 2>/dev/null
      if [ "$rem4" -gt 0 ]; then
        dd if="$dev" bs=4096 skip=$((full * 256)) count="$rem4" 2>/dev/null
      fi
    } | sha256sum 2>/dev/null | cut -d' ' -f1
  else
    dd if="$dev" bs=1048576 2>/dev/null | sha256sum 2>/dev/null | cut -d' ' -f1
  fi
}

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

# --- identity and state ----------------------------------------------------

MODEL=$(getprop ro.boot.em.model 2>/dev/null || true)
if [ -z "${MODEL:-}" ] && [ -r /proc/cmdline ]; then
  MODEL=$(tr ' ' '\n' < /proc/cmdline 2>/dev/null | sed -n 's/^androidboot\.em\.model=//p' | head -n 1)
fi

put "ORIGINOS7 - DIAGNOSTIC DE FLASH"
put "outil: diag-apres-flash.sh v$VERSION"
put "mode: apres flash"
put "date: $(date 2>/dev/null || echo inconnue)"
put "dossier: $OUT"

sec "IDENTITE"
put "modele: ${MODEL:-inconnu}"
put "device: $(getprop ro.product.device 2>/dev/null || echo inconnu)"
put "fingerprint: $(getprop ro.build.fingerprint 2>/dev/null || echo inconnu)"
put "twrp: $(getprop ro.twrp.version 2>/dev/null || echo inconnu)"
put "verifiedbootstate: $(getprop ro.boot.verifiedbootstate 2>/dev/null || echo inconnu)"
put "uptime: $(cat /proc/uptime 2>/dev/null || echo inconnu)"

BY=""
for d in "$DEV/block/by-name" "$DEV/block/bootdevice/by-name" \
         "$DEV"/block/platform/*/by-name "$DEV"/block/platform/*/*/by-name; do
  if [ -d "$d" ]; then BY=$d; break; fi
done

LPD=""
if have lpdump; then LPD=lpdump
elif [ -x /system/bin/lpdump ]; then LPD=/system/bin/lpdump
fi

sec "TABLE SUPER APRES FLASH - lpdump"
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

sec "MAPPERS APRES FLASH"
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
  put "ETAT_SUPER: aucun mapper apres le flash"
fi

sec "TAILLES PHYSIQUES APRES FLASH"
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

# --- manifest --------------------------------------------------------------

if [ -n "$ZIP" ] && [ -r "$ZIP" ] && have unzip; then
  unzip -p "$ZIP" images.sha256 > /tmp/originos7-images.sha256 2>/dev/null && \
    MAN=/tmp/originos7-images.sha256
fi
if [ -z "$MAN" ] || [ ! -r "$MAN" ]; then
  for c in /tmp/originos7-images.sha256 /external_sd/images.sha256 \
           /sdcard/images.sha256 /usb-otg/images.sha256; do
    [ -r "$c" ] && { MAN=$c; break; }
  done
fi

sec "EMPREINTES DES IMAGES ECRITES"
HASHED=0; REFN=0; BAD=0; MISS=0
if [ "$NOHASH" = "1" ]; then
  put "calcul: saute (--no-hash)"
elif ! have sha256sum; then
  put "sha256sum absent : empreintes non calculees"
elif [ ! -d "$DEV/block/mapper" ] && [ -z "$BY" ]; then
  put "aucun acces aux partitions"
else
  put "manifeste: ${MAN:-absent}"
  put "image|octets|sha256|reference|etat"
  for p in system system_ext product vendor odm boot dtbo; do
    dev=""
    [ -e "$DEV/block/mapper/$p" ] && dev="$DEV/block/mapper/$p"
    if [ -z "$dev" ] && [ -n "$BY" ] && [ -e "$BY/$p" ]; then
      dev="$BY/$p"
    fi
    if [ -z "$dev" ]; then
      put "$p|0|ABSENT||absent"
      MISS=$((MISS + 1))
      continue
    fi
    REF=$(ref_for "$p")
    rh=""; rs=""
    if [ -n "${REF:-}" ]; then
      rh=${REF%% *}
      rs=${REF#* }
    fi
    dsz=$(dev_size "$dev")
    size=${rs:-0}
    case "${size:-}" in ''|*[!0-9]*) size=0 ;; esac
    if [ "$size" -le 0 ]; then
      size=$dsz
    elif [ "$dsz" -gt 0 ] && [ "$size" -gt "$dsz" ]; then
      put "ATTENTION: $p, image $size > appareil $dsz octets"
      size=$dsz
    fi
    printf 'calcul sha256: %s (%s Mio)...\n' "$p" "$((size / 1048576))"
    H=$(sha_dev "$dev" "$size")
    case "${H:-}" in
      ''|*[!0-9a-f]*) put "$p|$size|ERREUR||erreur"; continue ;;
    esac
    HASHED=$((HASHED + 1))
    etat="sans_reference"
    if [ -n "$rh" ]; then
      REFN=$((REFN + 1))
      if [ "$H" = "$rh" ]; then
        etat="identique"
      else
        etat="DIFFERENT"
        BAD=$((BAD + 1))
      fi
    fi
    put "$p|$size|$H|${rh:-aucune}|$etat"
  done
  put "resume: hashees=$HASHED references=$REFN differentes=$BAD absentes=$MISS"
fi

# --- flash result ----------------------------------------------------------

sec "SAUVEGARDE BOOT/DTBO"
BACKUP="${DIAG_BACKUP:-/external_sd/OriginOS7-backup}"
if [ ! -d "$BACKUP" ] && [ -d /sdcard/OriginOS7-backup ]; then
  put "note: /external_sd absent, utilisation de /sdcard/OriginOS7-backup"
  BACKUP="/sdcard/OriginOS7-backup"
fi
put "dossier: $BACKUP"
if [ -d "$BACKUP" ]; then
  if have sha256sum; then
    for pair in "boot.img:$BOOT_SHA" "dtbo.img:$DTBO_SHA"; do
      f=${pair%%:*}
      exp=${pair#*:}
      if [ -r "$BACKUP/$f" ]; then
        H=$(sha256sum "$BACKUP/$f" 2>/dev/null | cut -d' ' -f1)
        if [ "$H" = "$exp" ]; then
          put "$f|$H|$exp|identique"
        else
          put "$f|$H|$exp|DIFFERENT"
        fi
      else
        put "$f|ABSENT|$exp|absent"
      fi
    done
    put "note: boot attendu df86...; un dtbo different peut etre le dtbo d'origine."
  else
    put "sha256sum absent : sauvegarde non verifiee"
  fi
else
  put "dossier absent : aucune sauvegarde a verifier"
fi

sec "INSTALL-LOGICAL"
INSTALL_EXIT=""
INSTALL_EXIT_SRC=""
if [ -r "$INSTALL_LOG" ]; then
  put "install-logical.log: present"
  put "[200 dernieres lignes]"
  tail -n 200 "$INSTALL_LOG" >> "$OUT" 2>/dev/null
  INSTALL_EXIT=$(tail -n 1 "$INSTALL_LOG" 2>/dev/null | tr -d '\r')
  INSTALL_EXIT_SRC="$INSTALL_LOG"
  INSTALL_HITS=$(grep -E "$INSTALL_PAT|$INSTALL_SOFT_PAT" "$INSTALL_LOG" 2>/dev/null | tail -n 40)
  if [ -n "$INSTALL_HITS" ]; then
    put "codes: MOTIF TROUVE"
    printf '%s\n' "$INSTALL_HITS" >> "$OUT"
  else
    put "codes: aucun motif"
  fi
else
  put "install-logical.log: absent"
fi

sec "JOURNAL DU FLASH"
if [ -r /tmp/recovery.log ]; then
  put "recovery.log: present"
  grep -E 'OriginOS7|Flashing|Installing|Done\.|E1001|E3004|E500[0-9]|E1100|E103[0-9]|E104[01]|failed|Failed|Error' \
    /tmp/recovery.log 2>/dev/null | tail -n 100 >> "$OUT"
else
  put "recovery.log: absent (TWRP a peut-etre redemarre)"
fi
if [ -r /cache/recovery/last_install ]; then
  put ""
  put "last_install: $(cat /cache/recovery/last_install 2>/dev/null | tr -d '\n')"
fi

CODE=""
FAILED=""
if [ -r "$INSTALL_LOG" ]; then
  CODE=$(grep -E "$INSTALL_PAT|$INSTALL_SOFT_PAT" "$INSTALL_LOG" 2>/dev/null | tail -n 1)
fi
if [ -z "$CODE" ] && [ -r /tmp/recovery.log ]; then
  CODE=$(grep -E "$INSTALL_PAT|$INSTALL_SOFT_PAT|E1001|E3004|E500[0-9]" /tmp/recovery.log 2>/dev/null | tail -n 1)
fi
if [ -r /tmp/recovery.log ] && grep -qE "$INSTALL_PAT|$INSTALL_SOFT_PAT|E1001|E3004|E500[0-9]|failed|Failed|Error" /tmp/recovery.log 2>/dev/null; then
  FAILED=1
fi
if [ -r "$INSTALL_LOG" ] && grep -qE "$INSTALL_PAT|$INSTALL_SOFT_PAT" "$INSTALL_LOG" 2>/dev/null; then
  FAILED=1
fi
if [ -z "$INSTALL_EXIT" ] && [ -r /tmp/recovery.log ]; then
  INSTALL_EXIT=$(grep -E "$INSTALL_PAT|$INSTALL_SOFT_PAT|E1001|E3004|E500[0-9]" /tmp/recovery.log 2>/dev/null | tail -n 1)
  INSTALL_EXIT_SRC="/tmp/recovery.log"
fi

sec "RESULTAT DU FLASH"
put "installation_exit_code: ${INSTALL_EXIT:-inconnu}"
put "installation_exit_source: ${INSTALL_EXIT_SRC:-aucune}"
if [ -n "${CODE:-}" ]; then
  put "FLASH: ECHEC - $CODE"
elif [ -n "${FAILED:-}" ]; then
  put "FLASH: ECHEC - voir JOURNAL DU FLASH"
elif [ "${MISS:-0}" -gt 0 ]; then
  put "FLASH: INCOMPLET - ${MISS:-0} image(s) absente(s)"
elif [ "${BAD:-0}" -gt 0 ]; then
  put "FLASH: DIFFERENT - ${BAD:-0} empreinte(s) differente(s)"
elif [ "${REFN:-0}" -gt 0 ] && [ "${HASHED:-0}" -ge 7 ]; then
  put "FLASH: COMPLET - ${HASHED:-0} images, ${REFN:-0} empreintes identiques"
else
  put "FLASH: PARTIEL - ${HASHED:-0} images hachees, ${REFN:-0} references"
fi
put "sortie: $OUT"
if [ "${NOHASH:-0}" = "1" ]; then
  put "note: empreintes sautees, le resultat ne dit rien sur les octets ecrits"
fi

say ""
say "Fichier pret : $OUT"
say "Envoie ce seul fichier (section AVANT + section APRES)."
