#!/bin/sh
# test-boot.sh - test one boot from a PC with adb. Linux and macOS.
#
# Waits for the phone, detects system, recovery or download mode, collects the
# evidence of the boot into runs/run-<date>/, then prints the French verdict.
#
# Usage:
#   ./test-boot.sh                    wait 120 s, write to ./runs/
#   ./test-boot.sh --wait 180         wait longer after the flash
#   ./test-boot.sh --out /tmp/pc      write somewhere else
#   ./test-boot.sh --serial R58M1234  pick one device
#
# Needs adb only. Nothing is flashed, formatted or rebooted. The phone may
# restart during the collection: the script reconnects and keeps what it has.

set -u

VERSION="1.0"
ADB="${ADB:-adb}"
WAIT=120
OUT=""
SERIAL="${ANDROID_SERIAL:-}"
TMO=60
RESTART="non"
INTERRUPT="non"
MODE="inconnu"

say() { printf '%s\n' "$*"; }

HERE=$(CDPATH= cd -- "$(dirname -- "$0")" 2>/dev/null && pwd) || HERE="."

while [ $# -gt 0 ]; do
  case "$1" in
    -h|--help)
      sed -n '2,14p' "$0" | sed 's/^# \{0,1\}//'
      exit 0
      ;;
    --wait) WAIT="${2:-120}"; shift 2 ;;
    --out) OUT="${2:-}"; shift 2 ;;
    --serial) SERIAL="${2:-}"; shift 2 ;;
    --adb) ADB="${2:-adb}"; shift 2 ;;
    *) say "Option inconnue : $1"; say "Voir : $0 --help"; exit 2 ;;
  esac
done

case "$WAIT" in ''|*[!0-9]*) say "--wait attend un nombre de secondes."; exit 2 ;; esac

if ! command -v "$ADB" >/dev/null 2>&1; then
  say "ERREUR : adb est introuvable."
  say "Installe les Platform-Tools Android, puis ouvre un nouveau terminal :"
  say "  https://developer.android.com/tools/releases/platform-tools"
  exit 2
fi

if command -v timeout >/dev/null 2>&1; then TMO_BIN=timeout
elif command -v gtimeout >/dev/null 2>&1; then TMO_BIN=gtimeout
else TMO_BIN=""; fi

say "OriginOS7 - test de demarrage par USB (v$VERSION)"
say "adb   : $("$ADB" version 2>/dev/null | head -1)"
say ""

# --- helpers ---------------------------------------------------------------

sh_on() {
  c=$1
  if [ -n "$TMO_BIN" ]; then
    if [ -n "$SERIAL" ]; then "$TMO_BIN" "$TMO" "$ADB" -s "$SERIAL" shell "$c" 2>&1
    else "$TMO_BIN" "$TMO" "$ADB" shell "$c" 2>&1; fi
  else
    if [ -n "$SERIAL" ]; then "$ADB" -s "$SERIAL" shell "$c" 2>&1
    else "$ADB" shell "$c" 2>&1; fi
  fi
}

adb_devices() { "$ADB" devices 2>/dev/null | awk 'NR>1 && NF>=2 {print $1, $2}'; }

device_state() {
  if [ -n "$SERIAL" ]; then
    "$ADB" -s "$SERIAL" get-state 2>/dev/null | tr -d '\r'
  else
    "$ADB" get-state 2>/dev/null | tr -d '\r'
  fi
}

meta() { printf '%s\n' "$*" >> "$RUN/meta.txt"; }

# --- wait for the phone ----------------------------------------------------

say "Attente de l'appareil ($WAIT s max)..."
i=0
DEVSTATE=""
while [ "$i" -lt "$WAIT" ]; do
  if [ -n "$SERIAL" ]; then
    DEVSTATE=$(device_state)
    case "$DEVSTATE" in device|recovery) break ;; esac
    DEVSTATE=""
  else
    list=$(adb_devices)
    n=$(printf '%s\n' "$list" | awk 'NF' | wc -l | tr -d ' ')
    case "${n:-0}" in
      0) : ;;
      1)
        SERIAL=$(printf '%s\n' "$list" | awk '{print $1}')
        DEVSTATE=$(printf '%s\n' "$list" | awk '{print $2}')
        break
        ;;
      *)
        say ""
        say "Plusieurs appareils sont branches :"
        printf '%s\n' "$list" | sed 's/^/  /'
        say "Relance avec : $0 --serial <numero>"
        exit 2
        ;;
    esac
  fi
  sleep 2
  i=$((i + 2))
  if [ $((i % 10)) -eq 0 ]; then printf '.'; fi
done
printf '\n'

# --- mode ------------------------------------------------------------------

SAMSUNG="non"
if [ -z "$DEVSTATE" ]; then
  if command -v lsusb >/dev/null 2>&1 && lsusb 2>/dev/null | grep -qi '04e8'; then
    SAMSUNG="oui"
  elif command -v system_profiler >/dev/null 2>&1; then
    if system_profiler SPUSBDataType 2>/dev/null | grep -qi 'samsung'; then
      SAMSUNG="oui"
    fi
  fi
  if [ "$SAMSUNG" = "oui" ]; then
    MODE=download
  else
    MODE=aucun
  fi
else
  case "$DEVSTATE" in
    unauthorized) MODE=unauthorized ;;
    offline) MODE=offline ;;
    sideload) MODE=sideload ;;
    bootloader|fastboot) MODE=download ;;
    recovery) MODE=recovery ;;
    device)
      TWRP=$(sh_on 'getprop ro.twrp.boot' | tr -d ' \r\n')
      BMODE=$(sh_on 'getprop ro.boot.mode' | tr -d ' \r\n')
      if [ "$TWRP" = "1" ] || [ "$BMODE" = "recovery" ]; then
        MODE=recovery
      else
        MODE=systeme
      fi
      ;;
    *) MODE=inconnu ;;
  esac
fi

# --- run folder ------------------------------------------------------------

[ -n "$OUT" ] || OUT="$HERE/runs"
if ! mkdir -p "$OUT" 2>/dev/null; then
  say "ERREUR : impossible d'ecrire dans $OUT"
  exit 1
fi
STAMP=$(date +%Y%m%d-%H%M%S 2>/dev/null || echo run)
RUN="$OUT/run-$STAMP"
if ! mkdir -p "$RUN" 2>/dev/null; then
  say "ERREUR : impossible de creer $RUN"
  exit 1
fi
printf '%s\n' "$RUN" > "$OUT/latest.txt" 2>/dev/null || true

{
  printf 'mode: %s\n' "$MODE"
  printf 'detection: %s\n' "${DEVSTATE:-aucun appareil adb}"
  printf 'version_outil: %s\n' "$VERSION"
  printf 'date_debut: %s\n' "$(date 2>/dev/null)"
  printf 'hote: %s\n' "$(uname -s 2>/dev/null) $(uname -r 2>/dev/null)"
  printf 'adb: %s\n' "$("$ADB" version 2>/dev/null | head -1)"
  printf 'serial: %s\n' "${SERIAL:-aucun}"
  printf 'samsung_usb_sans_adb: %s\n' "$SAMSUNG"
} > "$RUN/meta.txt" 2>&1

say "Mode detecte : $MODE"
say "Dossier      : $RUN"
say ""

# --- reconnect after a restart --------------------------------------------

ensure_device() {
  st=$(device_state)
  case "$st" in
    device|recovery) return 0 ;;
  esac
  say "  appareil perdu, attente de reconnexion (60 s)..."
  j=0
  while [ "$j" -lt 60 ]; do
    sleep 3
    j=$((j + 3))
    st=$(device_state)
    case "$st" in
      device|recovery)
        RESTART="oui"
        say "  appareil revenu : la collecte continue"
        return 0
        ;;
    esac
  done
  INTERRUPT="oui"
  meta "interruption: appareil perdu pendant la collecte"
  say "  appareil perdu definitivement"
  return 1
}

# collect <fichier> <max octets> <commande shell> <description>
collect() {
  name=$1
  max=$2
  cmd=$3
  desc=$4
  f="$RUN/$name"
  tmp="$f.tmp"
  {
    printf '# %s\n# commande : adb shell %s\n\n' "$desc" "$cmd"
    sh_on "$cmd"
    printf '\n# fin\n'
  } > "$tmp" 2>&1
  bytes=$(wc -c < "$tmp" 2>/dev/null | tr -d ' ')
  case "${bytes:-}" in ''|*[!0-9]*) bytes=0 ;; esac
  if [ "$bytes" -gt "$max" ]; then
    head -c "$max" "$tmp" > "$f" 2>/dev/null
    printf '\n# tronque a %s octets\n' "$max" >> "$f"
    rm -f "$tmp"
  else
    mv "$tmp" "$f"
  fi
  say "  $name ($(wc -c < "$f" 2>/dev/null | tr -d ' ') octets)"
}

step() {
  [ "$INTERRUPT" = "oui" ] && return 1
  ensure_device || return 1
  collect "$@"
}

# pull <chemin distant>
pull_path() {
  remote=$1
  exists=$(sh_on "test -e $remote && echo oui" | tr -d ' \r\n')
  if [ "$exists" != "oui" ]; then
    meta "pull_absent: $remote"
    return 0
  fi
  mkdir -p "$RUN/pulled"
  if [ -n "$TMO_BIN" ]; then
    if [ -n "$SERIAL" ]; then "$TMO_BIN" "$TMO" "$ADB" -s "$SERIAL" pull "$remote" "$RUN/pulled/" 2>&1 | tail -n 2 | sed 's/^/  /'
    else "$TMO_BIN" "$TMO" "$ADB" pull "$remote" "$RUN/pulled/" 2>&1 | tail -n 2 | sed 's/^/  /'; fi
  else
    if [ -n "$SERIAL" ]; then "$ADB" -s "$SERIAL" pull "$remote" "$RUN/pulled/" 2>&1 | tail -n 2 | sed 's/^/  /'
    else "$ADB" pull "$remote" "$RUN/pulled/" 2>&1 | tail -n 2 | sed 's/^/  /'; fi
  fi
}

# --- collection ------------------------------------------------------------

if [ "$MODE" = "systeme" ]; then
  say "Android a repondu. Collecte du systeme..."
  UPTIME_DEBUT=$(sh_on 'cut -d" " -f1 /proc/uptime' | tr -d ' \r\n')
  PROPS=$(sh_on 'for p in sys.boot_completed ro.product.model ro.product.device ro.build.fingerprint ro.vendor.build.fingerprint ro.boot.verifiedbootstate ro.boot.mode ro.hardware; do echo "$p: $(getprop $p)"; done; echo "est_selinux: $(getenforce 2>/dev/null)"; echo "uptime: $(cut -d" " -f1 /proc/uptime)"')
  printf '%s\n' "$PROPS" | tr -d '\r' >> "$RUN/meta.txt"

  step getprop.txt 4194304 'getprop' 'getprop complet'
  step services.txt 1048576 'service list; echo ---; dumpsys -l' 'services actifs et liste des dumpsys'
  step dumpsys.txt 2097152 'for s in activity package window display power mount media.camera media.audio_flinger; do echo "=== $s"; dumpsys $s 2>&1 | head -c 120000; done' 'dumpsys des services essentiels'
  step kernel.txt 4194304 'dmesg 2>/dev/null | tail -c 1048576; echo ---; logcat -b kernel -d 2>&1 | tail -c 1048576; echo ---; cat /proc/last_kmsg 2>/dev/null | tail -c 1048576' 'tampon kernel et last_kmsg'
  step selinux.txt 1048576 'getenforce; echo ---; cat /sys/fs/selinux/enforce; echo ---; logcat -b kernel -d 2>&1 | grep -E "avc: *denied|type=1400" | tail -n 300; echo ---; logcat -b all -d 2>&1 | grep -E "avc: *denied|type=1400" | tail -n 300' 'mode SELinux et refus du tampon kernel'
  step logcat.txt 4194304 'logcat -d -b all -v threadtime 2>&1 | tail -c 4194304' 'logcat complet, tous les tampons'
  step logcat-crash.txt 1048576 'logcat -d -b crash -v threadtime 2>&1 | tail -c 1048576' 'tampon crash'
  step logcat-events.txt 1048576 'logcat -d -b events -v threadtime 2>&1 | grep -iE "boot|am_proc|am_crash|watchdog|init|servicemanager" | tail -c 1048576' 'evenements de demarrage'
  step packages.txt 1048576 'pm list packages -f 2>&1 | head -c 900000; echo ---; pm list packages 2>&1 | wc -l' 'paquets installes'
  step fingerprint.txt 262144 'dumpsys fingerprint 2>&1 | head -c 100000; echo ---; dumpsys biometric 2>&1 | head -c 100000; echo ---; getprop | grep -iE "fingerprint|biometric"' 'etat de l empreinte'
  step camera.txt 262144 'dumpsys media.camera 2>&1 | head -c 150000; echo ---; getprop | grep -i camera; echo ---; ls -l /dev/video* 2>&1' 'etat des cameras'
  step display.txt 262144 'dumpsys display 2>&1 | head -c 120000; echo ---; wm size 2>&1; wm density 2>&1; echo ---; getprop | grep -iE "lcd|display|refresh|surface"' 'proprietes de l ecran'

  UPTIME_FIN=$(sh_on 'cut -d" " -f1 /proc/uptime' | tr -d ' \r\n')
  case "${UPTIME_DEBUT:-}:${UPTIME_FIN:-}" in
    *[!0-9.:]*|:|*:*:) : ;;
    *)
      if awk -v a="$UPTIME_DEBUT" -v b="$UPTIME_FIN" 'BEGIN { exit !(b + 0.5 < a) }'; then
        RESTART="oui"
        meta "redemarrage: oui (uptime de $UPTIME_DEBUT s a $UPTIME_FIN s)"
      fi
      ;;
  esac

elif [ "$MODE" = "recovery" ]; then
  say "Recovery detecte (TWRP). Collecte des journaux..."
  PROPS=$(sh_on 'for p in ro.twrp.version ro.product.model ro.product.device ro.boot.verifiedbootstate ro.boot.mode; do echo "$p: $(getprop $p)"; done; echo "est_selinux: $(getenforce 2>/dev/null)"; echo "uptime: $(cut -d" " -f1 /proc/uptime)"')
  printf '%s\n' "$PROPS" | tr -d '\r' >> "$RUN/meta.txt"

  step recovery.txt 2097152 'for f in /tmp/recovery.log /cache/recovery/last_log /cache/recovery/last_install /sdcard/recovery.log; do echo "### source : $f"; cat "$f" 2>&1; done' 'journaux du recovery'
  step kernel.txt 4194304 'for f in /proc/last_kmsg /proc/cmdline /proc/version /sys/fs/pstore/console-ramoops /sys/fs/pstore/console-ramoops-0 /sys/fs/pstore/dmesg-ramoops-0; do echo "### source : $f"; cat "$f" 2>&1; done' 'last_kmsg, cmdline et pstore'
  step partitions.txt 1048576 'for d in /dev/block/by-name /dev/block/bootdevice/by-name; do echo "### $d"; ls -l "$d" 2>&1; done; echo ---; cat /proc/partitions 2>&1; echo ---; cat /proc/mounts 2>&1; echo ---; df -h 2>&1' 'arborescence des partitions, montages et espace'
  step getprop.txt 1048576 'getprop' 'getprop du recovery'
  step dmesg-twrp.txt 1048576 'dmesg 2>&1 | tail -c 1048576' 'dmesg du recovery'
  step etat.txt 1048576 'ls -l /sdcard/Download 2>&1 | head -20; echo ---; ls -l /sdcard/OriginOS7-backup 2>&1; echo ---; ls -d /sdcard/OriginOS7-diag 2>&1' 'zip, sauvegarde et dossier de diagnostic presents'

  pull_path /sdcard/recovery.log
  pull_path /cache/recovery/last_log
  if [ "$(sh_on 'test -d /sdcard/OriginOS7-diag && echo oui' | tr -d ' \r\n')" = "oui" ]; then
    say "  copie de /sdcard/OriginOS7-diag..."
    pull_path /sdcard/OriginOS7-diag
  fi

else
  say "Aucune collecte possible dans ce mode."
  {
    printf '# mode : %s\n' "$MODE"
    printf '# detection : %s\n' "${DEVSTATE:-aucun appareil adb}"
    printf '\n'
    case "$MODE" in
      download) printf 'Le telephone est en mode download (Odin) : carte Samsung vue sur USB, adb ne repond pas.\n' ;;
      aucun) printf 'Aucun appareil adb et aucune carte Samsung sur USB.\n' ;;
      unauthorized) printf 'Le telephone repond mais le debogage USB n est pas autorise sur cet ordinateur.\n' ;;
      offline) printf 'Le telephone est vu mais adb le dit hors ligne.\n' ;;
      sideload) printf 'Le telephone est en mode sideload (TWRP).\n' ;;
      *) printf 'Mode inconnu.\n' ;;
    esac
    printf '\n# adb devices\n'
    "$ADB" devices 2>&1
  } > "$RUN/etat.txt" 2>&1
fi

# --- meta finish -----------------------------------------------------------

{
  printf 'restart: %s\n' "$RESTART"
  printf 'interruption: %s\n' "$INTERRUPT"
  printf 'date_fin: %s\n' "$(date 2>/dev/null)"
} >> "$RUN/meta.txt" 2>&1

# --- verdict ---------------------------------------------------------------

say ""
if [ -f "$HERE/analyze.sh" ]; then
  sh "$HERE/analyze.sh" "$RUN"
else
  say "Analyseur absent a cote du script : relance l analyse avec"
  say "  sh analyze.sh $RUN"
fi

# --- what changes mode means for the owner --------------------------------

case "$MODE" in
  download)
    say ""
    say "MODE DOWNLOAD : le telephone n'a pas demarre."
    say "Pour en sortir : maintenir Volume Bas + Power pendant 7 secondes."
    say "Attendre 60 secondes, rebrancher, relancer ce script."
    ;;
  aucun)
    say ""
    say "Aucun appareil detecte."
    say "Verifier le cable USB, le port, puis 'adb kill-server' et relancer."
    say "Sur le telephone : Options pour les developpeurs > Debogage USB."
    ;;
  unauthorized)
    say ""
    say "Debogage USB non autorise : accepter la fenetre sur l'ecran du telephone."
    ;;
  offline)
    say ""
    say "Appareil hors ligne : debrancher, rebrancher, puis 'adb kill-server'."
    ;;
esac
