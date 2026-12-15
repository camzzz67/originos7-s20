# HIDL/AIDL client libraries for the vendor executables (risk R1)

Status: 2026-12-15. This document closes risk R1 of
[`BOOT-PATH.md`](BOOT-PATH.md). All sizes, hashes, ELF classes, SONAMEs and
`NEEDED` lists below were measured on the actual files named in each section.
No phone was used, no image was written, nothing was flashed and no zip was
built.

## 0. Result

- **48 of 48** missing `NEEDED` libraries were found and measured.
- **Total:** **11,044,792 bytes** (10.53 MiB) for the 48 files:
  **45 arm64** files in `/system/lib64` (10,690,608 bytes) and **3 arm**
  files in `/system/lib` (354,184 bytes).
- **Dependency closure:** 0 unresolved direct `NEEDED` names. Each library was
  checked against the target `system`, `system_ext`, `vendor` and `odm`
  inventories plus the other selected libraries, with the ABI kept separate.
  No new missing dependency is introduced.
- **Source result:** Samsung `G981BXXSNHYB1` `system` supplied 24 libraries;
  Samsung `G981BXXSNHYB1` `vendor` supplied `liboemcrypto.so` (the only file
  not already covered by VNDK 30); LineageOS 24 `x1s` `vendor` supplied 7
  selected libraries (12 names were present, 5 duplicate Samsung); AOSP VNDK
  v30 arm64 prebuilts supplied the remaining 16.
- **Important VNDK 30 overlap:** 47 of the 48 names are members of the AOSP
  VNDK 30 core/SP library lists (254 core + 36 SP entries, measured in
  `docs/VNDK-APEX.md` and matching the AOSP v30 snapshot files fetched here).
  The build injects `com.android.vndk.v30.apex` into `/system/apex`; if that
  payload is the standard V30 set, the vendor linker resolves those 47 names
  from `/apex/com.android.vndk.v30/lib64` (or `lib`) without any copy in
  `/system/lib64`. Only `liboemcrypto.so` is outside the VNDK. The 48-file
  manifest and injection procedure below remain the safe, complete path; the
  minimal option is described in section 5.
- **No remaining missing library:** all 48 names are accounted for. The only
  blocker that prevented an even earlier measurement was access to the
  ColorOS 16.0.5 `system` image (section 1.1), not a missing file.

## 1. Method and provenance (in the required order)

### 1.1 Baseline

The ELF `NEEDED` scan of the 281 vendor executables under
`vendor/bin` and `vendor/bin/hw` produces 24 executables with unresolved
libraries. They contain **58 direct `NEEDED` edges** to **48 distinct library
names**. The distinct names are listed in Appendix B of `BOOT-PATH.md` and in
the tables below. `system_ext` resolves none of them.

Search order used, with results:

| Order | Source | Result |
|---:|---|---|
| 1 | ColorOS 16.0.5 `system` image | **Not obtained** (see 1.1.1) |
| 2 | Samsung `G981BXXSNHYB1` AP/CP | **25 names**: 24 in `system`, 1 in `vendor`; 0 in `product`; CP not needed |
| 3 | LineageOS 24 `x1s` vendor | **12 names**, of which **7 selected** (5 already in Samsung `system`); no further names in the LineageOS 24 `system` scan |
| 4 | AOSP VNDK v30 arm64 prebuilts | **16 names** remaining after steps 1–3 |

Result by selected source:

| Source | Libraries | Bytes |
|---|---:|---:|
| Samsung `G981BXXSNHYB1` `system` (`lib64`) | 24 | 3,761,264 |
| Samsung `G981BXXSNHYB1` `vendor` (`lib`, `liboemcrypto.so`) | 1 | 54,712 |
| LineageOS 24 `x1s` `vendor` (`lib64`) | 5 | 1,475,760 |
| LineageOS 24 `x1s` `vendor` (`lib`) | 2 | 299,472 |
| AOSP VNDK v30 arm64 prebuilts (`lib64`) | 16 | 5,453,584 |
| **Total** | **48** | **11,044,792** |

#### 1.1.1 ColorOS 16.0.5 `system`: attempted, unavailable

The ColorOS 16.0.5 zip audited in `docs/REBASE-AUDIT.md` is not present on
disk in this workspace (its known size is 5,897,736,122 bytes and its SHA-256
is `e1658acf0902eda732a50a5c2bba67985c79a486d855aca2b5144f3a4b295a19`).
The Google Drive file (`1jGcqsYH_vxp0Wv_YBqR7t9fyXmdXGz7B`) still returns the
quota message "Too many users have viewed or downloaded this file recently".
The XDA and 4PDA pages point to the same Google Drive folder; the Gofile
mirror requires Premium; SamFrew/Samfw direct pages return 403 or require
Premium for a single AP. No local copy of the 5.9 GB zip or of a ColorOS
`system` image remains in the workspace. **No ColorOS library was measured or
counted, and no size for it is guessed.**

### 1.2 Samsung `G981BXXSNHYB1` (AP/CP)

Downloaded through FUS with `samloader-rs` v2.2.0:

- Model `SM-G981B`, CSC `DBT`, version
  `G981BXXSNHYB1/G981BOXMNHYB1/G981BXXSNHYB2/G981BXXSNHYB1`.
- Firmware zip `SM-G981B_4_20250301093611_lwlpex4ev9_fac.zip`:
  **7,309,067,912 bytes**, MD5
  `83c6db11e155a72663b3c61ff8c04188`, SHA-256
  `9cc96956d4508a95ab9bcfccfa3f54ba583b97c275961af9e98dec775d32c564`.
- AP tar: 7,781,324,922 bytes; sparse `super` raw size 9,437,184,000 bytes.
  Extracted partitions:

| Partition | Bytes | SHA-256 | Matching libraries |
|---|---:|---|---:|
| `system` | 6,241,701,888 | `ee5f1bdfe5f57ff4f509f345f55f9d1d7cfa9e595f43f4c6dc7ec7c02f353947` | 24 |
| `vendor` | 1,459,277,824 | `99533d58a90c630e566ade9b8a050ddf83abc080c5a8e943d04abac40a52b37a` | 1 (`liboemcrypto.so`) |
| `product` | 1,264,017,408 | `6bd874d042c59c2410f6703009dd4debcaa7ee70b741254cee6c4f20a908ce78` | 0 |

The CP tar contains modem firmware only and was not extracted. All three
partition images and the firmware zip were deleted after measurement; only
the hashes and the small extracted libraries were retained during the
measurement and then deleted as described in section 6.

The 24 Samsung `system` libraries are `/system/lib64/*.so`. The Samsung
`vendor` library is `/lib/liboemcrypto.so` (ELF32 ARM). `liboemcrypto.so`
depends on `libteecl.so`, which is already present in the ColorOS vendor at
`vendor/lib/libteecl.so` (58,820 bytes).

### 1.3 LineageOS 24 `x1s` vendor

Official build `lineage-24.0-20261211-nightly-x1s-signed.zip`, SHA-256
`e2ad35f2f789182b351649c0c3b017ef1c65eb2a5d485fd66f16749b02465480`.
The vendor image contained 12 of the 48 names:

- Selected (7): `android.hardware.cas@1.1.so` and `cas@1.2.so` in 32-bit
  `vendor/lib`; `android.hardware.neuralnetworks@1.0..1.3.so` and
  `android.hardware.thermal@2.0.so` in 64-bit `vendor/lib64`.
- Not selected because Samsung `system` was found first and the stated
  priority is Samsung before LineageOS (5): `android.hardware.bluetooth@1.0.so`,
  `android.hardware.nfc@1.0..1.2.so`, `libwifi-system-iface.so`.

The `system` partition scan of the same LineageOS 24 build resolved none of
the 48 names. The zip and the extracted images were deleted after measurement.

### 1.4 AOSP VNDK 30 prebuilts

Source: `platform/prebuilts/vndk/v30`, branch `main`, commit
`5f9884aa352825291757dfd6694b874ad8c1805e`, `arm64` prebuilt files under
`arm64/arch-arm64-armv8-a/shared/vndk-core/` and, for
`android.hardware.common-V1-ndk_platform.so`, under `shared/vndk-sp/`.
Exact source paths and the commit are recorded here and in the extracted
metadata; the per-file SHA-256 prefix is in table 3.1.

The 16 files were fetched from Android Gitiles in base64 (`?format=TEXT`), and
each decoded file matches the repo source. The v30 snapshot is the AOSP API 30
VNDK prebuilt set: these are the standard AOSP client-side HIDL/AIDL interface
libraries, not Samsung or LineageOS additions. Licence: Apache-2.0 for the
AOSP interface code; the snapshot repository's `Android.bp` package also
references the third-party notice files under `common/NOTICE_FILES/`.

## 2. Exact list: 24 executables and their 48 missing `NEEDED`

| Executable (under `/vendor/`) | ABI | Count | Missing `NEEDED` (interface version in name) |
|---|---|---:|---|
| `/vendor/bin/hermesd` | ELF64 AArch64 | 1 | `android.hardware.weaver@1.0.so` |
| `/vendor/bin/hw/android.hardware.biometrics.face-service.facehal` | ELF64 AArch64 | 4 | `android.frameworks.cameraservice.device@2.0.so`<br>`android.frameworks.cameraservice.common@2.0.so`<br>`android.frameworks.cameraservice.service@2.0.so`<br>`android.frameworks.cameraservice.service@2.1.so` |
| `/vendor/bin/hw/android.hardware.bluetooth@1.0-service` | ELF64 AArch64 | 1 | `android.hardware.bluetooth@1.0.so` |
| `/vendor/bin/hw/android.hardware.cas@1.2-service-lazy` | ELF32 ARM | 2 | `android.hardware.cas@1.1.so`<br>`android.hardware.cas@1.2.so` |
| `/vendor/bin/hw/android.hardware.configstore@1.1-service` | ELF64 AArch64 | 2 | `android.hardware.configstore@1.0.so`<br>`android.hardware.configstore@1.1.so` |
| `/vendor/bin/hw/android.hardware.dumpstate@1.1-service-lazy` | ELF64 AArch64 | 2 | `android.hardware.dumpstate@1.0.so`<br>`android.hardware.dumpstate@1.1.so` |
| `/vendor/bin/hw/android.hardware.health@2.1-service-samsung` | ELF64 AArch64 | 1 | `android.hardware.thermal@2.0.so` |
| `/vendor/bin/hw/android.hardware.memtrack@1.0-service` | ELF64 AArch64 | 1 | `android.hardware.memtrack@1.0.so` |
| `/vendor/bin/hw/android.hardware.neuralnetworks@1.3-service.eden-drv` | ELF64 AArch64 | 4 | `android.hardware.neuralnetworks@1.0.so`<br>`android.hardware.neuralnetworks@1.1.so`<br>`android.hardware.neuralnetworks@1.2.so`<br>`android.hardware.neuralnetworks@1.3.so` |
| `/vendor/bin/hw/android.hardware.power.samsung-service` | ELF64 AArch64 | 1 | `android.hardware.power-V1-ndk_platform.so` |
| `/vendor/bin/hw/android.hardware.usb@1.3-service.coral` | ELF64 AArch64 | 3 | `android.hardware.usb@1.0.so`<br>`android.hardware.usb@1.1.so`<br>`android.hardware.usb@1.2.so` |
| `/vendor/bin/hw/android.hardware.wifi@1.0-service` | ELF64 AArch64 | 6 | `libwifi-system-iface.so`<br>`android.hardware.wifi@1.0.so`<br>`android.hardware.wifi@1.1.so`<br>`android.hardware.wifi@1.2.so`<br>`android.hardware.wifi@1.3.so`<br>`android.hardware.wifi@1.4.so` |
| `/vendor/bin/hw/hostapd` | ELF64 AArch64 | 4 | `android.hardware.wifi.hostapd@1.0.so`<br>`android.hardware.wifi.hostapd@1.1.so`<br>`android.hardware.wifi.hostapd@1.2.so`<br>`android.hardware.wifi.supplicant@1.0.so` |
| `/vendor/bin/hw/mppserver` | ELF64 AArch64 | 1 | `android.hardware.common-V1-ndk_platform.so` |
| `/vendor/bin/hw/rild` | ELF64 AArch64 | 1 | `android.hardware.radio.deprecated@1.0.so` |
| `/vendor/bin/hw/sec.android.hardware.nfc@1.2-service` | ELF64 AArch64 | 3 | `android.hardware.nfc@1.0.so`<br>`android.hardware.nfc@1.1.so`<br>`android.hardware.nfc@1.2.so` |
| `/vendor/bin/hw/vendor.samsung.hardware.biometrics.face@3.0-service` | ELF64 AArch64 | 1 | `android.hardware.biometrics.face@1.0.so` |
| `/vendor/bin/hw/vendor.samsung.hardware.biometrics.fingerprint@3.0-service` | ELF64 AArch64 | 1 | `android.hardware.biometrics.fingerprint@2.1.so` |
| `/vendor/bin/hw/vendor.samsung.hardware.camera.provider@4.0-service_64` | ELF64 AArch64 | 3 | `android.hardware.camera.provider@2.4.so`<br>`android.hardware.camera.provider@2.5.so`<br>`android.hardware.camera.provider@2.6.so` |
| `/vendor/bin/hw/vendor.samsung.hardware.thermal@1.0-service` | ELF64 AArch64 | 3 | `android.hardware.thermal@2.0.so`<br>`android.frameworks.cameraservice.service@2.0.so`<br>`android.frameworks.cameraservice.service@2.1.so` |
| `/vendor/bin/hw/vendor.samsung.hardware.vibrator-service` | ELF64 AArch64 | 1 | `android.hardware.vibrator-V1-ndk_platform.so` |
| `/vendor/bin/hw/vendor.samsung.hardware.wifi@2.0-service` | ELF64 AArch64 | 6 | `libwifi-system-iface.so`<br>`android.hardware.wifi@1.0.so`<br>`android.hardware.wifi@1.1.so`<br>`android.hardware.wifi@1.2.so`<br>`android.hardware.wifi@1.3.so`<br>`android.hardware.wifi@1.4.so` |
| `/vendor/bin/hw/wpa_supplicant` | ELF64 AArch64 | 5 | `android.hardware.wifi.supplicant@1.0.so`<br>`android.hardware.wifi.supplicant@1.1.so`<br>`android.hardware.wifi.supplicant@1.2.so`<br>`android.hardware.wifi.supplicant@1.3.so`<br>`android.system.wifi.keystore@1.0.so` |
| `/vendor/bin/wvkprov` | ELF32 ARM | 1 | `liboemcrypto.so` |

The 24 rows reference the same 48 distinct names. The binary side is 22
ELF64 AArch64 and 2 ELF32 ARM executables (`bin/hw/android.hardware.cas@1.2-service-lazy`
and `bin/wvkprov`); the 48 libraries are 45 ELF64 AArch64 and 3 ELF32 ARM
(`cas@1.1`, `cas@1.2`, `liboemcrypto.so`).

## 3. Measurements

The SHA-256 column is the first 12 hexadecimal characters of the full digest;
the full 48 digests are in `work/r1_final.json`. The size is the exact file
size in bytes. All 48 files are stripped shared objects with a SONAME equal
to their file name (verified with `readelf -d`). Source names: `Samsung system`
and `Samsung vendor` are `G981BXXSNHYB1` partitions; `LineageOS 24 vendor` is
the `x1s` build in section 1.3; `AOSP VNDK v30` is the snapshot in section 1.4.
Licence abbreviations: `Apache-2.0 iface` means the AOSP interface source is
Apache-2.0 and the binary is the named firmware/build artefact.

| Library | ABI | Interface | Source | Licence | Size (B) | SHA-256 (12) |
|---|---|---|---|---|---:|---|
| `android.frameworks.cameraservice.common@2.0.so` | ELF64 AArch64 | HIDL 2.0 | Samsung system | Apache-2.0 iface; Samsung FW | 10528 | `60ec40a951a2` |
| `android.frameworks.cameraservice.device@2.0.so` | ELF64 AArch64 | HIDL 2.0 | Samsung system | Apache-2.0 iface; Samsung FW | 188776 | `f586f4048148` |
| `android.frameworks.cameraservice.service@2.0.so` | ELF64 AArch64 | HIDL 2.0 | Samsung system | Apache-2.0 iface; Samsung FW | 140272 | `6c18cf47aad4` |
| `android.frameworks.cameraservice.service@2.1.so` | ELF64 AArch64 | HIDL 2.1 | Samsung system | Apache-2.0 iface; Samsung FW | 144848 | `bec3fb2fea0c` |
| `android.hardware.biometrics.face@1.0.so` | ELF64 AArch64 | HIDL 1.0 | Samsung system | Apache-2.0 iface; Samsung FW | 178512 | `121dda19726d` |
| `android.hardware.biometrics.fingerprint@2.1.so` | ELF64 AArch64 | HIDL 2.1 | Samsung system | Apache-2.0 iface; Samsung FW | 159728 | `833d7e983d9b` |
| `android.hardware.bluetooth@1.0.so` | ELF64 AArch64 | HIDL 1.0 | Samsung system | Apache-2.0 iface; Samsung FW | 125120 | `3a8c548a98b4` |
| `android.hardware.camera.provider@2.4.so` | ELF64 AArch64 | HIDL 2.4 | Samsung system | Apache-2.0 iface; Samsung FW | 144600 | `b552b7872866` |
| `android.hardware.camera.provider@2.5.so` | ELF64 AArch64 | HIDL 2.5 | Samsung system | Apache-2.0 iface; Samsung FW | 89096 | `5ffb620db431` |
| `android.hardware.camera.provider@2.6.so` | ELF64 AArch64 | HIDL 2.6 | Samsung system | Apache-2.0 iface; Samsung FW | 150240 | `8be1b9cf88c8` |
| `android.hardware.cas@1.1.so` | ELF32 ARM | HIDL 1.1 | LineageOS 24 vendor | Apache-2.0 iface; LineageOS 24 | 145308 | `41acce37bb90` |
| `android.hardware.cas@1.2.so` | ELF32 ARM | HIDL 1.2 | LineageOS 24 vendor | Apache-2.0 iface; LineageOS 24 | 154164 | `4c9845843c82` |
| `android.hardware.common-V1-ndk_platform.so` | ELF64 AArch64 | AIDL V1 | AOSP VNDK v30 | Apache-2.0 (AOSP) | 11416 | `9bb8bc443e4c` |
| `android.hardware.configstore@1.0.so` | ELF64 AArch64 | HIDL 1.0 | Samsung system | Apache-2.0 iface; Samsung FW | 116552 | `f778404cfc50` |
| `android.hardware.configstore@1.1.so` | ELF64 AArch64 | HIDL 1.1 | Samsung system | Apache-2.0 iface; Samsung FW | 98336 | `fb9a941740e4` |
| `android.hardware.dumpstate@1.0.so` | ELF64 AArch64 | HIDL 1.0 | Samsung system | Apache-2.0 iface; Samsung FW | 70744 | `e06e248ff487` |
| `android.hardware.dumpstate@1.1.so` | ELF64 AArch64 | HIDL 1.1 | Samsung system | Apache-2.0 iface; Samsung FW | 79816 | `405af99ff202` |
| `android.hardware.memtrack@1.0.so` | ELF64 AArch64 | HIDL 1.0 | Samsung system | Apache-2.0 iface; Samsung FW | 75408 | `8309744cf243` |
| `android.hardware.neuralnetworks@1.0.so` | ELF64 AArch64 | HIDL 1.0 | LineageOS 24 vendor | Apache-2.0 iface; LineageOS 24 | 239728 | `fb5fdd6dba1f` |
| `android.hardware.neuralnetworks@1.1.so` | ELF64 AArch64 | HIDL 1.1 | LineageOS 24 vendor | Apache-2.0 iface; LineageOS 24 | 115360 | `fe254edefaf2` |
| `android.hardware.neuralnetworks@1.2.so` | ELF64 AArch64 | HIDL 1.2 | LineageOS 24 vendor | Apache-2.0 iface; LineageOS 24 | 456552 | `d0afbff911f3` |
| `android.hardware.neuralnetworks@1.3.so` | ELF64 AArch64 | HIDL 1.3 | LineageOS 24 vendor | Apache-2.0 iface; LineageOS 24 | 490176 | `a5bc3e7457ce` |
| `android.hardware.nfc@1.0.so` | ELF64 AArch64 | HIDL 1.0 | Samsung system | Apache-2.0 iface; Samsung FW | 156080 | `287a1644632a` |
| `android.hardware.nfc@1.1.so` | ELF64 AArch64 | HIDL 1.1 | Samsung system | Apache-2.0 iface; Samsung FW | 166360 | `eb98821914d4` |
| `android.hardware.nfc@1.2.so` | ELF64 AArch64 | HIDL 1.2 | Samsung system | Apache-2.0 iface; Samsung FW | 115760 | `0814f88ada0b` |
| `android.hardware.power-V1-ndk_platform.so` | ELF64 AArch64 | AIDL V1 | AOSP VNDK v30 | Apache-2.0 (AOSP) | 34176 | `560f0ac5416e` |
| `android.hardware.radio.deprecated@1.0.so` | ELF64 AArch64 | HIDL 1.0 | Samsung system | Apache-2.0 iface; Samsung FW | 167672 | `93ddaff185d7` |
| `android.hardware.thermal@2.0.so` | ELF64 AArch64 | HIDL 2.0 | LineageOS 24 vendor | Apache-2.0 iface; LineageOS 24 | 173944 | `155c13b45d92` |
| `android.hardware.usb@1.0.so` | ELF64 AArch64 | HIDL 1.0 | Samsung system | Apache-2.0 iface; Samsung FW | 121472 | `6303f3133553` |
| `android.hardware.usb@1.1.so` | ELF64 AArch64 | HIDL 1.1 | Samsung system | Apache-2.0 iface; Samsung FW | 122952 | `d1d953851619` |
| `android.hardware.usb@1.2.so` | ELF64 AArch64 | HIDL 1.2 | AOSP VNDK v30 | Apache-2.0 (AOSP) | 147608 | `e81be391291f` |
| `android.hardware.vibrator-V1-ndk_platform.so` | ELF64 AArch64 | AIDL V1 | AOSP VNDK v30 | Apache-2.0 (AOSP) | 64792 | `bb622e5261d0` |
| `android.hardware.weaver@1.0.so` | ELF64 AArch64 | HIDL 1.0 | AOSP VNDK v30 | Apache-2.0 (AOSP) | 85624 | `43443545fc7f` |
| `android.hardware.wifi.hostapd@1.0.so` | ELF64 AArch64 | HIDL 1.0 | AOSP VNDK v30 | Apache-2.0 (AOSP) | 85600 | `ed21ed9b8428` |
| `android.hardware.wifi.hostapd@1.1.so` | ELF64 AArch64 | HIDL 1.1 | AOSP VNDK v30 | Apache-2.0 (AOSP) | 133016 | `28e4f18240c3` |
| `android.hardware.wifi.hostapd@1.2.so` | ELF64 AArch64 | HIDL 1.2 | AOSP VNDK v30 | Apache-2.0 (AOSP) | 108600 | `5d4832dd5af6` |
| `android.hardware.wifi.supplicant@1.0.so` | ELF64 AArch64 | HIDL 1.0 | AOSP VNDK v30 | Apache-2.0 (AOSP) | 1306368 | `15b29def338a` |
| `android.hardware.wifi.supplicant@1.1.so` | ELF64 AArch64 | HIDL 1.1 | AOSP VNDK v30 | Apache-2.0 (AOSP) | 479824 | `816ac33f5e4d` |
| `android.hardware.wifi.supplicant@1.2.so` | ELF64 AArch64 | HIDL 1.2 | AOSP VNDK v30 | Apache-2.0 (AOSP) | 716168 | `562d90f7a03a` |
| `android.hardware.wifi.supplicant@1.3.so` | ELF64 AArch64 | HIDL 1.3 | AOSP VNDK v30 | Apache-2.0 (AOSP) | 658192 | `5fbd5c1b1bb6` |
| `android.hardware.wifi@1.0.so` | ELF64 AArch64 | HIDL 1.0 | Samsung system | Apache-2.0 iface; Samsung FW | 1034648 | `a919c4e39acc` |
| `android.hardware.wifi@1.1.so` | ELF64 AArch64 | HIDL 1.1 | AOSP VNDK v30 | Apache-2.0 (AOSP) | 189592 | `fffe767b9ece` |
| `android.hardware.wifi@1.2.so` | ELF64 AArch64 | HIDL 1.2 | AOSP VNDK v30 | Apache-2.0 (AOSP) | 548320 | `6d158d5874da` |
| `android.hardware.wifi@1.3.so` | ELF64 AArch64 | HIDL 1.3 | AOSP VNDK v30 | Apache-2.0 (AOSP) | 317624 | `517b419644db` |
| `android.hardware.wifi@1.4.so` | ELF64 AArch64 | HIDL 1.4 | AOSP VNDK v30 | Apache-2.0 (AOSP) | 566664 | `625f2aafdc94` |
| `android.system.wifi.keystore@1.0.so` | ELF64 AArch64 | HIDL 1.0 | Samsung system | Apache-2.0 iface; Samsung FW | 84272 | `cbe53fef664f` |
| `liboemcrypto.so` | ELF32 ARM | n/a (Widevine) | Samsung vendor | Proprietary (Samsung/Widevine) | 54712 | `16729e754862` |
| `libwifi-system-iface.so` | ELF64 AArch64 | n/a (wifi helper) | Samsung system | Apache-2.0 iface; Samsung FW | 19472 | `fb714fe822b4` |

Licence notes:

- The 24 Samsung `system` files and the 5 LineageOS `vendor/lib64` plus 2
  `vendor/lib` interface files implement AOSP HIDL/AIDL interfaces
  (Apache-2.0 interface source); the binaries themselves are taken from the
  Samsung firmware and the LineageOS 24 build respectively. Samsung firmware
  files remain subject to Samsung's firmware terms; LineageOS binaries are
  distributed under the LineageOS build terms.
- The 16 AOSP VNDK v30 files are AOSP-built prebuilts, Apache-2.0; see the
  snapshot's `common/NOTICE_FILES/` for the third-party notices carried by the
  package.
- `liboemcrypto.so` is Samsung's 32-bit Widevine OEM crypto library from the
  Samsung `G981BXXSNHYB1` vendor image. It is proprietary (Samsung/Widevine,
  no open-source licence) and is not part of AOSP/VNDK.

### 3.2 Dependency closure (`NEEDED` per library)

Each entry below is the complete `DT_NEEDED` list of that library, written as
the base set union the extras. Base sets:

- `B_HIDL` = `libhidlbase.so`, `liblog.so`, `libutils.so`, `libcutils.so`,
  `libc++.so`, `libc.so`, `libm.so`, `libdl.so`
- `B_AIDL` = `libbinder_ndk.so`, `libc++.so`, `libc.so`, `libm.so`, `libdl.so`
- `B_WIFI` = `libbase.so`, `libc++.so`, `libc.so`, `libm.so`, `libdl.so`

The resolution check used the target inventories (vivo `system/lib64|lib`,
vivo `system_ext/lib64|lib`, ColorOS `vendor/lib64|lib`, `odm` and the runtime
bionic symlinks) plus the 48 selected libraries, keeping 32-bit and 64-bit
namespaces separate. **Unresolved count: 0.**

Bionic base libraries (`libc.so`, `libm.so`, `libdl.so`) are symlinks in the
vivo system tree to `/apex/com.android.runtime/lib64/bionic` (or `lib` for
32-bit); `libc++.so`, `liblog.so`, `libutils.so`, `libcutils.so`,
`libhidlbase.so` and `libbinder_ndk.so` are already in the vivo `system`
tree or the VNDK 30 set; `libteecl.so` is in the ColorOS vendor `lib`
tree. No new dependency is missing.

| Library | ABI | `NEEDED` (base set + extras) |
|---|---|---|
| `android.frameworks.cameraservice.common@2.0.so` | ELF64 AArch64 | `B_HIDL` |
| `android.frameworks.cameraservice.device@2.0.so` | ELF64 AArch64 | `B_HIDL` + `android.frameworks.cameraservice.common@2.0.so` |
| `android.frameworks.cameraservice.service@2.0.so` | ELF64 AArch64 | `B_HIDL` + `android.frameworks.cameraservice.common@2.0.so`, `android.frameworks.cameraservice.device@2.0.so` |
| `android.frameworks.cameraservice.service@2.1.so` | ELF64 AArch64 | `B_HIDL` + `android.frameworks.cameraservice.common@2.0.so`, `android.frameworks.cameraservice.device@2.0.so`, `android.frameworks.cameraservice.service@2.0.so` |
| `android.hardware.biometrics.face@1.0.so` | ELF64 AArch64 | `B_HIDL` |
| `android.hardware.biometrics.fingerprint@2.1.so` | ELF64 AArch64 | `B_HIDL` |
| `android.hardware.bluetooth@1.0.so` | ELF64 AArch64 | `B_HIDL` |
| `android.hardware.camera.provider@2.4.so` | ELF64 AArch64 | `B_HIDL` + `android.hardware.camera.common@1.0.so`, `android.hardware.camera.device@1.0.so`, `android.hardware.camera.device@3.2.so` |
| `android.hardware.camera.provider@2.5.so` | ELF64 AArch64 | `B_HIDL` + `android.hardware.camera.common@1.0.so`, `android.hardware.camera.device@1.0.so`, `android.hardware.camera.device@3.2.so`, `android.hardware.camera.provider@2.4.so` |
| `android.hardware.camera.provider@2.6.so` | ELF64 AArch64 | `B_HIDL` + `android.hardware.camera.common@1.0.so`, `android.hardware.camera.device@1.0.so`, `android.hardware.camera.device@3.2.so`, `android.hardware.camera.device@3.3.so`, `android.hardware.camera.device@3.4.so`, `android.hardware.camera.provider@2.4.so`, `android.hardware.camera.provider@2.5.so`, `android.hardware.graphics.common@1.0.so` |
| `android.hardware.cas@1.1.so` | ELF32 ARM | `B_HIDL` + `android.hardware.cas@1.0.so` |
| `android.hardware.cas@1.2.so` | ELF32 ARM | `B_HIDL` + `android.hardware.cas@1.0.so`, `android.hardware.cas@1.1.so` |
| `android.hardware.common-V1-ndk_platform.so` | ELF64 AArch64 | `B_AIDL` |
| `android.hardware.configstore@1.0.so` | ELF64 AArch64 | `B_HIDL` |
| `android.hardware.configstore@1.1.so` | ELF64 AArch64 | `B_HIDL` + `android.hardware.configstore@1.0.so` |
| `android.hardware.dumpstate@1.0.so` | ELF64 AArch64 | `B_HIDL` |
| `android.hardware.dumpstate@1.1.so` | ELF64 AArch64 | `B_HIDL` + `android.hardware.dumpstate@1.0.so` |
| `android.hardware.memtrack@1.0.so` | ELF64 AArch64 | `B_HIDL` |
| `android.hardware.neuralnetworks@1.0.so` | ELF64 AArch64 | `B_HIDL` |
| `android.hardware.neuralnetworks@1.1.so` | ELF64 AArch64 | `B_HIDL` + `android.hardware.neuralnetworks@1.0.so` |
| `android.hardware.neuralnetworks@1.2.so` | ELF64 AArch64 | `B_HIDL` + `android.hardware.neuralnetworks@1.0.so`, `android.hardware.neuralnetworks@1.1.so`, `android.hidl.safe_union@1.0.so` |
| `android.hardware.neuralnetworks@1.3.so` | ELF64 AArch64 | `B_HIDL` + `android.hardware.neuralnetworks@1.0.so`, `android.hardware.neuralnetworks@1.1.so`, `android.hardware.neuralnetworks@1.2.so`, `android.hidl.safe_union@1.0.so` |
| `android.hardware.nfc@1.0.so` | ELF64 AArch64 | `B_HIDL` |
| `android.hardware.nfc@1.1.so` | ELF64 AArch64 | `B_HIDL` + `android.hardware.nfc@1.0.so` |
| `android.hardware.nfc@1.2.so` | ELF64 AArch64 | `B_HIDL` + `android.hardware.nfc@1.0.so`, `android.hardware.nfc@1.1.so` |
| `android.hardware.power-V1-ndk_platform.so` | ELF64 AArch64 | `B_AIDL` |
| `android.hardware.radio.deprecated@1.0.so` | ELF64 AArch64 | `B_HIDL` + `android.hardware.radio@1.0.so` |
| `android.hardware.thermal@2.0.so` | ELF64 AArch64 | `B_HIDL` + `android.hardware.thermal@1.0.so` |
| `android.hardware.usb@1.0.so` | ELF64 AArch64 | `B_HIDL` |
| `android.hardware.usb@1.1.so` | ELF64 AArch64 | `B_HIDL` + `android.hardware.usb@1.0.so` |
| `android.hardware.usb@1.2.so` | ELF64 AArch64 | `B_HIDL` + `android.hardware.usb@1.0.so`, `android.hardware.usb@1.1.so` |
| `android.hardware.vibrator-V1-ndk_platform.so` | ELF64 AArch64 | `B_AIDL` |
| `android.hardware.weaver@1.0.so` | ELF64 AArch64 | `B_HIDL` |
| `android.hardware.wifi.hostapd@1.0.so` | ELF64 AArch64 | `B_HIDL` + `android.hardware.wifi.supplicant@1.0.so` |
| `android.hardware.wifi.hostapd@1.1.so` | ELF64 AArch64 | `B_HIDL` + `android.hardware.wifi.hostapd@1.0.so`, `android.hardware.wifi.supplicant@1.0.so` |
| `android.hardware.wifi.hostapd@1.2.so` | ELF64 AArch64 | `B_HIDL` + `android.hardware.wifi.hostapd@1.0.so`, `android.hardware.wifi.hostapd@1.1.so`, `android.hardware.wifi.supplicant@1.0.so` |
| `android.hardware.wifi.supplicant@1.0.so` | ELF64 AArch64 | `B_HIDL` |
| `android.hardware.wifi.supplicant@1.1.so` | ELF64 AArch64 | `B_HIDL` + `android.hardware.wifi.supplicant@1.0.so` |
| `android.hardware.wifi.supplicant@1.2.so` | ELF64 AArch64 | `B_HIDL` + `android.hardware.wifi.supplicant@1.0.so`, `android.hardware.wifi.supplicant@1.1.so` |
| `android.hardware.wifi.supplicant@1.3.so` | ELF64 AArch64 | `B_HIDL` + `android.hardware.wifi.supplicant@1.0.so`, `android.hardware.wifi.supplicant@1.1.so`, `android.hardware.wifi.supplicant@1.2.so`, `android.hardware.wifi@1.0.so` |
| `android.hardware.wifi@1.0.so` | ELF64 AArch64 | `B_HIDL` |
| `android.hardware.wifi@1.1.so` | ELF64 AArch64 | `B_HIDL` + `android.hardware.wifi@1.0.so` |
| `android.hardware.wifi@1.2.so` | ELF64 AArch64 | `B_HIDL` + `android.hardware.wifi@1.0.so`, `android.hardware.wifi@1.1.so` |
| `android.hardware.wifi@1.3.so` | ELF64 AArch64 | `B_HIDL` + `android.hardware.wifi@1.0.so`, `android.hardware.wifi@1.1.so`, `android.hardware.wifi@1.2.so` |
| `android.hardware.wifi@1.4.so` | ELF64 AArch64 | `B_HIDL` + `android.hardware.wifi@1.0.so`, `android.hardware.wifi@1.1.so`, `android.hardware.wifi@1.2.so`, `android.hardware.wifi@1.3.so` |
| `android.system.wifi.keystore@1.0.so` | ELF64 AArch64 | `B_HIDL` |
| `liboemcrypto.so` | ELF32 ARM | `libteecl.so`, `libc.so`, `libm.so`, `libdl.so`, `liblog.so` |
| `libwifi-system-iface.so` | ELF64 AArch64 | `B_WIFI` |


## 4. Budget

The reference table is the target `super` table from
`docs/REBASE-AUDIT.md` (capacity, 1 MiB alignment, non-A/B `group_basic`).
The R1 headroom is the **248,516,608-byte** margin of `BOOT-PATH.md` under
the CI ceiling `9,382,658,048` bytes (ceiling = 9,432,989,696 group limit
minus 48 MiB margin; four measured partitions 9,134,080,000 + minimal
`system_ext` 61,440).

| Check | Bytes |
|---|---:|
| `system` target capacity (`docs/REBASE-AUDIT.md`) | 7,374,635,008 |
| vivo `system` image used in `BOOT-PATH.md` | 7,313,661,952 |
| Headroom under the 7,033 MiB `system` limit before R1 | 60,973,056 |
| R1 libraries, raw total (conservative upper bound) | 11,044,792 |
| `system` after raw addition | 7,324,706,744 |
| Headroom under the `system` limit after raw addition | **49,928,264** |
| CI ceiling for `super` | 9,382,658,048 |
| Four-partition sum without `system_ext` | 9,134,080,000 |
| Minimal `system_ext` image (functional minimum) | 61,440 |
| **R1 margin before libraries** | **248,516,608** |
| R1 libraries, raw total | 11,044,792 |
| **Remaining `super` margin after raw addition** | **237,471,816** |

The raw sum is the worst case: `mkfs.erofs -zlz4hc` compresses the files into
the new `system.img`, so the real image growth is at most 11,044,792 bytes.
Even with no compression at all, the 48 files consume only 4.44% of the
248,516,608-byte R1 margin and leave 49,928,264 bytes under the `system`
capacity (7,324,706,744 <= 7,374,635,008). The target table's own group/super
margins remain unchanged because no partition capacity is changed.

If the VNDK 30 APEX is relied on for the 47 VNDK libraries, the only new
file is `liboemcrypto.so`: **54,712 bytes**; the `super` margin becomes
`248,516,608 - 54,712 = 248,461,896` bytes and the `system` headroom becomes
`60,973,056 - 54,712 = 60,918,344` bytes.

`docs/REBASE-BUILD.md` was not available at measurement time: the path
returns HTTP 404 on both `main` and `research/external-sources`. No disk
budget from that document is quoted or guessed. All large downloads were
removed after measurement (section 6).

## 5. Injection into the `system` image at build

The libraries belong in the `system` image, not in `vendor` and not in
`system_ext`. The build's system tree is selected exactly as in
`ci/build9.sh` and `ci/build16.sh`:

```sh
W="${WORK:-$PWD/work}"
S="$W/vivo/root/system"
[ -d "$S/system/priv-app" ] && S="$S/system"
```

Before the `mkfs.erofs` call in `ci/build9.sh` (after debloat/trim and after
the VNDK 30 APEX stage has placed `/system/apex/com.android.vndk.v30.apex`):

1. **Stage the files.** Keep 45 arm64 files in a staging directory `L/lib64`
   and 3 arm files in `L/lib`:
   - `L/lib/`: `android.hardware.cas@1.1.so`,
     `android.hardware.cas@1.2.so`, `liboemcrypto.so`.
   - `L/lib64/`: the other 45 files.

   Install them with root ownership and mode 0644:

   ```sh
   sudo install -d -m 0755 "$S/lib64" "$S/lib"
   sudo cp "$L/lib64/"*.so "$S/lib64/"
   sudo cp "$L/lib/"*.so    "$S/lib/"
   sudo chown 0:0 "$S/lib64/"*.so "$S/lib/"*.so
   sudo chmod 0644 "$S/lib64/"*.so "$S/lib/"*.so
   ```

   Do not overwrite an existing file: the 48 names are absent from the vivo
   `system` tree. Verify presence and SHA-256 against table 3.1 before
   packing (`sha256sum -c` with paths mapped to `$S/lib64` or `$S/lib`).

2. **Check SELinux labels after packing.** `mkfs.erofs` must receive the vivo
   platform file contexts so the files get labels, exactly like the current
   `ci/build9.sh`:

   ```sh
   sudo mkfs.erofs -zlz4hc --mount-point=/system \
     --file-contexts="$S/etc/selinux/plat_file_contexts" \
     "$O/system.img" "$S"
   ```

   (`-zlz4hc,12` is the measured variant in `docs/INIT-PATCH.md`; use the
   compression option matching the active CI script.) Do not use
   `fsck.erofs --extract` to check labels: it drops xattrs. Mount the image
   read-only and read `security.selinux` with `getfattr`, for example:

   ```sh
   sudo mount -t erofs -o loop,ro "$O/system.img" /mnt/ero
   sudo getfattr -n security.selinux --only-values /mnt/ero/lib64/android.hardware.wifi@1.4.so
   sudo getfattr -n security.selinux --only-values /mnt/ero/lib/liboemcrypto.so
   sudo umount /mnt/ero
   ```

   The generic `plat_file_contexts` rule should produce the normal system
   library label; verify it rather than assuming. The existing R1 fallback
   (`hw/sepolicy/02-vendor-permissive.sh`) already marks the 60 vendor HAL
   domains permissive; no new vendor policy rule is added by this procedure.

3. **Verify the vendor-side closure before packing.** Re-run the `NEEDED`
   scan on the 24 executables against `/system/lib64`, `/system/lib`,
   `/vendor/lib64`, `/vendor/lib` and the VNDK 30 list; assert every
   `NEEDED` name resolves in the matching ABI class and that the 48 names
   are the only ones added. A quick check of the 48 files is:

   ```sh
   for f in "$S/lib64/"*.so "$S/lib/"*.so; do
     readelf -d "$f" | awk '/NEEDED/{print $NF}'
   done
   ```

   All direct dependencies in table 3.2 must resolve; in particular
   `liboemcrypto.so` needs `libteecl.so` from `vendor/lib`, and the AIDL
   libraries need `libbinder_ndk.so` from the system/VNDK set. The measured
   closure result is zero unresolved.

4. **Size gate and pack.** Let `ci/build12.sh` do its existing image checks.
   Its target for the five logical partitions is
   `9,432,989,696 - 48 MiB = 9,382,658,048` bytes (the same CI ceiling used
   for the R1 margin). With the raw 11,044,792-byte addition the expected
   remaining margin is at least 237,471,816 bytes; the `system.img` must stay
   at or below `7,374,635,008` bytes (target capacity), and the packed image
   growth must be `<= 11,044,792` bytes. If any check fails, stop before
   `lpmake` / packaging.

5. **Optional minimal mode.** If the injected
   `/system/apex/com.android.vndk.v30.apex` is verified to contain the 47
   VNDK names (the v30 payload measured in `docs/VNDK-APEX.md` has 286
   `.so` per ABI and the 254/36 core/SP lists that include all 47), then copy
   only `liboemcrypto.so` to `$S/lib/` and skip the 47 copies. The vendor
   namespace search order is: vendor VNDK extension paths, then
   `/apex/com.android.vndk.v30/${LIB}`, then the default-namespace link that
   exposes `/system/${LIB}` (`system/linkerconfig/.../vndk.cc`); the full
   copy remains valid in either case, while the minimal mode adds only
   54,712 bytes. The 32-bit `liboemcrypto.so` is outside the VNDK and must
   be added in both modes.

Ordering matters: place the files and the VNDK 30 APEX before the final
`ci/build9.sh` system pack; otherwise they are not in `out/system.img` and the
`ci/build12.sh` five-partition budget checks will not see them.

## 6. Cleanup and limitations

- **Deleted after measurement:** the Samsung firmware zip, AP tar stream,
  `super.img.lz4`, `system.img`, `vendor.img`, `product.img`; the LineageOS 24
  zip and extracted images; all downloaded/extracted library staging files and temporary unpack
  trees from this turn. Only this document, small source metadata, the full digest list
  `work/r1_final.json` and the measurement scripts from this turn remain in
  `work/`.
- **Not done, as required:** no `super.img` was built, no zip was built, no
  phone was touched, nothing was flashed, `main` was not modified.
- **Not proven here:** the ColorOS 16.0.5 `system` was not read (quota); the
  VNDK 30 APEX payload was not re-extracted in this turn, so the 47-name
  VNDK overlap is a name-list match against the measured VNDK-APEX document,
  not a fresh payload extraction; the rebuilt `system.img` was not produced
  or booted. The measured 11,044,792 bytes are file sizes (raw upper bound),
  not a rebuilt image size.

