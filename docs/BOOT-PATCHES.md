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

### 4.3 Verdict of the trio

Command, on the extracted tree and on its own files (`--source` = the files of
the tree: it is a coherence check of the image, not a test of a foreign trio):

```sh
bash hw/boot/01-boot-triplet.sh --tree out --source out
```

| File | Verdict | Measures and reason |
|---|---|---|
| `system/bin/init` | **DOUTEUX** | ELF64 AArch64, `DYN` (PIE), has an interpreter, 19 `NEEDED` including `libfs_mgr.so`; marker `ro.vendor.api_level`. Reason of the verdict: "has a program interpreter (not a standalone init); links 19 shared library(ies); AOSP init is static". SDK 37 on both sides. 3 876 048 bytes, sha256 `4de76423…3b110e`. |
| `system/lib64/libfs_mgr.so` | **COMPATIBLE** | `DYN`, `SONAME libfs_mgr.so`, 13 `NEEDED`, all present in `system/lib64` of the tree, SDK 37 on both sides. 752 048 bytes, sha256 `b5de9160…09d3ecfb`. |
| `system/lib64/libfs_mgr_binder.so` | **COMPATIBLE** | `DYN`, `SONAME libfs_mgr_binder.so`, 15 `NEEDED`, all present, SDK 37 on both sides. 851 464 bytes, sha256 `84444bce…67e2de9a`. |

The `DOUTEUX` of `init` is not a defect of the image: it is the AOSP rule of
the script ("init is static") that does not hold for that vivo `init`, which is
dynamic. The important fact is elsewhere:

- `init` imports **82 symbols defined by `libfs_mgr.so`** (out of 644 undefined
  symbols in total). The trio is a linked set: a foreign `libfs_mgr.so` must
  export those 82 symbols, otherwise the link fails at boot, before any Android
  log.
- The `vendor` carries `etc/fstab.exynos990`, which declares `system`, `product`,
  `vendor` and `odm` in logical EROFS with `first_stage_mount` and `avb`. It is
  the form that `init` expects. That removes the objection "the vivo init waits
  for a vivo fstab"; it does not prove that the mount succeeds.

No file is `INCOMPATIBLE`. The trio of the image therefore has no reason to be
replaced. If a foreign trio is tried one day, the check that decides is the one
of the symbols, before any flash:

```sh
# the symbols that this init expects from libfs_mgr
readelf --dyn-syms -W system/bin/init | awk '$7=="UND"{print $8}' \
    | sed 's/@.*//' | LC_ALL=C sort -u > /tmp/init-und
# those that the candidate exports
readelf --dyn-syms -W /cand/libfs_mgr.so | awk '$7!="UND"{print $8}' \
    | sed 's/@.*//' | LC_ALL=C sort -u > /tmp/cand-def
comm -23 /tmp/init-und /tmp/cand-def | grep -E 'fs_mgr|FstabEntry|Fbe'
```

One line in output is enough to refuse the candidate. Then only:
`bash hw/boot/01-boot-triplet.sh --tree out --source /cand --only libfs_mgr`,
which checks the `NEEDED`, the `SONAME` and the SDK as well.

### 4.4 Fingerprint contract

```sh
python3 hw/fingerprint/verify/read-contract.py \
    --framework-res system/framework/framework-res.apk \
    --services system/framework/services.jar
```

| Fact | Value |
|---|---|
| dex in `services.jar` | `classes.dex` to `classes4.dex` |
| id of `array/config_biometric_sensors` | `0x01070035` |
| current entries | `0:2:15`, `1:8:4095` |
| fingerprint entries (modality 2) | `0:2:15` |
| overlayable resource | `unknown` (the tool does not read the overlayable section of that APK) |
| HIDL fingerprint client in `services.jar` | **yes** |
| vivo HAL names | none |

**Plan: B.** The framework declares a fingerprint sensor already. Do not build
the overlay. The next step is `hw/fingerprint/vintf/` and
`hw/fingerprint/sepolicy/`, then `probe.sh`. The `unknown` on "overlayable"
does not matter: plan B places no overlay.

### 4.5 Candidate methods in the real `services.jar`

```sh
bash hw/boot/03-framework-smali.sh --tree out --target display --list-candidates
bash hw/boot/03-framework-smali.sh --tree out --target vibration --list-candidates
```

`LogicalDisplayMapper` (filter on the name only):

| # | Name and signature |
|---|---|
| 1 | `createNewLogicalDisplayLocked(Lcom/android/server/display/DisplayDevice;I)Lcom/android/server/display/LogicalDisplay;` |
| 2 | `updateLogicalDisplaysLocked(I)V` |
| 3 | `updateLogicalDisplaysLocked(IZ)V` |
| 4 | `updateLogicalDisplays()V` |
| 5 | `updateLogicalDisplaysLocked()V` |

The method aimed at by patch 5 exists: `updateLogicalDisplaysLocked()V` (entry 5).
Patch 5 is therefore applicable with `--method updateLogicalDisplaysLocked
--signature '()V'`.

`VibratorController` (filter on the name only):

| # | Name and signature |
|---|---|
| 1 | `isVibrating(Lcom/android/server/vibrator/HalVibrator$State;)Z` |
| 2 | `isVibrating()Z` |
| 3 | `isVibratorInfoLoadSuccessful()Z` |
| 4 | `registerVibratorStateListener(Landroid/os/IVibratorStateListener;)Z` |
| 5 | `unregisterVibratorStateListener(Landroid/os/IVibratorStateListener;)Z` |

**`getEffectId` does not exist in `VibratorController`.** The string is absent
from three of the four dex too (0 occurrence in `classes.dex`, `classes2.dex`,
`classes4.dex`). The only `getEffectId` of `classes3.dex` belongs to
`Landroid/os/vibrator/PrebakedSegment;` (and to `ExtPrebakedSegment`), and
`VibratorController.smali` calls it at line 900, in
`on(JJLandroid/os/vibrator/PrebakedSegment;)J`.

**Target kept for patch 6: `PrebakedSegment.getEffectId()I`, in
`framework.jar`.** Three reasons:

1. It is the value that becomes the `long` sent to the HAL, at the exact place
   the source describes (`getEffectId` then `int-to-long`, [1]).
2. Two callers read that value: `VibratorController.on(…PrebakedSegment)J` and
   `PerformPrebakedVibratorStep`. Patching the method covers both. Patching a
   single caller covers that caller only.
3. `on(…VendorEffect)J` sees the `VendorEffect` effects only. A prebaked effect
   goes by another path, so that fallback does not cover the case described by
   the source.

Candidates of `PrebakedSegment` (filter `effect`, name only):

| # | Name and signature |
|---|---|
| 1 | `isValidEffectStrength(I)Z` |
| 2 | `applyEffectStrength(I)Landroid/os/vibrator/PrebakedSegment;` |
| 3 | `applyEffectStrength(I)Landroid/os/vibrator/VibrationEffectSegment;` |
| 4 | `getEffectId()I` |
| 5 | `getEffectStrength()I` |

The `vibration` target of `03` now aims at `framework.jar`, with the filter
`^geteffectid$`: one candidate only, so no `--method` to pass.

Measured on the real `framework.jar` (55 040 417 bytes):

- the method exists: `.method public blacklist getEffectId()I`;
- `--apply` writes the patch, the DEX read again holds `const/16 v1, 0x0` and
  `return v1`;
- `--revert` gives a `framework.jar` identical: sha256
  `ed41413d7ec4b8e43bfc9424a451dfc6d8922e4b5a4e35745129224ae600c29a` before and
  after.

**Fallback solution, not implemented**: `services.jar`, class
`com.android.server.vibrator.VibratorController`, method
`on(JJLandroid/os/VibrationEffect$VendorEffect;)J`, in `return 0` (long). To add
as third target of `03` if the phone test shows that the vivo effect goes via
`VendorEffect` and not via `PrebakedSegment`.

**Tool fix.** Before that measure, `--list-candidates` filtered the whole line.
But the parameter types of `LogicalDisplayMapper` contain `LogicalDisplay`
themselves, so the 33 methods of the class came out. The filter now applies to
the name only: 5 candidates for `display`, 5 for `vibration`.

### 4.6 What stays uncertain, and why

| Point | Why it is not settled |
|---|---|
| Does the trio of ArtisanROM Aether 4.0.2 replace this one? | Those files are not in the release. The verdict 4.3 applies to the files of the image, not to a foreign candidate. |
| Is patch 6 enough? | The target is fixed (`PrebakedSegment.getEffectId()I`) and the patch installs, but nothing shows yet that it is that value that makes the vibration last. The fallback `on(…VendorEffect)J` stays possible. |
| `ro.vendor.api_level` | Absent from the three `build.prop`. Its final value comes from `init` or another file, not measured. |
| The boot | All the measures above are off the phone: they apply to the files, not to a boot. |

### 4.7 Hashes of the measured files

| File | Bytes | sha256 |
|---|---|---|
| `system/bin/init` | 3 876 048 | `4de76423bd3ecc3b8ba700b29b2be531619b4ff5410d955572530ce1ae3b110e` |
| `system/lib64/libfs_mgr.so` | 752 048 | `b5de91600d71fa6e6cb0dad50f18ad54ca8c3140e8b409dd128ed4a309d3ecfb` |
| `system/lib64/libfs_mgr_binder.so` | 851 464 | `84444bce347c99e301b1e9179b96cd2934ca2e9e302edcec37fab48867e2de9a` |
| `system/framework/framework-res.apk` | 52 435 373 | `0292f1c51e89c8cf633f90f365053165ada08703ba4475fd8e3fa76e63b1b6a2` |
| `system/framework/services.jar` | 38 433 461 | `92b124462bc0a177dda7e87ebcb400d2d87f64688b4a0efeb1ca1f48f05cf57a` |
| `system/build.prop` | 19 687 | `57d0238bb6fc84e86626a0b3bd9d03e3c49c2eb4e19996b5e950c567e7754c3c` |
| `vendor/build.prop` | 5 696 | `5a8e3e32b6760c62f3f39bfbaeeab39c323e15a423845ff93a2905ce933a65dd` |

### 4.8 Android 11 vendor under Android 17 system

Question: does the zip really put an Android 11 `vendor` under an Android 17
system? **Yes.** The two partitions contradict each other.

| Measured fact | Value |
|---|---|
| `system/build.prop` | SDK 37, Android 17, `vivo/PD2609` |
| `vendor/build.prop` | SDK 30, Android 11, `samsung/x1sxxx/x1s:11/…/G981BXXSNHYB1` |
| `odm/etc/build.prop` | SDK 30, same Samsung base |
| `vendor/etc/vintf/manifest.xml` | `<manifest version="2.0" type="device" target-level="4">`, 48 `<hal>` entries |
| framework matrices of `system/etc/vintf` | `compatibility_matrix.7.xml`, `.8.xml`, `.202404.xml`, `.202504.xml`, `.202604.xml` |
| VNDK in `system` | no `com.android.vndk.*` APEX in `/system/apex`; no `/system/lib64/vndk-*` folder; only `libvndksupport.so` |
| `ro.product.first_api_level` | 29; `ro.vendor.api_level` absent, so `AVendorSupport_getVendorApiLevelOf(29)` returns `29` (identity under Android 17, SDK 37) |

What that breaks, in order:

1. **The VINTF check first.** The manifest of the `vendor` declares itself at
   level 4; the matrices of the system start at level 7. No matrix applies, so
   `checkvintf` declares the `vendor` incompatible. That check takes place at
   the second stage, before any interface.
2. **The loading of the HAL next.** The 48 HAL of the `vendor` are built against
   the VNDK libraries of Android 11 (`libbase`, `libcutils`, `libutils`,
   `libhidlbase`…). That system has no VNDK left: the 32 APEX of `/system/apex`
   hold none, and `/system/lib64` has no `vndk-30` folder left. Each HAL process
   then fails at the link (`CANNOT LINK EXECUTABLE`) and does not register.
3. **What stays compatible.** The LLNDK libraries (`libc`, `libm`, `liblog`,
   `libbinder_ndk`) keep a stable ABI. Vivo kept the HIDL client in
   `services.jar` too (§4.4). An old `vendor` is therefore not doomed everywhere,
   but its HAL do not start without VNDK.

**The VINTF level is not a boot check.** `checkvintf` fails with `Cannot find
framework matrix at FCM version 4` because `checkDeprecation()` keeps only the
matrices of the exact level of the `vendor`
(`system/libvintf/VintfObject.cpp:1009-1016`). The level 4 matrix shipped by the
port (`hw/vintf/compatibility_matrix.4.xml`, `level="4"`, no HAL required) is
enough to lift that message. No boot component reads that level: the `y2s`
reference boots with the same level 4 `vendor` and a system without a level 4
matrix (`STOCK-VENDOR-X1S.md` §5, `REFERENCE-VENDOR-VINTF.md` §6).

Consequence for what follows: the `init` / `libfs_mgr` trio is not the first
obstacle. Even perfect, it would mount the partitions, then the first measured
obstacle is the link of the HAL of the Android 11 `vendor`, which the VNDK 30
APEX treats (preflight `C15`), then the interfaces that the framework 17 asks
for and that this `vendor` does not serve. The exact line of the failure is to
be read on the device.

---

## 5. The smali patches: the full chain

`03-framework-smali.sh` does not edit a text blindly. It does:

1. read the jar and find the `classes*.dex` that holds the class, with the
   descriptor (`Lcom/android/server/display/LogicalDisplayMapper;` or
   `Landroid/os/vibrator/PrebakedSegment;`);
2. decompile that DEX with `baksmali`;
3. modify the method in the `.smali` file;
4. compile again with `smali`;
5. check the DEX: magic `dex\n03x` or `04x`, size, full read again by
   `baksmali`, presence of the instruction;
6. rebuild the jar, check `unzip -t` and the number of entries, then read the
   DEX again from the jar;
7. only then, replace the file and record the hash.

For `LogicalDisplayMapper`, the change is `return-void` as first instruction of
the method. The script does not choose the method blindly. Without `--method`, it
looks for the names that contain `updatelogical`, `updatedisplay` or
`logicaldisplay`:

- one result: it uses it and shows the signature;
- zero or several results: it stops and shows the full list with the signatures.
  Nothing is written.

`--list-candidates` shows that list without changing anything. The published
port speaks of a "cut of the rotation logic" without giving the signature ([1]).
AOSP 17 has `(I)V` and `(I,Z)V` too, which take a difference mask. On the real
jar, choose explicitly:

```sh
bash hw/boot/03-framework-smali.sh --tree out --target display --list-candidates
bash hw/boot/03-framework-smali.sh --tree out --target display \
    --method updateLogicalDisplaysLocked --signature '()V' --apply
```

For patch 6, the measured target (§4.5) is `PrebakedSegment.getEffectId()I`, in
`framework.jar`. The source advises to insert `const/4 v3, 0x0` between
`getEffectId` and `int-to-long` ([1]). The kit does the same thing one step
earlier: the method returns `0`. There is therefore no register number to guess,
which changes at each build.

```sh
bash hw/boot/03-framework-smali.sh --tree out --target vibration --list-candidates
bash hw/boot/03-framework-smali.sh --tree out --target vibration --apply
```

`--target vibration` reads `system/framework/framework.jar`. The filter
`^geteffectid$` gives one candidate only. If the method is missing, the script
stops before writing.

Two tooling defects found on the real jar, and fixed:

- `smali` 3.0.10 without `--api` stops on the first `hiddenapi` annotation,
  writes its errors in the log, and exits with code 0 **without writing a DEX**.
  `03` now passes `--api` (default 30, so DEX version 040) and checks that the
  file exists. `--api 35` (like `--api 37`) produces a DEX 041 that `baksmali`
  3.0.10 does not read again, hence the choice of 30.
- `--list-candidates` now filters the name only, not the whole line.

**What the chain does not prove**: that the vivo framework loads the new jar
(signature, `verity`, `dexopt`), that the chosen method is the one that
restarts, and that `0` is enough for the vibration. Only the phone shows it.

Tools: `java`, `baksmali`, `smali`, from
<https://github.com/baksmali/smali/releases>. Pass the jars with `--baksmali` and
`--smali`, or by the variables `BAKSMALI` and `SMALI`.

---

## 6. Recommended test order

We start with what cannot stop the boot, and finish with what can. Exception: if
the current port does not reach the interface, step 6 comes first. Without it,
no other one shows.

Before step 1, take the reference:

```sh
adb shell getprop | sort > before-props.txt
adb shell dmesg > before-dmesg.txt
adb logcat -b all -d > before-logcat.txt
```

| Step | Patch | Risk | What we must see if it works | Symptom if it breaks |
|---|---|---|---|---|
| 1 | Remove `Vivo3rdAlgoService` | low | The gallery opens and stays open. No loop on that package in `logcat -b crash` any more. | The gallery still freezes: the service was not the cause. Put the folder back. |
| 2 | `PrebakedSegment.getEffectId` (`framework.jar`) | low | A short, single vibration. `dumpsys vibrator_manager` shows an effect request `0`. | No vibration, or a vibration that does not stop. Return to the original jar. |
| 3 | `LogicalDisplayMapper` | medium | No reboot after the animation. No `FATAL EXCEPTION` in `logcat -b crash`. Rotation no longer reboots. | Software reboot at rotation or unlock; `system_server` dies. |
| 4 | VINTF radio matrix | medium | `checkvintf` without error. `lshal` lists the Samsung radio. `getprop gsm.sim.state` is no longer empty. | `system_server` falls in telephony, no SIM. Return to the original matrix. |
| 5 | `libfs_mgr_binder.so` | high | No more `CANNOT LINK EXECUTABLE` in `dmesg`. `gsid` starts. | Black screen after the logo, or reboot loop. Return to the original file. |
| 6 | `libfs_mgr.so`, then `init` | very high | `dmesg` shows `init first stage started` and the `[libfs_mgr]` mounts of `/system` and `/data`, without `Failed to mount`. `sys.boot_completed=1`. | Block at the logo, `Failed to mount /system`, or no Android log. Return to the file of the test. |
| 7 | Patched Samsung IMS APK | very high | `dumpsys isms` shows the service bound. A call stays in LTE (`dumpsys telephony.registry`). | No VoLTE, or telephony falls. Remove the APK and its permission. |

Step 2 touches `framework.jar`, step 3 `services.jar`. Apply 2, test, then 3.
Each `--revert` puts back its own jar only.

For each step, keep the trace:

```sh
adb shell dmesg > after-step5-dmesg.txt
adb logcat -b all -d > after-step5-logcat.txt
```

A step that changes nothing in the log proved nothing. Do not keep it "because
it does not break".

---

## 7. Samsung RIL and IMS: what is sure, what is not

**RIL.** Android 17 keeps the HIDL `IRadio` 1.4/1.5/1.6 client in `RIL.java`. The
Samsung `vendor` therefore needs no AIDL bridge to be tried. The first block is
the VINTF matrix (patch 7), not the code. The first command on the phone stays
`lshal | grep -i radio` ([docs/NETWORK.md](NETWORK.md)).

**IMS.** The Samsung IMS service is not in the `vendor`: it is
`system/priv-app/imsservice/imsservice.apk`, Samsung signed, with
`android.uid.system`. Copied as is on a vivo system, it does not start: it asks
for the Samsung platform signature and for `com.samsung.android.telephony.*`
API that are absent ([4]).

Three consequences:

1. Patch 8 is not a simple copy. The APK must be patched (project
   `myesxc/Samsung-s20-ims-compat-layer`, derived from
   `jameskdev/android_samsung_imsservice`, 163 smali files) ([5], [6]).
2. The framework must bind that service. The value is `config_ims_mmtel_package`,
   a resource of `Telephony.apk`. On a precompiled vivo image, an overlay (RRO)
   or a resource patch is needed. The vivo package name is read on the phone:
   `adb shell pm list packages | grep -i ims`.
3. Without that binding, the APK can be present and do nothing. The symptom is
   the same as without APK: no VoLTE.

`04-radio-ims.sh` does only the verifiable parts: check of the `vendor` files,
patch of the matrix, copy of the APK if it is given, with the check
`android.telephony.ims.ImsService`. It refuses the original Samsung APK.

---

## 8. What cannot be checked here

| Point | Why | How to check it later |
|---|---|---|
| The trio suits Android 17 | no Android 17 `x1s` build at hand | real boot, `dmesg`, one file at a time |
| The `LogicalDisplayMapper` method is the right one | the method is measured (§4.5), but the measure does not say its effect at reboot | a real reboot, `logcat -b crash` |
| `PrebakedSegment.getEffectId` is the faulty call | the method exists and the patch installs, but nothing proves that it is the one that makes the vibration last | test by hand, then fallback `on(…VendorEffect)J` |
| The generic vibration works | depends on the Samsung HAL and on `VibratorInfo` | test by hand, then `dumpsys vibrator_manager` |
| IMS binds to the framework | resource in `Telephony.apk` | `dumpsys isms`, `dumpsys telephony.registry` |
| The SELinux labels are right | an extracted tree loses the xattrs | mount the image and `getfattr` |
| The final zip boots | no flash | `hw/core/probe/core-probe.sh` after boot |

A `verify-boot-kit.sh` that passes means "the kit is applied and the files did not
move". It does not mean "the ROM boots".

---

## 9. Order of application and rollback

```sh
T=out                       # arbre extrait
SRC=/chemin/base-x1s        # image system qui contient le trio

bash hw/boot/01-boot-triplet.sh --tree $T --source $SRC --apply
bash hw/boot/02-vivo-services.sh --tree $T --apply
bash hw/boot/03-framework-smali.sh --tree $T --target display --apply
bash hw/boot/03-framework-smali.sh --tree $T --target vibration --apply
bash hw/boot/04-radio-ims.sh --tree $T --apply
bash hw/boot/verify-boot-kit.sh --tree $T
```

Rollback, in reverse order:

```sh
bash hw/boot/04-radio-ims.sh --tree $T --revert
bash hw/boot/03-framework-smali.sh --tree $T --target vibration --revert
bash hw/boot/03-framework-smali.sh --tree $T --target display --revert
bash hw/boot/02-vivo-services.sh --tree $T --revert
bash hw/boot/01-boot-triplet.sh --tree $T --revert
```

Patch 5 modifies `services.jar`, patch 6 `framework.jar`: each `--revert` puts
back its own jar only. It is the only coherent state: a half patched jar is not
reproducible.

The scripts ship in mode 644. The `bash` command above works in both cases.

---

## 10. Sources

1. AndGeek, "深度解析：OriginOS 6 移植中的常见缺陷修复与底层优化指南",
   2026-07-16: `init` / `libfs_mgr` trio, removal of `Vivo3rdAlgoService`,
   `LogicalDisplayMapper` in `return-void`, `VibratorController.getEffectId` and
   `const/4 v3, 0x0`.
   <https://andgeek.jizhiku.net/archives/338>
2. AOSP, `system/core/fs_mgr/Android.bp`: two variants of `libfs_mgr`,
   `libfs_mgr_binder` for `gsid`, no stable interface.
   <https://android.googlesource.com/platform/system/core/+/refs/heads/main/fs_mgr/Android.bp>
3. AOSP, `system/core/init/README.md`: first stage, mounting of the partitions,
   `system-as-root`.
   <https://android.googlesource.com/platform/system/core/+/master/init/README.md>
4. Repository, [docs/NETWORK.md](NETWORK.md) and [hw/ims/](../hw/ims/README.md):
   HIDL against AIDL radio, Samsung IMS service absent from the `vendor`, VINTF
   matrix.
5. `myesxc/Samsung-s20-ims-compat-layer`: Samsung IMS APK patched for AOSP,
   smali patches.
   <https://github.com/myesxc/Samsung-s20-ims-compat-layer>
6. `jameskdev/android_samsung_imsservice`: first version of the Samsung IMS
   bridge.
   <https://github.com/jameskdev/android_samsung_imsservice>
7. AOSP, `Implement IMS`: `config_ims_mmtel_package` and
   `config_ims_mmtel_package_override_string`.
   <https://source.android.com/docs/core/connect/ims>
8. HyperOS port to S20 Exynos, same hardware family:
   <https://github.com/Android-Artisan/HyperOS-S20x>
9. `minhmc2007`, One UI port on Exynos: what is kept from the target phone
   (`vendor`, `boot`, `dtbo`, modem) and what comes from the ported ROM.
   <https://gist.github.com/minhmc2007/5a2853b39e635c1545af49f3510f5bd3>
