# HIDL/AIDL closure proof for the ColorOS 16.0.5 vendor (risk R1)

Status: 2026-12-15. Scope: real files, no phone, no flash, no image rebuild.
This report re-measures the 48 libraries of
[`assets/hidl-libs.manifest.tsv`](../assets/hidl-libs.manifest.tsv) and proves
their effect on the 24 ColorOS 16.0.5 `x1s` vendor executables that had
unresolved `DT_NEEDED` entries.

## 1. Result

- **Manifest conformity: YES, 48/48.** Every file was downloaded or extracted
  from its recorded source, and its exact size and SHA-256 match the manifest.
  No divergence was found. Total: **11,044,792 bytes**.
- **Repaired executables: 24/24.** Before placement, 24 of the 281 executable
  paths under `/vendor/bin` fail the vendor closure (58 unresolved links to
  48 distinct names). After placing the 48 files at `/system/lib64` and
  `/system/lib`, **0 unresolved `NEEDED` names remain in the 24 closures**.
- **ABI / SONAME / interfaces:** all 48 files have the ELF class, machine and
  SONAME expected by the manifest; all 76 interface-versioned links in the
  24 closures resolve to providers with the requested version (55 of those
  links were missing before).
- **Symbols:** across all 24 binaries, 749 undefined symbols in the
  `android::hardware`, `android::frameworks` and `android::system` namespaces
  are resolved by the closed library set; 0 are missing. Eight representative
  binaries were checked with `readelf -d` and `readelf --dyn-syms`.
- **Shared-library versions:** the vendor tree contains no copy of `libc.so`,
  `liblog.so`, `libbase.so` or `libutils.so`, so there is no vendor-local copy
  conflict. The target system `liblog.so` defines the required `LIBLOG`
  version; the one recovered `@LIBLOG` symbol (`__android_log_assert`) exists.
  `libc` compatibility is not fully proven because the actual runtime bionic
  `libc.so` binary was not available (the target tree contains only the
  symlink to `/apex/com.android.runtime/lib64/bionic/libc.so`).
- **Still uncertain:** actual runtime `libc` symbol availability (43
  `LIBC*`-versioned symbols), the pinned VNDK 30 APEX payload (not fetched:
  its fetch helper requires a 4.4 GB image container, outside the budget),
  and the full rebuilt `system`/`system_ext` inventory. These are detailed in
  section 7.

## 2. Real inputs and provenance

| Input | Measured identity | Use |
|---|---|---|
| ColorOS 16.0.5 `x1s` vendor | `vendor.img` **1,232,957,440 B**, SHA-256 `8a9d390bc4550cab45fafe32d6710c6eca81240683da4a9394c59f2e5c5d7849` | Extracted fresh with `fsck.erofs` into a temporary vendor tree: 1,614 files, 281 executable paths (103 distinct ELF files plus 178 symlink aliases). The image already existed in the workspace; its size and SHA-256 were re-measured and match. |
| Samsung firmware `G981BXXSNHYB1` (SM-G981B, CSC DBT) | `SM-G981B_4_20250301093611_lwlpex4ev9_fac.zip` **7,309,067,912 B**, SHA-256 `9cc96956d4508a95ab9bcfccfa3f54ba583b97c275961af9e98dec775d32c564`, MD5 `83c6db11e155a72663b3c61ff8c04188` | Downloaded through Samsung FUS with `samloader-rs` 2.2.0 (`G981BXXSNHYB1/G981BOXMNHYB1/G981BXXSNHYB2/G981BXXSNHYB1`). |
| Samsung `super.img.lz4` | **5,899,675,675 B**, SHA-256 `0e671c10bfff588b5af9b5aad0da5edeb9e2ba32e299b1e2f1f5f7bb0cf66cc3` | Streamed out of the AP tar; liblp sparse reader extracted the partitions. |
| Samsung `system.img` | **6,241,701,888 B**, SHA-256 `ee5f1bdfe5f57ff4f509f345f55f9d1d7cfa9e595f43f4c6dc7ec7c02f353947` | Matches `docs/HIDL-LIBS.md`; 24 libraries dumped from `/system/lib64` with `debugfs`. |
| Samsung `vendor.img` | **1,459,277,824 B**, SHA-256 `99533d58a90c630e566ade9b8a050ddf83abc080c5a8e943d04abac40a52b37a` | Matches `docs/HIDL-LIBS.md`; `liboemcrypto.so` dumped from `/lib` with `debugfs`. |
| LineageOS 24 `x1s` | `lineage-24.0-20261211-nightly-x1s-signed.zip` **1,222,111,228 B**, SHA-256 `e2ad35f2f789182b351649c0c3b017ef1c65eb2a5d485fd66f16749b02465480` | Downloaded from the URL in the manifest. `vendor.new.dat.br` decompressed to 61,878 blocks (253,452,288 B) and extracted as EROFS; 7 files selected and hashed. |
| AOSP VNDK 30 prebuilts | 16 files from `platform/prebuilts/vndk/v30`, commit `5f9884aa352825291757dfd6694b874ad8c1805e` | Fetched individually from the pinned Gitiles URLs (`?format=TEXT`, base64 decoded) and hashed. |

**Download budget:** the downloads of this turn total **8,536,632,724 bytes**
(Samsung firmware 7,309,067,912 B + LineageOS zip 1,222,111,228 B + AOSP
5,453,584 B), which is 7.95 GiB / 8.54 GB decimal. Even if the pre-existing
ColorOS vendor image (1,232,957,440 B) is counted, the total is
9,769,590,164 bytes (9.77 GB decimal), below the 10 GB budget. All downloads
and intermediate extracted images from this turn were removed after the
measurements (section 9).

### 2.1 Source URLs and licence summary

- **Samsung system (24 files, 3,761,264 B):** source page
  `https://samfw.com/firmware/SM-G981B/DBT/G981BXXSNHYB1`; the binaries come
  from the Samsung Android 11 firmware `G981BXXSNHYB1`. The interfaces are
  AOSP HIDL/AIDL interfaces (Apache-2.0 interface source); the binaries remain
  subject to Samsung firmware terms.
- **Samsung vendor (1 file, 54,712 B):** `liboemcrypto.so` from the same
  firmware's `/vendor/lib`; proprietary Samsung/Widevine, no open-source
  licence.
- **LineageOS 24 vendor (7 files, 1,775,232 B):** official
  `lineage-24.0-20261211-nightly-x1s-signed.zip`, URL in the manifest; AOSP
  interface source Apache-2.0, binaries distributed under the LineageOS 24
  build terms.
- **AOSP VNDK 30 (16 files, 5,453,584 B):** pinned Gitiles commit above;
  Apache-2.0, with the snapshot's `common/NOTICE_FILES/` third-party notices.

## 3. Method

1. **Hash gate.** Each staged library is read from `libs/lib64` or `libs/lib`
   and compared byte-for-byte by size and SHA-256 to the manifest. Any
   divergence stops the run and names the file.
2. **Vendor closure before placement.** Every ELF executable path under
   `/vendor/bin` recursively (281 paths: 103 distinct ELF files plus 178
   symlink aliases) is inspected with `readelf -d`. Search path in order:
   `vendor/lib64|lib`, optional `system_ext/lib64|lib`, optional APEX library
   directories, target `system/lib64|lib`, then the injected `/system/lib64|lib`.
   The closure traverses `vendor`, `system_ext` and injected libraries; target
   `system` and APEX providers are platform leaves (their names must resolve,
   their own dependency graphs are not traversed). Symlinks to
   `/apex/com.android.runtime/...` are recorded as runtime links. Vendor
   symlinks such as `libOpenCL.so -> /vendor/lib64/egl/libGLES_mali.so` are
   resolved inside the vendor tree.
3. **Vendor closure after placement.** The same computation adds the 48
   verified files as `/system/lib64` or `/system/lib` providers. Before status:
   **24 executables, 58 unresolved links, 48 names**. After status: **24/24
   resolved, 0 unresolved**. Exactly the 48 manifest names are the baseline
   failure set.
4. **ABI, SONAME, symbol and interface checks.** `readelf -h`, `readelf -d`,
   `readelf -V` and `readelf --dyn-syms -W` are parsed for all 48 libraries and
   for the 24 targets; eight binaries are reported individually in section 6.
   Interface version equality is checked against both the provider filename
   and its `DT_SONAME`.

The target system inventory used for resolution is the real vivo library
extraction available in `work/vivo/system-lib64` and `work/vivo/system-lib`
(1,244 and 817 files). The target `/system_ext` is the minimal one from
`docs/REBASE-BUILD.md` section 4.4 (only `hwservicemanager` and its `.rc`), so
its `lib64`/`lib` search path is empty. Five vendor APEX files were scanned
with `debugfs` on their `apex_payload.img`; none contains a `.so` library.

## 4. Manifest verification: 48/48 conform

Every row below matched its manifest size **and** full SHA-256 (0 mismatches).
The table is the provenance/licence view of the same 48 rows; the authoritative
per-row URL and full digests are in
[`assets/hidl-libs.manifest.tsv`](../assets/hidl-libs.manifest.tsv).

| Library | ABI / destination | Bytes | Source | Licence |
|---|---|---:|---|---|
| `android.frameworks.cameraservice.common@2.0.so` | arm64 / `/system/lib64` | 10528 | Samsung system | Apache-2.0 iface; Samsung FW |
| `android.frameworks.cameraservice.device@2.0.so` | arm64 / `/system/lib64` | 188776 | Samsung system | Apache-2.0 iface; Samsung FW |
| `android.frameworks.cameraservice.service@2.0.so` | arm64 / `/system/lib64` | 140272 | Samsung system | Apache-2.0 iface; Samsung FW |
| `android.frameworks.cameraservice.service@2.1.so` | arm64 / `/system/lib64` | 144848 | Samsung system | Apache-2.0 iface; Samsung FW |
| `android.hardware.biometrics.face@1.0.so` | arm64 / `/system/lib64` | 178512 | Samsung system | Apache-2.0 iface; Samsung FW |
| `android.hardware.biometrics.fingerprint@2.1.so` | arm64 / `/system/lib64` | 159728 | Samsung system | Apache-2.0 iface; Samsung FW |
| `android.hardware.bluetooth@1.0.so` | arm64 / `/system/lib64` | 125120 | Samsung system | Apache-2.0 iface; Samsung FW |
| `android.hardware.camera.provider@2.4.so` | arm64 / `/system/lib64` | 144600 | Samsung system | Apache-2.0 iface; Samsung FW |
| `android.hardware.camera.provider@2.5.so` | arm64 / `/system/lib64` | 89096 | Samsung system | Apache-2.0 iface; Samsung FW |
| `android.hardware.camera.provider@2.6.so` | arm64 / `/system/lib64` | 150240 | Samsung system | Apache-2.0 iface; Samsung FW |
| `android.hardware.cas@1.1.so` | arm / `/system/lib` | 145308 | LineageOS 24 vendor | Apache-2.0 iface; LineageOS 24 |
| `android.hardware.cas@1.2.so` | arm / `/system/lib` | 154164 | LineageOS 24 vendor | Apache-2.0 iface; LineageOS 24 |
| `android.hardware.common-V1-ndk_platform.so` | arm64 / `/system/lib64` | 11416 | AOSP VNDK 30 | Apache-2.0 (AOSP) |
| `android.hardware.configstore@1.0.so` | arm64 / `/system/lib64` | 116552 | Samsung system | Apache-2.0 iface; Samsung FW |
| `android.hardware.configstore@1.1.so` | arm64 / `/system/lib64` | 98336 | Samsung system | Apache-2.0 iface; Samsung FW |
| `android.hardware.dumpstate@1.0.so` | arm64 / `/system/lib64` | 70744 | Samsung system | Apache-2.0 iface; Samsung FW |
| `android.hardware.dumpstate@1.1.so` | arm64 / `/system/lib64` | 79816 | Samsung system | Apache-2.0 iface; Samsung FW |
| `android.hardware.memtrack@1.0.so` | arm64 / `/system/lib64` | 75408 | Samsung system | Apache-2.0 iface; Samsung FW |
| `android.hardware.neuralnetworks@1.0.so` | arm64 / `/system/lib64` | 239728 | LineageOS 24 vendor | Apache-2.0 iface; LineageOS 24 |
| `android.hardware.neuralnetworks@1.1.so` | arm64 / `/system/lib64` | 115360 | LineageOS 24 vendor | Apache-2.0 iface; LineageOS 24 |
| `android.hardware.neuralnetworks@1.2.so` | arm64 / `/system/lib64` | 456552 | LineageOS 24 vendor | Apache-2.0 iface; LineageOS 24 |
| `android.hardware.neuralnetworks@1.3.so` | arm64 / `/system/lib64` | 490176 | LineageOS 24 vendor | Apache-2.0 iface; LineageOS 24 |
| `android.hardware.nfc@1.0.so` | arm64 / `/system/lib64` | 156080 | Samsung system | Apache-2.0 iface; Samsung FW |
| `android.hardware.nfc@1.1.so` | arm64 / `/system/lib64` | 166360 | Samsung system | Apache-2.0 iface; Samsung FW |
| `android.hardware.nfc@1.2.so` | arm64 / `/system/lib64` | 115760 | Samsung system | Apache-2.0 iface; Samsung FW |
| `android.hardware.power-V1-ndk_platform.so` | arm64 / `/system/lib64` | 34176 | AOSP VNDK 30 | Apache-2.0 (AOSP) |
| `android.hardware.radio.deprecated@1.0.so` | arm64 / `/system/lib64` | 167672 | Samsung system | Apache-2.0 iface; Samsung FW |
| `android.hardware.thermal@2.0.so` | arm64 / `/system/lib64` | 173944 | LineageOS 24 vendor | Apache-2.0 iface; LineageOS 24 |
| `android.hardware.usb@1.0.so` | arm64 / `/system/lib64` | 121472 | Samsung system | Apache-2.0 iface; Samsung FW |
| `android.hardware.usb@1.1.so` | arm64 / `/system/lib64` | 122952 | Samsung system | Apache-2.0 iface; Samsung FW |
| `android.hardware.usb@1.2.so` | arm64 / `/system/lib64` | 147608 | AOSP VNDK 30 | Apache-2.0 (AOSP) |
| `android.hardware.vibrator-V1-ndk_platform.so` | arm64 / `/system/lib64` | 64792 | AOSP VNDK 30 | Apache-2.0 (AOSP) |
| `android.hardware.weaver@1.0.so` | arm64 / `/system/lib64` | 85624 | AOSP VNDK 30 | Apache-2.0 (AOSP) |
| `android.hardware.wifi.hostapd@1.0.so` | arm64 / `/system/lib64` | 85600 | AOSP VNDK 30 | Apache-2.0 (AOSP) |
| `android.hardware.wifi.hostapd@1.1.so` | arm64 / `/system/lib64` | 133016 | AOSP VNDK 30 | Apache-2.0 (AOSP) |
| `android.hardware.wifi.hostapd@1.2.so` | arm64 / `/system/lib64` | 108600 | AOSP VNDK 30 | Apache-2.0 (AOSP) |
| `android.hardware.wifi.supplicant@1.0.so` | arm64 / `/system/lib64` | 1306368 | AOSP VNDK 30 | Apache-2.0 (AOSP) |
| `android.hardware.wifi.supplicant@1.1.so` | arm64 / `/system/lib64` | 479824 | AOSP VNDK 30 | Apache-2.0 (AOSP) |
| `android.hardware.wifi.supplicant@1.2.so` | arm64 / `/system/lib64` | 716168 | AOSP VNDK 30 | Apache-2.0 (AOSP) |
| `android.hardware.wifi.supplicant@1.3.so` | arm64 / `/system/lib64` | 658192 | AOSP VNDK 30 | Apache-2.0 (AOSP) |
| `android.hardware.wifi@1.0.so` | arm64 / `/system/lib64` | 1034648 | Samsung system | Apache-2.0 iface; Samsung FW |
| `android.hardware.wifi@1.1.so` | arm64 / `/system/lib64` | 189592 | AOSP VNDK 30 | Apache-2.0 (AOSP) |
| `android.hardware.wifi@1.2.so` | arm64 / `/system/lib64` | 548320 | AOSP VNDK 30 | Apache-2.0 (AOSP) |
| `android.hardware.wifi@1.3.so` | arm64 / `/system/lib64` | 317624 | AOSP VNDK 30 | Apache-2.0 (AOSP) |
| `android.hardware.wifi@1.4.so` | arm64 / `/system/lib64` | 566664 | AOSP VNDK 30 | Apache-2.0 (AOSP) |
| `android.system.wifi.keystore@1.0.so` | arm64 / `/system/lib64` | 84272 | Samsung system | Apache-2.0 iface; Samsung FW |
| `liboemcrypto.so` | arm / `/system/lib` | 54712 | Samsung vendor | Proprietary (Samsung/Widevine) |
| `libwifi-system-iface.so` | arm64 / `/system/lib64` | 19472 | Samsung system | Apache-2.0 iface; Samsung FW |

## 5. The 24 executables: before and after

*Missing before (direct)* is the executable's own `DT_NEEDED`. *Missing
before (vendor closure)* includes a missing library reached through a vendor
library. *R1 interface requested → provided* compares the version in the
needed library name with the version in the provider's filename/SONAME; `*`
in the tool output marks R1-missing interfaces. All values were measured on the
extracted vendor tree.

| Executable under `/vendor/` | ABI | Missing before (direct `DT_NEEDED`) | Missing before (vendor closure) | After | R1 interface requested → provided |
|---|---|---|---|---|---|
| `/bin/hermesd` | ELF64 AArch64 | android.hardware.weaver@1.0.so | android.hardware.weaver@1.0.so | resolved; none | `android.hardware.weaver@1.0` → 1.0 |
| `/bin/hw/android.hardware.biometrics.face-service.facehal` | ELF64 AArch64 | — | android.frameworks.cameraservice.common@2.0.so, android.frameworks.cameraservice.device@2.0.so, android.frameworks.cameraservice.service@2.0.so, android.frameworks.cameraservice.service@2.1.so | resolved; none | `android.frameworks.cameraservice.common@2.0` → 2.0, `android.frameworks.cameraservice.device@2.0` → 2.0, `android.frameworks.cameraservice.service@2.0` → 2.0, `android.frameworks.cameraservice.service@2.1` → 2.1 |
| `/bin/hw/android.hardware.bluetooth@1.0-service` | ELF64 AArch64 | android.hardware.bluetooth@1.0.so | android.hardware.bluetooth@1.0.so | resolved; none | `android.hardware.bluetooth@1.0` → 1.0 |
| `/bin/hw/android.hardware.cas@1.2-service-lazy` | ELF32 ARM | android.hardware.cas@1.1.so, android.hardware.cas@1.2.so | android.hardware.cas@1.1.so, android.hardware.cas@1.2.so | resolved; none | `android.hardware.cas@1.1` → 1.1, `android.hardware.cas@1.2` → 1.2 |
| `/bin/hw/android.hardware.configstore@1.1-service` | ELF64 AArch64 | android.hardware.configstore@1.0.so, android.hardware.configstore@1.1.so | android.hardware.configstore@1.0.so, android.hardware.configstore@1.1.so | resolved; none | `android.hardware.configstore@1.0` → 1.0, `android.hardware.configstore@1.1` → 1.1 |
| `/bin/hw/android.hardware.dumpstate@1.1-service-lazy` | ELF64 AArch64 | android.hardware.dumpstate@1.0.so, android.hardware.dumpstate@1.1.so | android.hardware.dumpstate@1.0.so, android.hardware.dumpstate@1.1.so | resolved; none | `android.hardware.dumpstate@1.0` → 1.0, `android.hardware.dumpstate@1.1` → 1.1 |
| `/bin/hw/android.hardware.health@2.1-service-samsung` | ELF64 AArch64 | — | android.hardware.thermal@2.0.so | resolved; none | `android.hardware.thermal@2.0` → 2.0 |
| `/bin/hw/android.hardware.memtrack@1.0-service` | ELF64 AArch64 | android.hardware.memtrack@1.0.so | android.hardware.memtrack@1.0.so | resolved; none | `android.hardware.memtrack@1.0` → 1.0 |
| `/bin/hw/android.hardware.neuralnetworks@1.3-service.eden-drv` | ELF64 AArch64 | android.hardware.neuralnetworks@1.0.so, android.hardware.neuralnetworks@1.1.so, android.hardware.neuralnetworks@1.2.so, android.hardware.neuralnetworks@1.3.so | android.hardware.neuralnetworks@1.0.so, android.hardware.neuralnetworks@1.1.so, android.hardware.neuralnetworks@1.2.so, android.hardware.neuralnetworks@1.3.so | resolved; none | `android.hardware.neuralnetworks@1.0` → 1.0, `android.hardware.neuralnetworks@1.1` → 1.1, `android.hardware.neuralnetworks@1.2` → 1.2, `android.hardware.neuralnetworks@1.3` → 1.3 |
| `/bin/hw/android.hardware.power.samsung-service` | ELF64 AArch64 | android.hardware.power-V1-ndk_platform.so | android.hardware.power-V1-ndk_platform.so | resolved; none | `android.hardware.power@V1` → V1 |
| `/bin/hw/android.hardware.usb@1.3-service.coral` | ELF64 AArch64 | android.hardware.usb@1.0.so, android.hardware.usb@1.1.so, android.hardware.usb@1.2.so | android.hardware.usb@1.0.so, android.hardware.usb@1.1.so, android.hardware.usb@1.2.so | resolved; none | `android.hardware.usb@1.0` → 1.0, `android.hardware.usb@1.1` → 1.1, `android.hardware.usb@1.2` → 1.2 |
| `/bin/hw/android.hardware.wifi@1.0-service` | ELF64 AArch64 | libwifi-system-iface.so, android.hardware.wifi@1.0.so, android.hardware.wifi@1.1.so, android.hardware.wifi@1.2.so, android.hardware.wifi@1.3.so, android.hardware.wifi@1.4.so | android.hardware.wifi@1.0.so, android.hardware.wifi@1.1.so, android.hardware.wifi@1.2.so, android.hardware.wifi@1.3.so, android.hardware.wifi@1.4.so, libwifi-system-iface.so | resolved; none | `android.hardware.wifi@1.0` → 1.0, `android.hardware.wifi@1.1` → 1.1, `android.hardware.wifi@1.2` → 1.2, `android.hardware.wifi@1.3` → 1.3, `android.hardware.wifi@1.4` → 1.4 |
| `/bin/hw/hostapd` | ELF64 AArch64 | android.hardware.wifi.hostapd@1.0.so, android.hardware.wifi.hostapd@1.1.so, android.hardware.wifi.hostapd@1.2.so | android.hardware.wifi.hostapd@1.0.so, android.hardware.wifi.hostapd@1.1.so, android.hardware.wifi.hostapd@1.2.so, android.hardware.wifi.supplicant@1.0.so | resolved; none | `android.hardware.wifi.hostapd@1.0` → 1.0, `android.hardware.wifi.hostapd@1.1` → 1.1, `android.hardware.wifi.hostapd@1.2` → 1.2, `android.hardware.wifi.supplicant@1.0` → 1.0 |
| `/bin/hw/mppserver` | ELF64 AArch64 | — | android.hardware.common-V1-ndk_platform.so | resolved; none | `android.hardware.common@V1` → V1 |
| `/bin/hw/rild` | ELF64 AArch64 | — | android.hardware.radio.deprecated@1.0.so | resolved; none | `android.hardware.radio.deprecated@1.0` → 1.0 |
| `/bin/hw/sec.android.hardware.nfc@1.2-service` | ELF64 AArch64 | android.hardware.nfc@1.0.so, android.hardware.nfc@1.1.so, android.hardware.nfc@1.2.so | android.hardware.nfc@1.0.so, android.hardware.nfc@1.1.so, android.hardware.nfc@1.2.so | resolved; none | `android.hardware.nfc@1.0` → 1.0, `android.hardware.nfc@1.1` → 1.1, `android.hardware.nfc@1.2` → 1.2 |
| `/bin/hw/vendor.samsung.hardware.biometrics.face@3.0-service` | ELF64 AArch64 | android.hardware.biometrics.face@1.0.so | android.hardware.biometrics.face@1.0.so | resolved; none | `android.hardware.biometrics.face@1.0` → 1.0 |
| `/bin/hw/vendor.samsung.hardware.biometrics.fingerprint@3.0-service` | ELF64 AArch64 | android.hardware.biometrics.fingerprint@2.1.so | android.hardware.biometrics.fingerprint@2.1.so | resolved; none | `android.hardware.biometrics.fingerprint@2.1` → 2.1 |
| `/bin/hw/vendor.samsung.hardware.camera.provider@4.0-service_64` | ELF64 AArch64 | android.hardware.camera.provider@2.4.so | android.hardware.camera.provider@2.4.so, android.hardware.camera.provider@2.5.so, android.hardware.camera.provider@2.6.so | resolved; none | `android.hardware.camera.provider@2.4` → 2.4, `android.hardware.camera.provider@2.5` → 2.5, `android.hardware.camera.provider@2.6` → 2.6 |
| `/bin/hw/vendor.samsung.hardware.thermal@1.0-service` | ELF64 AArch64 | android.hardware.thermal@2.0.so, android.frameworks.cameraservice.service@2.0.so, android.frameworks.cameraservice.service@2.1.so | android.frameworks.cameraservice.service@2.0.so, android.frameworks.cameraservice.service@2.1.so, android.hardware.thermal@2.0.so | resolved; none | `android.hardware.thermal@2.0` → 2.0, `android.frameworks.cameraservice.service@2.0` → 2.0, `android.frameworks.cameraservice.service@2.1` → 2.1 |
| `/bin/hw/vendor.samsung.hardware.vibrator-service` | ELF64 AArch64 | android.hardware.vibrator-V1-ndk_platform.so | android.hardware.vibrator-V1-ndk_platform.so | resolved; none | `android.hardware.vibrator@V1` → V1 |
| `/bin/hw/vendor.samsung.hardware.wifi@2.0-service` | ELF64 AArch64 | libwifi-system-iface.so, android.hardware.wifi@1.0.so, android.hardware.wifi@1.1.so, android.hardware.wifi@1.2.so, android.hardware.wifi@1.3.so, android.hardware.wifi@1.4.so | android.hardware.wifi@1.0.so, android.hardware.wifi@1.1.so, android.hardware.wifi@1.2.so, android.hardware.wifi@1.3.so, android.hardware.wifi@1.4.so, libwifi-system-iface.so | resolved; none | `android.hardware.wifi@1.0` → 1.0, `android.hardware.wifi@1.1` → 1.1, `android.hardware.wifi@1.2` → 1.2, `android.hardware.wifi@1.3` → 1.3, `android.hardware.wifi@1.4` → 1.4 |
| `/bin/hw/wpa_supplicant` | ELF64 AArch64 | android.hardware.wifi.supplicant@1.0.so, android.hardware.wifi.supplicant@1.1.so, android.hardware.wifi.supplicant@1.2.so, android.hardware.wifi.supplicant@1.3.so | android.hardware.wifi.supplicant@1.0.so, android.hardware.wifi.supplicant@1.1.so, android.hardware.wifi.supplicant@1.2.so, android.hardware.wifi.supplicant@1.3.so, android.system.wifi.keystore@1.0.so | resolved; none | `android.hardware.wifi.supplicant@1.0` → 1.0, `android.hardware.wifi.supplicant@1.1` → 1.1, `android.hardware.wifi.supplicant@1.2` → 1.2, `android.hardware.wifi.supplicant@1.3` → 1.3, `android.system.wifi.keystore@1.0` → 1.0 |
| `/bin/wvkprov` | ELF32 ARM | liboemcrypto.so | liboemcrypto.so | resolved; none | — |

Notes:

- **20** binaries have a direct missing `DT_NEEDED`; **4** (`facehal`,
  `health@2.1-service-samsung`, `mppserver`, `rild`) inherit the missing
  library through a vendor library's `NEEDED` list. The 58 links are the
  complete vendor-closure failure set and use exactly the 48 manifest names.
- **24/24** closures become empty of unresolved names after placement. Closure
  sizes (resolved libraries per binary) range from 8 (`wvkprov`) to 61
  (`neuralnetworks@1.3-service.eden-drv`); the exact closure lists are in the
  tool's JSON output.
- All 76 interface-versioned links in the 24 closures match requested =
  provided: 55 were in the missing set (table above) and 21 were already
  available from target system/vendor libraries. AIDL NDK versions (`V1`) are
  compared the same way.

## 6. ABI, symbols and shared-library versions

### 6.1 The 48 libraries

- **45 × ELF64 AArch64** in `/system/lib64` and **3 × ELF32 ARM** in
  `/system/lib` (`android.hardware.cas@1.1.so`, `cas@1.2.so`,
  `liboemcrypto.so`). All match the manifest ABI.
- **48/48 SONAME equals the file name**; no library has `DT_RPATH`/`DT_RUNPATH`.
- Total `DT_NEEDED` entries across the 48 files: **434**. Every direct
  dependency resolves in the target search path (with bionic symlinks treated
  as runtime links). No recovered file introduces a new missing dependency.

### 6.2 Sample dynamic-symbol checks (`readelf -d`, `readelf --dyn-syms`)

The eight samples span HIDL, AIDL-NDK, 32-bit ARM and the Widevine provider.
`Interface-ns` means undefined symbols beginning `_ZN7android8hardware`,
`_ZN7android10frameworks` or `_ZN7android6system`.

| Sample binary | ABI | `DT_NEEDED` | dynsym defined | dynsym undefined | Interface-ns undefined resolved | Interface-ns missing | Runtime symbols not checked |
|---|---|---:|---:|---:|---:|---:|---:|
| `/bin/hw/android.hardware.wifi@1.0-service` | ELF64 AArch64 | 17 | 17 | 328 | 197 | 0 | 32 |
| `/bin/hw/wpa_supplicant` | ELF64 AArch64 | 23 | 127 | 739 | 65 | 0 | 138 |
| `/bin/hw/android.hardware.cas@1.2-service-lazy` | ELF32 ARM | 14 | 0 | 145 | 73 | 0 | 18 |
| `/bin/hw/vendor.samsung.hardware.camera.provider@4.0-service_64` | ELF64 AArch64 | 26 | 1 | 40 | 2 | 0 | 2 |
| `/bin/hermesd` | ELF64 AArch64 | 14 | 16 | 217 | 16 | 0 | 77 |
| `/bin/wvkprov` | ELF32 ARM | 7 | 3 | 49 | 0 | 0 | 34 |
| `/bin/hw/mppserver` | ELF64 AArch64 | 10 | 10 | 35 | 0 | 0 | 6 |
| `/bin/hw/hostapd` | ELF64 AArch64 | 16 | 13 | 449 | 38 | 0 | 120 |

*Runtime symbols not checked* are undefined names not exported by any
extracted target provider. They are standard bionic/runtime entries (`malloc`,
`open`, `pthread_*`, `dlopen`, `__stack_chk_fail`, `android_fdsan_*`,
`__cfi_slowpath`, etc.); the actual `libc.so`, `libm.so` and `libdl.so` image
files are absent because the vivo tree holds symlinks to the unextracted
`/apex/com.android.runtime/.../bionic/` payload. They are therefore not
counted as missing, but they are also not proven present. Across **all 24**
binaries, **749** interface-namespace undefined symbols are resolved by the
closed set and **0** are missing.

### 6.3 Shared libraries `libc`, `liblog`, `libbase`, `libutils`

| Check | Measured result |
|---|---|
| Copies of `libc.so`, `liblog.so`, `libbase.so`, `libutils.so` in the ColorOS vendor tree | **0, 0, 0, 0** (no vendor-local version conflict) |
| Recovered libraries that list each as `DT_NEEDED` | `libc.so` 48, `liblog.so` 44, `libbase.so` 1, `libutils.so` 43 |
| Target provider found | `libc.so`: symlink to `/apex/com.android.runtime/lib64/bionic/libc.so`; `liblog.so`, `libbase.so`, `libutils.so`: real files in `work/vivo/system-lib64` with matching SONAMEs |
| Exported dynamic symbols of target providers | `liblog.so` 64, `libbase.so` 179, `libutils.so` 362 |
| Version requirements (`readelf -V`) across the 48 | `LIBBINDER_NDK`, `LIBBINDER_NDK30`, `LIBC`, `LIBC_OMR1`, `LIBC_Q`, `LIBLOG` (plus `liboemcrypto.so` self-version) |
| Target provider version definitions | `liblog.so` defines `LIBLOG`, `LIBLOG_M`, `LIBLOG_Q`, `LIBLOG_R`, etc.; `libbinder_ndk.so` defines `LIBBINDER_NDK`, `LIBBINDER_NDK30` (and later); `libbase.so`/`libutils.so` require only available `LIBC*`/`LIBLOG*` versions |
| Versioned `LIBLOG` symbols needed by recovered libraries | 1 (`__android_log_assert@LIBLOG`), **0 missing** in target `liblog.so` |
| Versioned `LIBC*` symbols needed by recovered libraries | 43; **unproven** — actual runtime `libc.so` binary not present |
| Recovered undefined dynamic symbols (all 48) | 2,005 total; 23 names not exported by any extracted target provider (all runtime/libc names listed below) |

The 23 remaining unresolved names are:
`__assert`, `__cfi_slowpath`, `__cxa_finalize`, `__errno`,
`__gnu_Unwind_Find_exidx`, `__memset_chk`, `__sF`, `__stack_chk_fail`,
`__stack_chk_guard`, `__strlcpy_chk`, `abort`, `access`,
`android_fdsan_close_with_tag`, `android_fdsan_create_owner_tag`,
`android_fdsan_exchange_owner_tag`, `close`, `dladdr`, `gettimeofday`,
`if_nametoindex`, `open`, `pthread_mutex_lock`, `pthread_mutex_unlock`,
`socket`.

Interpretation: no recovered library needs a different copy of `libc`,
`liblog`, `libbase` or `libutils` from the vendor; the vendor ships none.
The target platform's `liblog`, `libbase`, `libutils` provide the checked
symbols/versions without a measured conflict. The `libc` boundary is the
honest gap: the symlink target and 43 symbol-version requirements exist, but
the actual runtime `libc.so` bytes are not in the extracted target inventory.

## 7. What remains uncertain

1. **Runtime bionic/libc.** 43 `LIBC*`-versioned symbol requirements and the 23
   runtime undefined symbols above are assumed to resolve in the target
   Android runtime APEX (`/apex/com.android.runtime/.../bionic/libc.so`), whose
   actual file was not available. The vendor has no `libc` copy to conflict
   with, but runtime loading of the recovered libraries is not proven by
   `readelf`.
2. **VNDK 30 APEX.** The pinned `com.android.vndk.v30.apex` (114,761,728 B,
   SHA-256 `af0c5575...6eb97b`) is not present in the workspace. Its documented
   fetch path goes through a 4.4 GB pixeldrain image container; fetching it
   would break the 10 GB download budget, so it was not fetched. The five APEX
   files actually present in the vendor tree were inspected: none contains a
   `.so` payload. If the build injects the VNDK 30 APEX, its 47 VNDK names may
   shadow the `/system/lib64` copies; that payload must be re-measured before
   relying on the shadowing.
3. **Target system inventory.** Resolution used the available real vivo
   library extraction (`work/vivo/system-lib64`: 1,244 files;
   `work/vivo/system-lib`: 817 files) and the minimal `/system_ext` (no
   libraries). It is not a freshly rebuilt OriginOS 7 system image; full
   closure beyond the vendor graph and the 48 injected libraries was not
   audited. Libraries supplied by the stock vivo `system_ext` or other
   unextracted system APEX files (for example `libOpenCL` aliases are resolved
   inside vendor, but other stock `system_ext` libraries are outside the
   minimal target) were not included.
4. **Runtime proof.** No phone was used, no image was built, no zip was built
   and nothing was flashed. `readelf` name/version checks do not replace
   linker/runtime tests on the device; SELinux labels and VINTF checks are
   outside this report.

## 8. Reproducible control

`tools/audit/hidl-closure.sh` performs the manifest gate, the before/after
closure, ABI/SONAME/interface checks, the sample dynamic-symbol checks and the
shared-library conflict check on a staged library directory and a vendor tree
or vendor image. It exits 0 only when all required checks pass, 1 on a mismatch
or failed closure/ABI/interface check, and 2 on bad usage/missing input.

Run against the measured staging (exit 0 observed):

```sh
sh tools/audit/hidl-closure.sh --libs work/hidl-closure/libs --vendor-tree work/hidl-closure/vendor-target --system-lib64 work/vivo/system-lib64 --system-lib work/vivo/system-lib --json work/hidl-closure/tool-results.json
```

Observed summary:

```
MANIFEST 48/48 OK (11044792 bytes)
BEFORE 24 executables, 58 unresolved links, 48 names (match manifest: yes)
AFTER 24/24 resolved, 0 unresolved
ABI 48/48: OK; SONAME 48/48: OK
INTERFACES 76/76 requested=provided (R1 missing 55/55)
INTERFACE SYMBOLS 749 resolved, 0 missing
SHARED LIBS vendor copies: none
SHARED LIBS recovered undefined: 2005 total, 23 not found in target providers (runtime symbols)
LIBLOG versioned symbols: 1 needed, 0 missing in target liblog
LIBC versioned symbols: 43 needed; actual runtime libc binary not present (unproven)
RESULT PASS
```

A deliberately corrupted copy of `android.hardware.usb@1.0.so` was refused with
exit code 1:

```
MANIFEST 47/48 OK (11044792 bytes)
FAIL manifest android.hardware.usb@1.0.so: size 121472/121472 sha 1825db... / 6303f3...
RESULT FAIL (manifest mismatch)
```

The `--vendor-img` path was also run against the real
`work/coloros/vendor.img` (hash checked, temporary extraction removed): exit
code 0, same `RESULT PASS`. The vendor image was fresh-extracted with
`fsck.erofs`; the vendor tree had 1,614 files. Source archives and extracted
images were removed after measurement; only the report and the tool are part
of the change, plus the small local logs under `work/hidl-closure/`.

## 9. Cleanup and final state

Removed after measurement: Samsung firmware zip (7,309,067,912 B),
`super.img.lz4` (5,899,675,675 B), Samsung `system.img` and `vendor.img`
(6,241,701,888 + 1,459,277,024 B), LineageOS zip (1,222,111,228 B) and its
`vendor.new.dat.br`/`vendor.new.dat`/EROFS extraction, the 48 staged library
files (11,044,792 B), and the temporary ColorOS vendor extraction. The
pre-existing `work/coloros/vendor.img` was verified, not re-downloaded; it is
outside the downloads removed in this turn. No phone was touched and nothing
was flashed. `main` was not modified.
