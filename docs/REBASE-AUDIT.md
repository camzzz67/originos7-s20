# Rebase audit: ColorOS 16.0.5 base and vivo OriginOS 7 payload

This is step 1 of [`REBASE-COLOROS.md`](REBASE-COLOROS.md): the measured audit of
both inputs, their comparison, and the target `super` table. No image was built,
no zip was fabricated, no phone was used, and nothing was flashed.

## 0. Inputs, method, and disk

| Input | Source | Size |
|---|---|---:|
| ColorOS 16.0.5 `x1s` zip | Google Drive folder `1Zr0BQ1SWKsDrtxJR1eZh8JWvTAorm_Ri`, file `1jGcqsYH_vxp0Wv_YBqR7t9fyXmdXGz7B` (`ColorOS-16.0.5-x1s-@miguelbarretoo.zip`), linked from the XDA thread in `REBASE-COLOROS.md` | 5 897 736 122 B |
| vivo OTA zip | `https://sysupdxdl.vivo.com.cn/upgrade/oem/files/20260919214152e4ba49adf9db36886a6d44311a581940.zip` | 13 180 678 179 B (HTTP `Content-Length`) |

The ColorOS zip was downloaded once, hashed, listed, and extracted into the
gitignored work directory. The vivo payload was read with HTTP Range requests
from the OTA zip: the ZIP central directory, payload header, payload manifest,
and the per-operation zstd blobs needed to rebuild the audited partitions. No
13 GiB payload download was required. Rebuilt images were checked against the
SHA-256 values in the vivo manifest. EROFS images were read with `dump.erofs`
1.8.10 (Ubuntu `erofs-utils` package plus its `libdeflate0` runtime, extracted
locally because the host has no system package for it).

Disk check: `df -BG .` reported **16 GiB free at the start**, below the 25 GiB
requested. No file of this chat could be removed safely to recover space, and
files of other chats were not touched. Large staging images and downloads were
deleted after the measurements; `df -BG .` reports **16 GiB free at the end**.

## 1. ColorOS 16.0.5 zip

- Zip: 5 897 736 122 B, 26 entries, SHA-256
  `e1658acf0902eda732a50a5c2bba67985c79a486d855aca2b5144f3a4b295a19`.
- `META-INF/com/android/metadata`: `pre-device=x1s`, `post-sdk-level=36`,
  `post-security-patch-level=2026-07-01`,
  `post-build=OnePlus/PJX110/OP5D06L1:16/UKQ1.231108.001/U.1ee43a4_5ee930_5044b0:user/release-keys`.
- Main entries, measured from the zip directory:

| Entry | Bytes | Notes |
|---|---:|---|
| `META-INF/com/google/android/update-binary` | 2 392 288 | ELF64 aarch64, statically linked, stripped; SHA-256 `28378c9dcae8a0e6035e5f90e66c2a128eab3cce2982e43aa33424542507664a` |
| `META-INF/com/google/android/updater-script` | 2 822 | SHA-256 `ffe41eb1c48f61456e252f24698e4352e72b36d63bfff223fb28b4a5349fa606` |
| `boot.img` | 44 861 440 | see §1.2 |
| `dtbo.img` | 1 115 448 | see §1.2 |
| `dynamic_partitions_op_list` | 709 | SHA-256 `05b47c337bb56559a26165d488aacf81892132d269e339cbcf93bc19f4f27a14` |
| `unsparse_super_empty.img` | 4 688 | SHA-256 `4538485489e21fcf4b99a614f620ea5521fa85a73842010b477276b7e6b77f09` |
| `system.new.dat.br` / `.transfer.list` | 3 440 679 175 / 20 746 | 1 065 877 blocks of 4096 B = 4 365 832 192 B |
| `vendor.new.dat.br` / `.transfer.list` | 1 026 012 874 / 5 676 | 301 015 blocks = 1 232 957 440 B |
| `product.new.dat.br` / `.transfer.list` | 1 382 625 189 / 7 436 | 391 100 blocks = 1 601 945 600 B |
| `odm.new.dat.br` / `.transfer.list` | 1 909 / 18 | 2 blocks = 8 192 B |

The three `*.patch.dat` entries are 0 B. The zip has no `super.img`, no
`system_ext`, no `my_product`, no `mi_ext`, no `vbmeta`, and no separate boot
patch script. The `transfer.list` files are version 4 with only `new` commands
(`new 2,<start>,<end>`), and all block counts agree with
`dynamic_partitions_op_list`.

### 1.1 Installer behaviour

`updater-script` is a block-OTA install script:

1. It checks `ro.boot.em.model` against `SM-G980F` and `SM-G981B`.
2. It calls
   `update_dynamic_partitions(package_extract_file("dynamic_partitions_op_list"), package_extract_file("unsparse_super_empty.img"))`.
3. It calls `block_image_update(map_partition("<name>"), package_extract_file("<name>.transfer.list"), "<name>.new.dat.br", "<name>.patch.dat")`
   for `system`, `vendor`, `product`, and `odm`, in that order.
4. It writes `dtbo.img` and `boot.img` with
   `package_extract_file(..., "/dev/block/bootdevice/by-name/dtbo")` and
   `.../boot`.

Measured answers:

- **Logical partitions:** yes. `system`, `vendor`, `product`, and `odm` are
  grown in logical group `group_basic` by `update_dynamic_partitions`; `boot`
  and `dtbo` are physical partitions written raw.
- **Streaming:** yes. `block_image_update` reads the brotli `.new.dat.br`
  streams from the zip and writes blocks through the liblp mapping. The
  `update-binary` strings include `BrotliDecompressor`,
  `external/bsdiff/brotli_decompressor.cc`, `block_image_update expects 4
  arguments`, `ZipArchive`, `FileInputStream`, and `pwrite64`.
- **From `/tmp`:** no image staging via `/tmp` appears in `updater-script`.
  The binary contains the generic updater/recovery strings `/tmp/update-binary`,
  `/tmp/last_install`, `/tmp/recovery.log`, and `/cache/recovery`; they do not
  show a full-image extraction there. `boot.img` and `dtbo.img` are passed
  straight from the package to the block devices.
- **Wipe/mount:** no wipe, format, or mount command is present in
  `updater-script`. The recovery workflow and factory reset are external to the
  zip.
- **Boot patch scripts:** none. The zip has one install script and ships the
  prebuilt `boot.img` and `dtbo.img` verbatim. The XDA credits name boot-patch
  authors, but no patch program or patch data is in the package.

The installer table expected by the base is:

| Partition | Group | Size (B) | Blocks of 4096 B |
|---|---|---:|---:|
| `system` | `group_basic` | 4 365 832 192 | 1 065 877 |
| `vendor` | `group_basic` | 1 232 957 440 | 301 015 |
| `product` | `group_basic` | 1 601 945 600 | 391 100 |
| `odm` | `group_basic` | 8 192 | 2 |
| **total** | | **7 200 743 424** | |

`group_basic` maximum is 9 432 989 696 B (8 996 MiB), leaving
2 232 246 272 B in the group. The device `super` is 9 437 184 000 B
(9 000 MiB), leaving 2 236 440 576 B unused outside the group. Partition sizes
are 4 KiB aligned. `unsparse_super_empty.img` starts with LP metadata magic
`67 44 6c 61` (`gDla`) and contains the names `system`, `vendor`, `product`,
`default`, `group_basic`, and `super`.

### 1.2 Boot, dtbo, vendor, and odm

`boot.img`: 44 861 440 B, SHA-256
`84215db885b54efb412ae14f6c8e2520681f3c73ebfa30cd5a877f4cae7fd570`.
Android boot header version 2, page size 2048 B, board name `SRPSI19A018KU`,
cmdline `androidboot.hardware=exynos990 loop.max_part=7`, encoded OS version
16.0.0 (2025-08). Kernel: 43 821 072 B, SHA-256
`bfcd01129c27c63ed002f1c5c2a36b01793f9b1dfe90b2bf85d806c643554724`,
`Linux version 4.19.325-cip119-st3-gfd38342acfce-dirty (red@Alessandro)` built
with clang 14.0.6, `#1 SMP PREEMPT Tue Oct 13 14:06:47 UTC 2026`. Ramdisk:
693 602 B, SHA-256
`57c46f39017d06a60497d85a030f2c77eaca68750e4ad995f581a81819f7d75d`.
It has 13 cpio entries: directories with `.gitkeep`, `fstab.exynos990`
(2 917 B, SHA-256 `58c67df3751cb2449ca2172d06b0230d9e51b14fa511608977badfdf09b7f394`),
and `init` (1 502 320 B, ELF64 aarch64 static stripped, SHA-256
`cbc52cccb51c35e45936894192d6b8caf0802073b682331eb828c3f84db07032`), with no
`prop.default`. The image fits the 61 865 984 B `boot` partition with
17 004 544 B free. The kernel differs from the project's pinned kernel
(44 994 560 B, SHA-256
`3521f615624f182a12c5104c6711f33352ea6ee9857286aca359e75dd9013652`).

The boot ramdisk fstab mounts logical `system`, `product`, `vendor`, and `odm`
(`wait,logical,first_stage_mount`, with erofs/ext4/f2fs rows), then Samsung
physical `/prism`, `/optics`, `/metadata`, `/cache`, `/data`, `/efs`, `/cpefs`,
`/misc`, `/recovery`, `/boot`, and vold entries. It has no `system_ext`,
`my_product`, or `mi_ext` entry and no `slotselect` flag.

`dtbo.img`: 1 115 448 B, SHA-256
`7200573f6001679357dce0c96c23714826f84f354ef5f4cd00704db50eebceea`.
DT table magic `d7b7ab1e`, 5 entries (sizes 221 688 / 223 028 / 222 892 /
223 396 / 224 252 B at offsets 192 / 221 880 / 444 908 / 667 800 / 891 196 B),
entry id/revision 0. It fits the 8 388 608 B `dtbo` partition with
7 273 160 B free.

`vendor.img`: EROFS with LZ4 0-padding, 4096 B blocks, raw size
1 232 957 440 B, SHA-256
`8a9d390bc4550cab45fafe32d6710c6eca81240683da4a9394c59f2e5c5d7849`.
It is a Samsung Android 11 base:

- `/build.prop`: `ro.vendor.build.fingerprint=samsung/x1sxxx/x1s:11/RP1A.200720.012/G981BXXSNHYB1:user/release-keys`,
  SDK 30, Android 11, build date Thu Feb 27 09:56:40 KST 2025,
  `ro.product.first_api_level=29`, `ro.boot.dynamic_partitions=true`.
- `/default.prop`: `ro.vndk.version=30`.
- `/etc/selinux/plat_sepolicy_vers.txt`: `30.0`.
- `/etc/fstab.exynos990` (2 391 B): logical `system`, `product`, `vendor`,
  `odm` with `avb` and `first_stage_mount`; physical Samsung entries; no
  `system_ext`.
- `/apex`: five Samsung APEX files; `/etc/vintf/manifest.xml`: 17 036 B.

`odm.img`: EROFS with LZ4 0-padding, raw size 8 192 B, SHA-256
`0ee8d003cba53cc6177aed6a8504f29bd58f1c9d6fa839bc401861e1eed7c81b`,
2 filesystem blocks and 10 inodes. `/etc/build.prop` repeats the Samsung
`G981BXXSNHYB1` Android 11 identity.

The ColorOS `system` raw image reconstructed from the transfer list is EROFS,
4096 B blocks, 1 065 877 blocks (the raw image was deleted after inspection).
Its `/system/build.prop` reports OnePlus/PJX110 Android 16, SDK 36, ColorOS
16.0.5, security patch 2026-07-01, with `ro.product.model=Galaxy S20` and
`ro.product.cpuinfo=Exynos 990`. For Samsung compatibility it carries
`/system/etc/selinux/mapping/30.0.cil` (126 395 B), mappings 29.0 to 34.0 with
compat variants, mapping 202404/202504, and
`/system/etc/vintf/compatibility_matrix.5/6/7/8.xml`, 202404/202504, device, and
manifest files. No VNDK APEX inventory was retained before the raw image was
deleted.

## 2. vivo payload audit

The payload manifest is 36 153 B, payload version 2 (`CrAU`), block size 4096,
and contains 42 partitions. Every operation of the audited partitions has
type 14 (zstd streams; magic `28 b5 2f fd` measured on the first blob). The
following images were reconstructed from their operations and matched the
manifest SHA-256: `system`, `product`, `system_ext`, `boot`, `init_boot`,
`vendor_boot`, `dtbo`.

| Partition | Size (B) | SHA-256 (manifest; matched where rebuilt) | Filesystem / notes |
|---|---:|---|---|
| `system` | 9 803 005 952 | `63764f191d1fa43021f262375019478eb30da596ebadb94cf8b3bb05dbad62d3` | EROFS, 4096 B blocks, 2 348 480 blocks, 20 644 inodes |
| `system_ext` | 357 175 296 | `5b60383b102257b080bb2acabd0ca552ac8b0452489351912fa512950337f902` | EROFS, 4096 B blocks, 85 547 blocks, 948 inodes |
| `product` | 398 643 200 | `a27190ef81d845c4f196c59241950530cfaa16f8b91b0aca138449415098617c` | EROFS, 4096 B blocks, 95 482 blocks, 163 inodes |
| `odm` | 47 099 904 | `4dafe79bae21c02ff37938417da4f112ed976216f2204a5ba9007c33f8b338b6` | EROFS; vivo odm |
| `vendor` | 6 457 901 056 | `b9430e2a16847f05571e9dc0075c7094f91807308c365593460bc1effc9d08bb` | vivo/MediaTek vendor |
| `system_dlkm` | 8 224 768 | manifest | vivo kernel modules |
| `vendor_dlkm` | 30 130 176 | manifest | vivo kernel modules |
| `odm_dlkm` | 348 160 | manifest | vivo kernel modules |
| `boot` | 100 663 296 | `965e3bc54e643d90e9ee147aa15b1b44f1ac26674221d490f63d6c96e49863c4` | boot header v4, kernel 41 306 624 B, ramdisk 0 |
| `init_boot` | 8 388 608 | `7b1594b7312de71d3c51fb9a4165b6f8319158025187333ffd34ac5cfe600494` | LZ4 ramdisk 3 335 838 B |
| `vendor_boot` | 134 217 728 | `1757b32cf0d3e2d1d423388e8a87f4da8df026355db55f4be6523cd50ffe9f76` | header v4, ramdisk 117 065 305 B, dtb 679 560 B |
| `dtbo` | 360 448 | `64f585f1485dbe0274895ec6434fb8f2c2d9d01014ea7e350e3d711495cf8f09` | vivo dtbo |

**`mi_ext` is absent from the vivo manifest. `my_product` is absent from the
vivo manifest and from the vivo fstabs. `cust` and `vgc` are absent from the
manifest even though vivo's fstab and product properties reference them.**
The OTA zip size is 13 180 678 179 B; `payload.bin` is 12 971 539 606 B
(recorded SHA-256 `f45eab6e4d5cde6cc899faa0f1febcc0b3d7e06c1296d0c36cdd8dc87c223ca1`
from `SOURCES.md`, not recomputed here).

### 2.1 Properties

- `ro.vndk.version`: **not present** in the measured vivo property files:
  `system/build.prop` (19 510 B, SHA-256
  `a4828b0465d65edb89960d0e15cc60aaad101357e20c0f16336c9b4148d4cf4d`),
  `product/etc/build.prop`, `system_ext/etc/build.prop`, `init_boot` ramdisk
  `build.prop`, `vendor_boot` `prop.default` (both cpio archives), or
  `/system/ro.prop`. The system property that is present is
  `ro.llndk.api_level=202604`.
- `ro.board.api_level=202504` is in the `vendor_boot` ramdisk
  `prop.default` (archive 2 line 706, archive 0 line 130), together with
  `ro.board.first_api_level=202504` and `ro.product.first_api_level=37`.
- System identity: `ro.system.build.fingerprint=vivo/PD2609/PD2609:17/CP2A.260605.016/260919185055:user/release-keys`,
  Android 17, SDK 37, build date Sat Sep 19 18:50:55 CST 2026. `product` and
  `system_ext` carry the same fingerprint and SDK 37 in their build props.
- `bootimage` build props in `init_boot` also report `vivo/PD2609/PD2609:17`.
- The `vendor_boot` `prop.default` also carries
  `ro.vendor.build.fingerprint=vivo/PD2609/PD2609:16/BP2A.250605.031.A3/260919185055:user/release-keys`
  (Android 16, SDK 36).

### 2.2 vivo first-stage fstab and boot ramdisks

`vendor_boot.img` is header v4, page 4096, cmdline includes
`product.version=PD2609_A_17.0.14.9.W10`, `product.solution=MTK` and
`androidboot.hardware=mt6993`. Its 117 065 305 B vendor ramdisk is legacy LZ4
and contains two cpio archives. The active `fstab.mt6993` is
`first_stage_ramdisk/fstab.mt6993`, 8 403 B, SHA-256
`ac4fa2dea94bcec58cb40c68e3ed2621942d78c463e6f861e0f80d6ccc419cfe`.
Archive 2 also contains `fstab.emmc` (6 363 B, SHA-256
`e51e8eb2d73ac766d65295f50d3359b92e87ca822208c46698332890ada6cf3d`),
`fstab.raid` (7 947 B, SHA-256
`91ea60355962666e0768d65411e3006e2b96dfd39d5c21c7a2f0787a6e551ac9`),
and `prop.default` (47 372 B, SHA-256
`47140feff8ce4ba322d80ddcf1d4d03bde8f2a8d6e3ce410ca46516c48f4ceec`;
archive 0 `prop.default` is 18 228 B, SHA-256
`3541ede2ac461b56a4db9c0d58f42b2f0bb64da72c1e9602a79cc3b505a5e53b`).
`init_boot` ramdisk is LZ4 (3 335 838 B), with
`system/etc/ramdisk/build.prop` 963 B, SHA-256
`e14fdcd7f73e6ad743adce2b41edab62bbcc31d5647e53aeb49870bf0556999e`.

`fstab.mt6993` expects:

- **Logical mounts:** `system` -> `/system`, `system_ext` -> `/system_ext`,
  `vendor` -> `/vendor`, `product` -> `/product`, `odm` -> `/odm`,
  `vendor_dlkm` -> `/vendor_dlkm`, `odm_dlkm` -> `/odm_dlkm`,
  `system_dlkm` -> `/system_dlkm`, `cust` -> `/oem`, `vgc` ->
  `/mnt/vendor/vgc` (plus a bind mount to `/vgc`).
- All logical lines use `slotselect`, `logical`, `first_stage_mount`, and
  `avb` (with `vbmeta_system`/`avb_keys` for system and system_ext).
- **Physical mounts:** `metadata` (f2fs/ext4), `userdata` (f2fs/ext4),
  `logdata`, `factory`, `protect1`, `protect2`, `nvdata`, `md_sec`, `nvcfg`,
  `persist`, `frp`, `nvram`, `proinfo`, `lk1`, `bootloader2`, `para`, `misc`,
  `init_boot`, `boot`, `vendor_boot`, `pvmfw`, plus vold SD-card and OTG
  entries. These are MediaTek/vivo partition names, not Samsung `x1s` names.
- No `my_product` and no `mi_ext` line in any of the three vivo fstab files.

The vivo system image itself has no `/system/etc/fstab.*`; `/system/etc` has
only `fstab.postinstall`. Its `/system/etc/selinux/mapping` contains
202404/202504/202604 and 31.0 to 34.0 (no `29.0.cil`, no `30.0.cil`).
`/system/etc/vintf` contains compatibility matrices 7, 8, 202404, 202504, and
202604 (no 5 or 6). `system_ext/apex` contains `com.android.vndk.v31.apex`,
`v33`, and `v34`, not `v30`.

## 3. Comparison: what ColorOS provides vs what vivo requires

| Area | ColorOS base | vivo payload | Gap / decision |
|---|---|---|---|
| Boot chain | Samsung Exynos `boot` header v2, init/fstab for `exynos990`, `dtbo` 5 entries | MTK/vivo `boot` header v4, `init_boot`, `vendor_boot`, `dtbo` | Keep ColorOS `boot`/`dtbo` and its ramdisk init/fstab; do not use vivo boot images. Decide between ColorOS's Oct 2026 kernel and the pinned kernel. |
| Partition set | `system`, `vendor`, `product`, `odm` only | `system`, `system_ext`, `product`, `vendor`, `odm`, `system_dlkm`, `vendor_dlkm`, `odm_dlkm`; no `mi_ext`; no `my_product` | Add `system_ext` to the target table. Do not add `mi_ext` or `my_product`. Decide whether to drop `*_dlkm`; their vivo modules target MTK, not Exynos. `cust`/`vgc` are referenced but absent from the payload. |
| First-stage mount | ColorOS ramdisk fstab mounts 4 logical partitions, no slots; vendor fstab also mounts only those 4 | fstab.mt6993 mounts 10 logical targets, with `slotselect` and API-30 GSI AVB keys | Keep ColorOS non-slot style and add `system_ext`; `slotselect` cannot be copied to non-A/B `x1s`. Reconcile `avb` flags and vendor fstab with the new table. Drop or map dlkm/cust/vgc entries. |
| SELinux / VNDK / VINTF | vendor `ro.vndk.version=30`, `plat_sepolicy_vers=30.0`; system has `mapping/30.0.cil` 126 395 B, mappings 29.0-34.0, compatibility matrices 5-8 and 202404/202504 | system has mappings 31.0-34.0 and 2024/2025/2026, no 29.0/30.0; system_ext has vndk v31/v33/v34, no v30; `ro.vndk.version` absent in measured props; `ro.board.api_level=202504`; `ro.llndk.api_level=202604` | Carry the ColorOS `mapping/30.0.cil` (and the VNDK/APEX/VINTF pieces the Samsung vendor needs) into the vivo system/system_ext tree, or adapt the boot chain deliberately. Record the exact choice. |
| Sizes | system 4 365 832 192 B, product 1 601 945 600 B, vendor 1 232 957 440 B, odm 8 192 B | system 9 803 005 952 B, product 398 643 200 B, system_ext 357 175 296 B | Base `product` 1.60 GB is replaced by vivo `product` 398.6 MB; `system_ext` is new; vivo raw `system` alone is 365 821 952 B larger than the whole `super`. The vivo system must be debloated/rebased to the budget below; its rebuilt size is not measured until step 4. |
| Boot patch scripts | None in zip; prebuilt boot/dtbo only | vivo ships its own boot images | No ColorOS patch scripts exist to port. Boot-side changes must be made in the boot ramdisk/vendor or in the vivo system compatibility files and documented. |

## 4. Target `super` table

Design rules: device `super` = 9 437 184 000 B (9 000 MiB); group `group_basic`
maximum = 9 432 989 696 B (8 996 MiB), leaving the 4 MiB Samsung gap; no slots
(non-A/B `x1s`, no `_a`/`_b` suffix); all partition capacities and extents are
aligned to 1 MiB (1 048 576 B), which is also 4 KiB friendly; liblp metadata
starts in the first 1 MiB area. `lpmake --device super` must be given
9 437 184 000, not the group maximum.

| Partition | Group | Capacity (B) | Capacity (MiB) | Alignment | Image constraint / headroom |
|---|---|---:|---:|---|---|
| `system` | `group_basic` | 7 374 635 008 | 7 033 | 1 MiB | Budget; raw vivo 9 803 005 952 B must shrink by at least 2 428 370 944 B (2 315.875 MiB, 24.77%). Rebuilt image not produced in this step. |
| `system_ext` | `group_basic` | 357 564 416 | 341 | 1 MiB | Raw vivo 357 175 296 B fits; 389 120 B headroom. |
| `product` | `group_basic` | 399 507 456 | 381 | 1 MiB | Raw vivo 398 643 200 B fits; 864 256 B headroom. |
| `vendor` | `group_basic` | 1 233 125 376 | 1 176 | 1 MiB | Raw ColorOS 1 232 957 440 B fits; 167 936 B headroom. |
| `odm` | `group_basic` | 1 048 576 | 1 | 1 MiB | Raw ColorOS 8 192 B fits; 1 040 384 B headroom. |
| **total** | | **9 365 880 832** | **8 932** | | Group margin: 67 108 864 B (64 MiB); `super` margin: 71 303 168 B (68 MiB = 4 MiB gap + 64 MiB group headroom). |

No `my_product`, `mi_ext`, `system_dlkm`, `vendor_dlkm`, `odm_dlkm`, `cust`, or
`vgc` row is in the target table. If a later decision adds one of them, it must
take space from the 64 MiB group margin or from the `system` budget. The table
fits under 9 437 184 000 B with the stated margin and with every currently
available raw image at or under its capacity.

## 5. Proved by measurement and still to decide

Proved by measurement in this audit:

- ColorOS zip size/hash, entry list, installer logic, logical partition table,
  group and super usage, and the boot/dtbo/vendor/odm identities.
- ColorOS boot ramdisk init/fstab; no boot patch scripts in the zip.
- vivo payload partition sizes and hashes, operation compression, absence of
  `mi_ext`/`my_product`, EROFS layout, properties, vivo first-stage fstab, and
  vivo boot/ramdisk structure.
- vivo raw `system` exceeds `super` by itself; the arithmetic of the target
  table and its 64 MiB group / 68 MiB super margin.

Still to decide or execute:

1. Choose and run the vivo debloat set that brings `system` to at most
   7 374 635 008 B, then rebuild `system`, `product`, and `system_ext` as EROFS
   with the correct mount points, labels, and context files.
2. Decide which ColorOS compatibility files (at least `mapping/30.0.cil`, and
   the required VNDK/APEX/VINTF content for API 30) are carried into the vivo
   image tree, and how VINTF is adapted to Samsung vendor HALs.
3. Decide whether `*_dlkm`, `cust`, and `vgc` are omitted or mapped; update the
   ColorOS boot ramdisk fstab to add `system_ext` and remove references that
   do not exist on `x1s`; reconcile vendor fstab and AVB flags.
4. Decide whether the ColorOS `boot` kernel is kept or replaced by the pinned
   kernel, and whether ColorOS `vendor`/`odm` stay unmodified or are repacked.
5. Build the new `dynamic_partitions_op_list` and installer from these five
   partitions, update the model guard/progress, and produce the first rebuilt
   images in the next implementation step.

## 6. Notes

All extracted evidence and helper scripts are confined to the gitignored
`work/audit/` directory; the repository change for this step is this document
only. No device interaction, flashing, image build, or zip creation occurred.
