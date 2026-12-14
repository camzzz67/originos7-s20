#!/bin/sh
# selftest.sh - test the diag tools without a phone.
#
# Builds a fake adb and seven fake phones in a temporary directory, runs the
# real diag.sh against each one (booted, two logo, two recovery, unauthorized,
# no device), checks the report, the conclusion, the redaction, and that no
# command sent to the phone can write. Checks --dry-run too.
#
#   sh selftest.sh
#   KEEP=1 sh selftest.sh     keep the working folder
#
# Exit code 0 means every check passed.

set -u

HERE=$(CDPATH= cd -- "$(dirname -- "$0")" 2>/dev/null && pwd) || HERE="."
TMP=$(mktemp -d 2>/dev/null || echo "/tmp/diag-selftest-$$")
mkdir -p "$TMP" || exit 1
FAIL=0
PASS=0
if [ "${KEEP:-}" = "1" ]; then
  printf 'Dossier de travail garde : %s\n' "$TMP"
else
  trap 'rm -rf "$TMP"' 0 1 2 15
fi

pass() { PASS=$((PASS + 1)); printf 'OK   %s\n' "$1"; }
fail() { FAIL=$((FAIL + 1)); printf 'FAIL %s\n' "$1"; }

has() {
  if [ -f "$1" ] && grep -q -F -- "$2" "$1" 2>/dev/null; then pass "$3"; else fail "$3"; fi
}
has_not() {
  if [ -f "$1" ] && grep -q -F -- "$2" "$1" 2>/dev/null; then fail "$3"; else pass "$3"; fi
}
has_re() {
  if [ -f "$1" ] && grep -q -E -- "$2" "$1" 2>/dev/null; then pass "$3"; else fail "$3"; fi
}

FX="$TMP/fx"
FAKE_LOG="$TMP/adb.log"
mkdir -p "$FX" "$TMP/bin"
: > "$FAKE_LOG"

# --- fake adb --------------------------------------------------------------

cat > "$TMP/bin/adb" <<'FAKEADB'
#!/bin/sh
F="${FAKE_FIX:?}"
[ -n "${FAKE_LOG:-}" ] && printf '%s\n' "$*" >> "$FAKE_LOG"
if [ "${1:-}" = "-s" ]; then shift 2; fi
cmd="${1:-}"
[ $# -gt 0 ] && shift
case "$cmd" in
  version) echo "Android Debug Bridge version 1.0.41 (faux)" ;;
  devices) echo "List of devices attached"; cat "$F/devices" 2>/dev/null ;;
  get-state) awk 'NF {print $2; exit}' "$F/devices" 2>/dev/null ;;
  shell)
    c="$*"
    case "$c" in
      *getenforce*) cat "$F/selinux.txt" 2>/dev/null ;;
      *"pm list packages"*) cat "$F/packages.txt" 2>/dev/null ;;
      *"logcat -d -b system"*) cat "$F/logcat-system.txt" 2>/dev/null ;;
      *"logcat -d -b crash"*) cat "$F/logcat-crash.txt" 2>/dev/null ;;
      *"logcat -d -b events"*) cat "$F/logcat-events.txt" 2>/dev/null ;;
      *"for p in boot dtbo"*) cat "$F/parts.txt" 2>/dev/null ;;
      *"for p in sys.boot_completed"*) cat "$F/props.txt" 2>/dev/null ;;
      *"getprop ro.twrp.boot"*) cat "$F/twrp" 2>/dev/null ;;
      *"getprop ro.boot.mode"*) cat "$F/bootmode" 2>/dev/null ;;
      *"getprop sys.boot_completed"*) cat "$F/boot_complete" 2>/dev/null ;;
      *"init.svc"*) cat "$F/services.txt" 2>/dev/null ;;
      *"last_kmsg"*) cat "$F/kernel.txt" 2>/dev/null ;;
      *"logcat -b kernel"*) cat "$F/kernel.txt" 2>/dev/null ;;
      *"logcat -b all"*) cat "$F/logcat-all.txt" 2>/dev/null ;;
      *"dd if="*) cat "$F/direct.txt" 2>/dev/null ;;
      *"od -An"*) cat "$F/direct.txt" 2>/dev/null ;;
      *"recovery.log"*) cat "$F/recovery.txt" 2>/dev/null ;;
      *"uname"*) cat "$F/uname.txt" 2>/dev/null ;;
      *"cat /proc/partitions"*) cat "$F/parts-raw.txt" 2>/dev/null ;;
      *"getprop"*) cat "$F/getprop.txt" 2>/dev/null ;;
      *"dmesg"*) cat "$F/dmesg.txt" 2>/dev/null ;;
      *) : ;;
    esac
    ;;
  *) : ;;
esac
exit 0
FAKEADB
chmod +x "$TMP/bin/adb" || exit 1

# --- fixtures --------------------------------------------------------------

GETPROP='[ro.product.model]: [SM-G980F]
[ro.product.device]: [x1s]
[ro.build.version.release]: [14]
[ro.build.fingerprint]: [samsung/x1sxx/x1s:13/TP1A.220624.014/xx:user/release-keys]
[ro.serialno]: [R58M1234ABCD]
[ro.boot.serialno]: [R58M1234ABCD]
[gsm.sim.imei]: [356789012345678]
[persist.radio.mac]: [aa:bb:cc:dd:ee:ff]
[owner.email]: [owner.s20@example.com]
[net.hostname]: [s20-192.168.1.23]
[android_id]: [a1b2c3d4e5f60718]
[debug.phone]: [+33612345678]
[persist.wifi.password]: [motdepasse123]'

PARTS='part|boot|/dev/block/sda11|131072
part|dtbo|/dev/block/sda12|16384
part|vbmeta|/dev/block/sda13|16384
part|super|/dev/block/sda14|18423808
part|system|absent|0
part|vendor|absent|0
part|product|absent|0
part|odm|absent|0
part|metadata|/dev/block/sda15|65536
part|userdata|/dev/block/sda16|234375000
part|persist|/dev/block/sda17|65536
mount|system|/dev/block/dm-0 / ext4 ro 0 0
mount|vendor|/dev/block/dm-1 / ext4 ro 0 0
mount|product|non monte
mount|system_ext|non monte
mount|odm|/dev/block/dm-2 / ext4 ro 0 0
mount|metadata|non monte
mount|data|/dev/block/dm-3 / ext4 rw 0 0
--- /proc/partitions
8 0 234375000 sda
8 1 131072 sda1
--- /proc/mounts
/dev/block/dm-0 / ext4 ro 0 0
--- df
Filesystem 1K-blocks Used Available Use% Mounted on'

SUPER='### by-name/super
lrwxrwxrwx 1 root root 16 super -> /dev/block/sda14
### mapper
brw------- 1 root root 254, 0 system
### lpdump
Metadata version: 10.0
Partition table:
  0 system
  1 vendor
### geometrie liblp (offset 4096)
   g   D   l   a'

PACKAGES='### paquets
package:/system/app/Settings/Settings.apk=com.android.settings
package:/system/priv-app/SystemUI/SystemUI.apk=com.android.systemui
### total
      142'

SERVICES_OK='### init.svc arretes ou en boucle
[init.svc.adbd]: [running]
### sorties anormales
### service list
Found 180 services:
 0	phone: [com.android.internal.telephony.ITelephony]
### dumpsys -l
SurfaceFlinger: [android.ui.ISurfaceComposer]'

SELINUX_OK='getenforce=Enforcing
enforce=1
### refus dans le tampon kernel
### refus dans tous les tampons
### refus dans dmesg'

UNAME='Linux localhost 5.4.0 #1 SMP PREEMPT Fri Nov 1 00:00:00 UTC 2026'

# mkfx <nom> <boot_completed> <twrp> <bootmode>
mkfx() {
  d="$FX/$1"
  mkdir -p "$d"
  printf 'FAKE1\tdevice\n' > "$d/devices"
  printf '%s\n' "$4" > "$d/bootmode"
  printf '%s\n' "$2" > "$d/boot_complete"
  printf '%s\n' "$3" > "$d/twrp"
  {
    printf 'sys.boot_completed=%s\n' "$2"
    cat <<EOF
ro.product.model=SM-G980F
ro.product.device=x1s
ro.product.name=x1sxx
ro.build.version.release=14
ro.build.version.sdk=34
ro.build.display.id=OriginOS7-S20
ro.build.fingerprint=samsung/x1sxx/x1s:13/TP1A.220624.014/xx:user/release-keys
ro.build.type=userdebug
ro.vendor.build.fingerprint=vivo/x1s/vendor:14/xx:user/release-keys
ro.vendor.build.version.sdk=33
ro.vendor.api_level=7
ro.vndk.version=33
ro.boot.verifiedbootstate=orange
ro.boot.flash.locked=0
ro.boot.selinux=permissive
ro.boot.mode=$4
ro.twrp.boot=$3
ro.twrp.version=
EOF
  } > "$d/props.txt"
  printf '%s\n' "$GETPROP" > "$d/getprop.txt"
  printf '%s\n' "$PARTS" > "$d/parts.txt"
  printf '%s\n' "$SUPER" > "$d/super.txt"
  printf '%s\n' "$UNAME" > "$d/uname.txt"
  printf '%s\n' "$SELINUX_OK" > "$d/selinux.txt"
  printf '%s\n' "$SERVICES_OK" > "$d/services.txt"
  printf '%s\n' "$PACKAGES" > "$d/packages.txt"
  : > "$d/logcat-crash.txt"
  : > "$d/logcat-events.txt"
  : > "$d/logcat-all.txt"
  : > "$d/recovery.txt"
  printf 'Linux localhost 5.4.0\n' > "$d/dmesg.txt"
  printf 'ORIGINOS7 - LECTURE DIRECTE DES PARTITIONS (mode recovery)\n3. BOOT\nmagie (texte) : A N D R O I D !\n6. SUPER\nmagie : g D l a\n5. VBMETA\nmagie : A V B 0\n' > "$d/direct.txt"
}

# 1. booted, normal
mkfx booted 1 0 normal
printf '05-01 10:00:00.000  1000  1000 I ActivityManager: Start proc 1234:com.android.systemui/u0a12\n05-01 10:00:01.000  1000  1000 I PackageManager: Package com.android.settings installed\n05-01 10:00:02.000  1000  1000 E Diag: contact owner.s20@example.com from 192.168.1.23 tel +33612345678 mac aa:bb:cc:dd:ee:ff imei 356789012345678\n' > "$FX/booted/logcat-system.txt"
printf '[    0.000000] Booting Linux on physical CPU 0x0\n[    1.200000] init: init first stage started\n' > "$FX/booted/kernel.txt"

# 2. stuck on the logo, AVB refused
mkfx logo-avb '' 0 normal
printf 'E/avb: verification failed\n' > "$FX/logo-avb/logcat-crash.txt"
printf '[    0.000000] Booting Linux on physical CPU 0x0\n[    1.000000] avb_slot_verify: Error verifying vbmeta image: OK_NOT_SIGNED\n[    1.001000] Booting failed\n' > "$FX/logo-avb/kernel.txt"

# 3. stuck on the logo, one service dies in a loop
mkfx logo-loop '' 0 normal
{
  printf "init: Service 'vendor.vivo.hwservicemanager' (pid 501) exited with status 1\n"
  printf "init: Service 'vendor.vivo.hwservicemanager' (pid 512) exited with status 1\n"
  printf "init: Service 'vendor.vivo.hwservicemanager' (pid 520) exited with status 1\n"
  printf "init: Service 'vendor.vivo.hwservicemanager' (pid 531) exited with status 1\n"
} > "$FX/logo-loop/logcat-system.txt"
printf '### init.svc arretes ou en boucle\n[init.svc.vendor.vivo.hwservicemanager]: [restarting]\n### sorties anormales\n### service list\nFound 40 services:\n### dumpsys -l\n' > "$FX/logo-loop/services.txt"

# 4. recovery, the flash failed
mkfx recovery-flash '' 1 recovery
printf "Installing zip file '/sdcard/OriginOS7-S20.zip'\nE3004: This package is for device: x1s; this device is beyond1.\nError installing zip file\n" > "$FX/recovery-flash/recovery.txt"
printf '[    0.000000] Booting Linux on physical CPU 0x0\n[    1.000000] init: init first stage started\n' > "$FX/recovery-flash/kernel.txt"

# 5. recovery, AVB refused, partitions readable
mkfx recovery-avb '' 1 recovery
printf "Installing zip file '/sdcard/OriginOS7-S20.zip'\nDone\n" > "$FX/recovery-avb/recovery.txt"
printf '[    1.000000] avb_slot_verify: Error verifying vbmeta image: OK_NOT_SIGNED\n' > "$FX/recovery-avb/kernel.txt"

# 6. unauthorized
mkfx unauthorized '' 0 normal
printf 'FAKE1\tunauthorized\n' > "$FX/unauthorized/devices"

# 7. no device
mkfx nodevice '' 0 normal
: > "$FX/nodevice/devices"

# --- syntax ----------------------------------------------------------------

if sh -n "$HERE/diag.sh" 2>/dev/null; then pass 'diag.sh : syntaxe'; else fail 'diag.sh : syntaxe'; fi
if sh -n "$HERE/partition-read.sh" 2>/dev/null; then pass 'partition-read.sh : syntaxe'; else fail 'partition-read.sh : syntaxe'; fi

# --- run -------------------------------------------------------------------

run_diag() {
  name=$1
  shift
  out="$TMP/out-$name"
  : > "$FAKE_LOG"
  FAKE_FIX="$FX/$name" ADB="$TMP/bin/adb" FAKE_LOG="$FAKE_LOG" \
    sh "$HERE/diag.sh" --wait 4 --out "$out" "$@" > "$TMP/log-$name.txt" 2>&1
  echo $? > "$TMP/code-$name.txt"
  REPORT=$(ls "$out"/diag-*.txt 2>/dev/null | head -n 1)
}

# --- case 1: booted --------------------------------------------------------

run_diag booted
code=$(cat "$TMP/code-booted.txt")
[ "$code" = "0" ] && pass 'demarre : code 0' || fail 'demarre : code 0'

if [ -n "${REPORT:-}" ] && [ -f "$REPORT" ]; then pass 'demarre : rapport ecrit'; else fail 'demarre : rapport ecrit'; fi
N=$(ls "$TMP/out-booted" 2>/dev/null | wc -l | tr -d ' ')
if [ "$N" = "1" ]; then pass 'demarre : un seul fichier'; else fail "demarre : un seul fichier ($N)"; fi

has "$REPORT" 'TELEPHONE DEMARRE' 'demarre : cas nomme'
has "$REPORT" 'CONCLUSION' 'demarre : conclusion en tete'
has "$REPORT" 'Ce qui a marche' 'demarre : ce qui a marche'
has "$REPORT" 'Ce qui a echoue' 'demarre : ce qui a echoue'
has "$REPORT" 'Premiere cause probable' 'demarre : cause probable'
has "$REPORT" 'Prochaine action' 'demarre : prochaine action'
has "$REPORT" 'Le systeme a demarre' 'demarre : verdict de succes'
has_re "$REPORT" 'Vendor SDK +: 33' 'demarre : niveau du vendor'
has_re "$REPORT" 'Vendor API level +: 7' 'demarre : niveau VINTF'
has "$REPORT" '9432989696' 'demarre : taille de super'
has "$REPORT" 'com.android.settings' 'demarre : paquets'
has "$REPORT" '9. PAQUETS INSTALLES' 'demarre : section paquets'

# redaction
has "$REPORT" '[MASQUE]' 'masquage : marque presente'
has_not "$REPORT" 'R58M1234ABCD' 'masquage : numero de serie absent'
has_not "$REPORT" '356789012345678' 'masquage : IMEI absent'
has_not "$REPORT" 'owner.s20@example.com' 'masquage : e-mail absent'
has_not "$REPORT" 'aa:bb:cc:dd:ee:ff' 'masquage : MAC absente'
has_not "$REPORT" '192.168.1.23' 'masquage : adresse IP absente'
has_not "$REPORT" '+33612345678' 'masquage : telephone absent'
has_not "$REPORT" 'a1b2c3d4e5f60718' 'masquage : Android ID absent'
has_not "$REPORT" 'motdepasse123' 'masquage : mot de passe absent'

# --- case 2: stuck on the logo, AVB ---------------------------------------

run_diag logo-avb
has "$REPORT" 'BLOQUE SUR LE LOGO' 'logo AVB : cas nomme'
has "$REPORT" 'Verification AVB refusee' 'logo AVB : cause'
has "$REPORT" 'vbmeta' 'logo AVB : action vbmeta'
has "$REPORT" '6. LOGCAT CRASH' 'logo AVB : tampon crash collecte'
has "$REPORT" 'OK_NOT_SIGNED' 'logo AVB : preuve montree'

# --- case 3: stuck on the logo, service loop ------------------------------

run_diag logo-loop
has "$REPORT" 'BLOQUE SUR LE LOGO' 'logo boucle : cas nomme'
has "$REPORT" 'Boucle sur le service vendor.vivo.hwservicemanager' 'logo boucle : service nomme'
has "$REPORT" 'restarting' 'logo boucle : init.svc lu'

# --- case 4: recovery, flash failed ---------------------------------------

run_diag recovery-flash
has "$REPORT" 'EN RECOVERY' 'recovery flash : cas nomme'
has "$REPORT" 'Le flash a echoue' 'recovery flash : cause'
has "$REPORT" 'E3004' 'recovery flash : journal du recovery'
has "$REPORT" '10. JOURNAL DU RECOVERY' 'recovery flash : section 10'
has "$REPORT" '11. LECTURE DIRECTE DES PARTITIONS' 'recovery flash : section 11'

# --- case 5: recovery, AVB, direct partition read -------------------------

run_diag recovery-avb
has "$REPORT" 'Verification AVB refusee' 'recovery AVB : cause'
has "$REPORT" 'g D l a' 'recovery AVB : geometrie liblp lue'
has "$REPORT" 'A N D R O I D !' 'recovery AVB : en-tete de boot lu'
has "$REPORT" 'A V B 0' 'recovery AVB : en-tete de vbmeta lu'
has "$REPORT" 'Non applicable' 'recovery AVB : journaux absents marques non applicables'
has_not "$REPORT" 'R58M1234ABCD' 'recovery AVB : numero de serie absent'
has_not "$REPORT" 'owner.s20@example.com' 'recovery AVB : e-mail absent'
has_not "$REPORT" '356789012345678' 'recovery AVB : IMEI absent'

# --- case 6: unauthorized --------------------------------------------------

run_diag unauthorized
has "$REPORT" 'DEBOGAGE USB NON AUTORISE' 'non autorise : cas nomme'
has "$REPORT" "Le debogage USB n'est pas autorise" 'non autorise : cause'
has "$REPORT" 'COLLECTE IMPOSSIBLE' 'non autorise : collecte expliquee'

# --- case 7: no device -----------------------------------------------------

run_diag nodevice
has "$REPORT" 'AUCUN APPAREIL' 'aucun appareil : cas nomme'
has "$REPORT" 'Le telephone ne repond pas a adb' 'aucun appareil : cause'
has "$REPORT" 'adb kill-server' 'aucun appareil : action'
has "$REPORT" 'ETAT ADB' 'aucun appareil : etat joint'

# --- nothing can write on the phone ---------------------------------------

if grep -qE '(^| )(push|reboot|mkfs|wipe|format)( |$)' "$FAKE_LOG"; then
  fail 'aucune commande de telephone n ecrit (push, reboot, mkfs, wipe, format)'
else
  pass 'aucune commande de telephone n ecrit (push, reboot, mkfs, wipe, format)'
fi
if grep -qE 'dd [^|]*of=' "$FAKE_LOG"; then fail 'aucun dd of='; else pass 'aucun dd of='; fi
if grep -qE 'logcat (-c|--clear)' "$FAKE_LOG"; then fail 'aucun logcat -c'; else pass 'aucun logcat -c'; fi
if grep -qE '(^| )rm (|-)' "$FAKE_LOG"; then fail 'aucun rm'; else pass 'aucun rm'; fi
if grep -qE '(^| )mkdir ' "$FAKE_LOG"; then fail 'aucun mkdir'; else pass 'aucun mkdir'; fi
BAD=$(grep -vE '^(version|devices|get-state|shell )' "$FAKE_LOG" 2>/dev/null | grep -v '^$')
if [ -z "$BAD" ]; then pass 'toutes les commandes sont en lecture (shell, devices, get-state)'; else fail 'toutes les commandes sont en lecture'; fi

# --- dry run ---------------------------------------------------------------

rm -rf "$TMP/out-dry"
: > "$FAKE_LOG"
FAKE_FIX="$FX/booted" ADB="/nonexistent/adb" FAKE_LOG="$FAKE_LOG" \
  sh "$HERE/diag.sh" --dry-run --out "$TMP/out-dry" > "$TMP/dry.txt" 2>&1
has "$TMP/dry.txt" 'MODE --dry-run' 'dry-run : titre'
has "$TMP/dry.txt" 'CAS 1 - TELEPHONE DEMARRE' 'dry-run : cas 1'
has "$TMP/dry.txt" 'CAS 2 - BLOQUE SUR LE LOGO' 'dry-run : cas 2'
has "$TMP/dry.txt" 'CAS 3 - EN RECOVERY' 'dry-run : cas 3'
has "$TMP/dry.txt" 'adb shell' 'dry-run : commandes montrees'
has "$TMP/dry.txt" 'dd if=/dev/block/by-name/vbmeta' 'dry-run : lecture directe montree'
has "$TMP/dry.txt" 'MASQUE' 'dry-run : masquage annonce'
if [ -s "$FAKE_LOG" ]; then fail 'dry-run : aucun appel adb'; else pass 'dry-run : aucun appel adb'; fi
if [ -d "$TMP/out-dry" ]; then fail 'dry-run : aucun fichier ecrit'; else pass 'dry-run : aucun fichier ecrit'; fi

# --- summary ---------------------------------------------------------------

printf '\n%s reussites, %s echecs\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ] || exit 1
exit 0
