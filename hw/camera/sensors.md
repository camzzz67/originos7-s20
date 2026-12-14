# Sensor map — Galaxy S20 / S20+ Exynos 990 (x1s)

Sources for the sensor part numbers: the x1s vendor tuning files listed in the
LineageOS `proprietary-files.txt` for this device
(<https://github.com/LineageOS/android_device_samsung_x1s/blob/lineage-23.2/proprietary-files.txt>)
and the S20 reviews. The part numbers are **verified**; the camera2 identifiers,
the focal lengths and the zoom ranges are **expectations** and must be measured
on the device with `probe/cam-probe.sh`.

Note: the Exynos S20 does **not** use the Sony IMX555 of the Snapdragon model.
The main sensor is the Samsung ISOCELL S5K2LD.

## Rear cameras

| Role | Sensor | Tuning file in vendor | Pixel count | Aperture | 35 mm equivalent | Notes |
|---|---|---|---|---|---|---|
| Main wide | Samsung S5K2LD | `vendor/firmware/setfile_2ld.bin` | 12 MP (4000x3000) | f/1.8 | about 26 mm | Dual Pixel AF, OIS |
| Ultrawide | Samsung S5K2LA | `vendor/firmware/setfile_2la.bin` | 12 MP (4000x3000) | f/2.2 | about 13 mm (120 deg) | fixed focus |
| "Telephoto" | Samsung S5KGW2 | `vendor/firmware/setfile_gw2.bin` | 64 MP (9248x6936) | f/2.0 | about 28 mm native | **not a real tele lens**; 3x is a crop plus remosaic, OIS |
| Front | Samsung S5K3J1 | `vendor/firmware/setfile_3j1.bin` | 10 MP (3648x2736) | f/2.2 | about 25 mm | Dual Pixel AF |
| S20+ only: depth | Sony IMX516 (ToF) | none | VGA | none | none | SM-G981B only; never exposed through camera2 as a normal camera |

Also present in the vendor: `dual_cal_wide_swide.bin` and
`dual_cal_wide_tele.bin` — the wide/ultrawide and wide/tele dual-camera
calibration. Their presence is why logic that stitches two lenses can work at
all, but only the Samsung stack reads them.

## What the vivo camera app expects (and cannot get)

From the vivo firmware dumps, vivo's camera stack assumes this layout:

| vivo role | vivo calibration file | S20 equivalent |
|---|---|---|
| rear main | `/persist/camera/sn_data_rear_main` | S5K2LD — no vivo calibration file exists |
| rear wide | `sn_data_rear_wide` | S5K2LA |
| rear tele | `sn_data_rear_tele` | S5KGW2 (a crop, not a tele) |
| rear periscope | `sn_data_rear_periscope` | **absent** |
| rear macro | `sn_data_rear_macro` | **absent** |
| front | `sn_data_front_main` | S5K3J1 |

The vivo app also expects the `vendor.vivo.hardware.osccamera.provider` /
`vivopostproc` services, which the Samsung vendor does not provide. See
`../../docs/CAMERA.md` §1.

## Camera2 expectations to verify

| Item | Expected on the Samsung vendor |
|---|---|
| IDs in `getCameraIdList()` | 4 or more: back logical, front logical, and at least two physical back IDs. Real values vary; measure them. |
| IDs in `getSecCameraIdList()` | extra IDs that the AOSP framework never asks for (often the telephoto). Callable only by Samsung's framework. |
| `android.lens.info.availableFocalLengths` | 1 value per physical camera, in mm, e.g. main ~4.3, ultrawide ~1.8, tele ~6.9. Values are what the HAL reports, not marketing numbers. |
| `android.control.zoomRatioRange` | must exist and include 3.0 or more for third-party zoom. Required for `LIMITED` and better devices since Android 11. |
| `android.logicalMultiCamera.physicalIds` | present on the logical back camera only |
| `android.scaler.availableJpegSizes` | 12 MP and 64 MP for the back cameras; 10 MP front |
| `android.info.supportedHardwareLevel` | at least `LIMITED`; `FULL` expected on this device |

## Expected camera IDs

Values from public reports for this family, not from our device. The probe
confirms or corrects them.

| Camera | Expected ID | In `getCameraIdList()` |
|---|---|---|
| main wide | 0 | yes |
| front | 1 | yes |
| ultrawide | 2 | yes (reported working with GCam without any patch) |
| telephoto | 52 | **no**: hidden, only in `getSecCameraIdList()` |

LineageOS x1s adds exactly one extra ID in its own provider,
`$(call soong_config_set,samsungCameraVars,extra_ids,52) # ID=52 is telephoto`.
That is the strongest evidence that 52 is the telephoto on this device, and
that the ultrawide does not need an extra ID.

## How to fill `sensors.tsv`

1. Run `bash probe/cam-probe.sh` with the phone on.
2. Open `probe-report/03-characteristics.txt`.
3. For each camera ID, copy the focal length, the max JPEG size, the zoom range
   and the ID into `sensors.tsv`, in the columns marked `measured_*`.
4. Never replace an `expected` value with a guess. Either it is measured, or the
   column stays empty.
