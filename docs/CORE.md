# Sound, sensors, torch, vibration, USB: what will work, what breaks

State at 2026-12-12. Everything below about the device is a plan or a deduction,
not a result.

This document covers four hardware chains and daily stability. For each chain:
the components, what breaks in a cross-vendor port, what a configuration can fix,
and what will stay broken.

Marks used everywhere:

- **Certain** — read in a repository, a file list or the AOSP docs.
- **Probable** — follows from a certain fact, not seen on this device.
- **To test** — needs the phone.

Related files: [`hw/core/`](../hw/core/README.md). Nothing of `hw/core/` is in the
zip. The wiring is done in `ci/`, which belongs to another chat.

---

## 1. Sound

### 1.1 The two halves

| Half | Source | Role |
|---|---|---|
| `audioserver`, `AudioService`, `AudioFlinger` | vivo X500, `system` | audio policy, volumes, routing, effects |
| `audio.primary.exynos990.so`, `android.hardware.audio.service` | ArtisanROM vendor | opens the ALSA/ABOX streams to the DSP |
| `mixer_paths.xml`, `audio_policy_configuration.xml` | ArtisanROM vendor | routes and policy the HAL accepts |
| Amplifiers | `cs35l40` (Cirrus), `cs35l40-*` firmware | speakers |
| DSP | ABOX, `abox_tplg.bin`, `calliope_*` | processing, calls |

**Certain** for the file names on the Samsung side (Exynos 990 blob list):
`/vendor/lib64/hw/audio.primary.exynos990.so`,
`/vendor/lib64/hw/vendor.samsung.hardware.audio@1.0-impl.so`,
`/vendor/lib64/vendor.samsung.hardware.audio@1.0.so`,
`/vendor/lib/vndk/libtinyalsa.so`, `/vendor/lib/vndk/libaudioroute.so`,
`/vendor/lib/libaudio-ril.so`, `/vendor/lib64/soundfx/libswdap.so` (Dolby).

**Probable** for the policy files, read on a neighbouring Exynos 990 vendor
(SM-G986B, same `universal9830` family):
`/vendor/etc/audio_policy_configuration.xml`,
`/vendor/etc/audio_policy_configuration_base.xml`,
`/vendor/etc/mixer_paths.xml`, `/vendor/etc/mixer_gains.xml`,
`/vendor/etc/audio_effects.xml`, `/vendor/etc/audio_board_info.xml`, and the
`usb_`, `bluetooth_`, `a2dp_`, `r_submix_` fragments,
`hearing_aid_audio_policy_configuration.xml`.

The probe gives the real list: `hw/core/probe/core-probe.sh`, file
`03-audio-files.txt`.

### 1.2 The hard point: HIDL against AIDL

The Android 17 framework no longer knows the HIDL audio HAL in its compatibility
matrix. The AOSP matrix `compatibility_matrix.202604.xml` declares
`android.hardware.audio.core` (AIDL) and `android.hardware.audio.effect` (AIDL),
and **no** HIDL `android.hardware.audio` entry (**certain**, AOSP doc "HIDL to
AIDL" and matrix 202604).

Three cases, and only one is simple:

| Case | What the probe shows | Consequence |
|---|---|---|
| A. The ArtisanROM vendor has an **AIDL** audio HAL | `lshal` lists `android.hardware.audio.core.IConfig/default` | normal path: the policy comes from the HAL (CAP) or from the XML |
| B. The vendor has a **HIDL** HAL `@6.x` or `@7.x` | `lshal` lists `android.hardware.audio@6.0::IDevicesFactory/default` | `getAudioPolicyConfig()` fails, fallback to the XML; the framework can refuse the HAL at `checkvintf` |
| C. Neither | nothing in `lshal` | total silence, and the cause is the vendor or SELinux |

In case B, the XML fallback still exists in `libaudiohal` (the Android 17 code
keeps `HalDeathHandlerHidl.cpp`), so the sound **can** start. But a HIDL vendor is
not in the framework matrix, and some builds block the service even before the
fallback. That is not fixable with a property: either an AIDL vendor, or a matrix
entry on the `system` side (outside this scope).

**First measure, before anything else**: `lshal | grep -i audio`. It decides
whether the rest is configuration or porting.

### 1.3 What configuration fixes

| Lever | File or property | Effect | Risk |
|---|---|---|---|
| Choice of the policy file | `persist.bluetooth.a2dp_offload.disabled`, `persist.bluetooth.bluetooth_audio_hal.disabled` | changes the name looked for: `audio_policy_configuration_a2dp_offload_disabled.xml`, `..._bluetooth_legacy_hal.xml` | **high**: Samsung does not ship those variants. A missing variant drops the policy to a "speaker only" default |
| Search order | fixed in `libaudiohal`: `/odm/etc`, `/vendor/etc/audio/sku_<sku>`, `/vendor/etc`, `/system/etc` | explains which XML wins | none, it is reading |
| Mixer | `mixer_paths.xml`, `mixer_gains.xml`, `audio_board_info.xml` | routes for speaker, earpiece, headset, microphone | medium: a wrong route cuts one stream, it does not break the boot |
| Effects | `audio_effects.xml` | Samsung chain (Dolby `libswdap.so`, SoundAlive `libaudiosaplus_sec.so`) | medium: a missing effect makes its creation fail, not playback |
| Volume | `sec_audio_volume_curve.xml`, `audio_policy_volumes.xml` | curves and steps | low |

Practical rule: **do not touch the `persist.bluetooth.*` properties to
"simplify"**. On a vendor that does not have the matching variant, that removes
the earpiece, the headset and USB from the output list at once.

### 1.4 The four outputs

| Output | What it needs | Expected state |
|---|---|---|
| Speaker | `speaker` route in `mixer_paths.xml`, ABOX, 2× `cs35l40`, firmware loaded | probable. The first sound to test: a ringtone, then a video |
| Wired headset | jack detection (`sec_jack` driver), `headset` route, impedance | probable. Detection is often the broken part, not the sound |
| Microphone | `main-mic` / `sub-mic` route, `bidirmic.bin`, `RECORD_AUDIO` permission | probable in recording. Different in a call |
| Call | `voice-call` routes, `libaudio-ril.so`, `MODE_IN_CALL` sent by `AudioService` | **hard**. The Samsung call HAL expects Samsung RIL parameters |

Call sound is the most uncertain point of this section. It depends on three
layers at once: the Samsung radio, the Samsung audio HAL, and the vivo phone app
that must switch the audio mode. Two out of three can work and the call stays
silent.

### 1.5 What will stay broken

- **Dolby Atmos, SoundAlive, SoundBooster**: `vendor.samsung.hardware.audio@1.0`
  is called only by the Samsung framework. The vivo framework does not read it.
  The files stay in the vendor, without a client.
- **Samsung effects in the vivo settings**: no menu entry, no property creates
  them.
- **Volume per situation** (`situation_audio_policy_volumes_sec.xml`): same
  reason.
- **Call sound**: possible, not guaranteed, and a real call is needed to know.

---

## 2. Torch and vibration

### 2.1 The torch has no service of its own

**Certain**: on this vendor, the rear LED is driven by the camera stack.
`FlashlightManager` (framework) calls `CameraManager.setTorchMode(id, true)`, the
Samsung camera provider opens the device and writes into the flash driver. There
is no `light` HAL for the torch: the Samsung `light` HAL handles only the
backlight and the notification LEDs, and the S20 has no notification LED.

Direct consequence: **if the camera does not open, the torch does not light up.**
The two fall together.

Full chain:

1. The panel tile (vivo SystemUI) calls `FlashlightManager`.
2. `CameraService` asks the provider for the list of devices.
3. Device `0` (rear) must declare `FLASH_INFO_AVAILABLE = true`.
4. The HAL opens the sensor and sets the flash.
5. The driver exposes `/sys/class/camera/flash/rear_flash` (**probable** on x1s,
   certain on the Exynos 9820 of the same family).

### 2.2 Why it often breaks in ports

| Cause | Symptom | Where to see it |
|---|---|---|
| Camera provider not registered | tile absent or greyed out | `dumpsys media.camera`, `lshal \| grep camera` |
| No device declares the flash | tile present, nothing lights up | `dumpsys media.camera \| grep FLASH_INFO` |
| SELinux refuses to open the sensor | tile toggles then comes back | `avc: denied` with `hal_camera` |
| The sysfs node is not in the right group | failure in manual mode only | `ls -l /sys/class/camera/flash/` |
| vivo gestures not wired | tile OK, gesture has no effect | vivo settings, framework resources |

The tile and the gesture are two separate paths. The tile goes through the AOSP
framework and has a chance. The gesture ("double press Power" or "long press") is
a vivo feature: it reads a resource of `framework-res.apk` and a vivo service.
**To test**: the exact resource name is not known. The command that gives it, on
the build machine:

```sh
aapt2 dump resources out/system/framework/framework-res.apk \
  | grep -i -B2 -A6 -E 'torch|flashlight'
```

Without an entry, no setting creates the gesture. The framework would have to be
patched, so outside the scope.

### 2.3 Manual test of the LED (write, root, outside the probe)

The probe is read-only. To prove that the LED and the driver live, make **one**
try, as root, and note the original value before:

```sh
adb shell su -c 'cat /sys/class/camera/flash/rear_flash'   # valeur d'origine
adb shell su -c 'echo 200 > /sys/class/camera/flash/rear_flash'   # 350 mA continu
adb shell su -c 'echo 0 > /sys/class/camera/flash/rear_flash'
```

On the Exynos 9820, `2001` to `2015` give 20 to 300 mA in steps of 20, and `200`
gives 350 mA. **To confirm on x1s**: read the original values before writing. If
the node does not exist, the torch can only come from the camera HAL.

### 2.4 Vibration

| Element | Value | State |
|---|---|---|
| HAL expected on the vendor side | `vendor.samsung.hardware.vibrator@2.0-service` (HIDL) | probable |
| HAL on the Android 17 side | `android.hardware.vibrator.IVibrator/default` (AIDL) | certain on the AOSP side |
| Nodes | `/sys/class/timed_output/vibrator/enable`, `.../intensity`, `.../cp_trigger_index` | certain (AOSP Samsung HAL) |
| Intensity | 1000 to 10000, writes `amplitude * 10000` | certain |
| Effects | `/sys/class/vib_info_class/vib_support_info/functions`, input-FF `sec_vibrator_inputff` | certain |

The same problem as for audio repeats: a HIDL 2.0 HAL facing a framework that
speaks AIDL. Two outcomes:

- the vivo framework keeps a HIDL path (probable, as for the fingerprint): the
  vibration works without configuration;
- it does not keep it: an AIDL HAL is needed, so vendor code, outside the scope.

No property fixes that. What **can** be set by configuration: the default
intensity and the curves, in the Samsung HAL (vendor files) or in the vivo
settings. To do only after a basic vibration works.

### 2.5 What will stay broken

- **vivo torch gesture** if the resource does not exist: not fixable without a
  framework patch.
- **Fine haptic feedback** (per-use effects, `cp_trigger_index`): depends on the
  HAL and on the effect ids. Simple vibration is the only safe goal.
- **Torch if the camera stays dead**: the two are the same chain.

---

## 3. Sensors

### 3.1 The chain

```
app -> SensorManager (vivo) -> SensorService (vivo)
     -> android.hardware.sensors (AIDL v3 on Android 17)
     -> multihal -> sensors.sensorhub.so -> /dev/shub -> sensor MCU
```

**Certain**: the sensors are not declared by a framework resource, unlike the
fingerprint. `SensorService` queries the HAL and publishes what it finds. There is
therefore **no** `config_sensors` to fill: either the HAL answers, or there is no
sensor at all.

### 3.2 Vendor files needed

Detailed list: [`hw/core/sensors/required-files.txt`](../hw/core/sensors/required-files.txt).

| File | Role | State |
|---|---|---|
| `/vendor/bin/hw/android.hardware.sensors@2.1-service.multihal` | main HAL | probable (Samsung sibling) |
| `/vendor/etc/sensors/hals.conf` | list of the sub-HALs | certain on the neighbouring Samsungs |
| `/vendor/lib64/sensors.sensorhub.so` | accelerometer, gyroscope, light, proximity, magnetometer | certain (x1s list) |
| `/vendor/lib64/sensors.grip.so` | pocket detection | certain (x1s list) |
| `/vendor/lib64/sensors.flicker.so` | camera anti-flicker | certain (common exynos990) |
| `/vendor/firmware/shub.bin` | firmware of the hub | name certain (kernel), presence to test |
| `/vendor/bin/hw/android.hardware.contexthub@1.0-service` | context hub | certain on the LineageOS side |

The light sensor has no file of its own: it is in the hub, exposed by
`sensors.sensorhub.so`.

### 3.3 The five sensors, one by one

| Sensor | Chain | What breaks | Fixable by configuration |
|---|---|---|---|
| Accelerometer | hub, `SENSOR_TYPE_ACCELEROMETER` | HAL absent, or video handshake that fails | no |
| Gyroscope | same hub | same | no |
| Light | hub, then the vivo `DisplayPowerController` | sensor present but vivo brightness curves unfit for the Samsung panel | **partly**: curves in a RRO |
| Proximity | hub, then `ProximitySensor` in a call | threshold or vendor calibration different | no; threshold in the vendor |
| Magnetometer | hub, software compass | calibration absent in `/persist` | no |

Important point on brightness: even when the sensor works, the **regulation** can
be bad. vivo applies its curves (`config_autoBrightnessLcdBacklightValues`,
`config_autoBrightnessLevels`) to the Samsung panel, which has neither the same
scale nor the same gamma. The result is a brightness that jumps or stays too
dark. The only clean fix is a resource overlay (RRO), so on the framework side,
not the vendor side.

### 3.4 What will stay broken

- **Factory calibration**: the magnetometer and proximity calibration is in the
  `/persist` of the phone. It survives a ROM flash, so it can very well work. To
  check, not to assume.
- **vivo sensors with no equivalent** (colour sensor, flicker sensor for the
  camera): absent from the S20.
- **AOD and screen gestures** that depend on proximity: depend on the vivo
display HAL, not on this work.

---

## 4. USB and ADB

### 4.1 The USB chain

| Element | Value | State |
|---|---|---|
| Controller | DWC3, UDC `10e00000.dwc3` | certain (Exynos 990 device tree) |
| Gadget root | `/config/usb_gadget/g1` | certain (AOSP) |
| Functions | `mtp.gs0`, `ptp.gs1`, `ffs.adb`, `rndis.gs4` | certain |
| USB HAL on the vendor side | `android.hardware.usb@1.3-service.samsung` (HIDL) | probable |
| USB HAL on the Android 17 side | `android.hardware.usb.IUsb/default` (AIDL v3) | certain on the AOSP side |
| Port policy | `UsbDeviceManager` + USB HAL | certain |

`adb` has a useful property: **it does not depend on the USB HAL**. `adbd` starts
if `sys.usb.config` holds `adb` and if the `ffs.adb` function is bound to the
controller. Logs can therefore be collected even with a broken USB HAL.

MTP, on the other hand, depends on `UsbDeviceManager`, so on the HAL. Without a
HAL, the phone stays in charge-only mode.

### 4.2 The modes

| Mode | Functions | What it needs |
|---|---|---|
| Charge only | `none` | nothing |
| Files (MTP) | `mtp` | USB HAL, `com.android.mtp`, correct `sys.usb.controller` |
| Photo (PTP) | `ptp` | same |
| Debug | `adb` | `adbd`, `ffs.adb`, consistent `ro.adb.secure` |
| Files + debug | `mtp,adb` | both |
| USB tethering | `rndis` | network driver on the PC |

### 4.3 The debug properties, and the way back

They are read **at boot**: `ro.*` cannot be changed at run time. They must
therefore be written in the properties file at build time, then another build is
needed to go back.

| Property | Debug | Daily use | Effect |
|---|---|---|---|
| `ro.debuggable` | `1` | `0` | `adb root`, `adbd` at boot, full logs |
| `ro.adb.secure` | `0` | `1` | `0`: no authorisation dialog. `1`: RSA key required |
| `persist.sys.usb.config` | `mtp,adb` | `mtp` | functions requested at boot |

Ready files: [`hw/core/props/20-usb-debug.prop`](../hw/core/props/20-usb-debug.prop)
and [`hw/core/props/30-usb-release.prop`](../hw/core/props/30-usb-release.prop).

`ro.adb.secure=0` means that **any** USB cable can drive the phone without
confirmation. That is acceptable on a test phone, not on a daily phone. Put `1`
back before using it every day.

`persist.sys.usb.config` is the only one of the three that can be changed at run
time:

```sh
adb shell su -c 'setprop persist.sys.usb.config mtp,adb'
```

Unplug and replug the cable to apply.

### 4.4 What will stay broken

- **MTP if the USB HAL is HIDL and the framework AIDL**: the files mode may not
  be offered. USB tethering falls with it.
- **USB OTG**: depends on the controller and the kernel, not on this work. To
  test with a stick, not to assume.
- **vivo "USB options" menu**: can show choices the vendor does not know. No fix
  by property.

---

## 5. Stability and daily use

### 5.1 Permissive SELinux, without touching Knox

**The Knox point first.** The Knox warranty bit is written by the bootloader at
unlock. It has already flipped. Changing SELinux does not write it a second time
and changes nothing for Knox. The Knox applications (Secure Folder, Samsung Pay)
do not run on a vivo framework anyway. The Knox risk is therefore **already
spent**, and permissive adds nothing.

Two ways to be permissive:

| Method | Scope | Cost |
|---|---|---|
| `androidboot.selinux=permissive` in the kernel command line | permanent, from the first instant | modifying `boot.img`, so a build and a flash |
| `su -c setenforce 0` after boot | until the next reboot | root (Magisk), one command |

The second is enough for debugging. It is also safer: a reboot returns to
enforcing, so a forgotten problem does not stay hidden.

What permissive hides:

- the `avc` denials are still logged, but no longer block;
- a domain that fails for another reason (missing file, wrong owner) still
  fails;
- a permissive phone that "works" can break in enforcing without anyone knowing
  why.

The right sequence: permissive to boot, collect the `avc: denied`, add the exact
rules in `vendor_sepolicy`, then go back to enforcing. Rule template:
[`hw/core/sepolicy/core_vendor.te`](../hw/core/sepolicy/core_vendor.te). The rules
go in the vendor, so on the `ci/` side: they cannot be added to the repacked
system image without touching `system`.

**Do not touch**: `ro.boot.warranty_bit`, `ro.warranty_bit`,
`ro.boot.verifiedbootstate`, `ro.boot.flash.locked`. Those values come from the
bootloader. Falsifying them repairs nothing and can make services refuse.

### 5.2 Memory: zram and lmkd

The S20 has 8 GiB (SM-G980F) or 12 GiB (SM-G981B). The vivo system is heavier
than One UI. Three things count:

1. **zram**: Samsung sets it in `/vendor/etc/fstab.exynos990`, not in a property.
   Nothing must therefore be "enabled" by hand. The probe reads `/proc/swaps` and
   `/sys/block/zram0/disksize`. If zram is absent, it is a vendor fstab problem,
   outside the scope.
2. **lmkd**: Android 17 uses `lmkd` with PSI, not the old
   `/sys/module/lowmemorykiller/parameters/minfree`. Writing into that node does
   nothing on this kernel. The settings live in `lmkd` and in
   `persist.device_config.lmkd_native.*`.
3. **`ro.config.low_ram`**: must stay `false`. Setting it to `true` cuts features
   and frees no useful memory.

What is safe to do: measure. `dumpsys meminfo`, `/proc/pressure/memory`, and the
`lmkd` lines of `logcat -b events`. A setting without a measure is a risk, not an
optimisation.

### 5.3 Boot

Boot is the first obstacle. Three levers, from least to most risky:

| Lever | Effect | Risk |
|---|---|---|
| Wait 15 minutes at the first boot | a port often does one automatic reboot | none |
| `ro.hw_timeout_multiplier=10` | multiplies the init timeouts: a slow service does not kill the boot | low, no effect if all is well |
| permissive at boot | removes the SELinux denials from the critical path | medium: hides errors |

The rest (init service order, mounts, `ueventd`) is in `boot` and in the vendor.
Touching it without a test is the best way to stop booting at all. To avoid.

### 5.4 Daily performance

What makes a real difference, in order:

1. **120 Hz in FHD.** The S20 does not do 120 Hz in QHD. Forcing QHD keeps 60 Hz
   and heats up. The setting is in the vivo display, not in a property.
2. **zram present and used.** Checked by the probe, not set by hand.
3. **No reckless debloat.** Removing vivo services to gain memory often breaks
   more than it brings.
4. **Avoid the `debug.sf.*`, `persist.sys.*` benchmark properties**: they change
   the compositor or the frequencies, and a wrong value gives a black screen or a
   reboot.

None of those points needs the kernel to be touched.

---

## 6. Preparatory files

| File | Role |
|---|---|
| [`hw/core/README.md`](../hw/core/README.md) | index and wiring list for the build chat |
| [`hw/core/props/10-core-port.prop`](../hw/core/props/10-core-port.prop) | safe properties, one active only |
| [`hw/core/props/20-usb-debug.prop`](../hw/core/props/20-usb-debug.prop) | USB debug profile |
| [`hw/core/props/30-usb-release.prop`](../hw/core/props/30-usb-release.prop) | values to put back after debugging |
| [`hw/core/audio/README.md`](../hw/core/audio/README.md) | audio files to check, the policy variant trap |
| [`hw/core/sensors/required-files.txt`](../hw/core/sensors/required-files.txt) | vendor files, one per line, with role and state |
| [`hw/core/torch-vibrator/README.md`](../hw/core/torch-vibrator/README.md) | torch and vibration chain, manual test |
| [`hw/core/usb/README.md`](../hw/core/usb/README.md) | modes, gadget, properties |
| [`hw/core/stability/README.md`](../hw/core/stability/README.md) | SELinux, zram, lmkd, boot |
| [`hw/core/sepolicy/core_vendor.te`](../hw/core/sepolicy/core_vendor.te) | rule template, to enable only after a denial |
| [`hw/core/probe/core-probe.sh`](../hw/core/probe/core-probe.sh) | read-only host script |
| [`hw/core/probe/core-checklist.md`](../hw/core/probe/core-checklist.md) | numbered test plan |

---

## 7. What will stay broken

1. **Call sound** until the Samsung RIL + Samsung audio HAL + vivo call mode
   chain is proven. It is the most uncertain point.
2. **Dolby, SoundAlive, Samsung effects**: without a vivo client, they stay
   dormant.
3. **vivo torch gesture** if `framework-res.apk` has not the resource.
4. **Vibration** if the vendor is HIDL 2.0 and the framework has no HIDL path.
5. **Automatic brightness**: the sensor can work and the regulation stay bad, for
   lack of curves fit for the panel.
6. **MTP and USB tethering** if the USB HAL does not match the framework.
7. **SELinux enforcing** in daily use: possible only after a campaign of `avc`
   collection. Until that is done, the phone stays permissive, with the risks it
   hides.

---

## 8. Next action

1. Flash, wait for the first boot, then run the probe from a PC:

   ```sh
   bash hw/core/probe/core-probe.sh
   ```

2. Read `00-vintf.txt` first. It answers the three questions that decide the
   rest: audio AIDL or HIDL, sensors AIDL or HIDL, vibrator AIDL or HIDL.
3. If the audio is AIDL, go to `03-audio-files.txt` and to the ringtone test. If
   the audio is HIDL, note the block: fixing it needs a matrix entry on the
   `system` side, so outside this scope.
4. For the torch, check in `05-camera-torch.txt` that a device declares
   `FLASH_INFO_AVAILABLE`. If yes, test the tile. If no, the camera is the
   problem, not the torch.
5. Fill the table of [`core-checklist.md`](../hw/core/probe/core-checklist.md)
   with the real results, then update `docs/ETAT-DES-FONCTIONS.md`. No line goes to
   "Working" without a check on SM-G980F or SM-G981B.
