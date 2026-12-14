#!/usr/bin/env bash
# display-probe.sh - read the display capabilities of the S20 from a PC, over adb.
#
# READ ONLY. It never writes a setting, never runs "service call", never echoes
# into /sys, never changes density or size. It only reads files and dumps
# services. Safe to run on a phone in use.
#
# Usage:   bash hw/display/probe/display-probe.sh [output-dir]
# Default output dir: display-report/
#
# Writes one text file per section. Sends nothing anywhere. Needs only adb.
# Run it with the ROM booted, and again with the screen locked (section 08).
set -uo pipefail

OUT="${1:-display-report}"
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
  {
    echo "# $desc"
    echo "# shell: $cmd"
    echo ""
    adb shell "$cmd" 2>&1
  } > "$file" || true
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

# 1. The mode list. This is the ground truth: it comes from the vendor composer.
run 01-modes.txt "supported display modes (composer / DisplayManager)" \
  'dumpsys display 2>&1 | grep -E "mSupportedModes|DisplayDeviceInfo|modeId|fps=|width=|height=|renderFrameRate|mBaseDisplayInfo" | head -120'

# 1b. Android 12+ shell command. Fails on older builds, that is fine.
run 01b-display-cmd.txt "DisplayManager shell command" \
  'cmd display get-displays 2>&1; echo ---; cmd display get-user-preferred-display-mode 2>&1; echo ---; cmd display get-match-content-frame-rate-pref 2>&1'

# 1c. Full dump, for the record. Large.
run 01c-dumpsys-display.txt "full dumpsys display" 'dumpsys display 2>&1'

# 2. Which mode is active, and what SurfaceFlinger thinks the rate is.
run 02-framerate.txt "active mode and frame rate in SurfaceFlinger" \
  'dumpsys SurfaceFlinger 2>&1 | grep -iE "refresh|fps|frame rate|activeMode|Display Mode|vsync" | head -80'

# 3. Panel and kernel side. Reads only.
run 03-panel-sysfs.txt "panel, DRM, mdnie and backlight nodes" \
  'ls -l /sys/class/ 2>/dev/null | grep -iE "panel|drm|mdnie|backlight|display|lcd|graphics"; echo ---; ls -l /sys/devices/virtual/ 2>/dev/null | grep -iE "panel|mdnie|backlight|display|lcd"; echo ---; for f in /sys/class/panel_drv/panel_drv_0/display_mode /sys/class/panel_drv/panel_drv_0/mode /sys/class/drm/card0-DSI-1/modes /sys/class/graphics/fb0/modes /sys/class/lcd/panel/mode; do echo "== $f"; cat "$f" 2>&1; done'

# 4. Properties that name the display stack.
run 04-props.txt "display related properties" \
  'getprop 2>/dev/null | grep -iE "surface_flinger|hwc|display|lcd_density|refresh|panel|vivo.phone|persist.sys.sf|vivo.lcm"'

# 5. Settings. Read only, no "settings put".
run 05-settings.txt "display settings keys" \
  'for k in peak_refresh_rate min_refresh_rate screen_brightness screen_brightness_float screen_brightness_mode screen_off_timeout; do echo "system/$k=$(settings get system "$k" 2>&1)"; done; for k in ui_night_mode double_tap_to_wake doze_enabled doze_always_on doze_pulse_on_pick_up doze_pulse_on_double_tap display_color_mode; do echo "secure/$k=$(settings get secure "$k" 2>&1)"; done; echo ---; settings list system 2>/dev/null | grep -iE "refresh|display|brightness|color|dark"; echo ---; settings list secure 2>/dev/null | grep -iE "doze|aod|night|refresh|tap"'

# 6. Brightness and colour, vendor side.
run 06-brightness-color.txt "backlight, mdnie, composer and vendor config" \
  'ls -l /sys/class/backlight/ 2>&1; echo ---; for f in /sys/class/backlight/*/brightness /sys/class/backlight/*/max_brightness /sys/class/backlight/*/actual_brightness; do echo "== $f"; cat "$f" 2>&1; done; echo ---; for f in /sys/class/mdnie/*/mode /sys/class/mdnie/*/color_temperature /sys/class/mdnie/*/scenario /sys/class/mdnie/*/outdoor_visibility; do echo "== $f"; cat "$f" 2>&1; done; echo ---; ls /vendor/etc/ 2>/dev/null | grep -iE "display|panel|mdnie|floating"; echo ---; ls /vendor/lib64/hw/ 2>/dev/null | grep -iE "composer|display|light"'

# 7. Density, size and the cutout.
run 07-density-cutout.txt "density, size, cutout" \
  'wm size 2>&1; echo ---; wm density 2>&1; echo ---; getprop ro.sf.lcd_density; echo ---; dumpsys window displays 2>&1 | grep -iE "cutout|density|init=|cur=|app=" | head -40'

# 8. AOD and doze. Run this section once with the screen on and once locked.
run 08-aod-doze.txt "doze, AOD and screen state" \
  'dumpsys power 2>&1 | grep -iE "doze|aod|mWakefulness|mScreenBrightness|proximity" | head -80; echo ---; dumpsys display 2>&1 | grep -iE "doze|mScreenState|Display.State" | head -40; echo ---; pm list packages 2>/dev/null | grep -iE "aod|doze|nightpearl|alwayson|ambient"; echo ---; settings get secure doze_always_on; settings get secure doze_enabled'

# 9. Touch controller and sensors: double-tap wake, lift, proximity.
run 09-touch-sensors.txt "touch controller nodes and sensor list" \
  'ls -l /sys/class/sec/tsp/ 2>&1 | head -40; echo ---; cat /sys/class/sec/tsp/cmd_list 2>&1; echo ---; cat /sys/class/sec/tsp/support_feature 2>&1; echo ---; cat /sys/class/sec/tsp/cmd_status 2>&1; echo ---; dumpsys sensorservice 2>&1 | grep -iE "proximity|pick|handle|accel" | head -60'

# 10. HAL and VINTF: is the composer the Samsung one, and is it declared?
run 10-hal.txt "graphics and display HAL instances" \
  'lshal 2>/dev/null | grep -iE "composer|graphics|display|light|lcmctl|pixelworks|touch" || echo "lshal absent"; echo ---; service list 2>/dev/null | grep -iE "display|composer|surface|power|sensors"; echo ---; ls -l /vendor/bin/hw/ 2>/dev/null | grep -iE "composer|display|light|lcmctl|pixelworks"'

# 11. Errors.
say "collect: logcat and selinux denials"
{
  echo "# recent display logcat"
  echo ""
  adb logcat -d -b all 2>/dev/null | grep -iE 'surfaceflinger|hwcomposer|exynos|display|composer|mdnie|panel' | tail -400
  echo ""
  echo "# selinux denials mentioning display (needs root for dmesg)"
  adb shell 'dmesg 2>/dev/null | grep avc: | grep -iE "display|composer|surface|mdnie|panel" | tail -50' 2>&1
} > "$OUT/11-errors.txt"

echo ""
say "Report written to $OUT/"
say "Read 01-modes.txt first. If no mode has fps=120, the vendor composer does"
say "not publish it: the problem is HWC, VINTF or SELinux, not a setting."
say "Next: fill hw/display/configs/modes.tsv, then follow"
say "hw/display/probe/display-checklist.md."
