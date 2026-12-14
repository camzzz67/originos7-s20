#!/usr/bin/env bash
# cam-probe.sh - collect the camera state of the S20 from a PC, over adb.
#
# Usage:   bash hw/camera/probe/cam-probe.sh [output-dir]
# Default output dir: probe-report/
#
# Writes one text file per section. Sends nothing anywhere. Needs only adb.
# Run it with the ROM booted. Run it twice if you can: once cold, once with a
# camera app open.
set -uo pipefail

OUT="${1:-probe-report}"
mkdir -p "$OUT" || exit 1

say() { echo "$*" >&2; }

if ! command -v adb >/dev/null 2>&1; then
  say "adb not found in PATH. Install platform-tools, then run again."
  exit 2
fi

if ! adb get-state >/dev/null 2>&1; then
  say "No device. Check 'adb devices', the cable, and USB debugging."
  exit 3
fi

# run <file> <description> <shell command>
run() {
  local file="$OUT/$1"
  local desc="$2"
  local cmd="$3"
  say "collect: $desc -> $file"
  echo "# $desc" > "$file"
  echo "# shell: $cmd" >> "$file"
  echo "" >> "$file"
  adb shell "$cmd" >> "$file" 2>&1 || true
}

say "== device =="
{
  echo "# device"
  echo ""
  adb devices -l 2>&1
  echo ""
  echo "# build identity"
  adb shell 'getprop ro.product.model; getprop ro.product.device; getprop ro.build.version.release; getprop ro.build.version.sdk; getprop ro.build.fingerprint; getprop sys.boot_completed' 2>&1
} > "$OUT/00-device.txt"

# 1. Which camera HAL binaries, services and processes exist at all?
run 01-hal-services.txt "camera HAL binaries, init scripts, processes" 'ls -l /vendor/bin/hw/ 2>/dev/null | grep -i camera; echo ---; ls -l /vendor/etc/init/ 2>/dev/null | grep -i camera; echo ---; ps -A 2>/dev/null | grep -i camera; echo ---; ls -l /vendor/lib64/hw/ 2>/dev/null | grep -i camera; echo ---; ls -l /vendor/lib64/ 2>/dev/null | grep -i camera'

run 01b-service-list.txt "registered camera services (binder)" 'service list 2>/dev/null | grep -i camera; echo ---; dumpsys -l 2>/dev/null | grep -i camera'

run 01c-lshal.txt "HAL interfaces declared at runtime (HIDL and AIDL)" 'lshal 2>/dev/null | grep -i camera || echo "lshal absent or empty"'

# 2. Does cameraserver register any device? This is the go/no-go.
run 02-provider.txt "camera provider and device enumeration" 'dumpsys media.camera 2>&1 | head -60'

# 3. Full static characteristics: IDs, resolutions, focal lengths, zoom.
run 03-characteristics.txt "camera2 static metadata (full dump)" 'dumpsys media.camera 2>&1'

# 4. Vendor side: config files, sensor tuning, firmware.
run 06-vendor-files.txt "vendor camera files" 'ls -l /vendor/etc/ 2>/dev/null | grep -i -E "camera|floating"; echo ---; ls -l /vendor/firmware/ 2>/dev/null | grep -i -E "setfile|dual_cal|camera|is_lib|vts"; echo ---; ls -l /vendor/etc/camera/ 2>/dev/null; echo ---; ls -l /system/etc/camera/ 2>/dev/null'

run 07-props.txt "camera and vendor properties" 'getprop 2>/dev/null | grep -i -E "camera|samsung|vivo|floating"'

# 5. Errors. Root helps for the kernel ring buffer; the script does not need it.
say "collect: logcat and selinux denials"
{
  echo "# recent camera logcat"
  echo ""
  adb logcat -d -b all 2>/dev/null | grep -i -E 'camera|exynos|cameraserver|hal_camera' | tail -400
  echo ""
  echo "# selinux avc denials mentioning camera (dmesg)"
  adb shell 'dmesg 2>/dev/null | grep avc: | grep -i camera | tail -50' 2>&1
  echo ""
  echo "# if adb root works, also run: adb shell su 0 dmesg | grep avc:"
} > "$OUT/05-errors.txt"

# 6. Is a vivo camera app present, and which camera packages exist?
run 08-vivo-app.txt "camera packages" 'pm list packages 2>/dev/null | grep -i camera; echo ---; pm path com.android.camera 2>&1; echo ---; dumpsys package com.android.camera 2>/dev/null | head -40'

echo ""
say "Report written to $OUT/"
say "Read 02-provider.txt first. No device listed there means the problem is"
say "HAL, VINTF or SELinux, not the camera app."
say ""
say "Next: fill hw/camera/sensors.tsv from 03-characteristics.txt, then follow"
say "hw/camera/probe/cam-checklist.md."
