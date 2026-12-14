# Feature status

This page says what the build puts in the image and what it checks before it
writes the zip. It gives no result from a phone: no page of this repository
claims one, in either direction.

## What the build carries

| Feature | What the build carries | Where it comes from |
|---|---|---|
| Boot chain | `boot.img` built from `kernel/`, pinned by SHA256 in `kernel/boot-pinned.txt`; `dtbo.img` from ArtisanROM Aether 4.0.2 | `ci/kernel-boot.sh`, `ci/build16.sh` |
| Display | vivo framework, Samsung composer HIDL 2.3, panel declared 1440x3200 at 60 and 120 Hz | vendor image, `docs/AFFICHAGE-HIDL.md` |
| Touch | Samsung touch driver | factory vendor image |
| Brightness | Samsung light sensor HAL | factory vendor image |
| Wi-Fi | Samsung vendor driver and its HIDL service | factory vendor image |
| Bluetooth | Samsung BCM stack | factory vendor image |
| Mobile data and calls | vivo RIL on the Samsung radio stack; the IMS service is vivo's | system image, `docs/TELEPHONIE.md` |
| VoLTE / VoWiFi | vivo IMS service, written for the vivo radio | system image |
| Sound | Samsung audio HAL; `audio_policy_configuration.xml` is copied unchanged | factory vendor image |
| Cameras | vivo `cameraserver` linked to `vendor.vivo.hardware.camera.provider@1.0.so`; the vendor declares camera provider 2.6 | `docs/CAMERA.md` |
| Flash (torch) | part of the camera HAL | factory vendor image |
| Fingerprint | Samsung sensor HAL 2.3 under the vivo framework | `docs/FINGERPRINT.md` |
| Face unlock | vivo framework | system image |
| Sensors | `sensors@2.1.so`, required by `cm7.xml` | factory vendor image |
| Fast charge | Samsung charger driver | factory vendor image |
| Always On Display | vivo service and Samsung service, on the same panel state | both images |
| NFC | Samsung NFC HAL | factory vendor image |
| microSD | kernel driver and vendor configuration | kernel, factory vendor image |

## Size budget

The build measures every image and writes the result in `reports/measure.txt`;
the size and the SHA256 of the zip go to `docs/ZIP.txt`. No size is copied
here: it changes at each build.

The shape is fixed by the phone, not by the build:

| Partition | Source |
|---|---|
| `system` | vivo X500, trimmed and rebuilt |
| `product` | vivo X500, rebuilt |
| `system_ext` | vivo X500, taken from the OTA payload |
| `vendor` | factory Samsung image of `x1s` |
| `odm` | factory Samsung image of `x1s` |
| `super` budget | `BOARD_SUPER_PARTITION_SIZE` for the partition, `BOARD_SAMSUNG_DYNAMIC_PARTITIONS_SIZE` for the logical group; the values are in `docs/PARTITIONS.md` |

The stock `system` is larger than the whole budget, so the build trims it in
`ci/build6.sh` and `ci/build9.sh` and compresses it with `mkfs.erofs -zlz4hc`.
The cut list lives in `ci/fit.txt`; the app list lives in `ci/debloat.txt` and
in `ci/build6.sh`. `ci/build12.sh` refuses the zip when the five images do not
fit in `super` with its margin.

## Checks the build runs

- `ci/build13.sh` mounts the five images with `mount -o loop,ro` and reads a
  label with `getfattr -n security.selinux`: `system`, `system_ext`,
  `product`, `vendor` and `odm` each return a `u:object_r:` label on every
  sampled file. A file without a label stops the run.
- The types are specific, not one catch-all: `bin/app_process64` →
  `zygote_exec`, `bin/toybox` → `toolbox_exec`,
  `etc/selinux/plat_file_contexts` → `file_contexts_file`, and `vendor`
  carries `vendor_file`, `vendor_apex_file` and `hal_audio_default_exec`.
- `product` is rebuilt with `mkfs.erofs --mount-point=/product
  --file-contexts`; the rules come from the product tree, else from the stock
  product image, else from `plat_file_contexts` with `/system` rewritten to
  `/product`.
- `super.img` is built at the full partition size and cut to leave the margin,
  inside the S20 budget. It is the file the zip installs.
- Before the zip is written, the build checks the size and SHA256 of every
  image, refuses a missing image or a changed copy, and puts `images.sha256`
  in the zip.
- `tools/erofs-compat/check-system-erofs.sh` reads the boot image of the same
  zip and refuses a system image that this kernel cannot mount.

## What usually breaks in cross-vendor ports

1. **Camera** — the vivo camera HAL is tied to vivo hardware. Most ports keep
   the Samsung HAL and lose the vivo camera app.
2. **IMS (VoLTE)** — vivo's IMS service expects vivo's radio stack.
3. **Fingerprint** — sensor firmware comes from the vendor; the framework side
   is vivo's. Both must agree.
4. **SELinux** — a rebuilt system image must keep its file labels, or the
   device never reaches the boot animation. The labels are checked at each
   build (see above), so this risk is lower.

## How to report a result

Open an issue with: model, build date, what happens, and the last 50 lines of
`adb logcat` or `/proc/last_kmsg`. One issue per feature.
