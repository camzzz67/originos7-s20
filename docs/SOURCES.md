# Sources and measurements

Every input of the port, with its origin, its size and the tool used. Values
come from `reports/last-run.md` (CI run of 2026-12-12) or from the source
archive, as noted.

## 1. Source phone and firmware

| Item | Value |
|---|---|
| Phone | vivo X500 |
| System | OriginOS 7, Android 17 |
| Build | `17.0.14.9.W10.V000L1` |
| Model name | `PD2609` |
| OTA size | about 12 570 MiB (12.3 GiB) |
| OTA URL | `https://sysupdxdl.vivo.com.cn/upgrade/oem/files/20260919214152e4ba49adf9db36886a6d44311a581940.zip` |

The OTA is an A/B package with a `payload.bin`. It holds `system`, `product`
and `system_ext` as erofs images. `payload-dumper-go` extracts these three
partitions; the whole file is not unpacked.

The vivo link is temporary. Copy it when you start a build. The file is not
stored in this repository.

Source sizes before the port:

| Image | Size |
|---|---|
| `system` (stock vivo) | 9 348 MiB |
| `product` | about 373 MiB |
| `system_ext` | about 341 MiB |

The stock `system` is larger than the whole S20 `super` budget. Two debloat
passes and the final trim bring it to 6 974 MiB. See section 5.

## 2. Hardware layer: ArtisanROM Aether 4.0.2 (`x1s`)

ArtisanROM provides everything that talks to the Exynos 990 hardware: vendor
partition, odm, kernel, device tree overlays and the TWRP base.

| Item | Value |
|---|---|
| Version | ArtisanROM Aether 4.0.2, x1s build of 2026-10-17 |
| ROM zip | `ArtisanROM_OFFICIAL_4.0.2_20261017_x1s-sign.zip` |
| ROM zip size | 6 686 271 094 bytes (6.23 GiB) |
| ROM zip SHA256 | `2acf62dcc3fcc32dc01186d455015b24c3af9ffb4a085696abbd841447e1d0c4` |
| ROM zip link | <https://pixeldrain.com/u/rdFK8ZWq> |
| Release page | <https://github.com/ArtisanROM/ArtisanROM/releases/tag/v4.0.2> |

Parts used by the port:

| Part | Size | Use |
|---|---|---|
| `vendor.img` | 1 019 MiB in the pack | Samsung hardware HALs and firmware |
| `odm.img` | below 1 MiB | Samsung ODM |
| `boot.img` | 64 MiB | kernel |
| `dtbo.img` | 8 MiB | device tree overlays for `x1s` |
| `META-INF/com/google/android/update-binary` | — | TWRP installer used in the port zip |

`vendor` and `odm` are sparse data (`vendor.new.dat.br` +
`vendor.transfer.list`). `boot.img` and `dtbo.img` are plain images. The
installer writes `vendor` and `odm` with `block_image_update`, and the three
erofs images with `package_extract_file`.

Measurements after conversion, in the build:

| Partition | Size in the build |
|---|---|
| `system` | 7 313 661 952 bytes (6 974 MiB) |
| `product` | 587 452 416 bytes (560 MiB) |
| `system_ext` | 357 175 296 bytes (341 MiB) |
| `vendor` | 1 072 431 104 bytes (1 022 MiB) |
| `odm` | 540 672 bytes (below 1 MiB) |

`vendor` is 1 019 MiB in the pack and 1 022 MiB after conversion from sparse
to raw. Earlier documents round it to 1 023 MiB. This is expected.

### Odin pack

| Item | Value |
|---|---|
| File | `ArtisanROM_SM-G980F_SM-G981B_20260202.tar` |
| Size | 69 021 696 bytes (65.8 MiB) |
| SHA256 | `654cfcb2e6ef72cfe2a1f0af6f9728711ccc61a4ec4a630173588a5f5741794d` |
| Link | <https://pixeldrain.com/u/J9kMZ5zY> |
| Source | ArtisanROM 4.0.2 release page |
| Slot | AP in Odin |

Contents, read with `tar -tvf`:

| File | Size | Role |
|---|---|---|
| `recovery.img` | 69 009 408 bytes | TWRP for `x1s` |
| `vbmeta.img` | 9 936 bytes | `vbmeta` with verification disabled |

The pack gives a stock S20 a working TWRP and the correct `vbmeta`. It does not
contain `vendor`, `boot`, `dtbo` or the system: those come from the ArtisanROM
ROM zip above and from the port zip. Install steps: [odin/README.md](../odin/README.md).

## 3. Tools

| Tool | Package / source | Use |
|---|---|---|
| `payload-dumper-go` | `github.com/ssut/payload-dumper-go` | extract `system`, `product`, `system_ext` from the vivo OTA |
| `fsck.erofs` | `erofs-utils` | read the erofs images, check them |
| `mkfs.erofs` | `erofs-utils` | rebuild the erofs images with `-zlz4hc`, `--mount-point`, `--file-contexts` |
| `lpmake` | `Rprop/aosp15_partition_tools` | build `super.img` and the empty `super` metadata |
| `lpunpack` | `Rprop/aosp15_partition_tools` | split a `super.img` when needed |
| `brotli` | `brotli` | unpack `*.new.dat.br` |
| `sdat2img` | `xpirt/sdat2img` | convert `vendor` and `odm` sparse data to raw images |
| `getfattr` | `attr` | read `security.selinux` values |
| `mount -t erofs -o loop,ro` | kernel | mount an image to check labels (extraction loses xattrs) |
| `zip`, `unzip` | `zip` | assemble and check the TWRP zip |
| `curl` | `curl` | download inputs, upload the zip |
| GitHub Actions | `.github/workflows/build.yml` | build runner, report, release |

`lpmake` and `lpunpack` are static builds from
`https://raw.githubusercontent.com/Rprop/aosp15_partition_tools/main/linux_glibc_x86_64/lpmake`.
`payload-dumper-go` is installed with Go 1.22 or later.

The runner uses Ubuntu, `erofs-utils`, `brotli`, `attr`,
`android-sdk-libsparse-utils` and `policycoreutils` from the distribution
packages.

## 4. Partition budget of the S20

| Item | Value |
|---|---|
| `super` size (`BOARD_SAMSUNG_DYNAMIC_PARTITIONS_SIZE`) | 9 432 989 696 bytes = 8 996 MiB |
| Total of the five partitions (2026-12-12 build) | 8 660 MiB |
| Headroom | about 336 MiB |

The total is the `partitions sum` line of the build report. Sizes are rounded
to 4 KiB before `lpmake`, and the report rounds each value to the MiB, so the
sum of the table can differ from the total by a few MiB. The build of
2026-12-13 reports 9 331 261 440 bytes, 8 898 MiB, and leaves 49 MiB free after
the 48 MiB margin (`reports/last-run.md`, sections 17, 18 and 23).

`super.img` is written at the full 8 996 MiB, then cut to 8 948 MiB. The size
and the SHA256 of the zip belong to the build: `tools/release/update-docs.sh`
rewrites them in [`DOWNLOAD.md`](DOWNLOAD.md).

## 5. Size reduction

The stock vivo `system` is 9 348 MiB. The budget for all five partitions is
8 996 MiB, so at least 2.2 GiB must go. The build removes vivo apps in two
passes (`ci/build6.sh`, `ci/build9.sh`) and compresses with
`mkfs.erofs -zlz4hc`.

Removed packages: every package with `vivo`, `jovi`, `bbk` or `iqoo` in its
name, plus LiveWallpaperBoxRes, GameCube, NightPearlUI, HiBoard, VoiceWakeup,
VivoThemeRes and BBKAppStore. The full list is in `ci/debloat.txt`.

Result: `system` goes from 9 348 MiB to 6 974 MiB in the 2026-12-13 build
(7 313 661 952 bytes), after the two debloat passes and the final trim.

## 6. What is not in this repository

- The vivo OTA and its partitions.
- The ArtisanROM ROM zip and the Odin pack binaries.
- Any `boot.img`, `dtbo.img`, `vendor.img` or `super.img`.

The repository holds the scripts, the documentation and the measurements. The
download links above point to the official hosts. No vivo or Samsung
proprietary file is redistributed here.
