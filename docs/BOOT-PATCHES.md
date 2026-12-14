# Boot patches: the exact list

State on 2026-12-12. The scripts were tried on a test tree and on a small DEX
built for the occasion. This document says what must be changed, why, and what
breaks without the change. The files of release `v0.1.0-pre` were measured: see
§4. The tools are in [`hw/boot/`](../hw/boot/README.md).

Marking:

- **certain**: read in AOSP, in a published source or in a file of the
  repository.
- **probable**: follows from a certain fact, not seen on that device.
- **to test**: asks for the phone.

The `system/...` paths are the ones of the extracted tree. On the phone, the same
file is under `/system/...`.

---

## 1. The list, one line per patch

| # | Exact file | What the original does | What to change | Symptom if not done | Source |
|---|---|---|---|---|---|
| 1 | `system/bin/init` | First and second stage of the boot: mounts `/system`, `/vendor`, reads the SELinux policy, starts the services. The vivo version waits for the partition table and the vivo `fstab`. | Put the `init` adapted to the Samsung `x1s` mapped-boot (same base as the `vendor`). Same Android version if possible. **Probable**, provenance not proven. | Block at the second screen, or reboot loop after the logo. The first stage fails before `logcat`, so no Android log. | [1], [3] |
| 2 | `system/lib64/libfs_mgr.so` | Mounts the partitions, checks `dm-verity`, handles `fstab` and `overlayfs`. It is a private library, without a stable interface. | Put the `x1s` copy that goes with the `init` above. Do not mix two versions. **Probable**. | `Failed to mount /system`, `Invalid argument` on `/data`, or reboot before the second stage. | [1], [2] |
| 3 | `system/lib64/libfs_mgr_binder.so` | Variant of `libfs_mgr` for the second stage. It passes the `libfiemap` and `overlayfs` calls to `gsid` by binder. | Put the `x1s` copy of the same base. **Probable**. | `CANNOT LINK EXECUTABLE`, symbol missing in `system_server` or `installd`, or `adb remount` and the dynamic updates that fail. | [1], [2] |
| 4 | `system/system/app/Vivo3rdAlgoService` (whole folder) | vivo ISP algorithm service, called by the camera and the gallery. It waits for libraries and a vivo ISP. | Remove the folder. **Certain** for the method, seen in a published port. | The gallery opens and freezes. The service loops and fills `logcat`. | [1] |
| 5 | `system/framework/services.jar`, class `com.android.server.display.LogicalDisplayMapper`, method `updateLogicalDisplaysLocked()V` | Recomputes the logical displays when a display changes state or rotation. On unknown hardware, the rotation logic can raise an exception in `system_server`. | Put `return-void` at the start of the method. The recomputation no longer happens. **Measured**: `updateLogicalDisplaysLocked()V` is in the jar of `v0.1.0-pre` (§4.5). | Software reboot after the boot animation, or at each rotation change. | [1] |
| 6 | `system/framework/framework.jar`, class `android.os.vibrator.PrebakedSegment`, method `getEffectId()I` | Returns the identifier of a prebaked effect: `0` = click, `1` = double click, `2` = tick. `VibratorController.on(JJLandroid/os/vibrator/PrebakedSegment;)J` calls that method, converts the result to `long` and sends it to the HAL (`VibratorController.smali`, `classes3.dex`, line 900). | Make it return `0`: the HAL gets the generic effect instead of the vivo identifier. **Measured**: `getEffectId` does not exist in `VibratorController`; the target is `PrebakedSegment.getEffectId()I` (§4.5). Fallback: `VibratorController.on(JJLandroid/os/VibrationEffect$VendorEffect;)J` in `services.jar`. | A vibration that lasts or buzzes endlessly. After the patch, the vivo effect is lost: the vibration becomes the generic effect. | [1] |
| 7 | `system/etc/vintf/compatibility_matrix.xml` | The Android 17 matrix (FCM 202604) requires the AIDL radio in version 3 to 5. The Samsung `x1s` `vendor` exposes HIDL 1.4/1.5. | Remove the AIDL requirement and add the HIDL entries `radio` 1.4, `radio.config` 1.1, `sap` 1.2. The tool exists already: `hw/ims/vintf/patch_fcm_radio.py`. **Certain**. | `checkvintf` reports an incompatibility. `system_server` can refuse the HAL: no network, no SIM, no call. | [4], [7] |
| 8 | `system/priv-app/imsservice/imsservice.apk`, `system/etc/permissions/privapp-permissions-*.xml`, resource `config_ims_mmtel_package` | The vivo framework binds its own IMS service. The Samsung IMS service is a Samsung system APK, Samsung signed, with `android.uid.system`. | Two paths: (a) Samsung APK patched for AOSP, 163 smali files; (b) keep the vivo IMS service and make it speak to the Samsung RIL. The kit copies (a) if it is given. The binding by `config_ims_mmtel_package` stays manual. **Hard**. | No VoLTE. The call falls back to CS, or fails when there is no CS left. `dumpsys telephony.registry` shows `NOT_REGISTERED`. | [4], [5], [6] |

---

## 2. What each tool does

| Script | Patches | Proof given by the script |
|---|---|---|
| `hw/boot/01-boot-triplet.sh` | 1, 2, 3 | The three files come from an explicit source tree. Each is inspected: 64-bit AArch64 ELF, type, `SONAME`, libraries required, Android marker, SDK of both `build.prop`. Verdict per file before any write. |
| `hw/boot/02-vivo-services.sh` | 4 | The folder exists before, it is moved to `.boot-kit/backup/`, then absent. |
| `hw/boot/03-framework-smali.sh` | 5, 6 | The DEX is decompiled, the method is modified, the DEX is compiled again, read again, and the instruction is found. The jar passes `unzip -t` and keeps its number of entries. |
| `hw/boot/04-radio-ims.sh` | 7, 8 | The matrix holds the HIDL entry after the patch. The IMS APK declares `android.telephony.ims.ImsService`. |
| `hw/boot/verify-boot-kit.sh` | all | Reads the state again, compares the SHA-256, checks the smali patches with `baksmali` when it is there. Writes nothing. |

A script fails if the target does not exist. Example: `01` stops if
`system/bin/init` is missing. It does not create the file. Same for `02`: a
missing target without a state line is an error, not a success.

`01` and `03` accept `--only` or `--list-candidates` to work on a single file or
read without writing. Those are the two modes to use first.

---

## 3. The boot trio: which files, from where

**What is replaced** (exact list):

| File in the tree | Role | Mandatory |
|---|---|---|
| `system/bin/init` | first and second stage | yes |
| `system/lib64/libfs_mgr.so` | mount, verity, `fstab` | yes |
| `system/lib64/libfs_mgr_binder.so` | second stage mount by binder to `gsid` | yes |
| `system/lib/libfs_mgr.so` | 32-bit variant | only if the system and the source have it |
| `system/lib/libfs_mgr_binder.so` | 32-bit variant | only if the system and the source have it |

**Proposed provenance**: the `system` image of ArtisanROM Aether 4.0.2 for `x1s`,
the one that boots on that phone already. It is the only base known to mount the
`super` and the `vendor` of that model. The three files are in that image at the
paths above.

**Confidence level: probable, not proven.**

- That base is known to boot on `x1s`. That is certain: the pack is published
  for that model.
- Whether its `init` and `libfs_mgr` are built for Android 17 is not known.
  `docs/SOURCES.md` does not give the Android version of ArtisanROM. A private
  library from another version is the main risk.
- AOSP says that `libfs_mgr` has **no stable interface** and must not be a
  `vendor` library ([2]). A mix of Android 16 `init` and Android 17 system can
  therefore break at the second stage.

**Inspection before replacement.** `01-boot-triplet.sh` replaces nothing without
reading the candidate first:

| Check | Tool | Verdict if wrong |
|---|---|---|
| ELF, 64-bit, AArch64 | `readelf -h` | incompatible |
| class and machine identical to those of the replaced file | `readelf -h` | incompatible |
| no glibc dependency (`libc.so.6`, `ld-linux*`) | `readelf -d` | incompatible |
| each required library exists in a `lib64` of the tree | `readelf -d` | incompatible |
| `init`: executable, without interpreter, static | `readelf -h -l -d` | doubtful |
| `libfs_mgr*`: type `DYN`, `SONAME` equal to the file name | `readelf -d` | doubtful or incompatible |
| Android marker in `init` (`ro.vendor.api_level`) | `grep -a` | doubtful |
| SDK of the source against SDK of the tree | `build.prop` | doubtful |

Three verdicts: `COMPATIBLE`, `DOUTEUX`, `INCOMPATIBLE`. A `DOUTEUX` is installed
only with `--accept-risky`. An `INCOMPATIBLE` never is. If no file is
`COMPATIBLE`, the script stops without writing anything.

The Android version is not read in a stripped binary. The script takes it from
the `build.prop` of the source and from the one of the tree. Without both, it
answers `DOUTEUX` and says why.

**One file at a time.** `init` loads `libfs_mgr` at its start: the two form a
pair. Replacing a single file therefore shows which component speaks first, not
who is guilty. It is still the only way to see a change of symptom.

```sh
# the trio, one file per test
bash hw/boot/01-boot-triplet.sh --tree out --source /src --only libfs_mgr --apply
bash hw/boot/01-boot-triplet.sh --tree out --only libfs_mgr --revert

bash hw/boot/01-boot-triplet.sh --tree out --source /src --only init --apply
bash hw/boot/01-boot-triplet.sh --tree out --only init --revert
```

After each test: `adb shell getprop sys.boot_completed`. Expected return `1`. If
the phone stays at the logo, roll back before the next test.

**Test method, without breaking the phone:**

1. Run a simulation first: `bash hw/boot/01-boot-triplet.sh --tree out
   --source /src`. Read the verdicts.
2. First boot: keep `ro.hw_timeout_multiplier=10` (already in
   `hw/core/props/10-core-port.prop`).
3. Change one file per test only, in the order `libfs_mgr`, `init`,
   `libfs_mgr_binder`. Note each test.
4. A useful log arrives only if the second stage starts:
   `adb shell dmesg | grep -i -E 'fs_mgr|init'`,
   `adb shell getprop sys.boot_completed`.

**If the provenance is wrong**: look for the same trio in an Android 17 base
confirmed for `x1s`, or in a vivo/Flyme port that already booted on a neighbour
Samsung (S10, A24). Do not take the trio of another model: the partition table
and the `dtbo` change.

---

## 4. Measurements on the real files

The files of release `v0.1.0-pre` were read. They come from the zip
`OriginOS7-S20.zip.part00` to `part03`, read by HTTP ranges (`curl -r`): the zip
was never downloaded whole. What follows is measured on those bytes, not
deduced.

### 4.1 Extraction and check

| Object | Measure |
|---|---|
| `super.img` entry of the zip | deflate, 7 585 898 606 bytes compressed, 9 382 658 048 decompressed |
| stream check | CRC32 `0xf48a13bb`, equal to the CRC of the zip entry; exact length |
| LP image header | geometry `0x616c4467` at 4096 (`metadata_max_size` 65536, 2 slots); `LP_METADATA_HEADER` headers at 12288, 77824, 143360, 208896 |
| `system` | offset 1 048 576, 7 258 865 664 bytes, EROFS, `blkszbits` 12, 1 772 184 blocks |
| `system_ext` | offset 7 260 340 224, 357 175 296 bytes |
| `product` | offset 7 617 904 640, 391 098 368 bytes |
| `vendor` | offset 8 009 023 488, 1 072 431 104 bytes |
| `odm` | offset 9 081 716 736, 540 672 bytes |
| check of `system` | sha256 `376f39c8ae9c68589907dff17f326549814a63dbd44ac3684e44911f9c7b8c59`, equal to the `system.img` line of `images.sha256` in the zip |

The offsets are those of the start of the EROFS image of each partition in
`super.img` (EROFS superblock at +1024). `fsck.erofs` 1.9.4 read the image
without error; the files below were copied with `dump.erofs --cat`.

### 4.2 Real Android version of the tree

| File | Key | Measured value |
|---|---|---|
| `system/build.prop` | `ro.build.version.sdk` | `37` |
| | `ro.build.version.sdk_full` | `37.0` |
| | `ro.build.version.release` | `17` |
| | `ro.system.build.fingerprint` | `vivo/PD2609/PD2609:17/CP2A.260605.016/260919185055:user/release-keys` |
| | `ro.build.date` | `Sat Sep 19 18:50:55 CST 2026` |
| | `ro.product.model` / `ro.product.device` | `S20` / `x1s` |
| `vendor/build.prop` | `ro.vendor.build.version.sdk` | `30` |
| | `ro.vendor.build.version.release` | `11` |
| | `ro.vendor.build.fingerprint` | `samsung/x1sxxx/x1s:11/RP1A.200720.012/G981BXXSNHYB1:user/release-keys` |
| | `ro.board.platform` | `universal990` |
| | `ro.product.first_api_level` | `29` |
| `odm/etc/build.prop` | `ro.odm.build.version.sdk` | `30` (same Samsung base, `G981BXXSNHYB1`) |

Consequences, plainly:

- The system is **Android 17, SDK 37**, built for a vivo `PD2609`.
- The `vendor` and the `odm` are the **Samsung Android 11, SDK 30** base, for
  `SM-G981B` / `x1s`. It is not a vivo base.
- `ro.vendor.api_level` is absent from the three `build.prop`. The `init` reads
  that property (see 4.3), but its value comes from elsewhere: not measured
  here.
- `product/build.prop` and `system_ext/build.prop` could not be read: the inode
  of those files is beyond the 32 MiB of each partition that were captured. That
  does not change the version of the tree: it is given by `system`, `vendor` and
  `odm`, which are complete.

