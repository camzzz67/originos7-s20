# Provenance of the ten camera HIDL libraries

The Samsung camera stack of the `x1s` vendor needs ten AOSP HIDL camera
libraries. `REQUIRED` lists them. This page gives the source, the size, the
SHA-256 and the licence of each one, and says which ones are in this repository.

## The seven device and common libraries

They are read from the vivo `PD2609` system that the build already extracts
(`work/vivo/root/system/lib64`). They are **not duplicated in this repository**:
the build copies them from that tree and checks the pins in `SHA256SUMS`. The
reason is size and provenance: the tree is already on the build machine, and a
second copy in git would add 1.4 MB of binaries with no new information.

| Soname | Source | Bytes | SHA-256 | Interface exported | Licence |
|---|---|---:|---|---|---|
| `android.hardware.camera.common@1.0.so` | `PD2609` OTA, `system/lib64/` | 35 440 | `029110cc4fa95a63ebcb1b5d71a8a113502dd9e99dfa148fbbf772dada026ee0` | types library, no `ICamera*` descriptor | Apache-2.0 |
| `android.hardware.camera.device@1.0.so` | same | 301 416 | `ced71658f0efa0c6df6baed4753b92b434ef81f5d5bc6b2f1b86b2e617f841f3` | `@1.0::ICameraDevice` | Apache-2.0 |
| `android.hardware.camera.device@3.2.so` | same | 235 704 | `7b8e531d4fad24566fd87ee4183e3af0f5d0e6d6e50332975b14b873037b7090` | `@3.2::ICameraDevice` | Apache-2.0 |
| `android.hardware.camera.device@3.3.so` | same | 119 064 | `7bf429267b216ff7504deda02b22f83593f3dfa3afeae59ffaefadece054df8c` | `@3.3::ICameraDeviceSession` | Apache-2.0 |
| `android.hardware.camera.device@3.4.so` | same | 169 112 | `947992b1c860cc3c67c23bed74d87542566b5ba33ef2d5c5ac79e83888729883` | `@3.4::ICameraDeviceCallback`, `@3.4::ICameraDeviceSession` | Apache-2.0 |
| `android.hardware.camera.device@3.5.so` | same | 268 680 | `e36614ae014a60d9b85f3ee1aa113321fc077ed45cd69efcaf640f35bb95dc1a` | `@3.5::ICameraDevice`, `::ICameraDeviceCallback`, `::ICameraDeviceSession` | Apache-2.0 |
| `android.hardware.camera.device@3.6.so` | same | 268 624 | `aed0d34b83544e114787c55dad4294ea2b953620d7aec7edf5d95a7e8512fa48` | `@3.6::ICameraDevice`, `::ICameraDeviceSession`, `::ICameraOfflineSession` | Apache-2.0 |

Why these files: same device family (`x1s`), same ABI (ELF64, AArch64), same
AOSP branch as the vendor (Android 11, SDK 30), and the seven are the ones the
Samsung files were symbol-tested against (202 of 202 device and common symbols,
see `docs/CAMERA.md` §6.2).

## The three provider libraries

They are **not built in this environment**. No image we hold carries them:
the vivo system, the `y2s` system, the LineageOS 24 system and vendor, the
AOSP 11 GSI and the Pixel 5 factory system all ship only the 32-bit copies of
`provider@2.4`, `@2.5` and `@2.6`. The Samsung service is 64-bit, so the 32-bit
copies are not usable.

| Soname | Source | Licence | Status |
|---|---|---|---|
| `android.hardware.camera.provider@2.4.so` | AOSP `hardware/interfaces/camera/provider/2.4` | Apache-2.0 | to build |
| `android.hardware.camera.provider@2.5.so` | AOSP `hardware/interfaces/camera/provider/2.5` | Apache-2.0 | to build |
| `android.hardware.camera.provider@2.6.so` | AOSP `hardware/interfaces/camera/provider/2.6` | Apache-2.0 | to build |

The exact recipe is `build-provider.sh` and `docs/CAMERA.md` §6.5. It pins the
AOSP tag `android-11.0.0_r1` (`hardware/interfaces` commit
`2b81b64520696466acf1c2085172ed17c10c59f6`), forces `compile_multilib: "both"`
on the three `hidl_interface` modules, builds the three libraries, checks that
each is ELF64/AArch64 and exports its `ICameraProvider` descriptor, and prints
the three lines to add to `SHA256SUMS`.

## Licence check

The vivo system carries `system/etc/NOTICE.xml.gz`. It maps each of the seven
files to the Android licence entry `3b83ef96387f14655fc854ddc3c6bd57`, the same
entry as the other AOSP files of the image. That entry is the Apache-2.0
notice. No entry in the image adds a restriction to these seven files. The three
provider libraries are built from AOSP source under Apache-2.0.

No proprietary Samsung code is copied: the ten files are AOSP interface
libraries. The Samsung implementation libraries stay in the vendor image where
they already are.

## 32-bit copies

Not needed. The camera service
(`vendor/bin/hw/vendor.samsung.hardware.camera.provider@4.0-service_64`) is
ELF64 and links the ten 64-bit sonames. The only 32-bit camera HAL of the vendor,
`vendor/lib/hw/camera.exynos990.so`, links `libexynoscamera3.so` and no
`android.hardware.camera.*` library (`readelf -d`). So the build installs the ten
files in `vendor/lib64` only.
