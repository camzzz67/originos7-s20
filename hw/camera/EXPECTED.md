# Camera: expected results and open points

Each row states the expected result, the evidence that confirms it, and the
part no repository file establishes yet.

Device: SM-G980F or SM-G981B (`x1s`), Samsung vendor, OriginOS 7 system.
Camera app: GCam LMC8.4 R15, package `com.samsung.android.ruler`, installed in
`/product/app/GCam/`.

## 1. Expected results

| Function | Expected | Basis | Evidence required |
|---|---|---|---|
| Main | 12 MP photo, HDR+, autofocus | Camera2 ID 0, sensor S5K2LD, GCam applies its own HDR+ | a sharp photo, 4000x3000 or the largest size reported |
| Ultrawide | 12 MP photo, wide field | Camera2 ID 2, sensor S5K2LA, visible in the normal camera list | a photo with a wider field than the main camera |
| Telephoto | photo through ID 52, or 3x by crop | S5KGW2 64 MP sensor, but 29 mm lens: 3x is mostly a crop | a photo from the 3x button with a narrower field; check whether ID 52 opens |
| Front | 10 MP photo | Camera2 ID 1, sensor S5K3J1 | a front photo; failure is common on One UI vendor images |
| Torch | LED turns on and off | torch uses the Samsung camera HAL | toggle the torch and watch the LED |
| Video | 1080p30, 4K30; 4K60 disabled | 4K60 is rarely available on this vendor with GCam | record 10 s at 1080p30 and 4K30, play the files |
| Zoom | 3x and 10x produce an image | GCam digital zoom beyond the last lens | two photos, note the quality |

## 2. Established without the phone

- The APK is the expected one: 138 425 688 bytes, SHA256
  `bafd9a5737fafc2e5fd02f72e1de21e03a1ed685fadb34c61221a409c6c4af31`,
  package `com.samsung.android.ruler` read from `AndroidManifest.xml`.
- The settings file is valid XML, and all 23 keys exist in this APK.
  `apkcheck.py` verifies this.
- LMC8.4 reads its settings from `/sdcard/LMC8.4/`, not
  `/sdcard/GCam/Configs/`. The path is in the APK.
- The installer places the files, modes and hashes into a control product
  tree. The verification script runs end to end on a fake phone and produces
  four proof files.
- None of this proves that a sensor produces an image.

## 3. Open points

1. **Applying the settings.** LMC8.4 has no automatic load. The file is in
   place at first boot, but it must be imported once: double tap next to the
   shutter button, then `Import`.
2. **ID 52.** The Samsung provider hides it from non-Samsung frameworks.
   Without the LineageOS provider or a framework patch, the telephoto may stay
   absent. The 3x button can then be a crop.
3. **Front camera.** GCam reports for the S20 describe a front camera lost
   since One UI 2.5. The risk is real.
4. **Video.** 4K30 is probable. 4K60 and stabilization are not.
5. **Torch.** It depends on the HAL. There is no reason to doubt it, and no
   proof yet.
6. **Rendering.** GCam has no SEF, Super Night or Samsung look. This is not a
   port defect; it is the choice of the GCam route.
7. **SELinux.** The first-boot service needs
   `gcam/sepolicy/gcam_config.te`. If it is not compiled, the service is
   denied; the file can still be pushed with adb.

## 4. Checks on the phone

1. `adb logcat -s GCamBoot`: is the file copied?
2. `adb shell ls -l /sdcard/LMC8.4/`: is the file present with the expected
   hash?
3. Import the file in GCam. Does the zoom row show `0.6x`, `1x`, `3x`?
4. `python3 hw/camera/verify/verify-camera.py --capture all`: four photos, one
   per lens, in `camera-report/<date>/proof/`.
5. Test torch and video by hand, as in `gcam/README.md`, section 4.
6. Fill `sensors.tsv` with the measured IDs and focal lengths. Do not write
   "works" without a file or photo showing it.
