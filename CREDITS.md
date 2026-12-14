# Credits

## Project

**camzzz** (Matt): port, build scripts, documentation.
TikTok: [@flobrg59](https://www.tiktok.com/@flobrg59).

## System base

**vivo OriginOS 7**, Android 17, taken from the vivo X500 (`PD2609`), build
`17.0.14.9.W10.V000L1`. These are the `system`, `product` and `system_ext`
partitions. The file is not redistributed here; its origin and size are in
[`docs/SOURCES.md`](docs/SOURCES.md).

## Hardware layer

**Samsung**, for the factory vendor and odm of the Galaxy S20 `x1s`, Android
11, build `G981BXXSNHYB1`. These images come from the **ArtisanROM Aether
4.0.2** pack (`x1s`), which also brings `boot`, `dtbo` and the TWRP base:
<https://github.com/ArtisanROM/ArtisanROM>. The Samsung and ArtisanROM images
are not redistributed in this repository; see [`docs/VENDOR.md`](docs/VENDOR.md).

## Kernel

**ArtisanKRNL**, Linux 4.19.325 non-GKI, `-ArtisanKRNL-v5.0.0`, repository
<https://github.com/Android-Artisan/android_kernel_samsung_exynos990>, branch
`bpf111`. Build, frequency tables and rollback: [`docs/KERNEL.md`](docs/KERNEL.md).

## Reference port

**redminote11tech**, OriginOS 7 port for the S20+ (`y2s`), published on
2026-12-07 as `OriginOS7_A17_y2s_S20Plus_Exynos990_by_redminote11tech.zip`. It
is the reference for the `fstab`, the vendor properties and the VNDK values.
The extracted text files are in `hw/ref/`, the full measurement in
[`docs/REFERENCE-PORT-S20PLUS.md`](docs/REFERENCE-PORT-S20PLUS.md).

## Tools

- **erofs-utils**: `mkfs.erofs` and `fsck.erofs` to build and read the EROFS
  images.
- **lz4**: `-zlz4hc` compression of the EROFS images.
- **mkbootimg**: assembly of `boot.img` (header v2, 2048 byte pages).
- **mkdtimg**: assembly of `dtb.img` and `dtbo.img`.
- **payload-dumper-go**: extraction of the partitions of the vivo OTA.
- **lpmake** and **lpunpack** (static builds of `Rprop/aosp15_partition_tools`):
  build and read-back of `super.img`.
- **sdat2img** (`xpirt/sdat2img`) and **brotli**: conversion of the vendor and
  odm sparse data into raw images.
- **Magisk**: patch of `boot.img` for root.
- **TWRP**: recovery used by the installer.

Versions, use and packages: [`docs/SOURCES.md`](docs/SOURCES.md),
[`docs/BUILD.md`](docs/BUILD.md) and [`docs/KERNEL.md`](docs/KERNEL.md).

## Method

The flash method for dynamic partitions comes from the **UN1CA** and
**ExtremeROM** projects. The partition layout and the reference sizes come from
the **LineageOS** device tree for `x1s`.

## Licences

The scripts and the documentation of this repository are under GPL-3.0 or
later, see [`LICENSE`](LICENSE). The ArtisanKRNL kernel keeps its own licence,
GPL-2.0. vivo, Samsung and Google files remain the property of their owners and
are not redistributed. The third-party files of the look module keep their own
licence: Lawnchair (Apache-2.0), Inter font (SIL OFL 1.1).
