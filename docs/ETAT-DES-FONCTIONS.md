# Feature state: what the build provides, and what is missing

Everything comes from reading files: the images of the vivo system, the Samsung
vendor, the Android 17 code. This document says what the build puts in place
and what is missing in the files. It settles nothing about the phone: it does
not announce a boot, and it does not refuse one either.

This document gathers the measurements of the work: [`VNDK-APEX.md`](VNDK-APEX.md),
[`VENDOR-INIT.md`](VENDOR-INIT.md), [`AFFICHAGE-HIDL.md`](AFFICHAGE-HIDL.md),
[`SYSTEM-EXT.md`](SYSTEM-EXT.md), [`PRODUCT.md`](PRODUCT.md),
[`HAL-HIDL-ET-AIDL.md`](HAL-HIDL-ET-AIDL.md), [`TELEPHONIE.md`](TELEPHONIE.md)
and [`CAMERA.md`](CAMERA.md).

## 1. What the build puts in the image

| Feature | What the build provides | One-line evidence |
|---|---|---|
| Boot chain | `boot.img` built from `kernel/`, hash pinned in `kernel/boot-pinned.txt`; `dtbo` from ArtisanROM; patched `vbmeta` | `ci/kernel-boot.sh`, `ci/build16.sh`; in CI the five images mount and every file has a SELinux label (`STATUS.md`) |
| Display | the vivo framework and the HIDL 2.3 composer of the vendor, accepted by Android 17 | `HidlComposerHal.cpp` |
| Security policy | vendor level 30, the system provides `mapping/30.0.cil` | `docs/SEPOLICY.md` |
| Partition mounts | `system`, `product`, `vendor`, `odm` mounted; `system_ext` out of the fstab | `vendor/etc/fstab.exynos990:6-9` |
| adb | `adbd` of the vivo system and the USB service of the vendor | `docs/DIAG.md` |
| Wi-Fi | `service-wifi.jar` (6 521 401 B) keeps `WifiHalHidlImpl`, `WifiChipHidlImpl`, `SupplicantStaIfaceHalHidlImpl` and logs "HIDL service available for the Wifi Vendor HAL" | `service-wifi.jar` |
| Bluetooth | 54 `HIDL::IBluetoothHci` symbols in `libbluetooth_jni.so` | `libbluetooth_jni.so` |
| Telephony and data | the Android 17 RIL tries HIDL `V1_6`, `V1_5`, `V1_4` before AIDL | `RIL.java:728-754` |
| Audio | same names on both sides: `android.hardware.audio@6.0::IDevicesFactory/default`; `vendor/etc/audio_policy_configuration.xml` (9 122 B) declares `primary` 3.0 (line 8) and `a2dpsink` 2.0 (line 117), which we do not modify | `audio_policy_configuration.xml` |
| Camera | the vivo path is hard-linked; the Samsung HIDL 2.6 path remains possible: see `CAMERA.md` | `cameraserver`, `CAMERA.md` |
| Sensors | `sensors@2.1.so` (185 680 B), required by `cm7.xml:632-635` | `sensors@2.1.so` |
| Fingerprint | vivo framework and Samsung HAL 2.3; the link between the two is still to be written | `FINGERPRINT.md` |
| Play Store | GApps injected into `product` before `mkfs.erofs` | `GAPPS-MAGISK.md` |
| Root | `boot.img` patched by Magisk | `ROOT-MAGISK.md` |
| vivo apps kept | the bloat removal list keeps the essential services | `DEBLOAT.md` |

### 1.1 Camera detail

`cameraserver` (4 498 312 B) is hard-linked to the vivo stack:
`vendor.vivo.hardware.camera.provider@1.0.so` (218 552 B, in
`system_ext/lib64`), `vivodevice`, `vif`, `vivoreprocess`. The **service** of
that provider lives in the vivo vendor partition, which we replace with the
Samsung one. Three consequences:

- the vivo path `IVivoCameraProvider` does not find its service;
- the vivo camera app waits for its services;
- the standard HIDL path stays open: our vendor declares
  `android.hardware.camera.provider` **2.6**, and the binary knows 2.4 to 2.7
  and links `camera.device@3.3` to `3.7`.

GCam is the app to try. A lead to test on the phone, with no guarantee:
`persist.sys.nativecamera=1`, which starts the vivo `nativecamera` provider
present in the system.

## 2. What is missing in the files

- **Play certification.** Unlocked bootloader and patched `vbmeta`: Play
  Integrity refuses a "certified device". The repository cannot change that.
- **VoLTE and VoWiFi.** The vivo IMS waits for the vivo radio.
- **The vivo camera app.** See section 1.1. The Samsung camera or GCam go
  through the HIDL path; the vivo app waits for its services.
- **Wi-Fi without a vendor service.** The system knows how to talk to it; if
  there is no service in front, there is nothing to reach. And without Wi-Fi or
  data, the phone has no Internet at all.
- **Fast charging, NFC, the microSD card, Always On Display, face unlock.**
  These points go through the Samsung vendor; the repository does not set them.
- **The vivo OTA update.** It would overwrite the port; do not start it.

## 3. What the installer does

- **It writes the five logical partitions, `boot` and `dtbo`.** The five images
  go into `/dev/block/mapper/<name>`, inside the `super` table that
  `super.img` carries. The zip writes `super` in full, table included, then
  `boot`, then `dtbo`. It writes no bootloader, no recovery, no `vbmeta`, no
  `metadata`, no modem, no EFS.
- **It checks before it writes.** It resolves the five devices, reads the real
  size of each partition and compares it with the image; a check that fails
  stops everything before the first write, with a code from 30 to 41.
- **It reads back after the write.** Each partition is read back and its sha256
  is compared with `images.sha256`.
- **`boot` and `dtbo` are backed up before the first write**, on the memory
  card and in internal storage (`docs/INSTALL.md`).
- **The rollback needs no PC for the boot**: TWRP, `Install Image`, `boot.img`,
  then `dtbo.img`, then `Format Data`. The system partitions keep the ROM; a
  full return to the Samsung firmware needs Odin and a PC.
- **The recovery stays usable**: the zip does not replace it.

### 3.1 Two precautions not to forget

- **Never remove `system_ext/lib64/vendor.vivo.hardware.camera.*.so`.** Without
  them, `cameraserver` does not even load: they are `NEEDED` links of the
  binary, not options. Keep them even if the vivo camera app is removed.
- **Neutralisation only cuts `.rc` files.**
  `hw/vivo/targets/services-off.tsv` lists 22 files of `/system/etc/init`;
  `neutralize-boot-services.sh --apply` renames them to `.rc.off` and moves
  packages. No `.so` is touched. Do not extend that list to libraries:
  disabling a service must not take its library with it.

## 4. How to read the columns

- **What the build provides**: the files, services and configurations present
  in the images produced by this repository.
- **Evidence**: the file, the line or the script that establishes the line. A
  line without file evidence does not go into this table.

Nothing here describes a device result: this document says neither that the
system boots, nor that it does not.
