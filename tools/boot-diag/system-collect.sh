#!/system/bin/sh
# system-collect.sh - collect Android-side evidence once the ROM boots.
#
# Usage, on the phone (Termux or adb shell):
#   sh system-collect.sh [/sdcard/OriginOS7-diag]
#
# Writes to the same folder layout as twrp-collect.sh, so analyze-diag.sh reads
# both. No root needed: a command that is refused is written as such and the
# script goes on. Nothing here changes the system.
#
# What it reads: logcat (all buffers), dmesg, lshal, getprop, dumpsys of the
# services on the boot path, SELinux mode and denials, the VINTF manifests.

set -u

VERSION="1.0"
BASE="${1:-/sdcard/OriginOS7-diag}"
LMAX=4194304
DMAX=1048576
TMO=25

say() { printf '%s\n' "$*"; }
have() { command -v "$1" >/dev/null 2>&1; }

case "${1:-}" in
  -h|--help)
    sed -n '2,12p' "$0" | sed 's/^# \{0,1\}//'
    exit 0
    ;;
esac

STAMP=$(date +%Y%m%d-%H%M%S 2>/dev/null || echo run)
RUN="$BASE/run-$STAMP"

if ! mkdir -p "$RUN" 2>/dev/null; then
  say "ERREUR : impossible d'ecrire dans $RUN"
  say "Android demarre peut-etre en lecture seule. Utilise un autre dossier :"
  say "  sh $0 /data/local/tmp/OriginOS7-diag"
  exit 1
fi

printf '%s\n' "$RUN" > "$BASE/latest.txt" 2>/dev/null || true

say "OriginOS7 - collecte systeme v$VERSION"
say "dossier : $RUN"
say ""

# report <file> <description> <command line>
report() {
  name=$1
  desc=$2
  cmd=$3
  out="$RUN/$name"
  {
    printf '# %s\n# commande : %s\n\n' "$desc" "$cmd"
    if have timeout; then
      timeout "$TMO" sh -c "$cmd" 2>&1
    else
      sh -c "$cmd" 2>&1
    fi
    printf '\n# fin : code %s\n' "$?"
  } > "$out" 2>&1
  printf 'collecte : %s\n' "$name"
}

# copy_text <file> <max bytes> <source>...
copy_text() {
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

# --- 1. identity -----------------------------------------------------------

{
  printf 'mode: systeme\n'
  printf 'version_outil: %s\n' "$VERSION"
  printf 'date: %s\n' "$(date 2>/dev/null)"
  printf 'uptime: %s\n' "$(cat /proc/uptime 2>/dev/null)"
  printf 'boot_completed: %s\n' "$(getprop sys.boot_completed 2>/dev/null)"
  printf 'device: %s\n' "$(getprop ro.product.device 2>/dev/null)"
  printf 'model: %s\n' "$(getprop ro.product.model 2>/dev/null)"
  printf 'fingerprint: %s\n' "$(getprop ro.build.fingerprint 2>/dev/null)"
  printf 'vendor_fingerprint: %s\n' "$(getprop ro.vendor.build.fingerprint 2>/dev/null)"
  printf 'verifiedbootstate: %s\n' "$(getprop ro.boot.verifiedbootstate 2>/dev/null)"
  printf 'selinux: %s\n' "$(getenforce 2>/dev/null || echo inconnu)"
  printf 'permissif: %s\n' "$(cat /sys/fs/selinux/enforce 2>/dev/null || echo inconnu)"
} > "$RUN/meta.txt" 2>&1
printf 'collecte : meta.txt\n'

if have getprop; then
  { printf '# getprop\n\n'; getprop 2>/dev/null; } > "$RUN/getprop.txt"
else
  printf '# getprop absent\n' > "$RUN/getprop.txt"
fi
printf 'collecte : getprop.txt\n'

# --- 2. logs ---------------------------------------------------------------

if have logcat; then
  report logcat.txt "logcat, tous les tampons" \
    'logcat -d -b all -v threadtime 2>&1 | tail -c '"$LMAX"
  report logcat-crash.txt "tampon crash" \
    'logcat -d -b crash -v threadtime 2>&1 | tail -c '"$DMAX"
  report logcat-events.txt "tampon events (demarrage)" \
    'logcat -d -b events -v threadtime 2>&1 | grep -iE "boot|am_proc|am_crash|watchdog|init|servicemanager" | tail -c '"$DMAX"
else
  printf '# logcat absent\n' > "$RUN/logcat.txt"
  printf '# logcat absent\n' > "$RUN/logcat-crash.txt"
  printf '# logcat absent\n' > "$RUN/logcat-events.txt"
  printf 'logcat absent\n'
fi

if have dmesg; then
  report dmesg.txt "dmesg noyau" 'dmesg 2>&1 | tail -c '"$LMAX"
else
  report dmesg.txt "dmesg noyau (repli par logcat)" \
    'logcat -d -b kernel -v threadtime 2>&1 | tail -c '"$LMAX"
fi

# --- 3. HAL and VINTF ------------------------------------------------------

if have lshal; then
  report lshal.txt "HAL declares au runtime" 'lshal 2>&1'
else
  report lshal.txt "HAL declares (lshal absent, repli service list)" \
    'ls -l /vendor/bin/hw/ 2>&1; echo ---; service list 2>&1'
fi

if have dumpsys; then
  report dumpsys-services.txt "services Android du chemin de boot" \
    'dumpsys -l 2>&1 | head -120; echo ---; for s in activity package window display mount media.audio_flinger media.camera; do echo "=== $s"; dumpsys $s 2>&1 | head -60; done'
fi

copy_text vintf-manifest.txt 262144 \
  /vendor/etc/vintf/manifest.xml \
  /vendor/etc/vintf/manifest/*.xml \
  /odm/etc/vintf/manifest.xml \
  /odm/etc/vintf/manifest/*.xml \
  /system/etc/vintf/manifest.xml

copy_text vintf-matrix.txt 262144 \
  /vendor/etc/vintf/compatibility_matrix.xml \
  /vendor/etc/vintf/compatibility_matrix/*.xml

# --- 4. SELinux denials ----------------------------------------------------

{
  printf '# etat SELinux\n'
  getenforce 2>&1
  cat /sys/fs/selinux/enforce 2>&1
  printf '\n# refus dans dmesg\n'
  if have dmesg; then
    dmesg 2>&1 | grep -E 'avc: *denied|type=1400' | tail -n 300
  fi
  printf '\n# refus dans logcat\n'
  if have logcat; then
    logcat -d -b all 2>&1 | grep -E 'avc: *denied|type=1400|SELinux *:' | tail -n 300
  fi
  printf '\n# refus par domaine (les 20 plus frequents)\n'
  if have dmesg; then
    dmesg 2>&1 | grep -o 'scontext=[^ ]*' | sort | uniq -c | sort -rn | head -20
  fi
} > "$RUN/selinux.txt" 2>&1
printf 'collecte : selinux.txt\n'

# --- 5. processes, services, storage --------------------------------------

if have ps; then
  report ps.txt "processus" 'ps -A 2>&1'
fi
if have service; then
  report service-list.txt "services enregistres" 'service list 2>&1'
fi
report mounts.txt "montages et espace libre" 'cat /proc/mounts 2>&1; echo ---; df -h 2>&1'
report partitions.txt "table des partitions vue par Android" \
  'cat /proc/partitions 2>&1; echo ---; ls -l /dev/block/by-name 2>&1'

# --- 6. analyze here -------------------------------------------------------

HERE=$(dirname "$0" 2>/dev/null || echo .)

printf '\n'
say "Fichiers ecrits dans : $RUN"
say "Envoie tout ce dossier. Le verdict est a la fin (VERDICT-fr.txt)."
printf '\n'

if [ -f "$HERE/analyze-diag.sh" ]; then
  sh "$HERE/analyze-diag.sh" "$RUN"
else
  say "Analyseur absent a cote du script :"
  say "  sh analyze-diag.sh $RUN"
fi
