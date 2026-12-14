#!/bin/sh
# selftest.sh - test the pc-test tools without a phone.
#
# Builds a fake adb and fake phones in a temporary directory, runs the real
# test-boot.sh and flash-pc.sh against prepared scenarios, runs analyze.sh and
# analyze.ps1, and checks every verdict and every refusal. No phone, no network.
#
#   ./selftest.sh
#   PWSH=/path/to/pwsh ./selftest.sh    compare with analyze.ps1 as well
#   KEEP=1 ./selftest.sh                keep the working folder
#
# Exit code 0 means every check passed.

set -u

HERE=$(CDPATH= cd -- "$(dirname -- "$0")" 2>/dev/null && pwd) || HERE="."
TMP=$(mktemp -d 2>/dev/null || echo "/tmp/pc-selftest-$$")
mkdir -p "$TMP" || exit 1
PWSH_BIN="${PWSH:-pwsh}"
FAIL=0
PASS=0
if [ "${KEEP:-}" = "1" ]; then
  printf 'Dossier de travail garde : %s\n' "$TMP"
else
  trap 'rm -rf "$TMP"' 0 1 2 15
fi

pass() { PASS=$((PASS + 1)); printf 'OK   %s\n' "$1"; }
fail() { FAIL=$((FAIL + 1)); printf 'FAIL %s\n' "$1"; }

# has <fichier> <texte> <libelle>
has() {
  if [ -f "$1" ] && grep -q -F -- "$2" "$1" 2>/dev/null; then pass "$3"; else fail "$3"; fi
}

# has_not <fichier> <texte> <libelle>
has_not() {
  if [ -f "$1" ] && grep -q -F -- "$2" "$1" 2>/dev/null; then fail "$3"; else pass "$3"; fi
}

# --- fake adb --------------------------------------------------------------

mkdir -p "$TMP/bin"
cat > "$TMP/bin/adb" <<'FAKEADB'
#!/bin/sh
# Fake adb for selftest.sh. Reads canned answers from $FAKE_FIX.
F="${FAKE_FIX:?}"
if [ "${1:-}" = "-s" ]; then shift 2; fi
cmd="${1:-}"
[ $# -gt 0 ] && shift
case "$cmd" in
  version) echo "Android Debug Bridge version 1.0.41 (faux)" ;;
  devices)
    echo "List of devices attached"
    [ -f "$F/devices" ] && cat "$F/devices"
    ;;
  get-state)
    st=$(awk 'NF {print $2; exit}' "$F/devices" 2>/dev/null)
    echo "${st:-device}"
    ;;
  reboot)
    touch "$F/rebooted" 2>/dev/null
    if [ -f "$F/boot_after_reboot" ]; then
      printf '0\n' > "$F/twrp_boot"
      printf 'normal\n' > "$F/boot_mode"
      printf 'FAKE1\tdevice\n' > "$F/devices"
    fi
    ;;
  pull)
    src="${1:-}"
    dst="${2:-.}"
    base=$(basename "$src")
    if [ -e "$F/pull/$base" ]; then
      mkdir -p "$dst"
      cp -r "$F/pull/$base" "$dst/" 2>/dev/null
      echo "1 file pulled"
    else
      echo "0 files pulled"
    fi
    ;;
  push)
    [ "${1:-}" = "-p" ] && shift
    src="${1:-}"
    dst="${2:-}"
    base=$(basename "$src")
    mkdir -p "$F$dst"
    if [ -f "$src" ]; then cp "$src" "$F$dst$base" 2>/dev/null; fi
    if [ -f "$F/push_truncate" ] && [ -f "$F$dst$base" ]; then
      half=$(( $(wc -c < "$F$dst$base") / 2 ))
      head -c "$half" "$F$dst$base" > "$F$dst$base.tmp" && mv "$F$dst$base.tmp" "$F$dst$base"
    fi
    echo "[ 50%] $dst$base"
    echo "$(wc -c < "$F$dst$base" 2>/dev/null) bytes: 1 file pushed"
    ;;
  shell)
    c="$*"
    case "$c" in
      *"getprop ro.twrp.boot"*) cat "$F/twrp_boot" 2>/dev/null || echo 0 ;;
      *"getprop ro.boot.mode"*) cat "$F/boot_mode" 2>/dev/null ;;
      *"getprop ro.twrp.version"*) cat "$F/twrp_ver" 2>/dev/null || echo 3.7.0 ;;
      *"getprop ro.product.device"*) cat "$F/device.txt" 2>/dev/null || echo x1s ;;
      *"getprop ro.product.model"*) echo SM-G980F ;;
      *"command -v twrp"*) cat "$F/twrp_cmd" 2>/dev/null || echo /sbin/twrp ;;
      *"command -v sha256sum"*) echo /system/bin/sha256sum ;;
      *"readlink /dev/block/by-name/"*)
        p=$(printf '%s' "$c" | sed -n 's|.*readlink /dev/block/by-name/\([^ ]*\).*|\1|p')
        echo "/dev/block/sd-$p"
        ;;
      *"cat /sys/class/block/"*)
        b=$(printf '%s' "$c" | sed -n 's|.*/sys/class/block/\([^/]*\)/size.*|\1|p')
        case "$b" in
          sd-boot) echo 131072 ;;
          sd-dtbo) echo 16384 ;;
          sd-vbmeta) echo 16384 ;;
          sd-super) echo 18423808 ;;
          *) echo 2097152 ;;
        esac
        ;;
      *"mkdir -p /sdcard/recover-pc"*) mkdir -p "$F/sdcard/recover-pc"; echo ok ;;
      *"dd if=/sdcard/recover-pc/"*)
        src=$(printf '%s' "$c" | sed -n 's|.*dd if=\([^ ]*\).*|\1|p')
        part=$(printf '%s' "$c" | sed -n 's|.*of=/dev/block/by-name/\([^ ]*\).*|\1|p')
        mkdir -p "$F/partitions"
        cp "$F$src" "$F/partitions/$part.img" 2>/dev/null
        echo '16384+0 records in'
        echo '16384+0 records out'
        echo "DD_EXIT=$(cat "$F/dd_exit" 2>/dev/null || echo 0)"
        ;;
      *"head -c "*"sha256sum"*)
        part=$(printf '%s' "$c" | sed -n 's|.*/dev/block/by-name/\([^ ]*\).*|\1|p')
        n=$(printf '%s' "$c" | sed -n 's|.*head -c \([0-9]*\).*|\1|p')
        if [ -f "$F/partitions/$part.img" ]; then head -c "$n" "$F/partitions/$part.img" | sha256sum; else echo 'sha256sum: aucun fichier'; fi
        ;;
      *"sync"*) : ;;
      *"twrp install"*) cat "$F/install.txt" 2>/dev/null; echo "INSTALL_EXIT=$(cat "$F/install_exit" 2>/dev/null || echo 0)" ;;
      *"wc -c < /sdcard/"*)
        p=$(printf '%s' "$c" | sed -n 's|.*< \(/sdcard/[^ ]*\).*|\1|p')
        wc -c < "$F$p" 2>/dev/null || echo 0
        ;;
      *"df -k /sdcard"*)
        if [ -f "$F/df.txt" ]; then cat "$F/df.txt"; else printf 'Filesystem 1K-blocks Used Available Use%% Mounted on\n/dev/block/dm-0 9000000 100 8999900 1%% /sdcard\n'; fi
        ;;
      *"ls /dev/block/by-name"*)
        if [ -f "$F/by_name.txt" ]; then cat "$F/by_name.txt"; else printf 'boot\ndtbo\nvbmeta\nsuper\nuserdata\npersist\n'; fi
        ;;
      *"tail -n 50 /tmp/recovery.log"*) cat "$F/recovery_tail.txt" 2>/dev/null ;;
      *"reboot"*)
        touch "$F/rebooted" 2>/dev/null
        if [ -f "$F/boot_after_reboot" ]; then
          printf '0\n' > "$F/twrp_boot"
          printf 'FAKE1\tdevice\n' > "$F/devices"
        fi
        echo ''
        ;;
      *"for p in"*) cat "$F/props_meta" 2>/dev/null ;;
      *"/proc/uptime"*) echo 1234.5 ;;
      *"test -d"*|*"test -e"*) echo non ;;
      *"service list"*) cat "$F/services.txt" 2>/dev/null ;;
      *"dumpsys media.camera"*) cat "$F/camera.txt" 2>/dev/null ;;
      *"dumpsys fingerprint"*) cat "$F/fingerprint.txt" 2>/dev/null ;;
      *"dumpsys display"*) cat "$F/display.txt" 2>/dev/null ;;
      *"dumpsys activity"*) cat "$F/dumpsys.txt" 2>/dev/null ;;
      *"logcat -d -b all"*) cat "$F/logcat.txt" 2>/dev/null ;;
      *"logcat -d -b crash"*) cat "$F/crash.txt" 2>/dev/null ;;
      *"logcat -d -b events"*) cat "$F/events.txt" 2>/dev/null ;;
      *"logcat -b kernel"*) cat "$F/kernel.txt" 2>/dev/null ;;
      *"last_kmsg"*) cat "$F/last_kmsg.txt" 2>/dev/null ;;
      *"dmesg"*) cat "$F/dmesg.txt" 2>/dev/null ;;
      *"cat /sys/fs/selinux/enforce"*) cat "$F/selinux.txt" 2>/dev/null ;;
      *"pm list packages"*) cat "$F/packages.txt" 2>/dev/null ;;
      *"getprop"*) cat "$F/getprop.txt" 2>/dev/null ;;
      *"recovery.log"*) cat "$F/recovery.txt" 2>/dev/null ;;
      *"by-name"*) cat "$F/partitions.txt" 2>/dev/null ;;
      *) : ;;
    esac
    ;;
  *) : ;;
esac
exit 0
FAKEADB
chmod +x "$TMP/bin/adb" || exit 1

# --- fixtures --------------------------------------------------------------

FX="$TMP/fx"
mkdir -p "$FX/booted" "$FX/loop" "$FX/avb" "$FX/recovery"

printf 'FAKE1\tdevice\n' > "$FX/booted/devices"
printf '0\n' > "$FX/booted/twrp_boot"
printf 'sys.boot_completed: 1\nro.product.model: SM-G980F\nest_selinux: Enforcing\nuptime: 1234.5\n' > "$FX/booted/props_meta"
printf '[ro.product.model]: [SM-G980F]\n[ro.build.version.release]: [14]\n' > "$FX/booted/getprop.txt"
printf 'ActivityManager: Start proc 1234:com.android.phone/u0a12\nDisplayManager: Display device added: builtin:0\nPackageManager: Package com.android.settings installed\n' > "$FX/booted/logcat.txt"

printf 'FAKE1\tdevice\n' > "$FX/loop/devices"
printf '0\n' > "$FX/loop/twrp_boot"
printf 'sys.boot_completed: 0\nro.product.model: SM-G980F\nest_selinux: Enforcing\n' > "$FX/loop/props_meta"
printf "init: Service 'vendor.vivo.hwservicemanager' (pid 501) exited with status 1\ninit: Service 'vendor.vivo.hwservicemanager' (pid 512) exited with status 1\ninit: Service 'vendor.vivo.hwservicemanager' (pid 520) exited with status 1\ninit: Service 'vendor.vivo.hwservicemanager' (pid 531) exited with status 1\n" > "$FX/loop/logcat.txt"

printf 'FAKE1\tdevice\n' > "$FX/avb/devices"
printf '0\n' > "$FX/avb/twrp_boot"
printf 'sys.boot_completed: \nest_selinux: Enforcing\n' > "$FX/avb/props_meta"
printf 'init: Service '"'"'zygote'"'"' (pid 402) exited with status 1\navb_slot_verify: Error verifying vbmeta image: OK_NOT_SIGNED\nBooting failed\n' > "$FX/avb/logcat.txt"

printf 'FAKE1\tdevice\n' > "$FX/recovery/devices"
printf '1\n' > "$FX/recovery/twrp_boot"
printf 'ro.twrp.version: 3.7.0\nro.product.model: SM-G980F\n' > "$FX/recovery/props_meta"
printf 'Installing zip file /external_sd/OriginOS7-S20.zip\nE3004: This package is for device: x1s; this device is beyond1.\nError installing zip file\n' > "$FX/recovery/recovery.txt"
printf '[    0.000000] Booting Linux on physical CPU 0x0\n[    1.234567] avb_slot_verify: Error verifying vbmeta image: OK_NOT_SIGNED\n' > "$FX/recovery/last_kmsg.txt"
printf '### /dev/block/by-name\nlrwxrwxrwx boot -> /dev/block/sda1\n### /proc/partitions\n8 1 65536 sda1\n' > "$FX/recovery/partitions.txt"

# analyzer-only folders
mkdir -p "$FX/download" "$FX/trace"
printf 'mode: download\ndetection: aucun appareil adb\nsamsung_usb_sans_adb: oui\n' > "$FX/download/meta.txt"
printf 'Downloading... Do not turn off target !!\n' > "$FX/download/etat.txt"
printf 'mode: systeme\nsys.boot_completed: \n' > "$FX/trace/meta.txt"

# --- flash fixtures --------------------------------------------------------

rom_dir="$TMP/rom"
mkdir -p "$rom_dir"
if command -v sha256sum >/dev/null 2>&1; then
  head -c 20480 /dev/zero | tr '\0' 'x' > "$rom_dir/OriginOS7-S20.zip"
  ROM_SHA=$(sha256sum "$rom_dir/OriginOS7-S20.zip" | awk '{print $1}')
else
  head -c 20480 /dev/zero | tr '\0' 'x' > "$rom_dir/OriginOS7-S20.zip"
  ROM_SHA=$(shasum -a 256 "$rom_dir/OriginOS7-S20.zip" | awk '{print $1}')
fi
ROM_BYTES=$(wc -c < "$rom_dir/OriginOS7-S20.zip" | tr -d ' ')

# mkflash <nom> : telephone en TWRP, tout pret pour le flash
mkflash() {
  d="$FX/$1"
  mkdir -p "$d"
  printf 'FAKE1\tdevice\n' > "$d/devices"
  printf '1\n' > "$d/twrp_boot"
  printf 'recovery\n' > "$d/boot_mode"
  printf '3.7.0\n' > "$d/twrp_ver"
  printf '/sbin/twrp\n' > "$d/twrp_cmd"
  printf 'boot\ndtbo\nvbmeta\nsuper\nuserdata\npersist\n' > "$d/by_name.txt"
  printf 'Filesystem 1K-blocks Used Available Use%% Mounted on\n/dev/block/dm-0 9000000 100 8999900 1%% /sdcard\n' > "$d/df.txt"
  printf "Installing zip file '/sdcard/OriginOS7-S20.zip'\nAbout to flash boot and dtbo\nDone\n" > "$d/install.txt"
  printf '0\n' > "$d/install_exit"
  printf 'FAKE1\tdevice\n' > "$d/devices"
}

mkflash fl-ok
mkflash fl-badhash
mkflash fl-cancel
mkflash fl-check

mkflash fl-nospace
printf 'Filesystem 1K-blocks Used Available Use%% Mounted on\n/dev/block/dm-0 9000000 100 2 99%% /sdcard\n' > "$FX/fl-nospace/df.txt"

mkflash fl-notwrp
printf '0\n' > "$FX/fl-notwrp/twrp_boot"
printf '\n' > "$FX/fl-notwrp/boot_mode"

mkflash fl-truncate
: > "$FX/fl-truncate/push_truncate"

mkflash fl-fail
printf "Installing zip file '/sdcard/OriginOS7-S20.zip'\nE3004: This package is for device: x1s; this device is beyond1.\nError installing zip file '/sdcard/OriginOS7-S20.zip'\n" > "$FX/fl-fail/install.txt"
printf '1\n' > "$FX/fl-fail/install_exit"
printf 'E3004: This package is for device: x1s\nError installing zip file\n' > "$FX/fl-fail/recovery_tail.txt"
printf 'Installing zip file /sdcard/OriginOS7-S20.zip\nE3004: This package is for device: x1s; this device is beyond1.\nError installing zip file\n' > "$FX/fl-fail/recovery.txt"

# --- recover fixtures ------------------------------------------------------

rec_dir="$TMP/rec"
mkdir -p "$rec_dir/images" "$rec_dir/backup"
head -c 20480 /dev/zero | tr '\0' 'x' > "$rec_dir/restore-x1s.zip"
head -c 8192 /dev/zero | tr '\0' 'b' > "$rec_dir/images/boot.img"
head -c 4096 /dev/zero | tr '\0' 'd' > "$rec_dir/images/dtbo.img"
head -c 2048 /dev/zero | tr '\0' 'v' > "$rec_dir/images/vbmeta.img"
head -c 8192 /dev/zero | tr '\0' 'B' > "$rec_dir/backup/boot.emmc.win"
head -c 4096 /dev/zero | tr '\0' 'D' > "$rec_dir/backup/dtbo.emmc.win"
head -c 20480 /dev/zero | tr '\0' 'r' > "$rec_dir/evolution.zip"
if command -v sha256sum >/dev/null 2>&1; then
  REC_ZIP_SHA=$(sha256sum "$rec_dir/restore-x1s.zip" | awk '{print $1}')
  ROM2_SHA=$(sha256sum "$rec_dir/evolution.zip" | awk '{print $1}')
else
  REC_ZIP_SHA=$(shasum -a 256 "$rec_dir/restore-x1s.zip" | awk '{print $1}')
  ROM2_SHA=$(shasum -a 256 "$rec_dir/evolution.zip" | awk '{print $1}')
fi

# mkrec <nom> : telephone en TWRP, pret pour une restauration
mkrec() {
  d="$FX/$1"
  mkdir -p "$d"
  printf 'FAKE1\tdevice\n' > "$d/devices"
  printf '1\n' > "$d/twrp_boot"
  printf 'recovery\n' > "$d/boot_mode"
  printf '3.7.0\n' > "$d/twrp_ver"
  printf '/sbin/twrp\n' > "$d/twrp_cmd"
  printf 'boot\ndtbo\nvbmeta\nsuper\nuserdata\npersist\n' > "$d/by_name.txt"
  printf 'Filesystem 1K-blocks Used Available Use%% Mounted on\n/dev/block/dm-0 9000000 100 8999900 1%% /sdcard\n' > "$d/df.txt"
  printf '0\n' > "$d/dd_exit"
  printf "Installing zip file '/sdcard/recover-pc/restore-x1s.zip'\nDone\n" > "$d/install.txt"
  printf '0\n' > "$d/install_exit"
  printf 'sys.boot_completed: 1\nro.product.model: SM-G980F\nest_selinux: Enforcing\n' > "$d/props_meta"
}

mkrec rec-zip
: > "$FX/rec-zip/boot_after_reboot"
mkrec rec-zip-ps
: > "$FX/rec-zip-ps/boot_after_reboot"

mkrec rec-badhash
mkrec rec-cancel
mkrec rec-backup
mkrec rec-rom

mkrec rec-dd-fail
printf '1\n' > "$FX/rec-dd-fail/dd_exit"

mkrec rec-nosuper
printf 'boot\ndtbo\nvbmeta\nuserdata\npersist\n' > "$FX/rec-nosuper/by_name.txt"

mkrec rec-model
printf 'beyond1\n' > "$FX/rec-model/device.txt"

# --- run the collector -----------------------------------------------------

run_collect() {
  name=$1
  FAKE_FIX="$FX/$name" ADB="$TMP/bin/adb" \
    sh "$HERE/test-boot.sh" --wait 4 --out "$TMP/out-$name" > "$TMP/log-$name.txt" 2>&1
  ls -d "$TMP/out-$name"/run-* 2>/dev/null | head -n 1
}

BOOTED=$(run_collect booted)
LOOP=$(run_collect loop)
AVB=$(run_collect avb)
RECOVERY=$(run_collect recovery)

if [ -n "$BOOTED" ] && [ -f "$BOOTED/VERDICT-fr.txt" ]; then pass 'collecte : dossier et verdict ecrits'; else fail 'collecte : dossier et verdict ecrits'; fi

has "$BOOTED/VERDICT-fr.txt" 'DEMARRE CORRECTEMENT' 'systeme demarre : verdict'
has "$BOOTED/meta.txt" 'mode: systeme' 'systeme demarre : mode lu'
for f in getprop.txt services.txt dumpsys.txt kernel.txt selinux.txt logcat.txt logcat-crash.txt logcat-events.txt packages.txt fingerprint.txt camera.txt display.txt; do
  if [ -s "$BOOTED/$f" ]; then pass "collecte systeme : $f"; else fail "collecte systeme : $f"; fi
done

has "$LOOP/VERDICT-fr.txt" 'PLANTAGE AU DEMARRAGE' 'boucle : plantage detecte'
has "$LOOP/VERDICT-fr.txt" 'Boucle sur le service vendor.vivo.hwservicemanager' 'boucle : service nomme'
has "$LOOP/VERDICT-fr.txt" 'Prochaine action' 'boucle : prochaine action'

has "$AVB/VERDICT-fr.txt" 'Verification AVB refusee au demarrage' 'AVB : cause nommee'
has "$AVB/VERDICT-fr.txt" 'vbmeta' 'AVB : action vbmeta'

has "$RECOVERY/VERDICT-fr.txt" 'RECOVERY' 'recovery : mode detecte'
has "$RECOVERY/VERDICT-fr.txt" 'Cause la plus probable : Le flash a echoue' 'recovery : echec de flash en premier'
has "$RECOVERY/recovery.txt" 'E3004' 'recovery : recovery.log copie'
has "$RECOVERY/kernel.txt" 'avb_slot_verify' 'recovery : last_kmsg copie'
has "$RECOVERY/partitions.txt" '/proc/partitions' 'recovery : partitions listees'

# --- analyzer on download and empty folders --------------------------------

sh "$HERE/analyze.sh" "$FX/download" > /dev/null 2>&1
has "$FX/download/VERDICT-fr.txt" 'MODE DOWNLOAD' 'download : verdict'
has "$FX/download/VERDICT-fr.txt" 'Volume Bas + Power' 'download : sortie du mode'

sh "$HERE/analyze.sh" "$FX/trace" > /dev/null 2>&1
has "$FX/trace/VERDICT-fr.txt" 'AUCUNE TRACE' 'aucune trace : verdict'

# --- flash from the PC -----------------------------------------------------

run_flash() {
  name=$1
  answer=$2
  shift 2
  printf '%s\nnon\n' "$answer" | FAKE_FIX="$FX/$name" ADB="$TMP/bin/adb" \
    sh "$HERE/flash-pc.sh" --zip "$rom_dir/OriginOS7-S20.zip" --sha256 "$ROM_SHA" \
    --wait 4 --margin 0 --out "$TMP/fl-$name" "$@" > "$TMP/fl-$name.txt" 2>&1
  echo $?
}

run_flash fl-ok oui
has "$TMP/fl-fl-ok.txt" 'FLASH DEPUIS LE PC - RESUME' 'flash : resume affiche'
has "$TMP/fl-fl-ok.txt" 'SHA256 calcule' 'flash : empreinte affichee'
has "$TMP/fl-fl-ok.txt" 'boot:present dtbo:present vbmeta:present super:present' 'flash : partitions affichees'
has "$TMP/fl-fl-ok.txt" 'INSTALLATION REUSSIE' 'flash : installation reussie'
if ls "$TMP"/fl-fl-ok/flash-*/install.log >/dev/null 2>&1; then pass 'flash : sortie complete enregistree'; else fail 'flash : sortie complete enregistree'; fi
has "$TMP"/fl-fl-ok/flash-*/install.log 'About to flash boot and dtbo' 'flash : sortie twrp dans le fichier'
has "$TMP"/fl-fl-ok/flash-*/push.log '[ 50%]' 'flash : progression de la copie affichee'
has "$TMP"/fl-fl-ok/flash-*/resume.txt 'sha256_calcule: ' 'flash : resume ecrit'

run_flash fl-check non --check-only > /dev/null
has "$TMP/fl-fl-check.txt" 'tout est pret' 'check-only : prete a flasher'
has "$TMP/fl-fl-check.txt" 'Rien n'"'"'a ete installe' 'check-only : rien installe'
if ls "$TMP"/fl-fl-check/flash-*/install.log >/dev/null 2>&1; then fail 'check-only : aucun install.log'; else pass 'check-only : aucun install.log'; fi

run_flash fl-badhash oui --sha256 0000000000000000000000000000000000000000000000000000000000000000 > /dev/null
has "$TMP/fl-fl-badhash.txt" 'Verifications en echec' 'mauvaise empreinte : refus'
has "$TMP/fl-fl-badhash.txt" 'ne correspond pas a la valeur annoncee' 'mauvaise empreinte : message'
if ls "$TMP"/fl-fl-badhash/flash-*/push.log >/dev/null 2>&1; then fail 'mauvaise empreinte : aucune copie'; else pass 'mauvaise empreinte : aucune copie'; fi

run_flash fl-nospace oui > /dev/null
has "$TMP/fl-fl-nospace.txt" "pas assez d'espace" 'espace insuffisant : refus'

run_flash fl-notwrp oui > /dev/null
has "$TMP/fl-fl-notwrp.txt" "n'est pas dans TWRP" 'hors TWRP : refus'
has "$TMP/fl-fl-notwrp.txt" 'Volume Haut + Power' 'hors TWRP : marche a suivre'

run_flash fl-cancel non > /dev/null
has "$TMP/fl-fl-cancel.txt" "rien n'a ete fait" 'reponse non : rien fait'
if ls "$TMP"/fl-fl-cancel/flash-*/push.log >/dev/null 2>&1; then fail 'reponse non : aucune copie'; else pass 'reponse non : aucune copie'; fi

run_flash fl-truncate oui > /dev/null
has "$TMP/fl-fl-truncate.txt" 'ECHEC DE LA COPIE' 'copie incomplete : refus'
if ls "$TMP"/fl-fl-truncate/flash-*/install.log >/dev/null 2>&1; then fail 'copie incomplete : aucune installation'; else pass 'copie incomplete : aucune installation'; fi

FLASH_FAIL_CODE=$(run_flash fl-fail oui)
[ "$FLASH_FAIL_CODE" -ne 0 ] && pass 'echec : code de sortie non nul' || fail 'echec : code de sortie non nul'
has "$TMP/fl-fl-fail.txt" "ECHEC DE L'INSTALLATION" 'echec : resultat annonce'
has "$TMP/fl-fl-fail.txt" 'E3004' 'echec : ligne d erreur montree'
has "$TMP/fl-fl-fail.txt" 'Collecte du diagnostic' 'echec : diagnostic lance'
if ls "$TMP"/fl-fl-fail/run-*/VERDICT-fr.txt >/dev/null 2>&1; then pass 'echec : verdict de diagnostic ecrit'; else fail 'echec : verdict de diagnostic ecrit'; fi

# --- recover from the PC ---------------------------------------------------

run_recover() {
  name=$1
  answer=$2
  shift 2
  printf '%s\noui\n' "$answer" | FAKE_FIX="$FX/$name" ADB="$TMP/bin/adb" \
    sh "$HERE/recover-pc.sh" --wait 4 --out "$TMP/rc-$name" "$@" > "$TMP/rc-$name.txt" 2>&1
  echo $?
}

run_recover rec-zip oui --restore-zip "$rec_dir/restore-x1s.zip" --sha256 "$REC_ZIP_SHA"
has "$TMP/rc-rec-zip.txt" 'RETOUR EN ARRIERE - PLAN' 'recover zip : plan affiche'
has "$TMP/rc-rec-zip.txt" 'installer restore-x1s.zip' 'recover zip : installation prevue'
has "$TMP/rc-rec-zip.txt" 'RESTAURATION REUSSIE' 'recover zip : reussie'
has "$TMP/rc-rec-zip.txt" 'Le telephone est revenu' 'recover zip : telephone revenu'

run_recover rec-badhash oui --restore-zip "$rec_dir/restore-x1s.zip" --sha256 0000000000000000000000000000000000000000000000000000000000000000 > /dev/null
has "$TMP/rc-rec-badhash.txt" 'Verifications en echec' 'recover mauvaise empreinte : refus'
if ls "$TMP"/rc-rec-badhash/recover-*/push-install.log >/dev/null 2>&1; then fail 'recover mauvaise empreinte : aucune copie'; else pass 'recover mauvaise empreinte : aucune copie'; fi

run_recover rec-nosuper oui --restore-zip "$rec_dir/restore-x1s.zip" --sha256 "$REC_ZIP_SHA" > /dev/null
has "$TMP/rc-rec-nosuper.txt" 'partition super absente' 'recover partition absente : refus'
has "$TMP/rc-rec-nosuper.txt" 'Odin' 'recover partition absente : renvoi vers Odin'

run_recover rec-model oui --restore-zip "$rec_dir/restore-x1s.zip" --sha256 "$REC_ZIP_SHA" > /dev/null
has "$TMP/rc-rec-model.txt" 'Ce script ne restaure que le x1s' 'recover mauvais modele : refus'

run_recover rec-cancel non --restore-zip "$rec_dir/restore-x1s.zip" --sha256 "$REC_ZIP_SHA" > /dev/null
has "$TMP/rc-rec-cancel.txt" "rien n'a ete fait" 'recover reponse non : rien fait'
if ls "$TMP"/rc-rec-cancel/recover-*/push-install.log >/dev/null 2>&1; then fail 'recover reponse non : aucune copie'; else pass 'recover reponse non : aucune copie'; fi

run_recover rec-backup oui --backup "$rec_dir/backup" > /dev/null
has "$TMP/rc-rec-backup.txt" 'ecrire boot <- boot.emmc.win' 'recover sauvegarde : boot prevu'
has "$TMP/rc-rec-backup.txt" 'ecrire dtbo <- dtbo.emmc.win' 'recover sauvegarde : dtbo prevu'
has "$TMP/rc-rec-backup.txt" 'boot ecrit et verifie' 'recover sauvegarde : boot verifie'
has "$TMP/rc-rec-backup.txt" 'RESTAURATION REUSSIE (2/2' 'recover sauvegarde : reussie'

run_recover rec-rom oui --rom-zip "$rec_dir/evolution.zip" --rom-sha256 "$ROM2_SHA" --images "$rec_dir/images" > /dev/null
has "$TMP/rc-rec-rom.txt" 'ecrire boot <- boot.img' 'recover rom : image boot prevue'
has "$TMP/rc-rec-rom.txt" 'installer evolution.zip' 'recover rom : zip prevu'
has "$TMP/rc-rec-rom.txt" 'RESTAURATION REUSSIE' 'recover rom : reussie'

run_recover rec-dd-fail oui --rom-zip "$rec_dir/evolution.zip" --rom-sha256 "$ROM2_SHA" --images "$rec_dir/images" > /dev/null
has "$TMP/rc-rec-dd-fail.txt" 'ECHEC boot' 'recover dd en echec : signale'
has "$TMP/rc-rec-dd-fail.txt" 'RESTAURATION INCOMPLETE' 'recover dd en echec : resultat'

# --- flash with PowerShell -------------------------------------------------

if command -v "$PWSH_BIN" >/dev/null 2>&1; then
  printf 'oui\nnon\n' | FAKE_FIX="$FX/fl-ok" "$PWSH_BIN" -NoProfile -File "$HERE/flash-pc.ps1" \
    -Zip "$rom_dir/OriginOS7-S20.zip" -Sha256 "$ROM_SHA" -Wait 4 -Margin 0 -Out "$TMP/flps-ok" \
    -Adb "$TMP/bin/adb" > "$TMP/flps-ok.txt" 2>&1
  has "$TMP/flps-ok.txt" 'FLASH DEPUIS LE PC - RESUME' 'PowerShell flash : resume'
  has "$TMP/flps-ok.txt" 'INSTALLATION REUSSIE' 'PowerShell flash : reussi'

  printf '' | FAKE_FIX="$FX/fl-check" "$PWSH_BIN" -NoProfile -File "$HERE/flash-pc.ps1" \
    -Zip "$rom_dir/OriginOS7-S20.zip" -Sha256 "$ROM_SHA" -Wait 4 -Margin 0 -Out "$TMP/flps-check" \
    -Adb "$TMP/bin/adb" -CheckOnly > "$TMP/flps-check.txt" 2>&1
  has "$TMP/flps-check.txt" 'tout est pret' 'PowerShell check-only : prete'
  if ls "$TMP"/flps-check/flash-*/install.log >/dev/null 2>&1; then fail 'PowerShell check-only : aucun install.log'; else pass 'PowerShell check-only : aucun install.log'; fi

  printf 'oui\nnon\n' | FAKE_FIX="$FX/fl-fail" "$PWSH_BIN" -NoProfile -File "$HERE/flash-pc.ps1" \
    -Zip "$rom_dir/OriginOS7-S20.zip" -Sha256 "$ROM_SHA" -Wait 4 -Margin 0 -Out "$TMP/flps-fail" \
    -Adb "$TMP/bin/adb" > "$TMP/flps-fail.txt" 2>&1
  has "$TMP/flps-fail.txt" "ECHEC DE L'INSTALLATION" 'PowerShell flash : echec annonce'
  if ls "$TMP"/flps-fail/run-*/VERDICT-fr.txt >/dev/null 2>&1; then pass 'PowerShell echec : verdict de diagnostic'; else fail 'PowerShell echec : verdict de diagnostic'; fi

  printf 'oui\noui\n' | FAKE_FIX="$FX/rec-zip-ps" "$PWSH_BIN" -NoProfile -File "$HERE/recover-pc.ps1" \
    -RestoreZip "$rec_dir/restore-x1s.zip" -Sha256 "$REC_ZIP_SHA" -Wait 4 -Out "$TMP/rcps-zip" \
    -Adb "$TMP/bin/adb" > "$TMP/rcps-zip.txt" 2>&1
  has "$TMP/rcps-zip.txt" 'RETOUR EN ARRIERE - PLAN' 'PowerShell recover : plan'
  has "$TMP/rcps-zip.txt" 'RESTAURATION REUSSIE' 'PowerShell recover : reussie'
  has "$TMP/rcps-zip.txt" 'Le telephone est revenu' 'PowerShell recover : telephone revenu'

  printf 'oui\nnon\n' | FAKE_FIX="$FX/rec-backup" "$PWSH_BIN" -NoProfile -File "$HERE/recover-pc.ps1" \
    -Backup "$rec_dir/backup" -Wait 4 -Out "$TMP/rcps-backup" -Adb "$TMP/bin/adb" > "$TMP/rcps-backup.txt" 2>&1
  has "$TMP/rcps-backup.txt" 'boot ecrit et verifie' 'PowerShell recover : boot verifie'
  has "$TMP/rcps-backup.txt" 'RESTAURATION REUSSIE (2/2' 'PowerShell recover : sauvegarde'
else
  printf 'SKIP comparaison PowerShell : %s absent\n' "$PWSH_BIN"
fi

# --- same verdict with PowerShell -----------------------------------------

sig() {
  {
    grep -m1 -E '^(DEMARRE|PLANTAGE|RECOVERY|MODE DOWNLOAD|AUCUN|AUCUNE)' "$1" 2>/dev/null
    grep -m1 '^Cause la plus probable' "$1" 2>/dev/null
  } | tr -d '\r'
}

if command -v "$PWSH_BIN" >/dev/null 2>&1; then
  mkdir -p "$TMP/ps"
  for pair in "booted:$BOOTED" "loop:$LOOP" "avb:$AVB" "recovery:$RECOVERY" "download:$FX/download" "trace:$FX/trace"; do
    name=${pair%%:*}
    d=${pair#*:}
    [ -n "$d" ] || { fail "PowerShell : dossier absent ($name)"; continue; }
    cp -r "$d" "$TMP/ps/$name"
    "$PWSH_BIN" -NoProfile -File "$HERE/analyze.ps1" -Folder "$TMP/ps/$name" > /dev/null 2>&1
    if [ "$(sig "$d/VERDICT-fr.txt")" = "$(sig "$TMP/ps/$name/VERDICT-fr.txt")" ]; then
      pass "PowerShell : meme verdict que sh ($name)"
    else
      fail "PowerShell : meme verdict que sh ($name)"
    fi
  done
else
  printf 'SKIP comparaison PowerShell : %s absent\n' "$PWSH_BIN"
fi

# --- summary ---------------------------------------------------------------

printf '\n%s reussites, %s echecs\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ] || exit 1
exit 0
