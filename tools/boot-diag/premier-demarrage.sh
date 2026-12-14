#!/system/bin/sh
# premier-demarrage.sh - un seul journal pour un premier demarrage rate.
#
# Le script choisit son mode tout seul :
#   - Android partiellement demarre (adbd repond) : logcat, dmesg, services,
#     dropbox, tombstones, ANR, pstore, last_kmsg.
#   - TWRP (adbd d'Android ne repond pas) : monte /data, /persist et
#     /metadata en lecture, puis lit les memes journaux et recovery.log.
#
# Usage :
#   sh premier-demarrage.sh [dossier_de_sortie]
#   sh premier-demarrage.sh --android
#   sh premier-demarrage.sh --twrp
#
# Ecrit UN fichier texte :
#   Android : /sdcard/ORIGINOS7-JOURNAL-<date>.txt
#   TWRP    : /external_sd/ORIGINOS7-JOURNAL-<date>.txt  (ou /tmp)
#
# Ne formate rien, ne flashe rien, ne redemarre rien, n'envoie rien.
# POSIX sh (toybox). Chaque outil est teste avant usage.

set -u

VERSION="2.0"
FORCE=""
OUTDIR=""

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
    sed -n '2,22p' "$0" | sed 's/^# \{0,1\}//'
    exit 0
    ;;
esac

while [ $# -gt 0 ]; do
  case "$1" in
    --android) FORCE="android"; shift ;;
    --twrp)    FORCE="twrp"; shift ;;
    -h|--help) sed -n '2,22p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *)         OUTDIR=$1; shift ;;
  esac
done

# --- mode ------------------------------------------------------------------

TW=""
if [ "$FORCE" = "twrp" ]; then
  TW=1
elif [ "$FORCE" = "android" ]; then
  TW=0
elif [ -n "$(getprop ro.twrp.version 2>/dev/null)" ]; then
  TW=1
else
  TW=0
fi

if [ "$TW" = "1" ]; then
  MODE="twrp"
else
  MODE="android"
fi

STAMP=$(date +%Y%m%d-%H%M%S 2>/dev/null || echo run)
NAME="ORIGINOS7-JOURNAL-$STAMP.txt"

pick_out() {
  for d in "$1" /external_sd /sdcard1 /usb-otg /sdcard /data/local/tmp /tmp; do
    [ -n "$d" ] || continue
    [ -d "$d" ] || continue
    if ( : >> "$d/.originos7-write-test" ) 2>/dev/null; then
      rm -f "$d/.originos7-write-test" 2>/dev/null || true
      OUTDIR=$d
      OUT="$d/$NAME"
      return 0
    fi
  done
  return 1
}

OUT=""
if ! pick_out "$OUTDIR"; then
  say "ERREUR : aucun dossier accessible en ecriture."
  say "Android : utilise /sdcard. TWRP : monte la carte SD ou utilise /tmp."
  exit 1
fi

put() { printf '%s\n' "$*" >> "$OUT"; printf '%s\n' "$*"; }
sec() { put ""; put "----------------------------------------------------------------"; put "== $* =="; put "----------------------------------------------------------------"; }

# --- root ------------------------------------------------------------------

ROOT=""
if [ "$(id -u 2>/dev/null || echo 0)" = "0" ]; then
  ROOT="1"
elif have su; then
  ROOT="su"
fi

su_run() {
  if have timeout; then
    timeout 20 su -c "$1" 2>/dev/null
  else
    su -c "$1" 2>/dev/null
  fi
}

run_to() {
  n=$1; shift
  if have timeout; then
    timeout "$n" "$@"
  else
    "$@"
  fi
}

# --- helpers ---------------------------------------------------------------

is_mounted() {
  grep -q " $1 " /proc/mounts 2>/dev/null
}

dir_exists() {
  [ -d "$1" ] && return 0
  [ "$ROOT" = "su" ] && su_run "[ -d '$1' ]"
}

list_dir() {
  d=$1; n=$2
  if [ -r "$d" ]; then
    ls -t "$d" 2>/dev/null | head -n "$n"
  elif [ "$ROOT" = "su" ]; then
    su_run "ls -t '$d'" | head -n "$n"
  fi
}

dir_long() {
  d=$1; n=$2
  if [ -r "$d" ]; then
    ls -lt "$d" 2>/dev/null | head -n "$n"
  elif [ "$ROOT" = "su" ]; then
    su_run "ls -lt '$d'" | head -n "$n"
  fi
}

mount_one() {
  d=$1
  if is_mounted "$d"; then
    put "$d: deja monte"
    return 0
  fi
  if mount "$d" 2>/dev/null; then
    put "$d: monte par le script (le script ne fait que lire)"
    return 0
  fi
  put "$d: montage impossible (chiffre ou absent)"
  return 1
}

file_exists() {
  [ -e "$1" ] && return 0
  [ "$ROOT" = "su" ] && su_run "[ -e '$1' ]"
}

# entry <path> <label> <max> : text or gzip, direct or through su
entry() {
  p=$1; label=$2; max=$3
  put ""
  put "[$label] $p"
  if ! file_exists "$p"; then
    put "  absent"
    return
  fi
  if [ -r "$p" ]; then
    put "  octets: $(wc -c < "$p" 2>/dev/null | tr -d ' ')"
    if head -c 2 "$p" 2>/dev/null | od -An -tx1 2>/dev/null | tr -d ' \n' | grep -q '^1f8b' && have gzip; then
      put "  format: gzip, decompresse"
      gzip -dc "$p" 2>/dev/null | tail -c "$max" >> "$OUT"
    else
      tail -c "$max" "$p" >> "$OUT" 2>/dev/null
    fi
  elif [ "$ROOT" = "su" ]; then
    put "  octets: $(su_run "wc -c < '$p'" | tr -d ' ')"
    if su_run "head -c 2 '$p'" | od -An -tx1 2>/dev/null | tr -d ' \n' | grep -q '^1f8b' && have gzip; then
      put "  format: gzip, decompresse"
      su_run "gzip -dc '$p'" | tail -c "$max" >> "$OUT"
    else
      su_run "tail -c $max '$p'" >> "$OUT"
    fi
  else
    put "  illisible sans root"
  fi
}

# copy_raw <path> : keep a compressed pstore record next to the journal
copy_raw() {
  src=$1
  dst="$OUTDIR/$(basename "$src")"
  if [ -r "$src" ]; then
    cp "$src" "$dst" 2>/dev/null && put "  brut copie: $dst"
  elif [ "$ROOT" = "su" ]; then
    su_run "cp '$src' '$dst'" && put "  brut copie: $dst"
  fi
}

# text_small <path> <max> : strings only, for /persist binary files
text_small() {
  p=$1; max=$2
  if [ -r "$p" ] && have strings; then
    strings -n 6 "$p" 2>/dev/null | head -c "$max" >> "$OUT"
  elif [ "$ROOT" = "su" ] && have strings; then
    su_run "strings -n 6 '$p'" | head -c "$max" >> "$OUT"
  fi
}

# --- pstore and last_kmsg --------------------------------------------------

collect_kernel_logs() {
  sec "PSTORE"
  put "[ls -l /sys/fs/pstore]"
  if [ -d /sys/fs/pstore ]; then
    ls -l /sys/fs/pstore >> "$OUT" 2>&1
  else
    put "dossier /sys/fs/pstore absent"
  fi
  for f in /sys/fs/pstore/*; do
    [ -e "$f" ] || continue
    case "$f" in
      *.enc.z)
        put ""
        put "[pstore compresse] $f"
        put "  deflate brut : decompresser sur le PC (voir DIAGNOSTIC-PREMIER-BOOT.md)"
        copy_raw "$f"
        ;;
      *)
        entry "$f" "pstore:$(basename "$f")" 1000000
        ;;
    esac
  done

  sec "LAST_KMSG"
  entry /proc/last_kmsg "last_kmsg (journal du boot precedent)" 2097152
}

# --- data partitions -------------------------------------------------------

collect_dropbox() {
  sec "DATA - DROPBOX"
  if ! dir_exists /data/system/dropbox; then
    put "/data/system/dropbox: absent ou /data non dechiffre"
    return
  fi
  put "[ls -lt]"
  dir_long /data/system/dropbox 25 >> "$OUT"
  i=0
  for f in $(list_dir /data/system/dropbox 12); do
    i=$((i + 1))
    entry "/data/system/dropbox/$f" "dropbox:$f" 200000
  done
  put ""
  put "dropbox_lus: $i"
}

collect_tombstones() {
  sec "DATA - TOMBSTONES"
  if ! dir_exists /data/tombstones; then
    put "/data/tombstones: absent"
    return
  fi
  put "[ls -lt]"
  dir_long /data/tombstones 15 >> "$OUT"
  i=0
  for f in $(list_dir /data/tombstones 5); do
    i=$((i + 1))
    entry "/data/tombstones/$f" "tombstone:$f" 200000
  done
  put ""
  put "tombstones_lus: $i"
}

collect_anr() {
  sec "DATA - ANR"
  if ! dir_exists /data/anr; then
    put "/data/anr: absent"
    return
  fi
  put "[ls -lt]"
  dir_long /data/anr 15 >> "$OUT"
  i=0
  for f in $(list_dir /data/anr 5); do
    i=$((i + 1))
    entry "/data/anr/$f" "anr:$f" 200000
  done
  put ""
  put "anr_lus: $i"
}

collect_persist() {
  sec "PERSIST"
  if ! dir_exists /persist; then
    put "/persist: absent"
    return
  fi
  put "[ls -l /persist]"
  ls -l /persist 2>/dev/null | head -n 40 >> "$OUT"
  put ""
  put "[petits fichiers, texte extrait]"
  FILES=$(find /persist -maxdepth 2 -type f -size -65536c 2>/dev/null | head -n 30)
  if [ -z "$FILES" ] && [ "$ROOT" = "su" ]; then
    FILES=$(su_run "find /persist -maxdepth 2 -type f -size -65536c" | head -n 30)
  fi
  for f in $FILES; do
    put ""
    put "[persist] $f"
    put "  octets: $(wc -c < "$f" 2>/dev/null | tr -d ' ')"
    text_small "$f" 16384
  done
}

collect_install_log() {
  sec "INSTALL-LOGICAL"
  INSTALL_EXIT=""
  INSTALL_EXIT_SRC=""
  if [ -r "$INSTALL_LOG" ]; then
    put "install-logical.log: present"
    put "[200 dernieres lignes]"
    tail -n 200 "$INSTALL_LOG" >> "$OUT" 2>/dev/null
    INSTALL_EXIT=$(tail -n 1 "$INSTALL_LOG" 2>/dev/null | tr -d '\r')
    INSTALL_EXIT_SRC="$INSTALL_LOG"
    HITS=$(grep -E "$INSTALL_PAT|$INSTALL_SOFT_PAT" "$INSTALL_LOG" 2>/dev/null | tail -n 40)
    if [ -n "$HITS" ]; then
      put "codes: MOTIF TROUVE"
      printf '%s\n' "$HITS" >> "$OUT"
    else
      put "codes: aucun motif"
    fi
  else
    put "install-logical.log: absent"
    if [ -r /tmp/recovery.log ]; then
      HITS=$(grep -E "$INSTALL_PAT|$INSTALL_SOFT_PAT" /tmp/recovery.log 2>/dev/null | tail -n 40)
      if [ -n "$HITS" ]; then
        put "codes: MOTIF TROUVE dans recovery.log"
        printf '%s\n' "$HITS" >> "$OUT"
      else
        put "codes: aucun motif"
      fi
    fi
  fi
  if [ -z "$INSTALL_EXIT" ] && [ -r /tmp/recovery.log ]; then
    INSTALL_EXIT=$(grep -E "$INSTALL_PAT|$INSTALL_SOFT_PAT|E1001|E3004|E500[0-9]" /tmp/recovery.log 2>/dev/null | tail -n 1)
    INSTALL_EXIT_SRC="/tmp/recovery.log"
  fi
  put "installation_exit_code: ${INSTALL_EXIT:-inconnu}"
  put "installation_exit_source: ${INSTALL_EXIT_SRC:-aucune}"
}

collect_backup() {
  sec "SAUVEGARDE BOOT/DTBO"
  BACKUP="${DIAG_BACKUP:-/external_sd/OriginOS7-backup}"
  if [ ! -d "$BACKUP" ] && [ -d /sdcard/OriginOS7-backup ]; then
    put "note: /external_sd absent, utilisation de /sdcard/OriginOS7-backup"
    BACKUP="/sdcard/OriginOS7-backup"
  elif [ ! -d "$BACKUP" ] && [ -d /usb-otg/OriginOS7-backup ]; then
    put "note: /external_sd absent, utilisation de /usb-otg/OriginOS7-backup"
    BACKUP="/usb-otg/OriginOS7-backup"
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
}

# --- Android mode ----------------------------------------------------------

collect_android() {
  sec "IDENTITE"
  getprop >> "$OUT" 2>/dev/null || put "getprop absent"
  put ""
  put "ro.boot.em.model: $(getprop ro.boot.em.model 2>/dev/null || echo inconnu)"
  put "ro.vndk.version: $(getprop ro.vndk.version 2>/dev/null || echo inconnu)"
  put "sys.boot_completed: $(getprop sys.boot_completed 2>/dev/null || echo vide)"
  put "ro.boot.bootreason: $(getprop ro.boot.bootreason 2>/dev/null || echo inconnu)"
  put "ro.boot.verifiedbootstate: $(getprop ro.boot.verifiedbootstate 2>/dev/null || echo inconnu)"

  sec "NOYAU"
  entry /proc/version "proc/version" 20000
  entry /proc/cmdline "proc/cmdline" 20000
  entry /proc/bootconfig "proc/bootconfig" 200000

  sec "DMESG"
  TMPF="$OUTDIR/.originos7-dmesg.$$"
  dmesg > "$TMPF" 2>/dev/null || true
  if [ ! -s "$TMPF" ] && [ "$ROOT" = "su" ]; then
    if have timeout; then
      timeout 20 su -c dmesg > "$TMPF" 2>/dev/null || true
    else
      su -c dmesg > "$TMPF" 2>/dev/null || true
    fi
  fi
  if [ -s "$TMPF" ]; then
    put "octets: $(wc -c < "$TMPF" | tr -d ' ')"
    tail -c 4000000 "$TMPF" >> "$OUT"
  else
    put "dmesg vide (root absent ou noyau qui bloque)"
    if have logcat; then
      put "[logcat -b kernel]"
      run_to 30 logcat -d -b kernel -v threadtime 2>/dev/null | tail -c 2000000 >> "$OUT"
    fi
  fi
  rm -f "$TMPF" 2>/dev/null || true

  sec "LOGCAT"
  if have logcat; then
    put "[logcat -b all -v threadtime, fin seulement]"
    run_to 60 logcat -d -b all -v threadtime 2>/dev/null | tail -c 8000000 >> "$OUT"
    put ""
    put "[logcat -b events]"
    run_to 30 logcat -d -b events -v threadtime 2>/dev/null | tail -c 1000000 >> "$OUT"
  else
    put "logcat absent"
  fi

  sec "SERVICES"
  if have service; then
    put "[service list]"
    run_to 30 service list 2>/dev/null | head -c 200000 >> "$OUT"
  else
    put "service absent"
  fi
  put ""
  put "[ps -A]"
  if ps -A >/dev/null 2>&1; then
    ps -A 2>/dev/null | head -c 200000 >> "$OUT"
  else
    ps 2>/dev/null | head -c 200000 >> "$OUT"
  fi
  put ""
  put "[lshal]"
  if have lshal; then
    run_to 30 lshal 2>/dev/null | head -c 1000000 >> "$OUT"
  else
    put "lshal absent"
  fi
  put ""
  put "[dumpsys activity services]"
  if have dumpsys; then
    run_to 30 dumpsys activity services 2>/dev/null | head -c 500000 >> "$OUT"
    put ""
    put "[dumpsys window, focus]"
    run_to 30 dumpsys window windows 2>/dev/null \
      | grep -E 'mCurrentFocus|mFocusedApp|mDreamingLockscreen|mShowingLockscreen' \
      | head -c 50000 >> "$OUT"
  else
    put "dumpsys absent"
  fi

  collect_kernel_logs
  collect_dropbox
  collect_tombstones
  collect_anr

  sec "BASE VNDK 30"
  put "ro.vndk.version: $(getprop ro.vndk.version 2>/dev/null || echo inconnu)"
  put "[apex vndk]"
  ls -l /system/apex 2>/dev/null | grep -i 'vndk' >> "$OUT"
  put ""
  put "[mapping selinux]"
  ls -l /vendor/etc/selinux/mapping 2>/dev/null >> "$OUT"
  put ""
  put "[30.0.cil, 40 premieres lignes]"
  head -n 40 /vendor/etc/selinux/mapping/30.0.cil 2>/dev/null >> "$OUT"
}

# --- TWRP mode -------------------------------------------------------------

collect_twrp() {
  sec "TWRP"
  put "modele: $(getprop ro.boot.em.model 2>/dev/null || echo inconnu)"
  put "twrp: $(getprop ro.twrp.version 2>/dev/null || echo inconnu)"
  put "uptime: $(cat /proc/uptime 2>/dev/null || echo inconnu)"

  sec "NOYAU DU TWRP"
  entry /proc/version "noyau du TWRP (pas celui du boot rate)" 20000

  sec "RECOVERY"
  entry /tmp/recovery.log "recovery.log" 2000000
  entry /cache/recovery/last_log "last_log" 1000000
  entry /cache/recovery/last_install "last_install" 20000

  collect_kernel_logs

  sec "MONTAGE"
  mount_one /data
  mount_one /persist
  mount_one /metadata

  collect_dropbox
  collect_tombstones
  collect_anr
  collect_persist
}

# --- EROFS mount alert -----------------------------------------------------

erofs_scan() {
  PAT='erofs:.*(unidentified incompatible feature|cannot read erofs superblock|cannot find valid erofs superblock|try to load compressed fs|failed to decompress|blkszbits|failed to set erofs blksize|invalid checksum|isn.t supported)|(Failed to mount|failed to mount|Could not mount) /system'
  HITS=$(grep -i -E -- "$PAT" "$OUT" 2>/dev/null | head -n 40)
  sec "MONTAGE EROFS - MOTIFS"
  put "motifs: unidentified incompatible feature | cannot read/find superblock | try to load compressed fs | failed to decompress | blkszbits | Failed to mount /system"
  if [ -n "$HITS" ]; then
    put "resultat: MOTIF TROUVE"
    printf '%s\n' "$HITS" >> "$OUT"
    ALERT="$OUTDIR/.originos7-alert.$$"
    {
      printf '################################################################\n'
      printf '>>> ALERTE PRIORITAIRE : MONTAGE EROFS / SYSTEM\n'
      printf '>>> Ces lignes expliquent un ecran noir ou une boucle avant logcat.\n'
      printf '################################################################\n'
      printf '%s\n' "$HITS"
      printf '################################################################\n\n'
      cat "$OUT"
    } > "$ALERT" 2>/dev/null && mv "$ALERT" "$OUT"
    put "ALERTE: motifs EROFS places en tete du journal."
  else
    put "resultat: aucun motif trouve"
  fi
}

# --- run -------------------------------------------------------------------

put "ORIGINOS7 - JOURNAL DE PREMIER DEMARRAGE"
put "outil: premier-demarrage.sh v$VERSION"
put "mode: $MODE"
put "date: $(date 2>/dev/null || echo inconnue)"
put "modele: $(getprop ro.boot.em.model 2>/dev/null || echo inconnu)"
put "root: ${ROOT:-non}"
put "sortie: $OUT"

if [ "$TW" = "1" ]; then
  collect_twrp
else
  collect_android
fi

collect_install_log
collect_backup
erofs_scan

sec "FIN"
put "fichier: $OUT"
put "octets: $(wc -c < "$OUT" 2>/dev/null | tr -d ' ')"
put "Envoie ce fichier, pas une capture d'ecran."

say ""
say "Journal pret : $OUT"
say "Envoie ce fichier (et les .enc.z s'ils sont listes)."
