# Feature state

This page records what the build provides and what is missing in the files. It does not claim that the system boots, and it does not claim that it fails.

Sources: inspection of the vivo system images, the Samsung vendor, and the Android 17 manifests and code. Linked pages hold the detailed measurements.

## 1. Build content and missing parts

| Feature | Build provides | Missing or condition | Evidence |
|---|---|---|---|
| Boot chain | `boot.img` built from `kernel/` and pinned by SHA256 in `kernel/boot-pinned.txt`; `dtbo.img` from ArtisanROM Aether 4.0.2; patched `vbmeta` | The kernel must be permissive; otherwise RKP and Knox reboot the phone. | `ci/kernel-boot.sh`, `ci/build16.sh`, `docs/BOOT-PATCHES.md` |
| Security policy | Vendor level 30; system provides `mapping/30.0.cil` | The precompiled vendor policy and the mapping must match. | `docs/SEPOLICY.md` |
| Partitions | `system`, `product`, `vendor` and `odm` mounted; `system_ext` excluded from the fstab | See `docs/SYSTEM-EXT.md` for `system_ext`. | `vendor/etc/fstab.exynos990:6-9` |
| Display | vivo framework; Samsung HIDL 2.3 composer accepted by Android 17; panel declared 1440x3200 at 60 and 120 Hz | Resolution and density set in `build.prop` must match the panel. | `HidlComposerHal.cpp`, `docs/AFFICHAGE-HIDL.md` |
| Touch | Samsung touch driver in the vendor image | Dead zones and multi-touch are not set in the repository. | `vendor/etc/fstab.exynos990` |
| Brightness | Samsung light sensor HAL in the vendor image | None in the repository. | `docs/DISPLAY.md` |
| 120 Hz | FHD mode declared; Samsung vendor | Heat must be measured on the device. | `docs/DISPLAY.md` |
| Always On Display | vivo service and Samsung service in both images | Each layer has its own screen state. | `docs/DISPLAY.md` |
| Wi-Fi | Samsung vendor driver, HAL and HIDL service; `service-wifi.jar` (6 521 401 B) keeps `WifiHalHidlImpl`, `WifiChipHidlImpl` and `SupplicantStaIfaceHalHidlImpl` and logs "HIDL service available for the Wifi Vendor HAL" | The interface between the vivo framework and the Samsung vendor must provide the service. Without Wi-Fi or data the phone has no Internet access. | `service-wifi.jar`, `docs/VNDK-APEX.md` |
| Bluetooth | Samsung BCM stack in the vendor image; 54 `HIDL::IBluetoothHci` symbols in `libbluetooth_jni.so` | Same dependency as Wi-Fi. | `libbluetooth_jni.so` |
| USB and ADB | vivo `adbd` and the vendor USB service | None. ADB is also used to collect logs. | `docs/DIAG.md` |
| Mobile data and calls | Android 17 RIL tries HIDL `V1_6`, `V1_5`, `V1_4` before AIDL; Samsung radio stack | An `ImsService` bound to the framework and an operator `CarrierConfig`. | `RIL.java:728-754`, `docs/TELEPHONIE.md` |
| VoLTE and Wi-Fi calls | vivo IMS service, written for the vivo radio | The IMS stack depends on the vivo radio and on carrier support. | `docs/TELEPHONIE.md` |
| Audio | Same service name on both sides: `android.hardware.audio@6.0::IDevicesFactory/default`; vendor `audio_policy_configuration.xml` (9 122 B) declares `primary` 3.0 at line 8 and `a2dpsink` 2.0 at line 117, copied unchanged | None in the repository. | `vendor/etc/audio_policy_configuration.xml` |
| Sensors | `sensors@2.1.so` (185 680 B), required by `cm7.xml:632-635` | None in the repository. | `sensors@2.1.so` |
| Fast charging | Samsung charger driver in the vendor image | None in the repository. | Factory vendor image |
| NFC | Samsung NFC HAL in the vendor image | None in the repository. | Factory vendor image |
| microSD | Kernel driver and vendor configuration | None in the repository. | Kernel, factory vendor image |
| Cameras | vivo `cameraserver`; the vivo camera app is in the image (540 MiB); vendor declares camera provider 2.6; the binary knows 2.4 to 2.7 and links `camera.device@3.3` to 3.7 | The vivo path is hard-linked to a missing provider service; a third-party app such as GCam for Exynos is needed. | `docs/CAMERA.md` |
| Ultra wide and telephoto | Exposed by the Samsung vendor | Samsung hides direct access to the additional lenses. | `docs/CAMERA.md` |
| Flash (torch) | Part of the camera HAL in the vendor image | None in the repository. | Factory vendor image |
| Fingerprint | Samsung sensor HAL 2.3 under the vivo framework; sensor and secure chip in the vendor image | The bridge with the vivo framework is missing; the vivo TA does not run on the Exynos TEE. | `docs/FINGERPRINT.md` |
| Face unlock | vivo framework in the system image | None in the repository. | System image |
| Play Store | GApps `playstore` profile injected into `product` before `mkfs.erofs`, with privileged permissions | GApps must stay in `product` or `system_ext`; anywhere else no permission reaches the phone. Unlocked bootloader and patched `vbmeta` prevent Play certification. | `docs/GAPPS-MAGISK.md` |
| Root | Four methods: Magisk and APatch patch `boot.img`; KernelSU-Next and ReSukiSU are built into the kernel by `kernel/build-kernel.sh ROOT_DRIVER=…` | One method at a time; takeover depends on the kernel, Knox and RKP and is read from the log after a flash. | `docs/ROOT.md`, `docs/ROOT-MAGISK.md` |
| 3 GHz overclock | The build does not change frequencies. The kernel label announces 3016 MHz; ACPM limits the real value to about 2834 MHz. | A stable value near 2 GHz is expected; the undervolt was calibrated for One UI. | `docs/KERNEL.md` |
| vivo apps kept | The bloat removal lists keep the essential services. | The vivo OTA update would overwrite the port; do not start it. | `docs/DEBLOAT.md` |

### 1.1 Camera detail

`cameraserver` (4 498 312 B) is hard-linked to the vivo stack: `vendor.vivo.hardware.camera.provider@1.0.so` (218 552 B, in `system_ext/lib64`), `vivodevice`, `vif` and `vivoreprocess`. The service of that provider lives in the vivo vendor partition, which this port replaces with the Samsung vendor partition. Consequences:

- The vivo path `IVivoCameraProvider` does not find its service.
- The vivo camera app waits for its services.
- The standard HIDL path remains open. The Samsung vendor declares `android.hardware.camera.provider` 2.6; the binary knows 2.4 to 2.7 and links `camera.device@3.3` to 3.7.

GCam is the application to try. A lead for a phone test, with no guarantee: `persist.sys.nativecamera=1`, which starts the vivo `nativecamera` provider present in the system.

## 2. Missing in the files

- **Play certification.** An unlocked bootloader and patched `vbmeta` make Play Integrity refuse a certified device. The repository cannot change that.
- **VoLTE and VoWiFi.** The vivo IMS waits for the vivo radio.
- **The vivo camera app.** Section 1.1 gives the dependency. The Samsung camera or GCam uses the HIDL path; the vivo app waits for its services.
- **Wi-Fi without a vendor service.** The framework can talk to the service; without the service there is nothing to reach. Without Wi-Fi or data, the phone has no Internet access.
- **Fast charging, NFC, microSD card, Always On Display, face unlock.** These depend on the Samsung vendor; the repository does not configure them.
- **The vivo OTA update.** It would overwrite the port. Do not start it.

## 3. Installer behaviour

- The installer writes the five logical partitions through `/dev/block/mapper/<name>`, inside the `super` table that `super.img` carries. The zip writes `super` in full, table included, then `boot`, then `dtbo`. It writes no bootloader, recovery, `vbmeta`, `metadata`, modem or EFS.
- Before the first write it resolves the five devices, reads the real partition size and compares it with the image. A failed check stops the install with code 30 to 41.
- After writing, it reads each partition back and compares the SHA256 with `images.sha256`.
- It backs up `boot` and `dtbo` before the first write, on the memory card and in internal storage (`docs/INSTALL.md`).
- Rollback of the boot needs no PC: TWRP > `Install Image` > `boot.img`, then `dtbo.img`, then `Format Data`. System partitions keep the ROM. A full return to Samsung firmware needs Odin and a PC.
- The zip does not replace recovery.

### 3.1 Two precautions

- **Never remove `system_ext/lib64/vendor.vivo.hardware.camera.*.so`.** `cameraserver` links them as `NEEDED`; without them it does not load. Keep them even if the vivo camera app is removed.
- **Neutralisation cuts `.rc` files only.** `hw/vivo/targets/services-off.tsv` lists 22 files of `/system/etc/init`; `neutralize-boot-services.sh --apply` renames them to `.rc.off` and moves packages. No `.so` is touched. Do not extend that list to libraries.

## 4. Size budget

The build measures every image and writes the result to `reports/measure.txt`; the size and SHA256 of the zip go to `docs/ZIP.txt`.

| Partition | Source |
|---|---|
| `system` | vivo X500, trimmed and rebuilt |
| `product` | vivo X500, rebuilt |
| `system_ext` | vivo X500, taken from the OTA payload |
| `vendor` | Factory Samsung image of `x1s` |
| `odm` | Factory Samsung image of `x1s` |
| `super` budget | `BOARD_SUPER_PARTITION_SIZE` for the partition; `BOARD_SAMSUNG_DYNAMIC_PARTITIONS_SIZE` for the logical group; values in `docs/PARTITIONS.md` |

The stock `system` is larger than the whole budget. `ci/build6.sh` and `ci/build9.sh` trim it; `mkfs.erofs -zlz4hc` compresses it. The cut list is in `ci/fit.txt`; the application list is in `ci/debloat.txt` and `ci/build6.sh`. `ci/build12.sh` refuses the zip when the five images do not fit in `super` with its margin.

## 5. Checks the build runs

- `ci/build13.sh` mounts the five images with `mount -o loop,ro` and reads labels with `getfattr -n security.selinux`: `system`, `system_ext`, `product`, `vendor` and `odm` return a `u:object_r:` label on every sampled file. A file without a label stops the run.
- The types are specific: `bin/app_process64` → `zygote_exec`, `bin/toybox` → `toolbox_exec`, `etc/selinux/plat_file_contexts` → `file_contexts_file`; `vendor` carries `vendor_file`, `vendor_apex_file` and `hal_audio_default_exec`.
- `product` is rebuilt with `mkfs.erofs --mount-point=/product --file-contexts`. Rules come from the product tree, else from the stock product image, else from `plat_file_contexts` with `/system` rewritten to `/product`.
- `super.img` is built at the full partition size and cut to leave the margin, inside the S20 budget. The zip installs that file.
- Before writing the zip, the build checks the size and SHA256 of every image, refuses a missing image or a changed copy, and puts `images.sha256` in the zip.
- `tools/erofs-compat/check-system-erofs.sh` reads the boot image of the same zip and refuses a system image that this kernel cannot mount.

## 6. Common failures in cross-vendor ports

1. **Camera.** The vivo camera HAL depends on vivo hardware. Most ports keep the Samsung HAL and lose the vivo camera app.
2. **IMS (VoLTE).** The vivo IMS service expects the vivo radio stack.
3. **Fingerprint.** Sensor firmware comes from the vendor; the framework comes from vivo. Both sides must agree.
4. **SELinux.** A rebuilt system image must keep its file labels, or the device does not reach the boot animation. The build checks the labels at each run.

## 7. Reporting a result

Open one issue per feature with the model, build date, observed behaviour, and the last 50 lines of `adb logcat` or `/proc/last_kmsg`.

## See also

- Current measured state: [STATE.md](STATE.md)
- Forecast and limits: [FEASIBILITY.md](FEASIBILITY.md)
- Root methods: [ROOT.md](ROOT.md), [ROOT-MAGISK.md](ROOT-MAGISK.md)
- GApps: [GAPPS-MAGISK.md](GAPPS-MAGISK.md)
