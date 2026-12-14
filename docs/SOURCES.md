# Sources and measurements

Every entry of the port, with its origin, its size, its hash and the tool that
read it. The values come from `reports/last-run.md` (CI of 2026-12-12), from
`hw/vivo/fetch-vivo.sh` and from the files named, never from a firmware sheet.

## 1. The vivo firmware

| Item | Value |
|---|---|
| Phone | vivo X500 |
| Model name | `PD2609` |
| System | OriginOS 7, Android 17 (SDK 37) |
| Build | `17.0.14.9.W10.V000L1` |
| Build date | 2026-09-19 (`ro.system.build.fingerprint`, `…/260919185055`) |
| OTA file | A/B zip, **13 180 678 179 bytes** (12 570 MiB) |
| Download page | no public vivo page; the direct link of the update server is copied in `.github/workflows/build.yml:86` and `.github/workflows/build-content.yml:32` |
| OTA link | `https://sysupdxdl.vivo.com.cn/upgrade/oem/files/20260919214152e4ba49adf9db36886a6d44311a581940.zip` |
| SHA256 of the OTA zip | **unknown**: not measured, no reference file gives it |
| SHA256 of `payload.bin` | `f45eab6e4d5cde6cc899faa0f1febcc0b3d7e06c1296d0c36cdd8dc87c223ca1` |
| `payload.bin` | 12 971 539 606 bytes, entry **stored** (method 0), data at offset 61 |
| Payload header | `CrAU`, version 2, manifest 36 153 B, signature 267 B, data at 36 444 |

The zip contains `system`, `system_ext`, `product` and `odm`. Measurements on
the payload:

| Partition | Size | Operations |
|---|---|---|
| `system` | 9 803 005 952 B | 293 |
| `system_ext` | 357 175 296 B | 11 |
| `product` | 398 643 200 B | 12 |
| `odm` | 47 099 904 B | 2 |

The vivo link is temporary. Copy it at the start of a build. The file is not
stored in this repository.

**How these values were read.** `hw/vivo/fetch-vivo.sh` reads the end of the
zip, its central directory, then the `payload.bin` entry in HTTP ranges of
64 MiB. It checks the header, the size and the SHA-256 above; one different
byte stops the script and keeps the file as `.part`. `hw/vivo/extract-ota.py`
rebuilds one partition and compares the SHA-256 of **every** operation with the
`data_sha256_hash` of the manifest. Detail: [`VIVO-IMAGE.md`](VIVO-IMAGE.md).

```sh
bash hw/vivo/fetch-vivo.sh --ota-url '<OTA link>' --out work/ota
python3 hw/vivo/extract-ota.py --payload work/ota/payload.bin --partition system \
        --out work/x/system.img
```

## 2. The TWRP required for `x1s`

| Item | Value |
|---|---|
| Recovery required | ArtisanROM TWRP **3.7.1_12** for `x1s` |
| Version read | `3.7.1_12`, read on the device (`ro.twrp.version`) |
| Original file | `recovery.img`, entry of the Odin pack, slot **AP** |
| Size of `recovery.img` | 69 009 408 bytes |
| SHA256 of `recovery.img` | **unknown**: not measured |
| `vbmeta.img` of the pack | 9 936 bytes, sha256 **unknown**: not measured |
| Odin pack | `ArtisanROM_SM-G980F_SM-G981B_20260202.tar`, 69 021 696 bytes, SHA256 `654cfcb2e6ef72cfe2a1f0af6f9728711ccc61a4ec4a630173588a5f5741794d` |
| Where to get it | <https://pixeldrain.com/u/J9kMZ5zY>, release page <https://github.com/ArtisanROM/ArtisanROM/releases/tag/v4.0.2> |
| Source ArtisanROM ROM | `ArtisanROM_OFFICIAL_4.0.2_20261017_x1s-sign.zip`, 6 686 271 094 bytes, SHA256 `2acf62dcc3fcc32dc01186d455015b24c3af9ffb4a085696abbd841447e1d0c4` |

**What was checked.** The size and the SHA-256 of the Odin pack, and its
content read by `tar -tvf`: `recovery.img` and `vbmeta.img` only. The version
`3.7.1_12` comes from the device, not from a file of the repository: the pack
contains no version file.

**What is unknown.** The SHA-256 of `recovery.img` and the one of `vbmeta.img`.
They cannot be recomputed here: both images are not in the repository. After
download, get them with:

```sh
sha256sum ArtisanROM_SM-G980F_SM-G981B_20260202.tar
tar -xOf ArtisanROM_SM-G980F_SM-G981B_20260202.tar recovery.img | sha256sum
tar -xOf ArtisanROM_SM-G980F_SM-G981B_20260202.tar vbmeta.img | sha256sum
```

Odin steps: [`odin/README.md`](../odin/README.md).

## 3. The exact prerequisites

Read on the device on 14 December 2026, and in the files named.

| Prerequisite | Value | Evidence |
|---|---|---|
| Model | SM-G981B, device `x1s` | `ro.product.model`, `ro.product.device` |
| Bootloader | `G981BXXSNHYB1`, Android 13 | `ro.bootloader`; `vendor/build.prop` carries the same name (line 14) |
| Version counter | `RP SWREV: B:23` | download screen; no going back |
| CSC | `BOG` | `ro.csc.sales_code` |
| Bootloader unlocked | OEM unlock on, `KG state` other than `Prenormal` | download screen |
| `vbmeta` | check disabled by the `vbmeta.img` of the Odin pack | `odin/README.md` |
| Recovery | TWRP 3.7.1_12 for `x1s`, `ro.twrp.boot=1` | section 2 |
| `super` partition | **9 437 184 000 bytes**, measured on the device | `blockdev --getsize64`; `BOARD_SUPER_PARTITION_SIZE` (LineageOS); [PARTITIONS.md](PARTITIONS.md) |
| `boot` partition | **61 865 984 bytes**, measured on the device | `/proc/partitions` in TWRP |
| `boot` image of the build | 67 108 864 bytes | `docs/BASE.md` section 1, `boot.img` of the zip |
| `data` | formatted from TWRP before the first boot | `docs/INSTALL-FR.md` |
| Battery | above 50 % | `odin/README.md` |
| Backup | `boot` and `dtbo` on the microSD card | `docs/BASE.md` section 2 |

**The `boot` gap is settled: the partition is the right one, the image is too
large.** The image of 67 108 864 bytes comes from the `boot.img` of the
ArtisanROM pack, copied as it is; it is a 64 MiB image. The partition is
61 865 984 (59 MiB). An image larger than its partition does not write: TWRP
stops at `No space left on device` and `boot` keeps the previous image. So this
is not a different firmware (the CSC and the revision do not change the sizes:
see [PARTITIONS.md](PARTITIONS.md)), it is the recipe: produce a `boot` of
61 865 984 bytes at most. `kernel/build-kernel.sh` and `ci/build12.sh` now
refuse anything above, and `tools/audit/devices.conf` carries 61 865 984.

Install order: ArtisanROM base, `super` table if it is damaged, then the ROM
zip. Detail and recovery cases: [`BASE.md`](BASE.md).

## 4. The hardware layer: ArtisanROM Aether 4.0.2 (`x1s`)

ArtisanROM provides everything that talks to the Exynos 990 hardware: `vendor`,
`odm`, kernel, device tree overlays and the TWRP base.

| Item | Value |
|---|---|
| Version | ArtisanROM Aether 4.0.2, `x1s` build of 2026-10-17 |
| ROM zip | `ArtisanROM_OFFICIAL_4.0.2_20261017_x1s-sign.zip` |
| Size | 6 686 271 094 bytes (6.23 GiB) |
| SHA256 | `2acf62dcc3fcc32dc01186d455015b24c3af9ffb4a085696abbd841447e1d0c4` |
| Link | <https://pixeldrain.com/u/rdFK8ZWq> |
| Release page | <https://github.com/ArtisanROM/ArtisanROM/releases/tag/v4.0.2> |

Parts used by the port:

| Part | Size | Use |
|---|---|---|
| `vendor.img` | 1 019 MiB in the pack | Samsung HAL and firmware |
| `odm.img` | less than 1 MiB | Samsung ODM |
| `boot.img` | 64 MiB | kernel |
| `dtbo.img` | 8 MiB | device tree overlays for `x1s` |
| `META-INF/com/google/android/update-binary` | — | TWRP installer of the port zip |

`vendor` and `odm` are sparse data (`vendor.new.dat.br` +
`vendor.transfer.list`). `boot.img` and `dtbo.img` are raw images. The
installer writes `vendor` and `odm` with `block_image_update`.

Measurements after conversion, in the build:

| Partition | Size in the build |
|---|---|
| `system` | 7 313 661 952 bytes (6 974 MiB) |
| `product` | 587 452 416 bytes (560 MiB) |
| `system_ext` | 357 175 296 bytes (341 MiB) |
| `vendor` | 1 072 431 104 bytes (1 022 MiB) |
| `odm` | 540 672 bytes (less than 1 MiB) |

`vendor` is 1 019 MiB in the pack and 1 022 MiB after the sparse to raw
conversion. Older pages round it to 1 023 MiB.

### The Odin pack

| Item | Value |
|---|---|
| File | `ArtisanROM_SM-G980F_SM-G981B_20260202.tar` |
| Size | 69 021 696 bytes (65.8 MiB) |
| SHA256 | `654cfcb2e6ef72cfe2a1f0af6f9728711ccc61a4ec4a630173588a5f5741794d` |
| Link | <https://pixeldrain.com/u/J9kMZ5zY> |
| Source | ArtisanROM 4.0.2 release page |
| Slot | AP in Odin |

Content, read by `tar -tvf`:

| File | Size | Role |
|---|---|---|
| `recovery.img` | 69 009 408 bytes | TWRP for `x1s` |
| `vbmeta.img` | 9 936 bytes | `vbmeta` without verification |

The pack contains no `vendor`, no `boot`, no `dtbo`, no system: they come from
the ArtisanROM ROM zip above and from the port zip.

## 5. Tools

| Tool | Package or source | Use |
|---|---|---|
| `payload-dumper-go` | `github.com/ssut/payload-dumper-go` | extract `system`, `product`, `system_ext` from the vivo OTA |
| `fsck.erofs` | `erofs-utils` | read and check the erofs images |
| `mkfs.erofs` | `erofs-utils` | rebuild the erofs images with `-zlz4hc`, `--mount-point`, `--file-contexts` |
| `lpmake` | `Rprop/aosp15_partition_tools` | build `super.img` and the empty `super` metadata |
| `lpunpack` | `Rprop/aosp15_partition_tools` | split a `super.img` |
| `brotli` | `brotli` package | unpack the `*.new.dat.br` files |
| `sdat2img` | `xpirt/sdat2img` | convert `vendor` and `odm` from sparse to a raw image |
| `getfattr` | `attr` package | read the `security.selinux` values |
| `mount -t erofs -o loop,ro` | kernel | mount an image to check the labels (extraction loses the xattrs) |
| `zip`, `unzip` | `zip` package | assemble and check the TWRP zip |
| `curl` | `curl` package | download the entries, publish the zip |
| GitHub Actions | `.github/workflows/build.yml` | build runner, report, release |

`lpmake` and `lpunpack` are static binaries from
`https://raw.githubusercontent.com/Rprop/aosp15_partition_tools/main/linux_glibc_x86_64/lpmake`.
`payload-dumper-go` needs Go 1.22 or newer.

The runner uses Ubuntu, and the `erofs-utils`, `brotli`, `attr`,
`android-sdk-libsparse-utils` and `policycoreutils` packages.

## 6. Partition budget of the S20

| Item | Value |
|---|---|
| Size of `super` (`BOARD_SUPER_PARTITION_SIZE`) | 9 437 184 000 bytes = 9 000 MiB |
| Sum of the five partitions (build of 2026-12-12) | 8 660 MiB |
| Margin | about 340 MiB |

The total is the `partitions sum` line of the build report. The sizes are
rounded to 4 KiB before `lpmake`, and the report rounds to the MiB: the sum of
the table can differ from the total by a few MiB. The build of 2026-12-13
announces 9 331 261 440 bytes, 8 898 MiB, and leaves 49 MiB free after the
48 MiB margin (`reports/last-run.md`, sections 17, 18 and 23).

`super.img` is written at the full size of 9 000 MiB, then cut to 8 948 MiB.
The size and the SHA-256 of the zip belong to the build:
`tools/release/update-docs.sh` rewrites them in [`DOWNLOAD.md`](DOWNLOAD.md).

## 7. Size reduction

The original vivo `system` is 9 348 MiB. The budget of the five partitions is
9 000 MiB: at least 2.2 GiB must go. The build removes the vivo applications in
two passes (`ci/build6.sh`, `ci/build9.sh`) and compresses with
`mkfs.erofs -zlz4hc`.

Applications removed: every application whose name contains `vivo`, `jovi`,
`bbk` or `iqoo`, plus LiveWallpaperBoxRes, GameCube, NightPearlUI, HiBoard,
VoiceWakeup, VivoThemeRes and BBKAppStore. The full list is in
`ci/debloat.txt`.

Result: `system` goes from 9 348 MiB to 6 974 MiB in the build of 2026-12-13
(7 313 661 952 bytes), after the two passes and the final cut.

## 8. What is not in this repository

- The vivo OTA and its partitions.
- The ArtisanROM ROM zip and the binaries of the Odin pack.
- Any `boot.img`, `dtbo.img`, `vendor.img` or `super.img`.

The repository keeps the scripts, the documentation and the measurements. The
links above point to the official hosts. No proprietary vivo or Samsung file is
redistributed here.
