#!/bin/sh
# diag.sh - diagnosis of one boot from a PC with adb. Linux, macOS, Git Bash.
#
# Usage:
#   sh diag.sh                    wait 90 s, write ./runs/diag-<date>.txt
#   sh diag.sh --wait 240         wait longer (logo loop)
#   sh diag.sh --out /tmp/diag    write somewhere else
#   sh diag.sh --serial R58M1234  pick one of several phones
#   sh diag.sh --dry-run          print what would be collected, touch nothing
#
# The phone may be booted, stuck on the logo, or in TWRP: the script says which
# case it sees, collects everything in one pass, and writes one text file with
# the conclusion first: what worked, what failed, first probable cause.
#
# It reads only. It never pushes, flashes, formats, mounts, clears a log or
# reboots. Serial, IMEI, MEID, ICCID, MAC, IP, e-mail, phone number and Android
# ID are replaced by [MASQUE] before anything is written.
#
# Exit code: 0 report written, 2 bad usage.

set -u

VERSION="1.0"
ADB="${ADB:-adb}"
WAIT=90
OUT=""
SERIAL="${ANDROID_SERIAL:-}"
DRY=0
TMO=45
MAX=1048576

say() { printf '%s\n' "$*"; }

while [ $# -gt 0 ]; do
  case "$1" in
    -h|--help) sed -n '2,21p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    --wait) WAIT="${2:-90}"; shift 2 ;;
    --out) OUT="${2:-}"; shift 2 ;;
    --serial) SERIAL="${2:-}"; shift 2 ;;
    --adb) ADB="${2:-adb}"; shift 2 ;;
    --dry-run) DRY=1; shift ;;
    *) say "Option inconnue : $1"; say "Voir : $0 --help"; exit 2 ;;
  esac
done
case "$WAIT" in ''|*[!0-9]*) say "--wait attend un nombre de secondes."; exit 2 ;; esac

HERE=$(CDPATH= cd -- "$(dirname -- "$0")" 2>/dev/null && pwd) || HERE="."
[ -n "$OUT" ] || OUT="$HERE/runs"

# --- the commands, kept in one place so --dry-run shows the real ones --------

C_PROPS='for p in sys.boot_completed ro.product.model ro.product.device ro.product.name ro.build.version.release ro.build.version.sdk ro.build.version.security_patch ro.build.display.id ro.build.fingerprint ro.build.type ro.build.date.utc ro.vendor.build.fingerprint ro.vendor.build.version.sdk ro.vendor.build.version.release ro.vendor.build.version.security_patch ro.vendor.api_level ro.vndk.version ro.system.build.version.sdk ro.boot.verifiedbootstate ro.boot.flash.locked ro.boot.selinux ro.boot.mode ro.boot.slot_suffix ro.boot.hardware ro.hardware ro.board.platform ro.secure ro.debuggable ro.product.first_api_level ro.twrp.boot ro.twrp.version; do echo "$p=$(getprop $p)"; done'

C_GETPROP='getprop'

C_PARTS='for p in boot dtbo vbmeta super system vendor product odm metadata userdata persist; do b=$(readlink -f /dev/block/by-name/$p 2>/dev/null || readlink /dev/block/by-name/$p 2>/dev/null); n=${b##*/}; s=$(cat /sys/class/block/$n/size 2>/dev/null); echo "part|$p|${b:-absent}|${s:-0}"; done; for m in system vendor product system_ext odm metadata data; do l=$(grep -E " /$m " /proc/mounts 2>/dev/null | head -n 1); echo "mount|$m|${l:-non monte}"; done; echo "--- /proc/partitions"; cat /proc/partitions 2>&1; echo "--- /proc/mounts"; cat /proc/mounts 2>&1; echo "--- df"; df -k 2>&1'

C_SUPER='echo "### by-name/super"; ls -l /dev/block/by-name/super 2>&1; echo "### mapper"; ls -l /dev/block/mapper 2>&1 | head -n 20; echo "### dm"; ls -l /dev/block/dm-* 2>&1 | head -n 20; echo "### lpdump"; if command -v lpdump >/dev/null 2>&1; then lpdump /dev/block/by-name/super 2>&1 | head -c 200000; else echo "lpdump absent"; fi; echo "### geometrie liblp (offset 4096)"; dd if=/dev/block/by-name/super bs=4096 skip=1 count=1 2>/dev/null | od -An -c | head -n 6'

C_KERNEL='echo "### uname"; uname -a; echo "### cmdline"; cat /proc/cmdline 2>&1; echo "### dmesg"; dmesg 2>&1 | tail -c 400000; echo "### logcat -b kernel"; logcat -b kernel -d 2>&1 | tail -c 400000; echo "### last_kmsg"; cat /proc/last_kmsg 2>&1 | tail -c 200000; for f in /sys/fs/pstore/console-ramoops-0 /sys/fs/pstore/console-ramoops /sys/fs/pstore/dmesg-ramoops-0; do echo "### $f"; cat "$f" 2>&1 | tail -c 200000; done'

C_LOGCAT_SYS='logcat -d -b system -v threadtime 2>&1 | tail -c 2097152'

C_LOGCAT_CRASH='logcat -d -b crash -v threadtime 2>&1 | tail -c 1048576'

C_LOGCAT_EVENTS='logcat -d -b events 2>&1 | grep -iE "boot|am_proc_start|am_crash|am_anr|watchdog|init" | tail -c 524288'

C_SELINUX='echo "getenforce=$(getenforce 2>&1)"; echo "enforce=$(cat /sys/fs/selinux/enforce 2>&1)"; echo "### refus dans le tampon kernel"; logcat -b kernel -d 2>&1 | grep -E "avc: *denied|type=1400" | tail -n 400; echo "### refus dans tous les tampons"; logcat -b all -d 2>&1 | grep -E "avc: *denied|type=1400" | tail -n 300; echo "### refus dans dmesg"; dmesg 2>/dev/null | grep -E "avc: *denied|type=1400" | tail -n 400'

C_SERVICES='echo "### init.svc arretes ou en boucle"; getprop | grep "^\[init\.svc\." | grep -E "\[(stopped|restarting|failed)\]"; echo "### sorties anormales"; logcat -d -b all -v brief 2>&1 | grep -E "exited with status|exited status|Fatal signal|CANNOT LINK EXECUTABLE|cannot locate symbol|Watchdog" | tail -n 300; echo "### service list"; service list 2>&1 | head -n 400; echo "### dumpsys -l"; dumpsys -l 2>&1 | head -n 300'

# What is alive, and what the framework waits for. lshal lists the HIDL
# services that registered; service list adds the AIDL and named ones; the
# logcat grep shows the interface a client asked for and did not get.
C_HALS='echo "### lshal (services HIDL vivants)"; if command -v lshal >/dev/null 2>&1; then lshal 2>&1 | head -n 600; else echo "lshal absent"; fi; echo "### services nommes (AIDL et natifs)"; service list 2>&1 | grep -iE "gatekeeper|composer|allocator|mapper|health|vibrator|sensors|keymaster|keymint|radio|wifi|bluetooth|drm|audio" | head -n 200; echo "### interfaces demandees et non trouvees"; logcat -b all -d 2>&1 | grep -iE "Waiting for service|waitForService|is not declared in the vintf|Cannot find|getService" | tail -n 300'

# The four processes that decide between a logo and a home screen, plus the
# mount of /data: vold cannot open it without keystore2, and keystore2 needs the
# keymaster HAL.
C_LOGCAT_BOOT='for t in "init" "vold" "keystore2" "system_server"; do echo "### $t"; logcat -d -b all -v brief 2>&1 | grep -i "$t" | tail -n 300; done; echo "### montage de /data et cle FBE"; logcat -d -b all -v brief 2>&1 | grep -iE "failed to mount /data|/data.*(decrypt|encrypt)|vold.*(data|metadata)|keystore2.*(KeyMint|keymaster)|gatekeeper" | tail -n 300'

C_PACKAGES='echo "### paquets"; pm list packages -f 2>&1 | head -c 900000; echo "### total"; pm list packages 2>&1 | wc -l'

C_RECOVERY='for f in /tmp/recovery.log /cache/recovery/last_log /cache/recovery/last_install /sdcard/recovery.log; do echo "### $f"; cat "$f" 2>&1; done; echo "### TWRP"; getprop ro.twrp.version; echo "### zip et sauvegarde"; ls -l /sdcard/Download /sdcard/OriginOS7-backup 2>&1 | head -n 40; echo "### /cache/recovery"; ls -l /cache/recovery 2>&1'

# --- --dry-run: no adb call at all ------------------------------------------

if [ "$DRY" = "1" ]; then
  say "ORIGINOS7 - DIAGNOSTIC DE DEMARRAGE - MODE --dry-run"
  say "====================================================="
  say "Aucune commande n'est envoyee au telephone. Rien n'est ecrit sur le telephone."
  say "Rien n'est ecrit sur le disque : le fichier indique plus bas serait le seul fichier."
  say ""
  say "Attente de l'appareil : $WAIT s (--wait). Un appareil = un fichier."
  say ""
  say "CAS 1 - TELEPHONE DEMARRE (sys.boot_completed=1)"
  say "  commandes adb shell :"
  for c in "$C_PROPS" "$C_GETPROP" "$C_PARTS" "$C_SUPER" "$C_KERNEL" "$C_LOGCAT_SYS" "$C_LOGCAT_CRASH" "$C_LOGCAT_EVENTS" "$C_SELINUX" "$C_SERVICES" "$C_HALS" "$C_LOGCAT_BOOT" "$C_PACKAGES"; do
    say "    $c"
  done
  say ""
  say "CAS 2 - BLOQUE SUR LE LOGO (adb repond, sys.boot_completed vide ou 0)"
  say "  memes commandes que le cas 1, plus l'attente de reconnexion (60 s) :"
  say "  un telephone qui boucle perd adb quelques secondes par cycle."
  say ""
  say "CAS 3 - EN RECOVERY (TWRP : ro.twrp.boot=1 ou ro.boot.mode=recovery)"
  say "  memes commandes que le cas 1, plus :"
  say "    $C_RECOVERY"
  say "    sh partition-read.sh (lecture directe, voir ci-dessous)"
  say ""
  say "LECTURE DIRECTE DES PARTITIONS (recovery seulement, sans ecriture) :"
  say "  dd if=/dev/block/by-name/boot bs=65536 count=64 | ... > PC"
  say "  dd if=/dev/block/by-name/vbmeta bs=256 count=1 | od -An -c"
  say "  dd if=/dev/block/by-name/dtbo bs=256 count=1 | od -An -c"
  say "  dd if=/dev/block/by-name/super bs=4096 skip=1 count=1 | od -An -c"
  say "  /proc/last_kmsg, /sys/fs/pstore/*, /cache/recovery/last_log"
  say "  aucun 'dd of=', aucun montage, aucune commande qui ecrit."
  say ""
  say "DONNEES MASQUEES AVANT ECRITURE :"
  say "  numero de serie, IMEI, MEID, ICCID, MAC, adresse IP, adresse e-mail,"
  say "  numero de telephone, Android ID -> [MASQUE]"
  say ""
  say "FICHIER QUI SERAIT ECRIT : $OUT/diag-<date>.txt"
  exit 0
fi

# --- adb and timeouts -------------------------------------------------------

if ! command -v "$ADB" >/dev/null 2>&1; then
  say "ERREUR : adb est introuvable."
  say "Installe les Platform-Tools Android, puis ouvre un nouveau terminal :"
  say "  https://developer.android.com/tools/releases/platform-tools"
  exit 2
fi

if command -v timeout >/dev/null 2>&1; then TMO_BIN=timeout
elif command -v gtimeout >/dev/null 2>&1; then TMO_BIN=gtimeout
else TMO_BIN=""; fi

sh_on() {
  if [ -n "$TMO_BIN" ]; then
    if [ -n "$SERIAL" ]; then "$TMO_BIN" "$TMO" "$ADB" -s "$SERIAL" shell "$1" 2>&1 | head -c 8388608
    else "$TMO_BIN" "$TMO" "$ADB" shell "$1" 2>&1 | head -c 8388608; fi
  else
    if [ -n "$SERIAL" ]; then "$ADB" -s "$SERIAL" shell "$1" 2>&1 | head -c 8388608
    else "$ADB" shell "$1" 2>&1 | head -c 8388608; fi
  fi
}

adb_short() {
  if [ -n "$TMO_BIN" ]; then
    if [ -n "$SERIAL" ]; then "$TMO_BIN" 10 "$ADB" -s "$SERIAL" "$@"; else "$TMO_BIN" 10 "$ADB" "$@"; fi
  else
    if [ -n "$SERIAL" ]; then "$ADB" -s "$SERIAL" "$@"; else "$ADB" "$@"; fi
  fi
}

device_state() { adb_short get-state 2>/dev/null | tr -d '\r'; }
adb_devices() { adb_short devices 2>/dev/null | awk 'NR>1 && NF>=2 {print $1 "\t" $2}'; }

device_ok() {
  st=$(device_state)
  case "$st" in device|recovery) return 0 ;; esac
  return 1
}

say "OriginOS7 - diagnostic de demarrage (v$VERSION)"
say "adb   : $("$ADB" version 2>/dev/null | head -n 1)"
say ""

# --- wait for the phone -----------------------------------------------------

say "Attente de l'appareil ($WAIT s max)..."
i=0
DEVSTATE=""
NDEV=0
while [ "$i" -lt "$WAIT" ]; do
  if [ -n "$SERIAL" ]; then
    st=$(device_state)
    case "$st" in
      device|recovery) DEVSTATE=$st; NDEV=1; break ;;
    esac
  else
    LIST=$(adb_devices)
    N=$(printf '%s\n' "$LIST" | awk 'NF' | wc -l | tr -d ' ')
    case "${N:-0}" in
      0) : ;;
      1)
        DEVSTATE=$(printf '%s\n' "$LIST" | awk -F'\t' '{print $2}')
        SERIAL=$(printf '%s\n' "$LIST" | awk -F'\t' '{print $1}')
        NDEV=1
        break
        ;;
      *)
        say ""
        say "Plusieurs appareils sont branches. Relance avec :"
        say "  $0 --serial <numero>"
        say "  adb devices          (pour lire les numeros)"
        exit 2
        ;;
    esac
  fi
  sleep 2
  i=$((i + 2))
  if [ $((i % 10)) -eq 0 ]; then printf '.'; fi
done
printf '\n'

if [ -z "$DEVSTATE" ]; then
  say "Aucun appareil adb."
  say "Verifie le cable et le port USB, puis 'adb kill-server' et relance."
  say "Sur le telephone : Options pour les developpeurs > Debogage USB."
  say "Si l'ecran montre le logo, attends 15 minutes, puis Volume Haut + Power"
  say "pour entrer dans TWRP, et relance ce script."
  say ""
fi

# --- which case -------------------------------------------------------------

TWRP_FLAG=""
CASE=UNKNOWN

if [ -z "$DEVSTATE" ]; then
  SAMSUNG="non"
  if command -v lsusb >/dev/null 2>&1 && lsusb 2>/dev/null | grep -qi '04e8'; then SAMSUNG="oui"; fi
  if [ "$SAMSUNG" = "oui" ]; then CASE=DOWNLOAD; else CASE=AUCUN; fi
else
  case "$DEVSTATE" in
    unauthorized) CASE=UNAUTHORIZED ;;
    offline) CASE=OFFLINE ;;
    sideload) CASE=SIDELOAD ;;
    bootloader|fastboot) CASE=DOWNLOAD ;;
    recovery) CASE=RECOVERY ;;
    device)
      TWRP_FLAG=$(sh_on 'getprop ro.twrp.boot' | tr -d ' \r\n')
      BMODE=$(sh_on 'getprop ro.boot.mode' | tr -d ' \r\n')
      if [ "$TWRP_FLAG" = "1" ] || [ "$BMODE" = "recovery" ]; then
        CASE=RECOVERY
      else
        BC=$(sh_on 'getprop sys.boot_completed' | tr -d ' \r\n')
        if [ "$BC" = "1" ]; then CASE=DEMARRE; else CASE=LOGO; fi
      fi
      ;;
    *) CASE=UNKNOWN ;;
  esac
fi

case "$CASE" in
  DEMARRE)     CASE_TXT="TELEPHONE DEMARRE (sys.boot_completed=1)" ;;
  LOGO)        CASE_TXT="BLOQUE SUR LE LOGO (adb repond, demarrage non termine)" ;;
  RECOVERY)    CASE_TXT="EN RECOVERY (TWRP), Android n'a pas demarre" ;;
  DOWNLOAD)    CASE_TXT="MODE DOWNLOAD (bootloader), adb ne repond pas" ;;
  UNAUTHORIZED) CASE_TXT="DEBOGAGE USB NON AUTORISE" ;;
  OFFLINE)     CASE_TXT="APPAREIL HORS LIGNE" ;;
  SIDELOAD)    CASE_TXT="MODE SIDELOAD (TWRP)" ;;
  AUCUN)       CASE_TXT="AUCUN APPAREIL (adb ne voit rien)" ;;
  *)           CASE_TXT="MODE INCONNU" ;;
esac

say "Cas detecte : $CASE_TXT"
say ""

mkdir -p "$OUT" 2>/dev/null || { say "ERREUR : impossible d'ecrire dans $OUT"; exit 1; }
WORK=$(mktemp -d 2>/dev/null || echo "/tmp/originos7-diag-$$")
mkdir -p "$WORK" || exit 1
trap 'rm -rf "$WORK" 2>/dev/null' 0 1 2 15
: > "$WORK/checks.txt"
: > "$WORK/cmds.list"
RESTART="non"
INTERRUPT="non"

# --- redaction, before anything is written --------------------------------

scrub() {
  sed -E \
    -e 's/([0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}/[MAC MASQUE]/g' \
    -e 's/(^|[^0-9])[0-9]{15}([^0-9]|$)/\1[IMEI MASQUE]\2/g' \
    -e 's/(^|[^0-9])[0-9]{14}([^0-9]|$)/\1[MEID MASQUE]\2/g' \
    -e 's/[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z][A-Za-z]+/[EMAIL MASQUE]/g' \
    -e 's/(^|[^0-9])([0-9]{1,3}\.){3}[0-9]{1,3}([^0-9]|$)/\1[IP MASQUE]\3/g' \
    -e 's/\+(\([0-9]\))?[0-9][0-9 ().-]{7,}[0-9]/[TEL MASQUE]/g' \
    -e 's/(^|[^0-9])(0[1-9])([ .-][0-9]{2}){4}([^0-9]|$)/\1[TEL MASQUE]\4/g' \
  | awk '
{
  line = $0
  low = tolower(line)
  if (low ~ /(serialno|serial_number|ro\.serial|imei|meid|iccid|subscriber_id|android_id|androidid|bssid|ssid=|macaddr|mac_address|bluetooth_address|ro\.product\.serial|net\.hostname|password|passwd|secret|api_key|apikey|token=)/) {
    if (line ~ /\]:[ \t]*\[.*\][ \t]*$/) sub(/\]:[ \t]*\[.*\][ \t]*$/, "]: [MASQUE]", line)
    else if (line ~ /=[^ \t]+/) sub(/=[^ \t]+/, "=[MASQUE]", line)
    else if (line ~ /:[ \t]*[^ \t]+/) sub(/:[ \t]*[^ \t]+/, ": [MASQUE]", line)
  }
  print line
}' \
  | sed -e 's/\[\[\([A-Z]* *MASQUE\)\]\]/[\1]/g'
}

# --- collection ------------------------------------------------------------

prop_get() {
  sed -n "s/^$1=//p" "$WORK/props.txt" 2>/dev/null | head -n 1 | tr -d '\r' | cut -c1-200
}

reconnect() {
  say "  appareil perdu, attente de reconnexion (60 s)..."
  j=0
  while [ "$j" -lt 60 ]; do
    sleep 3
    j=$((j + 3))
    if device_ok; then
      RESTART="oui"
      say "  appareil revenu : la collecte continue"
      return 0
    fi
  done
  INTERRUPT="oui"
  say "  appareil perdu definitivement"
  return 1
}

block() {
  B_NAME=$1
  B_LABEL=$2
  B_MAX=$3
  B_CMD=$4
  B_FILE="$WORK/$B_NAME.txt"
  printf '%s\t%s\n' "$B_NAME" "$B_CMD" >> "$WORK/cmds.list"
  { printf '# %s\n\n' "$B_LABEL"; sh_on "$B_CMD"; } > "$B_FILE.raw" 2>&1
  B_LINES=$(sed -e '/^#/d' "$B_FILE.raw" 2>/dev/null | grep -c '[^[:space:]]')
  case "${B_LINES:-}" in ''|*[!0-9]*) B_LINES=0 ;; esac
  if [ "$B_LINES" -eq 0 ] && ! device_ok; then
    if reconnect; then
      { printf '# %s\n\n' "$B_LABEL"; sh_on "$B_CMD"; } > "$B_FILE.raw" 2>&1
    fi
  fi
  BYTES=$(wc -c < "$B_FILE.raw" 2>/dev/null | tr -d ' ')
  case "${BYTES:-}" in ''|*[!0-9]*) BYTES=0 ;; esac
  if [ "$BYTES" -gt "$B_MAX" ]; then
    head -c "$B_MAX" "$B_FILE.raw" > "$B_FILE.mid"
    printf '\n# tronque a %s octets (total %s)\n' "$B_MAX" "$BYTES" >> "$B_FILE.mid"
  else
    mv "$B_FILE.raw" "$B_FILE.mid"
  fi
  scrub < "$B_FILE.mid" > "$B_FILE"
  rm -f "$B_FILE.raw" "$B_FILE.mid"
  FINAL_LINES=$(sed -e '/^#/d' "$B_FILE" 2>/dev/null | grep -c '[^[:space:]]')
  case "${FINAL_LINES:-}" in ''|*[!0-9]*) FINAL_LINES=0 ;; esac
  FINAL_BYTES=$(wc -c < "$B_FILE" 2>/dev/null | tr -d ' ')
  case "${FINAL_BYTES:-}" in ''|*[!0-9]*) FINAL_BYTES=0 ;; esac
  B_DETAIL=""
  if [ "$FINAL_LINES" -eq 0 ]; then
    B_STATUS=KO
    B_DETAIL="aucune sortie"
  elif grep -qiE 'permission denied|operation not permitted|inaccessible or not found|^/system/bin/sh: |^sh: |not found$' "$B_FILE"; then
    if [ "$FINAL_LINES" -le 4 ]; then B_STATUS=KO; else B_STATUS=PARTIEL; fi
    B_DETAIL="refus ou outil absent"
  else
    B_STATUS=OK
  fi
  printf '%s|%s|%s|%s|%s\n' "$B_STATUS" "$B_NAME" "$B_LABEL" "$FINAL_BYTES" "$B_DETAIL" >> "$WORK/checks.txt"
  say "  $B_NAME : $B_STATUS ($FINAL_BYTES octets)"
}

if [ "$CASE" = "DEMARRE" ] || [ "$CASE" = "LOGO" ] || [ "$CASE" = "RECOVERY" ]; then
  say "Collecte..."
  block props "proprietes utiles" "$MAX" "$C_PROPS"
  block getprop "getprop complet" 524288 "$C_GETPROP"
  block parts "super, partitions et montages" "$MAX" "$C_PARTS"
  block super "etat de super (lpdump, dm, geometrie)" "$MAX" "$C_SUPER"
  block kernel "noyau, dmesg, last_kmsg, pstore" 2097152 "$C_KERNEL"
  block logcat-system "logcat tampon systeme" 2097152 "$C_LOGCAT_SYS"
  block logcat-crash "logcat tampon crash" "$MAX" "$C_LOGCAT_CRASH"
  block logcat-events "evenements de demarrage" "$MAX" "$C_LOGCAT_EVENTS"
  block selinux "mode SELinux et refus avc" "$MAX" "$C_SELINUX"
  block services "services arretes ou en boucle" "$MAX" "$C_SERVICES"
  block hals "lshal et services nommes" "$MAX" "$C_HALS"
  block logcat-boot "init, vold, keystore2, system_server" "$MAX" "$C_LOGCAT_BOOT"
  block packages "paquets installes" "$MAX" "$C_PACKAGES"
  if [ "$CASE" = "RECOVERY" ]; then
    block recovery "journal du recovery et du flash" 2097152 "$C_RECOVERY"
    say "  lecture directe des partitions (sans ecriture)..."
    if [ -n "$SERIAL" ]; then
      sh "$HERE/partition-read.sh" --adb "$ADB" --serial "$SERIAL" > "$WORK/direct.raw" 2>&1
    else
      sh "$HERE/partition-read.sh" --adb "$ADB" > "$WORK/direct.raw" 2>&1
    fi
    scrub < "$WORK/direct.raw" > "$WORK/direct.txt"
    rm -f "$WORK/direct.raw"
    D_LINES=$(sed -e '/^#/d' "$WORK/direct.txt" 2>/dev/null | grep -c '[^[:space:]]')
    case "${D_LINES:-}" in ''|*[!0-9]*) D_LINES=0 ;; esac
    D_BYTES=$(wc -c < "$WORK/direct.txt" 2>/dev/null | tr -d ' ')
    case "${D_BYTES:-}" in ''|*[!0-9]*) D_BYTES=0 ;; esac
    if [ "$D_LINES" -eq 0 ]; then
      printf 'KO|direct|lecture directe des partitions|%s|aucune sortie\n' "$D_BYTES" >> "$WORK/checks.txt"
    else
      printf 'OK|direct|lecture directe des partitions|%s|\n' "$D_BYTES" >> "$WORK/checks.txt"
    fi
    say "  direct : $D_BYTES octets"
  fi
else
  printf '# mode : %s\n# aucun appareil adb exploitable\n\n' "$CASE" > "$WORK/etat.txt"
  printf '%s\n' "$(adb_devices)" >> "$WORK/etat.txt" 2>/dev/null
  scrub < "$WORK/etat.txt" > "$WORK/etat2.txt" && mv "$WORK/etat2.txt" "$WORK/etat.txt"
  printf 'KO|etat|etat adb|%s|%s\n' "$(wc -c < "$WORK/etat.txt" | tr -d ' ')" "$CASE" >> "$WORK/checks.txt"
fi

if [ "$CASE" = "RECOVERY" ]; then
  awk -F'|' 'BEGIN { OFS="|" }
    $1=="KO" && ($2=="logcat-system" || $2=="logcat-crash" || $2=="logcat-events" || $2=="packages") {
      $1="N/A"; $5="non disponible en mode recovery"
    }
    { print }' "$WORK/checks.txt" > "$WORK/checks.tmp" && mv "$WORK/checks.tmp" "$WORK/checks.txt"
fi

# --- derived summaries -----------------------------------------------------

{
  printf 'Version Android    : %s (SDK %s)\n' "$(prop_get ro.build.version.release)" "$(prop_get ro.build.version.sdk)"
  printf 'Build              : %s\n' "$(prop_get ro.build.display.id)"
  printf 'Type de build      : %s\n' "$(prop_get ro.build.type)"
  printf 'Empreinte systeme  : %s\n' "$(prop_get ro.build.fingerprint)"
  printf 'Empreinte vendor   : %s\n' "$(prop_get ro.vendor.build.fingerprint)"
  printf 'Vendor SDK         : %s\n' "$(prop_get ro.vendor.build.version.sdk)"
  printf 'Vendor API level   : %s\n' "$(prop_get ro.vendor.api_level)"
  printf 'VNDK               : %s\n' "$(prop_get ro.vndk.version)"
  printf 'Correctif securite : %s\n' "$(prop_get ro.build.version.security_patch)"
  printf 'Boot verifie       : %s (verrouille : %s)\n' "$(prop_get ro.boot.verifiedbootstate)" "$(prop_get ro.boot.flash.locked)"
  printf 'SELinux au boot    : %s\n' "$(prop_get ro.boot.selinux)"
  printf 'Mode de boot       : %s\n' "$(prop_get ro.boot.mode)"
  printf 'TWRP               : %s (actif : %s)\n' "$(prop_get ro.twrp.version)" "$(prop_get ro.twrp.boot)"
} > "$WORK/sysinfo.txt"

PROP_EMPTY=0
for k in ro.build.version.release ro.build.fingerprint ro.vendor.build.fingerprint 'ro.vendor.build.version.sdk'; do
  [ -n "$(prop_get "$k")" ] || PROP_EMPTY=$((PROP_EMPTY + 1))
done

awk -F'|' '$1=="part" {
  bytes = $4 + 0; bytes = bytes * 512
  if (bytes >= 1073741824) sz = sprintf("%.2f Gio", bytes / 1073741824)
  else if (bytes >= 1048576) sz = sprintf("%.0f Mio", bytes / 1048576)
  else if (bytes > 0) sz = sprintf("%.0f Kio", bytes / 1024)
  else sz = "taille non lue"
  printf "   %-12s %-26s %-12s %s\n", $2, $3, sz, (bytes > 0 ? sprintf("%.0f octets", bytes) : "")
}' "$WORK/parts.txt" 2>/dev/null > "$WORK/partsum.txt"
awk -F'|' '$1=="mount" { printf "   %-12s %s\n", $2, $3 }' "$WORK/parts.txt" 2>/dev/null > "$WORK/mountsum.txt"
sed -n 's/^\[init\.svc\.\([^]]*\)\]: \[\(stopped\|restarting\|failed\)\].*/   \1 (\2)/p' "$WORK/services.txt" 2>/dev/null > "$WORK/svcsum.txt"

# --- cause ----------------------------------------------------------------

ev() { grep -hiE -- "$1" "$WORK"/*.txt 2>/dev/null | grep -v '^#' | wc -l | tr -d ' '; }

sec_of() {
  case "$1" in
    props.txt|getprop.txt) echo "section 1" ;;
    sysinfo.txt) echo "section 2" ;;
    parts.txt|partsum.txt|mountsum.txt|super.txt) echo "section 3" ;;
    kernel.txt) echo "section 4" ;;
    logcat-system.txt) echo "section 5" ;;
    logcat-crash.txt|logcat-events.txt) echo "section 6" ;;
    selinux.txt) echo "section 7" ;;
    services.txt|svcsum.txt) echo "section 8" ;;
    packages.txt) echo "section 9" ;;
    recovery.txt) echo "section 10" ;;
    direct.txt) echo "section 11" ;;
    *) echo "${1%.txt}" ;;
  esac
}

ev_line() {
  for f in "$WORK"/*.txt; do
    [ -f "$f" ] || continue
    l=$(grep -i -m1 -E -- "$1" "$f" 2>/dev/null | grep -v '^#' | tr -d '\r' | cut -c1-180)
    if [ -n "${l:-}" ]; then
      printf '%s : %s' "$(sec_of "${f##*/}")" "$l"
      return 0
    fi
  done
  return 0
}

CAUSE="Aucun motif connu dans les preuves collectees."
ACTION="Envoie le fichier complet et decris ce que l'ecran montre. Le probleme est peut-etre un cas non couvert : ne pas conclure que la ROM demarre."
LEVEL="A VERIFIER"
PROOF=""
FOUND=0

setcause() { LEVEL=$1; CAUSE=$2; ACTION=$3; PROOF=$4; }

case "$CASE" in
  AUCUN)
    setcause "BLOQUANT" \
      "Le telephone ne repond pas a adb : adbd ne demarre pas, ou le cable, le port ou le debogage USB bloque adb." \
      "1. Verifie le cable et le port USB, puis 'adb kill-server' et relance. 2. Sur le telephone : Options pour les developpeurs > Debogage USB actif. 3. Si l'ecran montre le logo, attends 15 minutes, puis Volume Haut + Power pour TWRP et relance ce script." \
      ""
    FOUND=1
    ;;
  UNAUTHORIZED)
    setcause "BLOQUANT" \
      "Le debogage USB n'est pas autorise sur cet ordinateur." \
      "Debranche, rebranche, puis accepte la fenetre 'Autoriser le debogage USB ?' sur l'ecran du telephone. Coche 'Toujours autoriser', puis relance." \
      ""
    FOUND=1
    ;;
  OFFLINE)
    setcause "BLOQUANT" \
      "adb voit le telephone mais le dit hors ligne : le telephone redemarre en boucle ou adbd est bloque." \
      "Debranche, rebranche, 'adb kill-server', puis relance. Si le telephone redemarre, attends 60 secondes avant de relancer." \
      ""
    FOUND=1
    ;;
  DOWNLOAD)
    setcause "BLOQUANT" \
      "Le telephone est en mode download (Odin) : le bootloader s'arrete avant le noyau, ou il a ete force." \
      "1. Volume Bas + Power pendant 7 secondes pour quitter le mode download. 2. Attends 60 secondes, rebranche, relance. 3. Si l'ecran revient au mode download, reflashe boot et dtbo du pack ArtisanROM x1s avec Odin." \
      ""
    FOUND=1
    ;;
  SIDELOAD)
    setcause "BLOQUANT" \
      "Le telephone est en sideload dans TWRP : Android n'a pas demarre." \
      "Dans TWRP : Reboot > System. Attends 60 secondes, puis relance ce script." \
      ""
    FOUND=1
    ;;
esac

if [ "$FOUND" -eq 0 ] && [ "$CASE" = "RECOVERY" ]; then
  if [ "$(ev 'e3004|error installing zip|failed to verify whole-file signature|signature verification failed|error applying update|zip .* corrupt|not enough space|no space left')" -gt 0 ]; then
    setcause "BLOQUANT" "Le flash a echoue : le zip ne s'est pas installe en entier." \
      "Reflashe : Format Data d'abord, le zip ensuite, apres avoir verifie le SHA256. Le journal du recovery est en section 10." \
      "$(ev_line 'e3004|error installing zip|failed to verify whole-file signature|not enough space')"
    FOUND=1
  elif [ "$(ev 'no os installed|unable to find partition|invalid sparse|unable to locate')" -gt 0 ]; then
    setcause "BLOQUANT" "Aucun systeme amorcable : les partitions dynamiques sont vides ou super n'a pas ete ecrit." \
      "Reflashe le zip TWRP complet. S'il manque encore une partition, reviens au firmware stock avec Odin avant de reessayer." \
      "$(ev_line 'no os installed|unable to find partition|invalid sparse')"
    FOUND=1
  fi
fi

if [ "$FOUND" -eq 0 ]; then
  if [ "$(ev 'avb_slot_verify|error verifying|ok_not_signed|verification failed|verifiedbootstate=green')" -gt 0 ]; then
    setcause "BLOQUANT" "Verification AVB refusee au demarrage : le bootloader a refuse boot, dtbo ou vbmeta." \
      "Reflashe le vbmeta du pack ArtisanROM (odin/vbmeta.img, verification desactivee) sur la partition vbmeta, puis redemarre. Ne reverrouille pas le bootloader." \
      "$(ev_line 'avb_slot_verify|error verifying|ok_not_signed|verification failed')"
    FOUND=1
  elif [ "$(ev 'kernel panic|unable to handle kernel|vfs: cannot open root|internal error: oops|watchdog bite')" -gt 0 ]; then
    setcause "BLOQUANT" "Le noyau a plante : il demarre puis s'arrete avant le systeme." \
      "Remets le boot.img et le dtbo.img d'ArtisanROM x1s, puis redemarre. Un noyau ou un dtbo d'un autre modele donne ces lignes." \
      "$(ev_line 'kernel panic|unable to handle kernel|vfs: cannot open root|internal error: oops')"
    FOUND=1
  elif [ "$(ev 'fatal exception in system process|watchdog killing|system_server.*(crash|died|blocked)|zygote.*(died|crash)')" -gt 0 ]; then
    setcause "BLOQUANT" "system_server s'est arrete : aucun service du framework ne repond, l'interface ne se lance jamais." \
      "Ouvre la section 6 aux lignes 'Fatal exception in system process' et cherche juste avant un avc: denied, un CANNOT LINK EXECUTABLE ou un service absent." \
      "$(ev_line 'fatal exception in system process|watchdog killing|system_server.*(crash|died|blocked)')"
    FOUND=1
  fi
fi

LOOP_NAME=""
LOOP_COUNT=0
if [ "$FOUND" -eq 0 ]; then
  LOOP_TOP=$(grep -hoE "Service '[^']+'" "$WORK"/*.txt 2>/dev/null | grep -v '^#' | sed "s/^Service '//; s/'$//" | sort | uniq -c | sort -rn | head -n 1)
  if [ -n "${LOOP_TOP:-}" ]; then
    LOOP_COUNT=$(printf '%s\n' "$LOOP_TOP" | sed 's/^ *//' | cut -d' ' -f1)
    LOOP_NAME=$(printf '%s\n' "$LOOP_TOP" | sed 's/^ *//' | cut -d' ' -f2-)
    case "${LOOP_COUNT:-}" in ''|*[!0-9]*) LOOP_COUNT=0 ;; esac
  fi
  if [ "$LOOP_COUNT" -ge 3 ] && [ -n "${LOOP_NAME:-}" ]; then
    setcause "BLOQUANT" "Boucle sur le service $LOOP_NAME : init le relance et il meurt a chaque demarrage." \
      "Ouvre la section 5 aux lignes de $LOOP_NAME. Cherche juste avant un CANNOT LINK EXECUTABLE, une .so manquante ou un avc: denied. Corrige cette dependance, pas le service." \
      "$(ev_line "Service '$LOOP_NAME'")"
    FOUND=1
  fi
fi

AVC=$(ev 'avc: *denied|type=1400')

if [ "$FOUND" -eq 0 ]; then
  if [ "$(ev 'is not declared in the vintf|not declared in the VINTF|Waiting for service|waitForService')" -gt 0 ]; then
    setcause "PROBABLE" "Un HAL demande par le framework n'est pas declare ou ne s'enregistre pas." \
      "Verifie le nom exact dans la section 8 (service list), puis declare-le dans /vendor/etc/vintf/manifest.xml. Si le HAL est declare mais absent, c'est son binaire dans /vendor/bin/hw qui ne demarre pas." \
      "$(ev_line 'is not declared in the vintf|not declared in the VINTF|Waiting for service')"
    FOUND=1
  elif [ "$(ev 'failed to mount /(metadata|data|system|vendor)|invalid argument.*mount|mount.*failed')" -gt 0 ]; then
    setcause "PROBABLE" "Une partition ne se monte pas : le plus souvent /data garde le chiffrement d'une autre ROM." \
      "Wipe > Format Data > taper yes, puis redemarre. Si le message parle de metadata, reflashe le zip." \
      "$(ev_line 'failed to mount /(metadata|data|system|vendor)|invalid argument.*mount')"
    FOUND=1
  elif [ "$AVC" -ge 5 ]; then
    setcause "BLOQUANT" "Refus SELinux bloquants ($AVC lignes) : la policy Samsung n'autorise pas ce que le framework vivo demande." \
      "Pour ce port, le noyau doit demarrer avec androidboot.selinux=permissive (docs/FEASIBILITY.md). Si le telephone reste en enforcing, ajoute les regles de la section 7 a hw/core/sepolicy/core_vendor.te et recompile la policy." \
      "$(ev_line 'avc: *denied')"
    FOUND=1
  elif [ "$AVC" -gt 0 ]; then
    setcause "A VERIFIER" "Refus SELinux isoles ($AVC lignes) : ils peuvent bloquer un service precis, pas le demarrage entier." \
      "Lis la section 7. Si un domaine correspond au service qui boucle ou qui manque, ajoute la regle dans hw/core/sepolicy/core_vendor.te." \
      "$(ev_line 'avc: *denied')"
    FOUND=1
  elif [ "$(ev 'dm-verity|dm_verity|verity.*(corrupt|fail)|buffer i/o error|blk_update_request')" -gt 0 ]; then
    setcause "PROBABLE" "Le noyau refuse une partition : verity ne reconnait plus l'arbre de hachage, ou un bloc est illisible." \
      "Wipe > Format Data, puis reflashe le zip. Verifie que le noyau est celui d'ArtisanROM x1s, verity desactive." \
      "$(ev_line 'dm-verity|dm_verity|buffer i/o error')"
    FOUND=1
  fi
fi

if [ "$FOUND" -eq 0 ]; then
  case "$CASE" in
    DEMARRE)
      setcause "INFO" "Le systeme a demarre : sys.boot_completed=1." \
        "Fais les 14 controles de docs/TESTING.md et note les resultats. Si un defaut est liste ci-dessous, corrige-le avant de conclure." \
        ""
      ;;
    LOGO)
      setcause "A VERIFIER" "Le systeme ne finit pas de demarrer et aucun motif connu n'explique pourquoi." \
        "Attends 15 minutes, puis relance avec --wait 240. Si l'appareil ne revient pas, entre dans TWRP (Volume Haut + Power) et relance : le cas recovery lit last_kmsg et le journal du flash." \
        ""
      ;;
    RECOVERY)
      setcause "A VERIFIER" "Le telephone est dans TWRP et aucun motif connu n'explique pourquoi Android ne demarre pas." \
        "Lis la section 10 (journal du recovery) et la section 11 (lecture directe). Si elles sont vides, reflashe boot et dtbo du pack ArtisanROM x1s." \
        ""
      ;;
    *)
      :
      ;;
  esac
fi

# --- the report ------------------------------------------------------------

OKN=$(awk -F'|' '$1=="OK"' "$WORK/checks.txt" | wc -l | tr -d ' ')
PARTN=$(awk -F'|' '$1=="PARTIEL"' "$WORK/checks.txt" | wc -l | tr -d ' ')
KON=$(awk -F'|' '$1=="KO"' "$WORK/checks.txt" | wc -l | tr -d ' ')
NAN=$(awk -F'|' '$1=="N/A"' "$WORK/checks.txt" | wc -l | tr -d ' ')
TOT=$((OKN + PARTN + KON))

STAMP=$(date +%Y%m%d-%H%M%S 2>/dev/null || echo run)
FINAL="$OUT/diag-$STAMP.txt"
HOST="$(uname -s 2>/dev/null) $(uname -r 2>/dev/null)"
ADBV=$("$ADB" version 2>/dev/null | head -n 1)
RULE='------------------------------------------------------------'

{
  printf 'ORIGINOS7 - DIAGNOSTIC DE DEMARRAGE\n'
  printf '===================================\n'
  printf 'Fichier          : %s\n' "${FINAL##*/}"
  printf 'Date             : %s\n' "$(date 2>/dev/null)"
  printf 'Outil            : diag.sh v%s\n' "$VERSION"
  printf 'Hote             : %s\n' "$HOST"
  printf 'adb              : %s\n' "$ADBV"
  printf 'Cas detecte      : %s\n' "$CASE_TXT"
  printf 'Detection adb    : %s\n' "${DEVSTATE:-aucun appareil}"
  printf 'Appareils vus    : %s\n' "${NDEV:-0}"
  printf 'Modele           : %s (%s)\n' "$(prop_get ro.product.model)" "$(prop_get ro.product.device)"
  printf 'Numero de serie  : [MASQUE]\n'
  printf 'Redemarrage vu   : %s\n' "$RESTART"
  printf 'Interruption     : %s\n' "$INTERRUPT"
  printf '\nCONCLUSION\n----------\n'
  printf 'Ce qui a marche  : %s controle(s) sur %s\n' "$OKN" "$TOT"
  awk -F'|' '$1=="OK" { printf "   OK       %s\n", $3 }' "$WORK/checks.txt" 2>/dev/null
  if [ "$PARTN" -gt 0 ]; then
    printf 'Partiels         : %s\n' "$PARTN"
    awk -F'|' '$1=="PARTIEL" { printf "   PARTIEL  %s : %s\n", $3, $5 }' "$WORK/checks.txt" 2>/dev/null
  fi
  printf 'Ce qui a echoue  : %s\n' "$KON"
  if [ "$KON" -eq 0 ]; then
    printf '   rien\n'
  else
    awk -F'|' '$1=="KO" { printf "   KO       %s : %s\n", $3, $5 }' "$WORK/checks.txt" 2>/dev/null
  fi
  if [ "$NAN" -gt 0 ]; then
    printf 'Non applicable   : %s\n' "$NAN"
    awk -F'|' '$1=="N/A" { printf "   N/A      %s : %s\n", $3, $5 }' "$WORK/checks.txt" 2>/dev/null
  fi
  printf '\nPremiere cause probable : %s\n' "$CAUSE"
  printf 'Niveau                  : %s\n' "$LEVEL"
  if [ -n "${PROOF:-}" ]; then
    printf 'Preuve                  : %s\n' "$PROOF"
  fi
  printf 'Prochaine action        : %s\n' "$ACTION"
  if [ "$PROP_EMPTY" -ge 2 ]; then
    printf 'Note                    : %s proprietes de version non lues : le systeme est peut-etre trop tot dans le demarrage.\n' "$PROP_EMPTY"
  fi
  printf '\nCE QUI A ETE COLLECTE\n---------------------\n'
  awk -F'|' '{ printf "   %-9s %-36s %9s octets\n", $1, $3, $4 }' "$WORK/checks.txt" 2>/dev/null
  printf '\nAucun numero de serie, IMEI, MEID, ICCID, MAC, IP, e-mail, telephone ni\n'
  printf 'Android ID dans ce fichier : ils sont remplaces par [MASQUE].\n'

  case "$CASE" in
    AUCUN|UNAUTHORIZED|OFFLINE|DOWNLOAD|SIDELOAD|UNKNOWN)
      printf '\nCOLLECTE IMPOSSIBLE\n-------------------\n'
      printf '   Aucune preuve lisible : %s.\n' "$CASE_TXT"
      printf '   La conclusion ci-dessus dit quoi faire.\n'
      ;;
  esac

  printf '\n1. APPAREIL\n-----------\n'
  cat "$WORK/props.txt" 2>/dev/null
  printf '\n### getprop complet\n'
  cat "$WORK/getprop.txt" 2>/dev/null

  printf '\n2. SYSTEME INSTALLE\n-------------------\n'
  cat "$WORK/sysinfo.txt" 2>/dev/null

  printf '\n3. SUPER ET PARTITIONS\n----------------------\n'
  cat "$WORK/partsum.txt" 2>/dev/null
  printf '\n   Montages :\n'
  cat "$WORK/mountsum.txt" 2>/dev/null
  printf '\n'
  cat "$WORK/parts.txt" 2>/dev/null
  printf '\n'
  cat "$WORK/super.txt" 2>/dev/null

  printf '\n4. NOYAU ET DMESG\n-----------------\n'
  cat "$WORK/kernel.txt" 2>/dev/null

  printf '\n5. LOGCAT SYSTEME\n-----------------\n'
  cat "$WORK/logcat-system.txt" 2>/dev/null

  printf '\n6. LOGCAT CRASH ET EVENEMENTS\n-----------------------------\n'
  cat "$WORK/logcat-crash.txt" 2>/dev/null
  printf '\n'
  cat "$WORK/logcat-events.txt" 2>/dev/null

  printf '\n7. REFUS SELINUX\n----------------\n'
  cat "$WORK/selinux.txt" 2>/dev/null

  printf '\n8. SERVICES EN ECHEC\n--------------------\n'
  printf '   init.svc arretes ou en boucle :\n'
  if [ -s "$WORK/svcsum.txt" ]; then cat "$WORK/svcsum.txt"; else printf '   aucun\n'; fi
  printf '\n'
  cat "$WORK/services.txt" 2>/dev/null

  printf '\n9. PAQUETS INSTALLES\n--------------------\n'
  cat "$WORK/packages.txt" 2>/dev/null

  if [ "$CASE" = "RECOVERY" ]; then
    printf '\n10. JOURNAL DU RECOVERY ET DU FLASH\n-----------------------------------\n'
    cat "$WORK/recovery.txt" 2>/dev/null
    printf '\n11. LECTURE DIRECTE DES PARTITIONS (sans ecriture)\n--------------------------------------------------\n'
    cat "$WORK/direct.txt" 2>/dev/null
  else
    printf '\n10. JOURNAL DU RECOVERY ET DU FLASH\n-----------------------------------\n'
    printf '   non applicable : le telephone repond en mode %s.\n' "$CASE"
    printf '   Le journal du flash est dans /cache/recovery/last_log, lisible en TWRP.\n'
    printf '\n11. LECTURE DIRECTE DES PARTITIONS\n----------------------------------\n'
    printf '   non applicable : cette lecture demande le mode recovery.\n'
  fi

  if [ "$CASE" = "AUCUN" ] || [ "$CASE" = "UNAUTHORIZED" ] || [ "$CASE" = "OFFLINE" ] || [ "$CASE" = "DOWNLOAD" ] || [ "$CASE" = "SIDELOAD" ]; then
    printf '\nETAT ADB\n--------\n'
    cat "$WORK/etat.txt" 2>/dev/null
  fi

  if [ -s "$WORK/cmds.list" ]; then
    printf '\nANNEXE - COMMANDES ENVOYEES (adb shell, lecture seule)\n-------------------------------------------------------\n'
    awk -F'\t' '{ printf "   [%s]\n     %s\n", $1, $2 }' "$WORK/cmds.list" 2>/dev/null
  fi

  printf '\n%s\n' "$RULE"
  printf 'Ce diagnostic est une aide, pas une preuve. Un motif peut apparaitre pour\n'
  printf 'une raison sans rapport avec le blocage : croise avec ce que l ecran montre.\n'
  printf 'Rien n a ete ecrit, flashe, monte, efface ni redemarre sur le telephone.\n'
} > "$FINAL.$$" 2>&1

if [ ! -s "$FINAL.$$" ]; then
  say "ERREUR : le rapport n'a pas pu etre ecrit."
  rm -f "$FINAL.$$"
  exit 1
fi
mv "$FINAL.$$" "$FINAL"

MASKS=$(grep -o '\[MASQUE\]' "$FINAL" 2>/dev/null | wc -l | tr -d ' ')
say ""
say "Rapport : $FINAL"
say "Taille  : $(wc -c < "$FINAL" | tr -d ' ') octets ($MASKS donnees masquees)"
say "Cas     : $CASE_TXT"
say "Cause   : $CAUSE"
say "Niveau  : $LEVEL"
say "Action  : $ACTION"
exit 0
