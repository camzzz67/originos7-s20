# Camera check plan on the device

Phone: SM-G980F or SM-G981B, ROM flashed.
Fill the Result column by hand after each step, and write **Working** in
`docs/ETAT-DES-FONCTIONS.md` only when the rows pass.

Preconditions: USB debugging on, `adb devices` shows the phone, screen unlocked.
Where a command output is long, keep the lines that mention camera.

| # | Step | Command | Expected | Result |
|---|---|---|---|---|
| 0 | Device ready | `adb shell getprop sys.boot_completed` | `1` | |
| 1 | Camera HAL binaries exist | `adb shell ls /vendor/bin/hw` | a camera provider binary, Samsung name | |
| 2 | HAL started | `adb shell ps -A` | a camera provider process | |
| 3 | Service registered | `adb shell service list` | `media.camera` | |
| 4 | Provider enumerates a device | `adb shell dumpsys media.camera` | `Number of camera devices: N`, N > 0 | |
| 5 | Cold characteristics | `adb shell dumpsys media.camera > cold.txt` | dump has no error lines | |
| 6 | Warm characteristics | open any camera app, repeat step 5 | same or more detail | |
| 7 | Count the back cameras | search `availableFocalLengths` in the dump | 3 different focal lengths for the back | |
| 8 | Resolutions | search `availableJpegSizes` | 4000x3000 and 9248x6936 present | |
| 9 | Zoom range | search `zoomRatioRange` | value present, max 3.0 or more | |
| 10 | Logical camera | search `logicalMultiCamera.physicalIds` | present on the back logical camera | |
| 11 | Fill the sensor table | edit `hw/camera/sensors.tsv` | measured columns filled | |
| 12 | vivo app present? | `adb shell pm list packages` | `com.android.camera` only if kept in the build | |
| 13 | vivo app starts? | `adb shell am start -n com.android.camera/.CameraActivity` | app opens (then check step 14) | |
| 14 | vivo app captures? | take one photo | JPEG saved, preview alive | |
| 15 | GCam installed | `adb shell pm list packages` | ruler, scan3d or googlecamera present | |
| 16 | GCam main photo | take one photo | sharp photo, no green frame | |
| 17 | GCam ultrawide | switch lens, one photo | wide field of view | |
| 18 | GCam telephoto | switch to 3x or lens 2, one photo | narrower field, not a pure crop | |
| 19 | GCam 10x | zoom to 10x | image produced, quality noted | |
| 20 | GCam front | switch to front | preview and photo, or a documented failure | |
| 21 | Video 1080p30 | record 10 s | playable file | |
| 22 | Video 4K30 | record 10 s | playable file | |
| 23 | Video 4K60 | record 10 s | playable file, or documented failure | |
| 24 | Torch | toggle the flashlight | LED on and off | |
| 25 | SELinux | `adb shell dmesg` | list every avc denial that mentions camera | |

## Decision gates

- **Gate 1 (step 4).** No camera device listed: stop the camera work. The
  problem is VINTF, SELinux or the HAL registration. Report the dump and the
  logcat, and go back to the boot work.
- **Gate 2 (step 7).** Only one focal length: the provider gives one camera
  only. Third-party zoom is then impossible; the fix is on the provider side.
- **Gate 3 (step 14).** The vivo app captures a photo: route A becomes worth a
  second look, because the app tolerates the Samsung HAL for basic capture.
  Steps 13 to 14 take two minutes and save weeks.
- **Gate 4 (step 20).** Front camera dead with GCam: record it, do not spend
  time. It is a known weakness of GCam on Samsung vendors.

## What to send back

1. the whole `probe-report/` folder;
2. three logcat excerpts: app start, one photo, one video;
3. the filled `sensors.tsv`;
4. the camera dump taken with a camera app open.

Without these four items, no camera line in `docs/ETAT-DES-FONCTIONS.md` can change.
