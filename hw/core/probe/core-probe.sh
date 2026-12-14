#!/usr/bin/env bash
# core-probe.sh - read-only state report of the hardware core of this port.
#
# Usage:   bash hw/core/probe/core-probe.sh [output-dir]
# Default: core-report/
#
# Covers sound, sensors, torch, vibration, USB, SELinux and memory.
# Sends nothing anywhere. Needs only adb, and a booted ROM.
#
# READ-ONLY: this script runs no setprop, no echo into sysfs, no reboot and no
# su. It only reads. Run it twice if you can: once cold after boot, once with
# music playing and the camera open.
set -uo pipefail

OUT="${1:-core-report}"

say() { echo "$*" >&2; }

if [ "${1:-}" = "-h" ] || [ "${1:-}" = "--help" ]; then
  sed -n '2,12p' "$0" | sed 's/^# \{0,1\}//'
  exit 0
fi

if ! command -v adb >/dev/null 2>&1; then
  say "adb not found in PATH. Install platform-tools, then run again."
  exit 2
fi

if ! adb get-state >/dev/null 2>&1; then
  say "No device. Check 'adb devices', the cable, and USB debugging."
  exit 3
fi

mkdir -p "$OUT" || exit 1

# run <file> <description> <shell command>
run() {
  local file="$OUT/$1" desc="$2" cmd="$3"
  say "collect: $desc -> $file"
  {
    echo "# $desc"
    echo "# shell: $cmd"
    echo ""
    adb shell "$cmd" 2>&1 || true
  } > "$file"
}

say "== device =="
{
  echo "# device"
  echo ""
  adb devices -l 2>&1
  echo ""
  echo "# identity"
  adb shell 'getprop ro.product.model; getprop ro.product.device; getprop ro.build.version.release; getprop ro.build.version.sdk; getprop ro.build.fingerprint; getprop ro.vendor.build.version.sdk; getprop sys.boot_completed; uptime' 2>&1 || true
} > "$OUT/00-device.txt"

# 1. VINTF: which HAL versions does the vendor declare? This decides the rest.
run 01-vintf.txt "HAL interfaces at runtime (AIDL and HIDL)" 'lshal 2>/dev/null | grep -iE "audio|sensor|vibrat|usb|camera|light" || echo "lshal absent or returned nothing"'

run 01b-manifest.txt "device VINTF manifest entries of interest" 'grep -h -A4 -E "<name>android.hardware.(audio|sensors|vibrator|usb|camera)" /vendor/etc/vintf/manifest.xml /vendor/etc/vintf/manifest/*.xml /odm/etc/vintf/manifest.xml 2>/dev/null || echo "no manifest fragment found"'

run 01c-services.txt "registered services and HAL binaries" 'service list 2>/dev/null | grep -iE "audio|sensor|vibrat|usb|camera|light"; echo ---; ls -l /vendor/bin/hw/ 2>/dev/null | grep -iE "audio|sensor|vibrat|usb|camera|light"; echo ---; ls -l /vendor/lib64/hw/ 2>/dev/null | grep -iE "audio|sensor|vibrat|usb|camera|light"'

# 2. SELinux and the properties that matter.
run 02-selinux.txt "SELinux mode and recent avc denials" 'getenforce 2>/dev/null; cat /sys/fs/selinux/enforce 2>/dev/null; echo ---; dmesg 2>/dev/null | grep "avc:" | tail -80 || echo "dmesg not readable without root"'

run 02b-props.txt "properties read by the core chains" 'getprop 2>/dev/null | grep -iE "audio|sensor|vibrat|torch|flash|usb|adb|debuggable|selinux|zram|lmk|low_ram|camera" | sort'

# 3. Audio: files, then runtime state.
run 03-audio-files.txt "audio files on vendor and system" 'ls -l /vendor/etc/ 2>/dev/null | grep -iE "audio|mixer|sound|dax|volume"; echo ---; ls -l /vendor/etc/audio/ 2>/dev/null; echo ---; ls -l /vendor/lib64/hw/ 2>/dev/null | grep -i audio; echo ---; ls -l /vendor/lib64/soundfx/ 2>/dev/null; echo ---; ls -l /vendor/firmware/ 2>/dev/null | grep -iE "abox|calliope|cs35|cs40|bil|vts|txse|rxse|a2dp"; echo ---; ls -l /vendor/etc/init/ 2>/dev/null | grep -i audio'

run 03b-audio-policy.txt "audio policy file and its includes" 'grep -o "xi:include href=\"[^\"]*\"" /vendor/etc/audio_policy_configuration.xml 2>/dev/null; echo ---; ls -l /vendor/etc/audio_policy_configuration*.xml 2>/dev/null; echo ---; ls -l /system/etc/audio_policy_configuration*.xml 2>/dev/null'

run 04-audio-runtime.txt "audio devices, volume, routes" 'dumpsys audio 2>&1 | head -120; echo ===; dumpsys media.audio_policy 2>&1 | head -120'

run 04b-audio-hal.txt "audio HAL and ALSA state" 'cat /proc/asound/cards 2>/dev/null; echo ---; cat /proc/asound/pcm 2>/dev/null; echo ---; dumpsys media.audio_flinger 2>&1 | head -80; echo ---; command -v tinymix >/dev/null 2>&1 && tinymix 2>&1 | head -60 || echo "tinymix absent"'

# 4. Torch: the camera chain is the torch chain.
run 05-camera-torch.txt "camera provider, flash capability, flash sysfs" 'dumpsys media.camera 2>&1 | grep -E "Camera [0-9]+|FLASH_INFO|android.flash|Device [0-9]+|Provider" | head -80; echo ---; ls -l /sys/class/camera/flash/ 2>/dev/null; echo ---; for f in /sys/class/camera/flash/*; do [ -r "$f" ] && echo "$f: $(cat "$f" 2>/dev/null)"; done; echo ---; ls -l /sys/class/leds/ 2>/dev/null | grep -iE "flash|torch"'

# 5. Sensors: HAL, hub, and what the framework published.
run 06-sensors.txt "sensor list from the framework" 'dumpsys sensorservice 2>&1 | head -150'

run 06b-sensors-vendor.txt "sensors vendor files and hub devices" 'cat /vendor/etc/sensors/hals.conf 2>/dev/null; echo ---; ls -l /vendor/etc/sensors/ 2>/dev/null; echo ---; ls -l /vendor/etc/sensor/ 2>/dev/null; echo ---; ls -l /dev/shub* /dev/sensorhub* 2>/dev/null; echo ---; ls -l /vendor/firmware/ 2>/dev/null | grep -iE "shub|sensorhub|sensor"'

# 6. Vibrator.
run 07-vibrator.txt "vibrator service and sysfs" 'dumpsys vibrator_manager 2>&1 | head -60; echo ---; ls -l /sys/class/timed_output/vibrator/ 2>/dev/null; echo ---; for f in /sys/class/timed_output/vibrator/*; do [ -r "$f" ] && echo "$f: $(cat "$f" 2>/dev/null)"; done; echo ---; ls -l /sys/class/vib_info_class/ 2>/dev/null; echo ---; ls -l /sys/class/sec_vib_inputff/ 2>/dev/null'

# 7. USB and ADB.
run 08-usb.txt "USB gadget, functions and mode" 'getprop sys.usb.controller; getprop sys.usb.config; getprop sys.usb.state; getprop sys.usb.ffs.ready; getprop persist.sys.usb.config; getprop ro.adb.secure; getprop ro.debuggable; echo ---; ls /config/usb_gadget/g1 2>/dev/null; echo ---; cat /config/usb_gadget/g1/UDC 2>/dev/null; echo ---; ls /config/usb_gadget/g1/functions 2>/dev/null; echo ---; ls -l /config/usb_gadget/g1/configs/b.1/ 2>/dev/null'

run 08b-usb-service.txt "USB service state" 'dumpsys usb 2>&1 | head -80; echo ---; service list 2>/dev/null | grep -i usb'

# 8. Memory and boot.
run 09-memory.txt "memory, zram, pressure" 'head -8 /proc/meminfo; echo ---; cat /proc/swaps; echo ---; cat /sys/block/zram0/disksize 2>/dev/null; echo ---; cat /sys/block/zram0/mm_stat 2>/dev/null; echo ---; cat /proc/pressure/memory 2>/dev/null; echo ---; dumpsys meminfo 2>&1 | head -30'

run 09b-lmkd.txt "low memory killer state" 'getprop 2>/dev/null | grep -iE "lmk|low_ram"; echo ---; cat /sys/module/lowmemorykiller/parameters/minfree 2>/dev/null; echo ---; logcat -b events -d 2>/dev/null | grep -i lmkd | tail -20'

run 09c-boot.txt "boot timeline" 'uptime; echo ---; getprop sys.boot_completed; getprop dev.bootcomplete; echo ---; logcat -b events -d 2>/dev/null | grep -iE "boot_progress|sysui|am_proc_start" | head -40'

# 9. Errors, last.
say "collect: logcat and crash buffer"
{
  echo "# core logcat"
  echo ""
  adb logcat -d -b all 2>/dev/null | grep -iE 'audio|audioserver|AudioFlinger|sensor|vibrat|torch|flash|camera|usb|avc: denied' | tail -400
  echo ""
  echo "# crash buffer"
  echo ""
  adb logcat -d -b crash 2>/dev/null | tail -100
} > "$OUT/10-errors.txt"

echo ""
say "Report written to $OUT/"
say "Read 01-vintf.txt first: AIDL or HIDL decides what configuration can do."
say "Then 04-audio-runtime.txt for sound, 06-sensors.txt for sensors,"
say "05-camera-torch.txt for the torch."
say ""
say "Next: fill hw/core/probe/core-checklist.md with the real results."
