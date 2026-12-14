#!/system/bin/sh
# twrp-collect.sh - collect the evidence of a failed boot, from TWRP.
#
# Runs before Android starts: no system needed. Read-only on the phone.
# Copies everything into /sdcard/OriginOS7-diag/run-<date>/.
#
# Usage, in the TWRP terminal:
#   sh twrp-collect.sh [/sdcard/OriginOS7-diag]
#
# POSIX sh only: toybox and busybox, no bash. Every command is checked first.
# Nothing here writes to a partition, sets a property or reboots.
#
# What it reads: last_kmsg, pstore (ramoops), recovery logs, the partition
# table with sizes, the vbmeta header and its first KiB, cmdline, mounts.

set -u

VERSION="1.0"
BASE="${1:-/sdcard/OriginOS7-diag}"
PROC="${DIAG_PROC:-/proc}"
SYS="${DIAG_SYS:-/sys}"
DEV="${DIAG_DEV:-/dev}"

KMAX=4194304
RMAX=2097152
PMAX=1048576

say() { printf '%s\n' "$*"; }
have() { command -v "$1" >/dev/null 2>&1; }

case "${1:-}" in
  -h|--help)
    sed -n '2,14p' "$0" | sed 's/^# \{0,1\}//'
    exit 0
    ;;
esac

STAMP=$(date +%Y%m%d-%H%M%S 2>/dev/null || echo run)
RUN="$BASE/run-$STAMP"

if ! mkdir -p "$RUN" 2>/dev/null; then
  say "ERREUR : impossible d'ecrire dans $RUN"
  say "Verifie que /sdcard est monte (TWRP > Mount > Internal Storage)."
  exit 1
fi

printf '%s\n' "$RUN" > "$BASE/latest.txt" 2>/dev/null || true

say "OriginOS7 - collecte TWRP v$VERSION"
say "dossier : $RUN"
say ""

# --- helpers ---------------------------------------------------------------

# grab <file> <max bytes> <source>...
grab() {
  name=$1
  max=$2
  shift 2
  out="$RUN/$name"
  : > "$out" || return 1
  for src in "$@"; do
    if [ ! -e "$src" ]; then
      printf '### absent : %s\n\n' "$src" >> "$out"
      continue
    fi
    if [ ! -r "$src" ]; then
      printf '### illisible (permission refusee) : %s\n\n' "$src" >> "$out"
      continue
    fi
    bytes=$(wc -c < "$src" 2>/dev/null | tr -d ' ')
    printf '### source : %s (%s octets)\n' "$src" "${bytes:-inconnu}" >> "$out"
    if [ -n "${bytes:-}" ] && [ "$bytes" -gt "$max" ] 2>/dev/null; then
      printf '### tronque : %s derniers octets seulement\n' "$max" >> "$out"
      tail -c "$max" "$src" >> "$out" 2>/dev/null
    else
      cat "$src" >> "$out" 2>/dev/null
    fi
    printf '\n\n' >> "$out"
  done
  printf 'collecte : %s\n' "$name"
}

# u32 <file> <offset> - little endian 32 bit, empty when unreadable
u32() {
  v=$(od -An -tu4 -j "$2" -N 4 "$1" 2>/dev/null | tr -d ' \t\n')
  case "${v:-}" in
    ''|*[!0-9]*) printf '%s' "" ;;
    *) printf '%s' "$v" ;;
  esac
}

# hexdump_first <file> <bytes>
hexdump_first() {
  f=$1
  n=$2
  if have hexdump; then
    hexdump -C -n "$n" "$f" 2>/dev/null
  elif have od; then
    od -A x -t x1z -N "$n" "$f" 2>/dev/null
  else
    printf 'aucun outil hexdump/od\n'
  fi
}

# --- 1. identity -----------------------------------------------------------

{
  printf 'mode: twrp\n'
  printf 'version_outil: %s\n' "$VERSION"
  printf 'date: %s\n' "$(date 2>/dev/null)"
  printf 'uptime: %s\n' "$(cat "$PROC/uptime" 2>/dev/null)"
  if have getprop; then
    printf 'ro.product.device: %s\n' "$(getprop ro.product.device 2>/dev/null)"
    printf 'ro.product.model: %s\n' "$(getprop ro.product.model 2>/dev/null)"
    printf 'ro.twrp.version: %s\n' "$(getprop ro.twrp.version 2>/dev/null)"
    printf 'ro.build.fingerprint: %s\n' "$(getprop ro.build.fingerprint 2>/dev/null)"
    printf 'ro.boot.verifiedbootstate: %s\n' "$(getprop ro.boot.verifiedbootstate 2>/dev/null)"
  else
    printf 'getprop: absent dans ce recovery\n'
  fi
  printf 'selinux: %s\n' "$(cat "$SYS/fs/selinux/enforce" 2>/dev/null || echo inconnu)"
} > "$RUN/meta.txt" 2>&1

if have getprop; then
  { printf '# getprop (recovery)\n\n'; getprop 2>/dev/null; } > "$RUN/getprop.txt"
else
  printf '# getprop absent dans ce recovery\n' > "$RUN/getprop.txt"
fi
printf 'collecte : meta.txt\n'

# --- 2. kernel and pstore --------------------------------------------------

grab kernel.txt "$KMAX" \
  "$PROC/last_kmsg" \
  "$PROC/cmdline" \
  "$PROC/version" \
  "$PROC/bootconfig"

grab ramoops.txt "$KMAX" \
  "$SYS/fs/pstore/console-ramoops" \
  "$SYS/fs/pstore/console-ramoops-0" \
  "$SYS/fs/pstore/dmesg-ramoops-0" \
  "$SYS/fs/pstore/dmesg-ramoops-1" \
  "$SYS/fs/pstore/dmesg-ramoops-2" \
  "$SYS/fs/pstore/dmesg-ramoops-3"

if have dmesg; then
  { printf '# dmesg du recovery (session actuelle)\n\n'; dmesg 2>/dev/null; } > "$RUN/dmesg-twrp.txt"
else
  printf '# dmesg absent\n' > "$RUN/dmesg-twrp.txt"
fi
printf 'collecte : dmesg-twrp.txt\n'

# --- 3. recovery logs ------------------------------------------------------

grab recovery.txt "$RMAX" \
  /tmp/recovery.log \
  /cache/recovery/last_log \
  /cache/recovery/last_install \
  /sdcard/recovery.log

# --- 4. partitions and sizes ----------------------------------------------

BYNAME=""
for d in "$DEV/block/by-name" "$DEV/block/bootdevice/by-name" "$DEV"/block/platform/*/by-name "$DEV"/block/platform/*/*/by-name; do
  if [ -d "$d" ]; then
    BYNAME="$d"
    break
  fi
done

{
  printf '# by-name : %s\n' "${BYNAME:-aucun}"
  printf '# nom|chemin|octets|mio|source_taille\n'
  if [ -n "$BYNAME" ]; then
    for p in "$BYNAME"/*; do
      [ -e "$p" ] || continue
      name=$(basename "$p")
      tgt=$(readlink "$p" 2>/dev/null || true)
      blk=$(basename "${tgt:-$name}")
      sz=""
      src=""
      for cand in "$SYS/class/block/$blk/size" "$SYS/block/$blk/size" "$SYS/class/block/$name/size" "$SYS/block/$name/size"; do
        if [ -r "$cand" ]; then
          sectors=$(cat "$cand" 2>/dev/null | tr -d ' ')
          case "${sectors:-}" in
            ''|*[!0-9]*) : ;;
            *) sz=$((sectors * 512)); src="$cand" ;;
          esac
          break
        fi
      done
      if [ -n "${sz:-}" ]; then
        printf '%s|%s|%s|%s|%s\n' "$name" "${tgt:-$p}" "$sz" "$((sz / 1048576))" "${src:-}"
      else
        printf '%s|%s|0|0|taille_inconnue\n' "$name" "${tgt:-$p}"
      fi
    done
  else
    printf '# aucun repertoire by-name trouve\n'
  fi
  printf '\n# ls -l des liens\n'
  [ -n "$BYNAME" ] && ls -l "$BYNAME" 2>/dev/null
  printf '\n# /proc/partitions\n'
  cat "$PROC/partitions" 2>/dev/null
  printf '\n# fstab du recovery\n'
  cat /etc/recovery.fstab 2>/dev/null
  cat /etc/twrp.fstab 2>/dev/null
  printf '\n# montages\n'
  cat "$PROC/mounts" 2>/dev/null
} > "$RUN/partitions.txt" 2>&1
printf 'collecte : partitions.txt\n'

# --- 5. vbmeta -------------------------------------------------------------

dump_vbmeta() {
  label=$1
  dev=$2
  txt="$RUN/vbmeta-$label.txt"
  img="$RUN/vbmeta-$label.img"
  [ -e "$dev" ] || return 1
  if have dd; then
    dd if="$dev" of="$img" bs=1024 count=1024 2>/dev/null || true
  else
    head -c "$PMAX" "$dev" > "$img" 2>/dev/null || true
  fi
  {
    printf '### vbmeta : %s\n' "$label"
    printf 'partition: %s\n' "$dev"
    if [ ! -s "$img" ]; then
      printf 'etat: dump vide ou illisible\n'
    else
      magic=$(head -c 4 "$img" 2>/dev/null | tr -d '\000')
      printf 'magic: %s\n' "${magic:-inconnu}"
      flags=$(u32 "$img" 120)
      rollback=$(u32 "$img" 112)
      algo=$(u32 "$img" 28)
      printf 'flags: %s\n' "${flags:-inconnu}"
      case "${flags:-}" in
        ''|*[!0-9]*)
          printf 'verification_disabled: inconnu\n'
          printf 'hashtree_disabled: inconnu\n'
          ;;
        *)
          if [ $((flags & 2)) -ne 0 ]; then
            printf 'verification_disabled: oui\n'
          else
            printf 'verification_disabled: non\n'
          fi
          if [ $((flags & 1)) -ne 0 ]; then
            printf 'hashtree_disabled: oui\n'
          else
            printf 'hashtree_disabled: non\n'
          fi
          ;;
      esac
      printf 'algorithm_type: %s\n' "${algo:-inconnu}"
      printf 'rollback_index: %s\n' "${rollback:-inconnu}"
      release=$(dd if="$img" bs=1 skip=128 count=48 2>/dev/null | tr -cd '[:print:]')
      printf 'release_string: %s\n' "${release:-vide}"
      bytes=$(wc -c < "$img" 2>/dev/null | tr -d ' ')
      printf 'octets_lus: %s\n' "${bytes:-0}"
      printf '\n### premiers 256 octets\n'
      hexdump_first "$img" 256
    fi
  } > "$txt" 2>&1
  printf 'collecte : %s (%s)\n' "${txt##*/}" "$label"
}

if [ -n "$BYNAME" ]; then
  dump_vbmeta vbmeta "$BYNAME/vbmeta" || printf 'vbmeta : partition absente\n'
  [ -e "$BYNAME/vbmeta_system" ] && dump_vbmeta system "$BYNAME/vbmeta_system"
  [ -e "$BYNAME/vbmeta_vendor" ] && dump_vbmeta vendor "$BYNAME/vbmeta_vendor"
else
  printf '# vbmeta non lu : aucun by-name\n' > "$RUN/vbmeta-vbmeta.txt"
fi

# --- 6. what the recovery sees --------------------------------------------

{
  printf '# presence des partitions cles\n'
  if [ -n "$BYNAME" ]; then
    for n in boot dtbo vbmeta super userdata metadata persist recovery misc param modem efs; do
      if [ -e "$BYNAME/$n" ]; then
        printf '%s: present\n' "$n"
      else
        printf '%s: absent\n' "$n"
      fi
    done
  fi
  printf '\n# stockage\n'
  if have df; then df -h 2>/dev/null; fi
  printf '\n# dossier du zip\n'
  ls -l /sdcard/Download 2>/dev/null | head -20
  printf '\n# tete du fichier zip (taille attendue 7571766351)\n'
  if [ -f /sdcard/Download/OriginOS7-S20.zip ]; then
    wc -c < /sdcard/Download/OriginOS7-S20.zip 2>/dev/null
  else
    printf 'zip absent de /sdcard/Download\n'
  fi
} > "$RUN/etat.txt" 2>&1
printf 'collecte : etat.txt\n'

# --- 7. run the analyzer here, on the phone --------------------------------

HERE=$(dirname "$0" 2>/dev/null || echo .)

printf '\n'
say "Fichiers ecrits dans : $RUN"
say "Envoie tout ce dossier. Le verdict est a la fin (VERDICT-fr.txt)."
printf '\n'

if [ -f "$HERE/analyze-diag.sh" ]; then
  sh "$HERE/analyze-diag.sh" "$RUN"
else
  say "Analyseur absent a cote du script : verifie que analyze-diag.sh a ete"
  say "telecharge dans le meme dossier, ou lance-le plus tard :"
  say "  sh analyze-diag.sh $RUN"
fi
