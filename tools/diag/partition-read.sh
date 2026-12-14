#!/bin/sh
# partition-read.sh - read the phone's partitions from TWRP, without writing.
#
# Usage (phone in TWRP, cable connected):
#   sh partition-read.sh
#   sh partition-read.sh --serial R58M1234
#   sh partition-read.sh --adb adb --out /tmp/partitions.txt
#
# It reads with 'dd if=...' to the PC only: no 'dd of=', no mount, no mkfs, no
# reboot, no push. It shows the boot and vbmeta headers, searches the boot
# ramdisk for init and androidboot strings, checks the liblp geometry of super,
# and reads the persistent journal (last_kmsg, pstore, /cache/recovery).
#
# diag.sh calls this in the recovery case and adds the text to the report.
# The output goes through diag.sh's redaction; when run alone it is raw.

set -u

ADB="${ADB:-adb}"
SERIAL="${ANDROID_SERIAL:-}"
OUT=""
TMO=45

say() { printf '%s\n' "$*"; }

while [ $# -gt 0 ]; do
  case "$1" in
    -h|--help) sed -n '2,16p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    --adb) ADB="${2:-adb}"; shift 2 ;;
    --serial) SERIAL="${2:-}"; shift 2 ;;
    --out) OUT="${2:-}"; shift 2 ;;
    *) say "Option inconnue : $1"; exit 2 ;;
  esac
done

if ! command -v "$ADB" >/dev/null 2>&1; then
  say "ERREUR : adb est introuvable."
  exit 2
fi

if command -v timeout >/dev/null 2>&1; then TMO_BIN=timeout
elif command -v gtimeout >/dev/null 2>&1; then TMO_BIN=gtimeout
else TMO_BIN=""; fi

r() {
  if [ -n "$TMO_BIN" ]; then
    if [ -n "$SERIAL" ]; then "$TMO_BIN" "$TMO" "$ADB" -s "$SERIAL" shell "$1" 2>&1
    else "$TMO_BIN" "$TMO" "$ADB" shell "$1" 2>&1; fi
  else
    if [ -n "$SERIAL" ]; then "$ADB" -s "$SERIAL" shell "$1" 2>&1
    else "$ADB" shell "$1" 2>&1; fi
  fi
}

emit() {
  if [ -n "$OUT" ]; then
    { printf '%s\n' "$*"; } >> "$OUT"
  else
    say "$*"
  fi
}

head_hex() {
  r "dd if=/dev/block/by-name/$1 bs=16 count=1 2>/dev/null | od -An -tx1 | tr -s \" \""
}

header() {
  emit ""
  emit "$1"
  emit "------------------------------------------------------------"
}

emit "ORIGINOS7 - LECTURE DIRECTE DES PARTITIONS (mode recovery)"
emit "=========================================================="
emit "Aucune ecriture : chaque lecture va vers le PC. Pas de 'dd of=', pas de"
emit "montage, pas de redemarrage."
emit ""

header "1. IDENTITE DU RECOVERY"
r 'uname -a'
r 'echo "cmdline: $(cat /proc/cmdline 2>/dev/null)"'
r 'for p in ro.twrp.version ro.twrp.boot ro.boot.mode ro.boot.verifiedbootstate ro.boot.selinux ro.boot.hardware ro.product.model ro.product.device; do echo "$p=$(getprop $p)"; done'

header "2. TABLE ET TAILLES (lues, rien de modifie)"
r 'for p in boot dtbo vbmeta super system vendor product odm metadata userdata persist; do b=$(readlink -f /dev/block/by-name/$p 2>/dev/null || readlink /dev/block/by-name/$p 2>/dev/null); n=${b##*/}; s=$(cat /sys/class/block/$n/size 2>/dev/null); echo "part|$p|${b:-absent}|${s:-0}"; done; echo "--- /proc/partitions"; cat /proc/partitions 2>&1 | head -n 80; echo "--- mapper"; ls -l /dev/block/mapper 2>&1 | head -n 30'

header "3. BOOT : EN-TETE ET CONTENU DU RAMDISK"
r 'echo "magie (hex) : $(dd if=/dev/block/by-name/boot bs=16 count=1 2>/dev/null | od -An -tx1 | tr -s " ")"; echo "magie (texte) : $(dd if=/dev/block/by-name/boot bs=16 count=1 2>/dev/null | od -An -c | tr -s " ")"; echo "taille partition : $(cat /sys/class/block/$(basename $(readlink -f /dev/block/by-name/boot))/size 2>/dev/null) secteurs"'
r 'if command -v strings >/dev/null 2>&1; then S=strings; else S=cat; fi; dd if=/dev/block/by-name/boot bs=65536 count=64 2>/dev/null | $S | grep -aE "androidboot\.|init\.rc|import /init\.|fstab|selinux|verity|magisk|originos" | head -n 120'

header "4. DTBO : EN-TETE"
r 'echo "magie (hex) : $(dd if=/dev/block/by-name/dtbo bs=16 count=1 2>/dev/null | od -An -tx1 | tr -s " ")"; echo "attendu     : d7 b7 ab 1e"; echo "taille      : $(cat /sys/class/block/$(basename $(readlink -f /dev/block/by-name/dtbo))/size 2>/dev/null) secteurs"'

header "5. VBMETA : EN-TETE ET DRAPEAUX"
r 'echo "magie (texte) : $(dd if=/dev/block/by-name/vbmeta bs=16 count=1 2>/dev/null | od -An -c | tr -s " ")"; echo "attendu       : A V B 0"; echo "premiers 256 octets :"; dd if=/dev/block/by-name/vbmeta bs=256 count=1 2>/dev/null | od -An -tx1 | head -n 16; echo "taille partition : $(cat /sys/class/block/$(basename $(readlink -f /dev/block/by-name/vbmeta))/size 2>/dev/null) secteurs"'

header "6. SUPER : GEOMETRIE LIBLP (offset 4096)"
r 'echo "magie attendue : gDla (0x616c4467)"; echo "octets a 4096 :"; dd if=/dev/block/by-name/super bs=4096 skip=1 count=1 2>/dev/null | od -An -c | head -n 8; echo "--- lpdump"; if command -v lpdump >/dev/null 2>&1; then lpdump /dev/block/by-name/super 2>&1 | head -n 80; else echo "lpdump absent dans ce recovery"; fi; echo "--- systemes de fichiers montes sous /system, /vendor, /product"; grep -E " /(system|vendor|product|system_ext|odm|metadata) " /proc/mounts 2>&1'

header "7. INIT : ARBRE DU RECOVERY (pas celui de la ROM)"
r 'echo "Arbre du recovery. Les fichiers de la ROM sont dans le ramdisk de boot,"; echo "compresse : la recherche de la section 3 les trouve par motif."; ls -l /system/etc/init/hw /system/etc/init /vendor/etc/init 2>&1 | head -n 60'

header "8. JOURNAL PERSISTANT (lu tel quel)"
r 'for f in /proc/last_kmsg /sys/fs/pstore/console-ramoops-0 /sys/fs/pstore/console-ramoops /sys/fs/pstore/dmesg-ramoops-0; do echo "### $f"; cat "$f" 2>&1 | tail -c 200000; done'
r 'for f in /tmp/recovery.log /cache/recovery/last_log /cache/recovery/last_install; do echo "### $f"; cat "$f" 2>&1 | tail -c 400000; done'
r 'echo "### /cache/recovery"; ls -l /cache/recovery 2>&1; echo "### /persist"; ls -l /persist 2>&1 | head -n 40; echo "### /sdcard/OriginOS7-backup"; ls -l /sdcard/OriginOS7-backup 2>&1'

header "9. DMESG DU RECOVERY (fin du tampon)"
r 'dmesg 2>&1 | tail -c 400000'

emit ""
emit "Fin de la lecture directe."
emit "Cette section dit ce que contiennent les partitions, pas si le systeme demarre."
