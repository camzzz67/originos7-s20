# Credits

## Project

**camzzz** (Matt): port, build scripts, documentation. TikTok:
[@flobrg59](https://www.tiktok.com/@flobrg59).

## System base

**vivo OriginOS 7**, Android 17, from the vivo X500 (`PD2609`), build
`17.0.14.9.W10.V000L1`. This base provides `system`, `product` and `system_ext`.
The file is not redistributed here. Origin and size:
[`docs/SOURCES.md`](docs/SOURCES.md).

## Hardware layer

**Samsung** provides the factory `vendor` and `odm` of the Galaxy S20 `x1s`,
Android 11, build `G981BXXSNHYB1`. These images come from the **ArtisanROM
Aether 4.0.2** pack (`x1s`), which also provides `boot`, `dtbo` and the TWRP
base: <https://github.com/ArtisanROM/ArtisanROM>. The Samsung and ArtisanROM
images are not redistributed here. See [`docs/VENDOR.md`](docs/VENDOR.md).

## Kernel

**ArtisanKRNL**, Linux 4.19.325 non-GKI, `-ArtisanKRNL-v5.0.0`:
<https://github.com/Android-Artisan/android_kernel_samsung_exynos990>, branch
`bpf111`. Build, frequency tables and rollback:
[`docs/KERNEL.md`](docs/KERNEL.md).

## Reference port

**redminote11tech**, OriginOS 7 port for the S20+ (`y2s`), published on
2026-12-07 as `OriginOS7_A17_y2s_S20Plus_Exynos990_by_redminote11tech.zip`. It
is the reference for the `fstab`, the vendor properties and the VNDK values.
The extracted text files are in `hw/ref/`. Full measurement:
[`docs/REFERENCE-PORT-S20PLUS.md`](docs/REFERENCE-PORT-S20PLUS.md).

## Tools

- **erofs-utils**: `mkfs.erofs` and `fsck.erofs`.
- **lz4**: `-zlz4hc` compression of the EROFS images.
- **mkbootimg**: `boot.img` assembly (header v2, 2048 byte pages).
- **mkdtimg**: `dtb.img` and `dtbo.img` assembly.
- **payload-dumper-go**: extraction of the vivo OTA partitions.
- **lpmake** and **lpunpack** (static builds of `Rprop/aosp15_partition_tools`):
  build and read-back of `super.img`.
- **sdat2img** (`xpirt/sdat2img`) and **brotli**: conversion of the vendor and
  odm sparse data into raw images.
- **Magisk**: `boot.img` patch for root.
- **TWRP**: recovery used by the installer.

Versions, use and packages: [`docs/SOURCES.md`](docs/SOURCES.md),
[`docs/BUILD.md`](docs/BUILD.md) and [`docs/KERNEL.md`](docs/KERNEL.md).

## Method

The flash method for dynamic partitions comes from **UN1CA** and
**ExtremeROM**. The partition layout and reference sizes come from the
**LineageOS** device tree for `x1s`.

## Licences

The scripts and documentation of this repository are under GPL-3.0 or later;
see [`LICENSE`](LICENSE). ArtisanKRNL keeps its own licence, GPL-2.0. vivo,
Samsung and Google files remain the property of their owners and are not
redistributed. Third-party files in the look module keep their own licences:
Lawnchair (Apache-2.0), Inter font (SIL OFL 1.1).
