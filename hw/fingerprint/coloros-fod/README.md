# ColorOS 16 FOD hotfix, read and adapted for OriginOS 7 (`x1s`)

This folder holds a download of the ColorOS 16 fingerprint hotfix, a
line-by-line description of it, an OriginOS-adapted script, the `x1s` circle
geometry recomputed from the S20 screen, and the SELinux rules to try one by
one.

The full reasoning is in
[docs/FINGERPRINT.md](../../../docs/FINGERPRINT.md), section 4.

## 1. Sources

### The hotfix (downloaded)

| Item | Value |
|---|---|
| Thread | [XDA 4805175](https://xdaforums.com/t/rom-port-16-coloros-16-0-5-port-for-galaxy-s20-series.4805175/), first post, by MiguelBarreto7669 |
| Link | <https://pixeldrain.com/u/uMXN9Vgp> |
| File name on pixeldrain | `S20Ultra_ColorOS16_Fix_Gestures_Fingerprint.zip` |
| Size | 14 023 bytes |
| SHA256 | `7d141d08c6119993ee0ff509b9a26b8b7b53bd8da13a643b60a3e2cd69468ab1` (see note) |
| Author in `module.prop` | `@sushnac` |
| Downloaded | 2026-12-12 |

Note: the SHA256 line above is the value measured on the downloaded copy. Run
`sha256sum` on your own copy before you rely on it.

The thread calls it "Hotfix if fingerprint circle dissapear" and adds
"zip name is s20u but works for all devices". One user reports on page 10
(post #181) that it works on `x1s` and not on `y2s`. Another user on page 2
reports a G981B where the circle appears but touching it does nothing. **So the
`x1s` result is one user's report, not a confirmation.**

### The rinusho rebuild (not downloaded)

| Item | Value |
|---|---|
| Thread post | [page 6, post #112](https://xdaforums.com/t/rom-port-16-coloros-16-0-5-port-for-galaxy-s20-series.4805175/page-6) |
| Link | <https://mocha.my/share/hMqbPsyjqtcA_stxqRLA9DSBw-Wexz8e> (also attached to the post) |
| File | `ColorOS-16.0.5-z3s-rinusho-enforcing-full-v2.zip`, 5.4 GB |
| Downloaded | **No.** A full 5.4 GB ROM does not fit the checkpoint budget of this workspace, and the link is a browser share page, not a direct file URL. |

What the post says, and nothing more:

- Fixes: data and cellular, brightness, "Experimental FOD in-rom fix".
- KernelSU-Next removed from the kernel; SELinux changed from permissive to
  **enforcing**.
- Written for the S20 Ultra Exynos (`z3s`, SM-G988B), where the hotfix comes from.
- The author then asks users of other models to check whether FOD works
  (post #116), so FOD is **not** confirmed on `x1s` in that build.

That build is the only source that claims an in-ROM FOD fix under enforcing
SELinux. Its contents are not public except as this zip. Everything below comes
from the small hotfix, which **is** public and readable.

## 2. Every file in the hotfix, and its role

Extracted copy: [`original/`](original/). The zip itself is not committed
(`*.zip` is in `.gitignore`); download it from the link above.

| File | Bytes | What it is | Role in the hotfix |
|---|---:|---|---|
| `module.prop` | 264 | KernelSU/Magisk module description | id `s20u_gestures_fingerprint_fix`, version v1.0, author `@sushnac`. Shows this is a module, not a ROM patch. |
| `META-INF/com/google/android/update-binary` | 3 516 | Shell installer | Runs in TWRP or in the Magisk app. Copies the module to `/data/adb/modules/s20u_gestures_fingerprint_fix`, copies `s20_init.sh` to `/data/adb/service.d/00_s20_fixes.sh`, and on a writable system writes `s20_init.sh` and the permission XML into `/system`. |
| `META-INF/com/google/android/updater-script` | 0 | Empty file (not stored here: it is empty) | Not an Edify script. This zip is driven by shell only. |
| `post-fs-data.sh` | 839 | Module stage 1 | `resetprop` for the navigation bar and for six fingerprint properties. Runs before `/data` is ready. |
| `service.sh` | 2 349 | Module stage 2 | After boot: sets the gesture settings, sends five commands to `/sys/class/sec/tsp/cmd`, mounts `/efs`, prepares `/data/vendor/biometrics`, starts the Samsung HAL. **This is the fingerprint part in its shortest form.** |
| `s20_init.sh` | 18 965 | Boot service | The full script, installed as `/data/adb/service.d/00_s20_fixes.sh`. Bind-mounts files from `/system/etc/s20_fixes` (HAL binary, `libeden_rt.so`, `libvpl.so`, overlays, `oplus_mock.jar`), clears the bootloader control block, mounts `/efs`, writes `cell_id`, sets a long list of properties, starts a guardian loop that restarts the DT2W helper and the HAL every 15 s. |
| `system/bin/s20_init.sh` | 18 965 | Same script, byte for byte (SHA256 `8b1b4a31…`) | Copy used by `update-binary` for `/system/bin` and `/data/adb/service.d`. Not stored twice here: `original/s20_init.sh` is that file. |
| `system/etc/permissions/com.oplus.software.fp.ultrasonic_support.xml` | 212 | Permission XML | Declares `com.oplus.software.fp.ultrasonic_support` and `oplus.software.fingerprint.ultrasonic_underwater_shutter`. Read by ColorOS only. |

### What the zip references but does not contain

These paths are used by `s20_init.sh` and are **not** in the zip. They come
from the ColorOS port's `/system/etc/s20_fixes`:

- `android.hardware.biometrics.fingerprint-service.samsung` (the HAL binary)
- `libeden_rt.so`, `libvpl.so` (vendor libraries, bind-mounted over
  `/vendor/lib64/`)
- `SystemUIFingerprintRes_16_0_HY.apk` (circle resources)
- `oplus_mock.jar`, `s20_dt2w`, camera configs, overlays

So the hotfix is **not self-contained**. On the ColorOS port these files exist
in the ROM. On OriginOS they may exist in the Samsung vendor, or not at all.
The script below checks them and says which are missing.

## 3. What the hotfix does, step by step

Only the fingerprint part. The rest of the module (navigation bar, battery
label "5000 mAh", fake `ro.boot.flash.locked=1`, `ro.boot.warranty_bit=0`,
`magisk --denylist`, log services stopped, camera configs) is **not** carried
over. It is unrelated to the sensor and it lies to the system.

| Step | Command in the hotfix | Why |
|---|---|---|
| 1. Mount EFS | `mount -o rw /dev/block/by-name/sec_efs /efs` | The sensor identity and calibration live on the Samsung EFS partition. A donor system does not mount it. |
| 2. Identity | copy `/efs/biometrics/meta/sensor_id` to `/data/vendor/biometrics/meta/`; write `cell_id` from `/sys/class/lcd/panel/cell_id` | The HAL expects them under `/data/vendor`, owned by `system`. |
| 3. Permissions | `chown -R system:system`, `chmod -R 770` on `/data/vendor/biometrics` **and** `/efs/biometrics` | The HAL runs as `system`. |
| 4. Properties | `sensor_type=ultrasonic`, `ro.vendor.fingerprint.type=udfps`, `sensor_location=540\|1792\|113`, `optical.iconlocation=811`, `optical.iconsize=226`, `iconnumber=1`, `gaia...=true` | Tells the donor framework the sensor type and where the circle goes. The `optical.*` and `gaia` props are OPPO/ColorOS names. |
| 5. Touch panel | `fod_enable,1` (also `fix_active_mode`, `aot_enable`, `aod_enable`, `spay_enable`) to `/sys/class/sec/tsp/cmd` | Puts the Samsung touch controller in fingerprint mode. Without it the circle shows but touches are not reported. |
| 6. HAL | `nohup /vendor/bin/hw/android.hardware.biometrics.fingerprint-service.samsung`, and the guardian loop restarts it every 15 s | The donor init does not start the Samsung HAL, or it exits. |
| 7. Feature XML | bind-mount `com.oplus.software.fp.ultrasonic_support.xml` into `/my_product/etc/permissions/` | Lets ColorOS Settings show the ultrasonic fingerprint UI. |

The hotfix does **not** touch the framework's sensor declaration
(`config_biometric_sensors`), the VINTF matrix, or the trustlet. Those remain
the open questions of the port, see `docs/FINGERPRINT.md` sections 3 and 5.

## 4. What is taken as-is, what is adapted, what is blind

| Item | Status | Note |
|---|---|---|
| EFS mount, `sensor_id`, `cell_id`, owner and mode | **As-is** | Same paths on any Samsung `x1s`. EFS is mounted read-only by the adapted script. |
| `/sys/class/sec/tsp/cmd` + `fod_enable,1` | **As-is** | Samsung touch driver, same node on the `x1s`. The exact command string is copied from the hotfix; the `x1s` coordinates are computed from the screen size. |
| Start the Samsung HAL | **As-is, name detected** | The hotfix hard-codes `android.hardware.biometrics.fingerprint-service.samsung`. ArtisanROM may ship `android.hardware.biometrics.fingerprint@2.3-service.samsung`. The adapted script finds whichever exists and starts it by its init service. |
| `libeden_rt.so`, `libvpl.so` | **As-is check** | They are vendor files. The hotfix bind-mounts them from the ColorOS system. On OriginOS the vendor copy is used; the script only reports if one is missing. |
| `persist.vendor.fingerprint.optical.*`, `sys.gaia...` | **Dropped by default** | OPPO/ColorOS properties. OriginOS does not run the OPPO fingerprint shim. Set `FOD_SET_OPLUS_PROPS=1` only if the phone shows OriginOS reads them. |
| `com.oplus.software.fp.ultrasonic_support.xml` | **Dropped** | Declares an OPPO feature name. vivo Settings does not read it. |
| `ro.vendor.fingerprint.sensor_location` | **Adapted** | Recomputed for the `x1s` panel, section 5. |
| SELinux | **Unknown** | The hotfix assumes a permissive or module context. Under enforcing, the rules in [`sepolicy/origin_fod.te`](sepolicy/origin_fod.te) are guesses to confirm one by one. |
| Guardian loop | **Adapted** | The hotfix restarts the HAL every 15 s forever. The adapted script starts it once and reports. A restart loop hides the reason the HAL exits. |
| Circle position | **Adapted blind** | The numbers are computed from the `z3s` anchor, not measured on an `x1s`. See section 5. |

## 5. Geometry for `x1s`

The hotfix values for `z3s`:

```
ro.vendor.fingerprint.sensor_location = 540|1792|113
persist.vendor.fingerprint.optical.iconlocation = 811
persist.vendor.fingerprint.optical.iconsize = 226
```

`x|y|radius` is in the resolution the system reports. The z3s port runs at
1080x2400: `x=540` is the centre, `y=1792`, `r=113`. The `iconlocation` is the
distance from the bottom edge in **native** pixels: `3200 - 1792*(3200/2400) =
811`. That equality is the check that the model is right. `iconsize` is the
diameter: `2*113 = 226`.

Recomputed for the `x1s` (1440x3200, 6.2 in), keeping the same physical
distance from the bottom edge and the same physical radius (a finger-sized
target):

| Value | `z3s` (anchor) | `x1s`, 1080x2400 | `x1s`, 1440x3200 |
|---|---|---|---|
| `sensor_location` | `540\|1792\|113` | **`540\|1723\|126`** | `720\|2298\|168` |
| `iconlocation` | 811 | **902** | 902 |
| `iconsize` | 226 | **252** | 336 |

The calculation is in [`calc-fod-geometry.py`](calc-fod-geometry.py); run it
with no argument to print every line. In short: `z3s` panel height 159.8 mm,
pixel pitch 0.04994 mm; the sensor sits 40.49 mm above the bottom edge and its
radius is 7.53 mm. `x1s` panel height 143.6 mm, pitch 0.04488 mm; 40.49 mm is
902 px, and 7.53 mm is 168 native px (126 at 1080x2400).

Honest limit: the real sensor is a hardware part. These values assume it sits
at the same physical distance from the bottom on both phones, which is
plausible but unmeasured. **Check on the phone** with `wm size`,
`dumpsys fingerprint`, and by touching the circle. If the circle is off by a
few millimetres, change `FOD_XYR` in [`fod-geometry.env`](fod-geometry.env)
and re-run.

## 6. The adapted script

[`originos-fod.sh`](originos-fod.sh) — POSIX shell, runs on the phone as root.

```sh
adb push originos-fod.sh fod-geometry.env /data/local/tmp/
adb shell su -c 'cd /data/local/tmp && sh originos-fod.sh check'
adb shell su -c 'cd /data/local/tmp && sh originos-fod.sh apply'
```

Modes:

| Mode | What it does |
|---|---|
| `check` | Read-only report: device, display, SELinux, HAL binary and init service, libraries, EFS, data dir, properties, touch node, recent denials. |
| `apply` | The six steps. Prints `[ ok ]`, `[ .. ]` or `[fail]` for each. |
| `boot` | Waits for `sys.boot_completed`, then applies, and logs to `/data/local/tmp/originos-fod.log`. For a boot service. |

To run it at each boot under KernelSU or Magisk, copy both files to
`/data/adb/service.d/` and add a wrapper `/data/adb/service.d/99-originos-fod.sh`:

```sh
#!/system/bin/sh
sh /data/adb/service.d/originos-fod.sh boot
```

Differences from the ColorOS module, all deliberate:

1. **HAL name is detected**, not hard-coded: `@2.3-service.samsung` or
   `fingerprint-service.samsung`, whichever the vendor ships.
2. **Start by init service** (`setprop ctl.start`) when an `.rc` names one,
   then fall back to running the binary. This keeps the SELinux domain right.
3. **No permissive SELinux**, no property faking, no unrelated tweaks.
4. **`/efs` is mounted read-only** by default (`FOD_EFS_RW=1` to change). The
   hotfix mounts it read-write and `chown`s it to `system`; that is a risk on a
   partition that holds the IMEI.
5. **No guardian loop.** One start, then a report. A loop hides the error.
6. **No OPPO properties or feature XML** by default.
7. **Geometry** in `fod-geometry.env`, so a correction is one line.

## 7. SELinux

[`sepolicy/origin_fod.te`](sepolicy/origin_fod.te) lists ten likely denials
with the exact rule to try, all commented out. The short list: framework to
HAL (`hal_client_domain`), HAL to `/efs`, HAL to `/data/vendor/biometrics`, HAL
to the TEE, HAL to its config, `su` to the touch node. Add one rule at a time,
only when the phone prints that denial.

## 8. Order of checks

1. Flash the ROM and boot it once. Run this script on a phone that already
   boots: otherwise you cannot tell what broke it.
2. `check` mode. Read the HAL line and the library lines. If the HAL binary is
   missing, stop: the fix is in the vendor, not here.
3. `apply`. Then Settings > Security > Fingerprint. Lock the screen and touch
   the circle.
4. `logcat -b all | grep -iE 'finger|bauth|biometric'` and
   `dmesg | grep 'avc: denied'`.
5. Reboot. If the sensor works only until the reboot, the script must run as a
   boot service (section 6).
6. If nothing happens at all, the framework does not know the sensor: go to
   `docs/FINGERPRINT.md` section 5 (plan A), not to this script.

Do not report "fingerprint works" without enroll **and** unlock after a
reboot.

## 9. Limits

- The `x1s` geometry is calculated from the screen size, not measured on the
  sensor.
- The hotfix was made for ColorOS 16 on `z3s`; its success there does not
  transfer to OriginOS.
- The kilobyte-scale hotfix does not contain the HAL, the TEE libraries or the
  circle resources. Those come from the vendor and the system.
- The rinusho 5.4 GB build was not downloaded, so its "FOD in-rom fix" is
  documented from the author's post only.
- The vivo framework may never declare a fingerprint sensor
  (`config_biometric_sensors`). In that case nothing here is enough; see plan A
  in `docs/FINGERPRINT.md`.
