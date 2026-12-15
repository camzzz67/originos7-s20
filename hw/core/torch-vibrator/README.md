# Torch and vibration

Full analysis: [docs/CORE.md §2](../../../docs/CORE.md).

## Torch: one chain, no separate service

```
SystemUI tile -> FlashlightManager -> CameraManager.setTorchMode(id, true)
              -> camera provider (Samsung) -> kernel flash driver
              -> /sys/class/camera/flash/rear_flash
```

There is **no** torch HAL on this vendor. The Samsung `light` HAL only handles
the backlight; the S20 has no notification LED. Therefore:

- Camera provider missing: no torch.
- No camera declaring `FLASH_INFO_AVAILABLE`: no torch.
- Camera works but torch does not: suspect the flash sub-device or its sysfs
  permission.

Checks, in order:

```sh
adb shell lshal | grep -i camera
adb shell dumpsys media.camera | grep -E 'Camera [0-9]+|FLASH_INFO_AVAILABLE'
adb shell ls -l /sys/class/camera/flash/ 2>/dev/null
```

A camera entry with `FLASH_INFO_AVAILABLE: true` means the framework has a torch
to offer. Test the tile, then the vivo gesture.

## The gesture is a separate path

The tile is AOSP code. The gesture ("double press Power" or "long press") is a
vivo feature: it reads a resource in `framework-res.apk` and a vivo service. The
resource name is not known here. Find it on the build machine:

```sh
aapt2 dump resources out/system/framework/framework-res.apk \
  | grep -i -B2 -A6 -E 'torch|flashlight'
```

No entry means no setting creates the gesture. That requires a framework patch,
which is outside this folder.

## Manual LED test (writes, root, run once)

Read the original value first and restore it.

```sh
adb shell su -c 'cat /sys/class/camera/flash/rear_flash'
adb shell su -c 'echo 200 > /sys/class/camera/flash/rear_flash'   # 350 mA
adb shell su -c 'echo 0 > /sys/class/camera/flash/rear_flash'
```

On Exynos 9820 the node takes `2001`..`2015` for 20..300 mA in 20 mA steps, and
`200` for 350 mA continuous. Confirm on x1s before writing: the semantics can
differ. If the node is absent, the camera HAL is the only path.

## Vibrator

| Item | Value |
|---|---|
| Vendor HAL | `vendor.samsung.hardware.vibrator@2.0-service` (HIDL) |
| Framework HAL | `android.hardware.vibrator.IVibrator/default` (AIDL) |
| Enable | `/sys/class/timed_output/vibrator/enable` (milliseconds) |
| Intensity | `/sys/class/timed_output/vibrator/intensity` (1000..10000) |
| Effects | `cp_trigger_index`, input-FF `sec_vibrator_inputff` |

This has the same cross-version problem as audio: a HIDL 2.0 vendor against an
AIDL-only framework gives no vibration, and no property fixes it. If the vivo
framework still has a HIDL path, it works unchanged.

Read-only checks:

```sh
adb shell lshal | grep -i vibrat
adb shell dumpsys vibrator_manager | head -40
adb shell ls -l /sys/class/timed_output/vibrator/
```

Test: Settings > Sound > vibration, then long-press the home screen. Note
whether the intensity setting changes anything.
