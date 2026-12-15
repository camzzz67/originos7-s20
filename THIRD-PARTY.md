# Third-party components

Everything this port uses that was not written here, with its version, licence,
provenance and hash. A component whose file cannot be measured is written
`unknown`; nothing below is guessed.

The machine-readable copy of this table is [`third_party/sources.tsv`](third_party/sources.tsv). It is checked by `tools/docs/check-third-party.sh`.

## 0. What the licence of this repository covers

`LICENSE` is GPL-3.0-or-later. It covers the code, the scripts, the patches and
the documentation written for this project: `ci/`, `assets/`, `hw/`, `kernel/`,
`tools/`, `site/`, `docs/` and the files at the root.

It covers nothing else. The vivo system, the Samsung vendor and odm, the
ArtisanROM images, the Google applications, the TWRP build and the reference
port `y2s` keep their own terms. None of them is stored in this repository.
A patch written here that applies to the Linux kernel is a derived work of that
kernel and stays under GPL-2.0 when it is distributed inside a kernel build.

## 1. Kernel and boot

| Component | Version or commit | Licence | Provenance | SHA256 | Used by |
|---|---|---|---|---|---|
| ArtisanKRNL source (`android_kernel_samsung_exynos990`) | branch `bpf111`, commit `0fc53c9a554ec990732c0cdf9cc9e434a15139dd` (2026-10-28) | GPL-2.0 WITH Linux-syscall-note (`COPYING` of the tree) | <https://github.com/Android-Artisan/android_kernel_samsung_exynos990> | not applicable: git tree, pinned by commit | `kernel/build-kernel.sh` |
| KernelSU-Next (submodule `KernelSU-Next`) | gitlink `c81cdf51c3bb606836c6fc9a7cc858053eb0bc62` | GPL-3.0 (repository); the driver is built into a GPL-2.0 kernel | <https://github.com/KernelSU-Next/KernelSU-Next> | not applicable: git tree | `ROOT_DRIVER=ksunext` |
| BakaSU (ReSukiSU) | default branch, no pinned commit | GPL-3.0 | <https://github.com/Baka-SU/BakaSU> | not applicable: git tree | `ROOT_DRIVER=resukisu` |
| clang-r450784d | archive of tag `android-13.0.0_r13` | Apache-2.0 WITH LLVM-exception (LLVM licence, as the AOSP prebuilt ships it) | <https://android.googlesource.com/platform/prebuilts/clang/host/linux-x86/+archive/refs/tags/android-13.0.0_r13/clang-r450784d.tar.gz> | unknown: archive not measured | `kernel/build-kernel.sh` |
| `mkbootimg`, `mkdtimg` | prebuilts inside the kernel tree above | Apache-2.0 (AOSP tools) | the kernel tree, `toolchain/` | unknown: part of the tree | `kernel/build-kernel.sh` |
| Kernel patches 0001-0003 | `kernel/patches/`, written here | GPL-3.0-or-later here; GPL-2.0 in a kernel build | this repository | see `kernel/patches/` | `kernel/build-kernel.sh` |
| `boot.img` in the ROM | 2026-12-13, kernel `bpf111` @ `0fc53c9a5`, no overclock | as the kernel above | built here | 44 994 560 bytes, `c69ca9c2147c3e037a73680d93a01493a007d9ecf95b1692f8b496420c7239a3` | `ci/kernel-boot.sh`, `kernel/boot-pinned.txt` |

## 2. Recovery and hardware layer

| Component | Version or commit | Licence | Provenance | SHA256 | Used by |
|---|---|---|---|---|---|
| TWRP for `x1s` (ArtisanROM build) | 3.7.1_12, read on the device | GPL-3.0-or-later (`NOTICE` of Team Win Recovery Project) | pack `ArtisanROM_SM-G980F_SM-G981B_20260202.tar`, <https://pixeldrain.com/u/J9kMZ5zY> | pack 69 021 696 bytes, `654cfcb2e6ef72cfe2a1f0af6f9728711ccc61a4ec4a630173588a5f5741794d`; `recovery.img` 69 009 408 bytes, sha unknown; `vbmeta.img` 9 936 bytes, sha unknown | the install, `odin/README.md` |
| ArtisanROM Aether 4.0.2 (`x1s`) | build 2026-10-17 | GPL-3.0 repository; the Samsung blobs inside `vendor` and `odm` keep Samsung's terms | <https://pixeldrain.com/u/rdFK8ZWq>, release <https://github.com/ArtisanROM/ArtisanROM/releases/tag/v4.0.2> | 6 686 271 094 bytes, `2acf62dcc3fcc32dc01186d455015b24c3af9ffb4a085696abbd841447e1d0c4` | `ci/build2.sh`: `vendor`, `odm`, `boot`, `dtbo` |
| Samsung vendor and odm of the `x1s` | Android 11, `G981BXXSNHYB1` | proprietary, no licence allows redistribution | inside the ArtisanROM zip above | vendor of the factory image `1c08aef3…c321a2`, odm `3036ebe2…c8fdad` (`docs/VENDOR-LEVEL.md`) | the ROM |
| HIDL fingerprint 2.1 interface library (`android.hardware.biometrics.fingerprint@2.1.so`) | AOSP `hardware/interfaces/biometrics/fingerprint/2.1`, taken from the LineageOS 18.1 GSI of 2024-01-21 | Apache-2.0 | AOSP, extracted with `hw/fingerprint/fetch.sh`; see `hw/fingerprint/prebuilt/PROVENANCE.md` | 190 984 bytes, `f5be5187cf0bc821f2742cdde42d53975d2894f1c438c47745c85ba4ce3c4225` | `hw/fingerprint/install-lib.sh`, `hw/fingerprint/verify/check-lib.sh` |

## 3. Partition and image tools

The three `lp*` programs are static x86_64 builds. They are fetched at build
time and never stored here: their repository has no licence file, so this
project has no right to redistribute them.

| Component | Version or commit | Licence | Provenance | SHA256 | Used by |
|---|---|---|---|---|---|
| `lpmake` | no version; file from `main` | **none**: the repository has no licence file | `Rprop/aosp15_partition_tools`, `linux_glibc_x86_64/lpmake` | 4 105 840 bytes, `49a41a330e3fee77fa907ad5a7518b631d623c8de8d52cc1aa3736ba96de42b3` (2026-12-14) | `ci/make-super.sh`, `ci/build12.sh`, `.github/workflows/build.yml` |
| `lpdumps` | no version; file from `main` | **none**, as above | same repository | 11 065 400 bytes, `3032e45e3e48f90f0fde67a4aa3fc9f1776615ff45ee5ac1c8d4c5c238c303e9` | `ci/super-selftest.sh`, `.github/workflows/build.yml` |
| `lpunpack` | no version; file from `main` | **none**, as above | same repository | 3 691 112 bytes, `1ea4d7f9da8b9d87a25688639439f4ad6b7582d01e1dffe5617f2be70ceef41b` | `ci/super-selftest.sh`, manual use |
| `sdat2img.py` | `master` of 2026-12-14, vendored | MIT (`third_party/sdat2img/LICENSE`) | <https://github.com/xpirt/sdat2img>, copy in `third_party/sdat2img/` | 5 148 bytes, `35c39baf6f7e700e4cbebf70b86d602e312e3146e58ec1e8b08c1baf046edeb9` | `hw/vendor/fetch-vendor.sh` |
| `payload-dumper-go` | `@latest`, no pinned version | Apache-2.0 | <https://github.com/ssut/payload-dumper-go> | unknown: built by `go install` | `ci/build2.sh`, `ci/build12.sh` |
| `mkfs.erofs`, `fsck.erofs` (erofs-utils) | distribution package, exact version not recorded | GPL-2.0-or-later | <https://git.kernel.org/pub/scm/linux/kernel/git/xiang/erofs-utils.git> | unknown: distribution binary | `ci/build2.sh`, `ci/build7.sh`, `ci/build9.sh`, `ci/build12.sh`, `ci/build13.sh` |
| `brotli` | distribution package | MIT | <https://github.com/google/brotli> | unknown: distribution binary | `hw/vendor/fetch-vendor.sh`, `ci/build12.sh` |
| `lz4` | distribution package | BSD-2-Clause for `lib/`, GPL-2.0-or-later for the programs | <https://github.com/lz4/lz4> | unknown: distribution binary | `mkfs.erofs -zlz4hc` |
| `simg2img` (`android-sdk-libsparse-utils`) | distribution package | Apache-2.0 | AOSP | unknown: distribution binary | `ci/build2.sh` |
| `getfattr` (`attr`) | distribution package | GPL-2.0 | <https://pagure.io/attr> | unknown | `ci/build13.sh` |
| `e2fsprogs` | distribution package | GPL-2.0 | <https://e2fsprogs.sourceforge.net> | unknown | `ci/build12.sh` |
| `zip`, `unzip` | distribution package | Info-ZIP licence | <https://infozip.sourceforge.net> | unknown | `ci/build12.sh`, `kernel/build-kernel.sh` |

## 4. Framework tools

| Component | Version or commit | Licence | Provenance | SHA256 | Used by |
|---|---|---|---|---|---|
| `baksmali` | 3.0.10, fat jar | BSD-3-Clause (Ben Gruver, `third_party/NOTICE` of the project) | <https://github.com/baksmali/smali/releases/tag/3.0.10> | 4 447 943 bytes, `37ae4a41a8886e15c20b8362fa4250f96bbdb55e1a608199ad8b5dff068b588f` | `hw/boot/03-framework-smali.sh`, `.github/workflows/build.yml`, `.github/workflows/polish-build.yml` |
| `smali` | 3.0.10, fat jar | BSD-3-Clause | same release | 5 384 623 bytes, `32fa0e88a6c397b3922201adf5f3e534fbaed5a663c71d0c558c3ddce0af844a` | same |

## 5. Applications and fonts

| Component | Version or commit | Licence | Provenance | SHA256 | Used by |
|---|---|---|---|---|---|
| Lawnchair | `v15.0.0-beta3.0` | Apache-2.0 | <https://github.com/LawnchairLauncher/lawnchair/releases/tag/v15.0.0-beta3.0> | 17 314 003 bytes, `d4200d0985169fd79ba1bd225d653f2a2fe7b50aa07cb0d05ca64c7623f86059` | `hw/look/` |
| Inter | variable font, `main` of 2026-12-14 | SIL OFL 1.1 | <https://github.com/google/fonts/tree/main/ofl/inter> | 876 576 bytes, `29160a80ff49ddcab2c97711247e08b1fab27a484a329ce8b813d820dc559031` | `hw/look/` |
| Magisk | `v31.1` | GPL-3.0 | <https://github.com/topjohnwu/Magisk/releases/tag/v31.1> | APK `89cefac0a318afa39fb3880c45c87b036c05bc1ebf02a7a715b7f8d7c26ac6e7` | `hw/magisk/` |
| MindTheGapps | `17.0.0-arm64-20261127_104311` | **unknown**: the zip ships no licence file; the Google applications inside are proprietary | <https://github.com/MindTheGapps/17.0.0-arm64/releases> | `3e4cbb79d9b5caf74ebbbfaacf2097a59c48ad9432eaeff4c879842fda3bbd75` | `ci/build2.sh` |
| Google Play services and Play Store | as shipped in the GApps zip | proprietary | the zip above | inside the zip | the ROM |

## 6. Firmware and reference material

| Component | Version or commit | Licence | Provenance | SHA256 | Used by |
|---|---|---|---|---|---|
| vivo OriginOS 7 OTA | build `17.0.14.9.W10.V000L1`, vivo X500 `PD2609` | proprietary, no licence | <https://sysupdxdl.vivo.com.cn/upgrade/oem/files/20260919214152e4ba49adf9db36886a6d44311a581940.zip> | zip 13 180 678 179 bytes, sha unknown; `payload.bin` 12 971 539 606 bytes, `f45eab6e4d5cde6cc899faa0f1febcc0b3d7e06c1296d0c36cdd8dc87c223ca1` | `ci/build2.sh`, `hw/vivo/fetch-vivo.sh` |
| LineageOS 24.0 nightly for `x1s` (vendor path) | 2026-12-11 | Apache-2.0 and GPL-2.0, per file (LineageOS) | <https://mirrorbits.lineageos.org/full/x1s/20261211/lineage-24.0-20261211-nightly-x1s-signed.zip> | zip 1 222 111 228 bytes, `e2ad35f2f789182b351649c0c3b017ef1c65eb2a5d485fd66f16749b02465480`; `vendor.img` 253 452 288 bytes, `6c2103a13647cba3166ba19744908745ea0db5bb876f116261b48d653195246a` | `hw/vendor/fetch-vendor.sh` |
| LineageOS device tree for `x1s` | branch `lineage-24.0`, commit not recorded | the tree has no licence file; LineageOS publishes device trees under Apache-2.0 | <https://github.com/LineageOS/android_device_samsung_x1s> | not applicable: git tree | partition sizes, `dtbo` layout, reference for the vendor |
| Reference port `y2s` (redminote11tech) | zip of 2026-12-07 | **none**: a community zip with no licence | `OriginOS7_A17_y2s_S20Plus_Exynos990_by_redminote11tech.zip` | unknown: not downloaded here | text extracts only, `hw/ref/`, `docs/REFERENCE-PORT-S20PLUS.md` |
| Base release `OriginOS7-base-x1s.zip` | `base-v1.0.0` | as the Samsung images it carries: proprietary | release of this repository, rebuilt from the ArtisanROM zip on 2026-12-14 | 938 658 370 bytes, `6e8dd54c7eb9ad2e8906f0b5829e42f892f9a88b6303f0485e917f305b249f22` | `docs/VENDOR.md`, `docs/BASE.md`, `ci/build15.sh` |

## 7. Provenance that is still missing

| Gap | Why it matters |
|---|---|
| SHA256 of the vivo OTA zip | the payload hash is known, the container hash is not; a re-download cannot be checked against the whole file |
| SHA256 of `recovery.img` and `vbmeta.img` in the TWRP pack | only the pack is pinned; the two images are not |
| Source tree of the ArtisanROM TWRP build | the pack is a binary; no device tree or commit is published for `x1s` |
| Licence of `lpmake`, `lpdumps`, `lpunpack` | no licence file: the binaries cannot be redistributed, and a build depends on them |
| Version of `payload-dumper-go` | installed with `@latest`; two builds can use two different versions |
| Commit of BakaSU | cloned from the default branch; the tree moves |
| Commit of the LineageOS `x1s` device tree | branch only |
| SHA256 of the clang archive | the toolchain of every kernel build is not pinned by hash |
| Licence of MindTheGapps | no licence file in the zip |
| SHA256 of `OriginOS7-base-x1s.zip` | the base release is described by a size only |
