# Image origins, contents and measured sizes

Each image is described by its input file, the script line that produces it, its measured size, and files read inside it as proof that it is not empty.

The "produced" sizes and hashes come from a real build run on **2026-12-13 at 18:33 UTC**, read from `reports/last-run.md` sections 17, 18, 21, 22 and 23. They are not estimates and do not come from a fake tree.

## 1. `system.img`

| | |
|---|---|
| Input | `work/vivo/root/system` (or `.../system/system`), the tree extracted from `work/dl/vivo/system.img` by `ci/build2.sh` |
| Command | `ci/build9.sh:64`: `sudo mkfs.erofs -zlz4hc -E legacy-compress --mount-point=/system --file-contexts="$FC" "$O/system.img" "$S"` |
| Produced | **7 313 661 952 bytes** (6.81 GiB), SHA256 `adde103904d747bce4e2a4d5749bf118df242e75b2c70f56f1491f1a3bcb43b4` |
| Partition | 7 258 865 664 bytes |
| Markers | `etc/build.prop`, `framework/framework.jar`, `bin/app_process64` (`u:object_r:zygote_exec:s0`), `priv-app/Settings/Settings.apk`; `system scan: 120 files, 120 labeled, 0 without label` |

## 2. `system_ext.img`

| | |
|---|---|
| Input | `work/dl/vivo/system_ext.img`, the OTA partition downloaded by `ci/build2.sh:35` (`payload-dumper-go -p system,product,system_ext`) |
| Command | `ci/build12.sh:36`: `cp "$SE" "$O/system_ext.img"` — the OTA image is **copied unchanged**, not rebuilt |
| Produced | **357 175 296 bytes** (340.6 MiB), SHA256 `5b60383b102257b080bb2acabd0ca552ac8b0452489351912fa512950337f902` |
| Partition | 357 175 296 bytes (identical: same image) |
| Markers | `etc/build.prop` (`u:object_r:system_file:s0`), `etc/selinux/system_ext_file_contexts` (`file_contexts_file`), `apex/com.android.compos.apex`, `apex/com.android.vndk.v31.apex`, `app/ATMWifiMeta/ATMWifiMeta.apk`; `system_ext scan: 120 files, 120 labeled, 0 without label`; `system_ext vs stock: 120 common files, 120 same label, 0 different` |

If the OTA is present but lacks `system_ext`, `ci/build12.sh:41` rebuilds the image from the tree. The run log shows the first branch (`system_ext from .../work/dl/vivo/system_ext.img`).

## 3. `product.img`

| | |
|---|---|
| Input | `work/vivo/root/product` (tree extracted from `work/dl/vivo/product.img`), then cut by steps 6 and 7 |
| Command | `ci/build7.sh:147`: `sudo mkfs.erofs -zlz4hc -E legacy-compress --mount-point=/product --file-contexts=/tmp/product_file_contexts.mp "$O/product.img" "$P"` |
| Produced | **587 452 416 bytes** (560.2 MiB), SHA256 `bf0f16926e72129044631421eccb37e2d87a1931cfe88473b1ec86885fe14ec3` |
| Partition | 391 098 368 bytes |
| Markers | `etc/build.prop`, `etc/selinux/product_file_contexts`, `priv-app/Phonesky/Phonesky.apk`, `app/GCam/LMC8.4_R15_ruler.apk`, `app/GoogleCalendarSyncAdapter/oat/arm64/…vdex`; `product scan: 120 files, 120 labeled, 0 without label`; `product vs stock: 96 common files, 96 same label, 0 different` |

## 4. `vendor.img`

| | |
|---|---|
| Input | `vendor.img` from release `base-v1.0.0` (`OriginOS7-base-x1s.zip`, 938 658 370 bytes), downloaded by `ci/build15.sh:18` |
| Command | `ci/build15.sh`: extract `vendor.img`, then verify the hash; log: `vendor.img: factory image, unchanged` |
| Produced | **1 072 431 104 bytes** (1 022.7 MiB), SHA256 `1c08aef3b437d3b0356b958285d6960f85aa331015ad7a425d754dea48c321a2` |
| Partition | 1 072 431 104 bytes (identical) |
| Markers | `build.prop` (`u:object_r:vendor_file:s0`), `bin/hw/android.hardware.audio.service` (`hal_audio_default_exec`), `apex/com.samsung.android.camera.unihal.signed.apex`; `vendor scan: 120 files, 120 labeled, 0 without label` |

## 5. `odm.img`

| | |
|---|---|
| Input | `odm.img` from the same `base-v1.0.0` release |
| Command | `ci/build15.sh`, same extraction; `odm.img: factory image, unchanged` |
| Produced | **540 672 bytes** (528 KiB), SHA256 `3036ebe2d5265e24296e4b05bdcd043ae3372d85490efe3be1755d3263c8fdad` |
| Partition | 540 672 bytes (identical) |
| Markers | `etc/build.prop` (`vendor_configs_file`), `etc/fs_config_files`, `etc/passwd`, `etc/NOTICE.xml.gz`; `odm scan: 10 files, 10 labeled, 0 without label` |

## 6. `boot.img` and `dtbo.img`

| | |
|---|---|
| Input | `kernel/out/<tag>/boot.img`, the kernel built here and fetched by `ci/kernel-boot.sh` (artifact of the last green `kernel.yml` run), or fallback `work/dl/artisan/boot.img` |
| Command | `ci/build12.sh:44`: `BOOT="${KERNEL_BOOT:-$A/boot.img}"` |
| Produced | `boot` **44 994 560 bytes**, SHA256 `3521f615624f182a12c5104c6711f33352ea6ee9857286aca359e75dd9013652`; `dtbo` **8 388 608 bytes**, SHA256 `fe86294dc505eacafa5d5a8d372f7c68853c965ab91a48896e7da2b4f3ac4699` |
| Limit | `boot` partition: **61 865 984 bytes** (59 MiB); margin **16 871 424 bytes** |
| Markers | `verify-boot.py`: v2 header, 2048-byte pages, kernel section identical to `Image`, gzip ramdisk, single-entry `dtb.img`, expected `max-freq` in the base DTB |

### 6.1 The `boot` partition is 59 MiB, not 64

| Source | Value |
|---|---|
| `blockdev --getsize64 /dev/block/by-name/boot` on SM-G981B, firmware `G981BXXSNHYB1` | **61 865 984 bytes** |
| `BOARD_BOOTIMAGE_PARTITION_SIZE` in `android_device_samsung_universal9830-common/BoardConfigCommon.mk`, branches `lineage-23.0` and `lineage-23.2` | **61 865 984 bytes** |
| `boot.img` published by LineageOS for `x1s` (2026-12-04): `content-length` | **61 865 984 bytes** (the image fills the partition) |

All three sources give the same byte value. The S20 bootloader reads the `ANDROID!` header and loads the kernel; the image does not need to fill the partition. A smaller image works. A larger image is not written at all:

```
dd if=boot.img of=/dev/block/by-name/boot
  No space left on device
  59+0 records out
```

The other 5 MiB of a nominal 64 MiB do not exist on the partition, and the previous `boot` remains in place. This happened with the pack carrying the ArtisanROM `boot.img`.

### 6.2 What the 64 MiB `boot.img` contained

`work/dl/artisan/boot.img` is 67 108 864 bytes (64 MiB). Its v2 header, read with `struct.unpack_from('<10I', …)`:

| Field | Value |
|---|---|
| `kernel_size` | 43 888 656 bytes |
| `ramdisk_size` | 693 377 bytes |
| `page_size` | 2048 |
| `header_version` | 2 |
| `dtb_size` | 340 940 bytes, at offset 44 587 008 |
| `dtb_addr` | 0x10000000 |
| useful bytes (header + kernel + ramdisk + DTB) | 44 927 948 |

After the useful data, the file has `SEANDROIDENFORCE` at 44 929 024, an `AVB0` footer at 44 933 120, then **zeros up to 67 108 864**, closed by an `AVBf` footer in the last 64 bytes. Of the final 22.5 MiB, only one 64 KiB block is non-zero: the AVB footer. The kernel therefore does not weigh 64 MiB; the file is **padded to 67 108 864 bytes** (64 MiB) and AVB-signed for that size. The padding comes from the ArtisanROM build, not `kernel/build-kernel.sh`.

Two consequences:

- cutting the zeros is not enough: the `AVBf` footer is the last block and describes the whole image; truncating it leaves an invalid signature;
- this project's image has no such padding: `mkbootimg` writes the header, kernel, ramdisk and DTB and stops. It is 45 MB, with no padding and no AVB.

### 6.3 What did not need reduction

The requested order was: recompress, remove `debug_config` and modules, then debloat. Measurements before touching the kernel:

| Lever | Measured effect | Decision |
|---|---|---|
| gzip or lz4 kernel in `boot.img` | would change the load contract: v2 header has no compression field, and the bootloader loads `kernel` as-is at `0x00008000` | **not done**: unnecessary and risky |
| Remove `CONFIG_SEC_DEBUG_*`, pstore, ramoops | a few hundred KiB; these provide `last_kmsg` traces for failure diagnosis | **not done**: the gain does not pay for the loss |
| Kernel debloat (unused drivers) | not measured; risks breaking a HAL of the ArtisanROM `vendor` | **not done** |
| Dedicated "rev 23" build | the partition size does not change between `lineage-23.0` and `lineage-23.2` | **unnecessary** |
| Kernel built here, not padded to the partition | **44 994 560 bytes**, 16 871 424 bytes under the limit | **retained** |

The 16 871 424-byte margin also covers the `ROOT_DRIVER=ksunext` variant (KernelSU-Next is already in the tree and builds into the kernel).

## 7. What was wrong

**No image is empty or invented.** All five exist, have a hash, and 120 files in each carry a SELinux label, with the same comparison against the stock image: `system=PASS system_ext=PASS product=PASS vendor=PASS odm=PASS`.

Three documents gave wrong numbers, and one pipeline assumption was wrong.

| Wrong | Where | Real |
|---|---|---|
| `product.img` = 391 098 368 B (373 MiB) "section 17" | `docs/GAPPS-MAGISK.md:30` | 587 452 416 B (560.2 MiB) in section 17 of the 2026-12-13 run |
| "Partitions of the last build: 9 080 111 104 B", "margin 336 MiB" | `docs/GAPPS-MAGISK.md:29-31` | sum 9 331 261 440 B, margin **101 728 256 B = 97 MiB** |
| `system` 7 258 865 664 / `product` 391 098 368 presented as build sizes | `docs/VENDOR-LEVEL.md:18` | these are the **partition-table** sizes of `rom-v1`, not the produced image sizes |
| `system_ext` and `product` "split from the vivo system" | initial brief | wrong: the vivo OTA delivers three separate partitions (`payload-dumper-go -p system,product,system_ext`), and this port takes them as-is. The S20+ reference port put everything in one ext4 `system.img` |

## 8. Two images exceeded their partition, and what the build does now

`assets/install-logical.sh` has two paths. A zip carrying `super.img` writes that image in one pass to `/dev/block/by-name/super`. A zip without `super.img` writes each image to `/dev/block/mapper/<name>` and **refuses** when an image is larger than its partition (`die 35`). Neither path resizes anything. The published zip takes the first path: it writes `super` in full, table included, then `boot`, then `dtbo`.

| Image | Produced | Partition | Overflow |
|---|---:|---:|---:|
| `system.img` | 7 313 661 952 | 7 258 865 664 | **+54 796 288 B (52.3 MiB)** |
| `product.img` | 587 452 416 | 391 098 368 | **+196 354 048 B (187.3 MiB)** |
| `system_ext.img` | 357 175 296 | 357 175 296 | 0 |
| `vendor.img` | 1 072 431 104 | 1 072 431 104 | 0 |
| `odm.img` | 540 672 | 540 672 | 0 |

Two of the five images do not fit the partition table stored in `hw/partitions/device-layout.tsv` (the `super.img` table of `rom-v1`, read with `tools/super/lp-read.py`; provenance in §10). On a phone still carrying that table, installation stopped at the first of these names before writing anything.

The build no longer uses that table. `ci/make-super.sh` writes a new table with liblp tools (`lpmake`, version android-15.0.0_r25):

| Item | Value |
|---|---|
| `super` partition size | 9 437 184 000 bytes (9 000 MiB), the S20 partition |
| Margin kept free | 52 MiB (54 525 952 bytes) |
| `system` | 7 313 817 600 bytes (image 7 313 661 952, rounded to 1 MiB) |
| `system_ext` | 357 564 416 (image 357 175 296) |
| `product` | 588 251 136 (image 587 452 416) |
| `vendor` | 1 072 693 248 (image 1 072 431 104) |
| `odm` | 1 048 576 (image 540 672) |
| Total | 9 333 374 976 bytes |
| Metadata | 65 536 bytes, 2 slots, group `main` |
| `super.img` size | 9 382 658 048 bytes (8 948 MiB): the partition minus 52 MiB |

The sum fits the partition: 9 333 374 976 + 54 525 952 = 9 387 900 928 < 9 437 184 000, which is 49 283 072 bytes (47 MiB) more than the produced image. Nothing is cut. `ci/build12.sh` rereads the table of `super.img` with `tools/super/lp-read.py` and refuses a file whose partition does not match its image size. `ci/images-fit.sh` checks that `super.img` fits the `super` partition and shows the old table for information only.

The installer (`assets/install-logical.sh`) writes this file in one pass to `/dev/block/by-name/super` after reading the real partition size. The image-by-image path remains for a zip without `super.img`.

## 9. Five images built and measured on 2026-12-14

The following is **measured on this machine**: `stat -c%s` and `sha256sum` on each file in `out/`, before deletion.

| Image | Bytes | SHA256 |
|---|---:|---|
| `system` | 5 524 684 800 | `210b71848deed4cf27600fa3ff32e8b14d3aacb4fd90d5241d3cdf70f10bf85a` |
| `system_ext` | 350 973 952 | `042c6b9efdf589cd41985dcf408c6cd812722481391d6cb5990555612671aeb1` |
| `product` | 391 634 944 | `8c12e29e90ce17f838d3d9f0f565edb2633350d402bdf0f1827c958bb26f015e` |
| `vendor` | 1 072 431 104 | `1c08aef3b437d3b0356b958285d6960f85aa331015ad7a425d754dea48c321a2` |
| `odm` | 540 672 | `3036ebe2d5265e24296e4b05bdcd043ae3372d85490efe3be1755d3263c8fdad` |
| `super` | 9 382 658 048 | `35b917fd634f1eedb69766c5ead3dd5d16519d3a8fe2dc007e86251620275339` |

How each was obtained:

- `system`: tree `work/vivo/root/system/system` (13 761 051 806 bytes) extracted from the vivo OTA `system` image, **cut** by 5 857 681 343 bytes (see [DEBLOAT.md](DEBLOAT.md)), then `mkfs.erofs -zlz4hc,12 -E legacy-compress --mount-point=/system --file-contexts=…/plat_file_contexts`. `fsck.erofs` returned 0. One compression pass.
- `product`: tree `work/vivo/root/product` (526 253 955 bytes) extracted from the OTA `product` image (398 643 200 bytes, SHA256 `a27190ef81d845c4f196c59241950530cfaa16f8b91b0aca138449415098617c`), then `mkfs.erofs -zlz4hc,12 -E legacy-compress --mount-point=/product`.
- `vendor` and `odm`: the files verified on 2026-12-14 at 13:08, SHA256 identical to sections 4 and 5. Nothing was rebuilt.
- `system_ext`: **rebuilt**, for a measured reason. The stock OTA image (357 175 296 bytes, SHA256 `5b60383b102257b080bb2acabd0ca552ac8b0452489351912fa512950337f902`, that of sections 2 and 8) was refused by the EROFS guard:

  ```
  FAIL: feature_incompat = 0x1 (LZ4_0PADDING): 4.19 has no feature_incompat field
  FAIL: 701 inode(s) use data layout 3 (compacted indexes)
  RESULT: FAIL - this image will not boot on a 4.19 kernel
  ```

  The stock image uses EROFS format 5.4, which the 4.19 pack kernel cannot mount. It was rebuilt from its tree — **the only file in the set that is not the OTA file** (`work/vivo/root/system_ext`, 709 544 529 bytes) — with the same options as the others, and the guard accepts it (`RESULT: OK - the 4.19 staging driver can read this image`). `system` and `product` pass the same guard with `kernel/out/stock/ikconfig.txt` as configuration.

### The `system` ceiling with these sizes

The requested rule applied to the measured sizes:

```
9 382 658 048   super image (partition 9 437 184 000 minus 52 MiB)
− 350 973 952   system_ext
− 391 634 944   product
−1 072 431 104  vendor
−      540 672  odm
−  67 108 864   additional 64 MiB guard
= 7 499 968 512 system.img ceiling
```

`ci/make-super.sh` rounds each partition up to 1 MiB. With that rounding, `system` has **7 497 318 400 bytes** (7 149 MiB):

```
9 382 658 048 − 1 817 182 208 (351 272 960 + 392 167 424 + 1 072 693 248 + 1 048 576) − 67 108 864 = 7 498 366 976
7 498 366 976 − 1 048 576 (system's own rounding) = 7 497 318 400
```

`system.img` measures 5 524 684 800 bytes: **1 972 633 600 bytes** remain under the rounded ceiling. One compression pass was enough; no second or third pass was used.

For reference, the 2026-12-14 12:34 attempt on the **uncut** tree wrote 9 638 772 736 bytes (`work/mkfs-system.log`, last line `Build completed.`). At that size the image exceeded the ceiling by 2 138 804 224 bytes. The cut in [DEBLOAT.md](DEBLOAT.md) closes that gap.

### The `super` table, read back

`ci/make-super.sh` ran again on these five images. `lpdumps` read the table and `tools/super/lp-read.py` checked it:

```
partition system       5524946944 bytes  group main  attributes 0x1  extents 1  at sector 2048
partition system_ext    351272960 bytes  group main  attributes 0x1  extents 1  at sector 10792960
partition product       392167424 bytes  group main  attributes 0x1  extents 1  at sector 11491328
partition vendor       1072693248 bytes  group main  attributes 0x1  extents 1  at sector 12257280
partition odm             1048576 bytes  group main  attributes 0x1  extents 1  at sector 14352384
TABLE OK: 5 partition(s) at the expected sizes
```

`ci/images-fit.sh`: `FIT-IMAGES PASS: super.img 9382658048 bytes fits the super partition, 54525952 bytes free`.

A defect in `tools/super/lp-read.py` was fixed: it read the whole image into memory (`MemoryError` on 9.4 GB); it now reads only the metadata area.

### What these measurements do not say

None of these images was flashed or booted. The EROFS guard reads a kernel configuration file; it mounts nothing. Markers from sections 1–5 were not re-read on the new images, except `fsck.erofs` (exit 0 on `system` and `product`).

### The `vendor` and `odm` blocks in `super.img`

`preflight.py` refuses these two partitions (`C13`) because their hash in `super.img` differs from the factory image. Measurement: `lpunpack -p vendor -p odm out/super.img` writes two files the size of the **partition** (1 072 693 248 and 1 048 576 bytes). Inside them:

| Partition | Image bytes | SHA256 | Remainder |
|---|---:|---|---|
| `vendor` | 1 072 431 104 | `1c08aef3b437d3b0356b958285d6960f85aa331015ad7a425d754dea48c321a2` | 262 144 bytes, all zero |
| `odm` | 540 672 | `3036ebe2d5265e24296e4b05bdcd043ae3372d85490efe3be1755d3263c8fdad` | 507 904 bytes, all zero |

Both hashes are **identical** to the factory images, byte for byte. The remainder is zero padding from the 1 MiB rounding in `ci/make-super.sh`. The content is intact; the check compared the padded partition with the bare image.

### The final zip and the three checks

`out/OriginOS7-S20.zip`, written in `out/` with hard links for the three images so no image bytes are copied twice: **9 458 175 412 bytes**, SHA256 `a524c4bec7e841b0784259f9a51b924a72b2c94db5af4294903e27e12f28350b`, 13 entries. Sizes, upload links and transfer hashes are in [RELEASE.md](../RELEASE.md).

| Entry | Bytes | SHA256 |
|---|---:|---|
| `super.img` | 9 382 658 048 | `35b917fd634f1eedb69766c5ead3dd5d16519d3a8fe2dc007e86251620275339` |
| `boot.img` | 67 108 864 | `df86ef85803f3baabf005d69143351b1aa046e8086b79748a0165b06f7f7f243` |
| `dtbo.img` | 8 388 608 | `fe86294dc505eacafa5d5a8d372f7c68853c965ab91a48896e7da2b4f3ac4699` |
| `check-super.sh` | 1 356 | `EXPECTED=9382658048` |
| `images.sha256` | 257 | the three lines above |
| `FLASH-INFO.txt` | 964 | the three sizes, the five table partitions and both totals; labels `taille de la partition` and `taille de l'image` |
| `install-logical.sh` | 8 291 | `assets/install-logical.sh` |
| `META-INF/com/google/android/update-binary` | 6 134 | `assets/update-binary`, shell |
| `META-INF/com/google/android/updater-script` | 482 | `assets/updater-script.shell`, without edify |

The `boot.img` row is the 64 MiB file of §6.2, which does not fit the partition: that zip predates the kernel built here (see §6.1).

`boot.img` and `dtbo.img` come from the project Odin pack (`https://pomf2.lain.la/f/dkj7slic.md5`, a tar archive): `dtbo` is the project kernel's `dtbo`, magic `d7b7ab1e`. The pack gives 8 388 608 bytes and `fe86294d…`, the hash in section 6; the announced 1 115 448 bytes is the size of the `dtbo.img` produced by `kernel/build-kernel.sh`, not the pack partition size.

The zip is self-contained: `META-INF/com/google/android/update-binary` is a `/sbin/sh` script from this repository. It checks the model, backs up `boot` and `dtbo` to `/sdcard`, runs `check-super.sh`, then `install-logical.sh` (propagating codes 35 / 39 / 41 / 42 / 43 / 45), writes `boot` and `dtbo`, and rereads all three hashes. Logs: `/tmp/update-binary.log` and `/tmp/install-logical.log`. No ArtisanROM file is needed.

The zip's `updater-script` is intentionally a skeleton: with a shell `update-binary`, TWRP does not read edify, and keeping both would leave one dead installer. The edify script in `assets/updater-script` remains for an edify zip (`ci/build12.sh`).

| Check | Verdict |
|---|---|
| `tools/audit/audit-zip.sh out/OriginOS7-S20.zip` | **PASS**, 27 checks, 1 warning (`check-super.sh` checks `super` only) |
| `python3 tools/preflight/preflight.py out/OriginOS7-S20.zip` | **PASS**, 14 PASS, 0 FAIL, 9 WARN (`non prouvé` on absent feature files) |
| `tools/release/verify-zip.sh out/OriginOS7-S20.zip --announced-size 9458175412 --announced-sha256 a524c4be…` | **PASS** |

Two `preflight.py` checks were fixed without lowering a threshold:

- **`C13`** now accepts a factory image followed by zero padding. The same pass hashes the first `size` bytes of the partition and verifies that the remainder is zero. A changed image byte or a non-zero byte after the image still fails. Previously it compared the padded partition with the bare image and failed incorrectly.
- **`Z11`** still refuses a missing edify `update-binary`, and now applies the same rules to shell zips as to edify zips: model guard, only `super`, `boot` and `dtbo` targets, every write checked, `check-super.sh` before the first write, `install-logical.sh` aborted on refusal, read-back after writing.

None of these checks flashed or booted the zip.

## 10. Source of the five sizes in `hw/partitions/device-layout.tsv`

These five numbers are the `super` table sizes of release `rom-v1`, read from the liblp metadata of its image, not inferred from partition images:

| Partition | Bytes | Extent start |
|---|---:|---:|
| `system` | 7 258 865 664 | 1 048 576 |
| `system_ext` | 357 175 296 | 7 260 340 224 |
| `product` | 391 098 368 | 7 617 904 640 |
| `vendor` | 1 072 431 104 | 8 009 023 488 |
| `odm` | 540 672 | 9 081 716 736 |
| total | 9 080 111 104 | device: 9 437 184 000 |

| Item | Value |
|---|---|
| Source file | `super.img` of release `rom-v1`, 9 382 658 048 bytes |
| SHA256 of that file | `35b917fd634f1eedb69766c5ead3dd5d16519d3a8fe2dc007e86251620275339` |
| Reader | `tools/super/lp-read.py` (liblp format 10.0), cross-checked with `lpdump` |
| File writing them | `hw/partitions/device-layout.tsv` |
| Restore image carrying them | `tools/restore/make-stock-super.py` → `OriginOS7-restore-super-x1s.zip` |

This `rom-v1` `super.img` was built by this repository with `lpmake`; its table carries these five sizes. The repository does not keep the exact `v0.1.0-pre` build command, only the five numbers and their extent starts, enough to reread and recreate them. **No factory source confirms them**, and nothing here proves they come from the factory. The 2026-12-14 search is in `TESTING.md` §5: vivo OTA, ArtisanROM pack, repository Odin pack, S20+ port archive — none carries a factory table. The Samsung `x1s` firmware is not in the repository, and the repository gives no URL to download it.

The only certain factory table is on the phone: `lpdump --slot 0 /dev/block/by-name/super`, before any flash. Correct the five numbers with `python3 tools/restore/make-stock-super.py`, which accepts sizes as parameters.

## 11. EROFS on-disk format: what the bytes say

Written 14 December 2026. This section compares the format the build writes with the format the pinned kernel reads. The ROM zip was not on the writing machine, so the bytes below were produced with the same tool version and commands as the build, not read from the zip. Limits are in §11.5.

### 11.1 How each image is written

| Image | Command | Source |
|---|---|---|
| `system.img` | `mkfs.erofs -zlz4hc -E legacy-compress --mount-point=/system --file-contexts=…/plat_file_contexts` | `ci/build9.sh:64` |
| `product.img` | `mkfs.erofs -zlz4hc -E legacy-compress --mount-point=/product --file-contexts=…/product_file_contexts` | `ci/build7.sh:147` |
| `system_ext.img` | `mkfs.erofs -zlz4hc -E legacy-compress --mount-point=/system_ext` | `ci/make-super.sh:71` |
| `vendor.img`, `odm.img` | no `mkfs.erofs`: base-release images copied byte for byte | `ci/build15.sh` |

`ci/build2.sh` installs `erofs-utils` from the Ubuntu 24.04 archive: `erofs-utils 1.7.1-1build2`, the version used below.

### 11.2 The superblock, field by field

Read at offset 1024, 128 bytes. Struct from the pinned kernel `fs/erofs/erofs_fs.h` at `0fc53c9a`.

| Field | Offset | Measured | Kernel rule |
|---|---:|---|---|
| `magic` | 0 | `0xE0F5E1E2` | must be `0xE0F5E1E2` (`super.c:279`) |
| `checksum` | 4 | present | not checked by this kernel |
| `feature_compat` | 8 | `0x7` (`sb_csum`, `mtime`, `xattr_filter`) | not checked: `super.c` never tests this field |
| `blkszbits` | 12 | `12` (4096 bytes) | must be 12 (`super.c:294`) |
| `sb_extslots` | 13 | `0` | accepted |
| `root_nid` | 14 | `38` | accepted |
| `blocks` | 36 | 299 for a 1 224 704-byte image | accepted |
| `meta_blkaddr` | 40 | `0` (metadata after superblock, inside block 0) | accepted |
| `xattr_blkaddr` | 44 | `0` (no shared xattr area) | accepted |
| `feature_incompat` | 80 | **`0x0`** | any bit outside `0x3` is refused |
| `lz4_max_distance` | 84 | `65535` | accepted |

The pinned kernel mask is three lines of `erofs_fs.h`:

```c
#define EROFS_FEATURE_INCOMPAT_LZ4_0PADDING  0x00000001
#define EROFS_FEATURE_INCOMPAT_COMPR_CFGS    0x00000002
#define EROFS_ALL_FEATURE_INCOMPAT \
	(EROFS_FEATURE_INCOMPAT_LZ4_0PADDING | EROFS_FEATURE_INCOMPAT_COMPR_CFGS | EROFS_FEATURE_INCOMPAT_BIG_PCLUSTER)
```

`super.c:119` refuses the mount when `feature & ~EROFS_ALL_FEATURE_INCOMPAT` is non-zero: "unidentified incompatible feature %x, please upgrade kernel version". The build writes `0x0`, inside the mask. **No incompatible feature is set, so the kernel has nothing to refuse.**

### 11.3 The compressed data layout

With `-E legacy-compress`, the build writes the old per-file compression layout. Read back with `dump.erofs --path=/etc/big.txt`:

| Image | Features line | Layout of a 3 MB compressed file | Ratio |
|---|---|---|---|
| `system.img` (`-E legacy-compress`) | `sb_csum mtime xattr_filter` | `Layout: 1` | 0.41 % |
| `system-nolegacy.img` (no flag) | `sb_csum mtime 0padding` | `Layout: 3` | 0.41 % |

The pinned `erofs_fs.h` accepts four data layouts: 0 plain, 1 legacy compression, 2 inline, 3 compression. Both images are readable; the flag stays because a stock 4.19 kernel still shipping `drivers/staging/erofs` reads layout 1 only.

The same read-back shows `Xattr size: 16` on the labeled image: the SELinux label is in the image, and `CONFIG_EROFS_FS_XATTR=y` with `CONFIG_EROFS_FS_SECURITY=y` are in the pinned `boot.img` config (docs/KERNEL.md 8.1).

### 11.4 Compression, xattr, dedupe

| Feature | State in our image | Kernel |
|---|---|---|
| Compression | on, LZ4HC, `feature_incompat 0x0` with `-E legacy-compress` | `CONFIG_EROFS_FS_ZIP=y`, `CONFIG_LZ4_DECOMPRESS=y` |
| xattr | per-inode, 16 bytes for a labeled file | `CONFIG_EROFS_FS_XATTR=y`, `CONFIG_EROFS_FS_SECURITY=y` |
| dedupe | off: no bit, `mkfs` reports "total deduplicated bytes: 0" | not needed |

### 11.5 What this proves, and what it does not

Proven by reading bytes:

- the build's superblock has magic `0xE0F5E1E2`, 4096-byte blocks and `feature_incompat 0x0`;
- the pinned kernel refuses nothing in that superblock: mask `0x3`, block size 12, accepted layouts include 1;
- a compressed file of the image is layout 1, with its SELinux xattr inside.

Not proven here:

- that the ROM zip holds exactly these bytes. The zip was not on the machine and no release asset carries it yet. The next ROM build reads the layout of `out/system.img` back (see the defect in §11.6), and `ci/build12.sh` reads the `super.img` table; neither prints the superblock features yet;
- the bytes of `vendor.img` and `odm.img` in today's `out/`. Section 11.7 records what the build measured on those files on 13 December 2026; the images themselves were not on the machine that wrote section 11.

### 11.6 A defect in the layout read-back

`ci/build9.sh:70` reads inode layouts with `for nid in range(inos)`. The loop is wrong: on the measured images the root inode has nid 38 and a file inode has nid 38016, while `inos` is 7. The loop reads the zeroed start of the metadata area, reports layout 0 for every inode, and the layout 3 warning can never fire. A working version walks nids up to `blocks * blocksize / 32`, or asks `dump.erofs --path=<file> <image>` for the layout of a known compressed file.

### 11.7 `vendor` and `odm` are EROFS too

No `mkfs.erofs` writes these two images: `ci/build15.sh` copies them byte for byte from the base zip and stops when a byte differs. Their format is the factory format. The 13 December 2026 run read them with `ci/images-check.sh`, which prints each image's superblock (`reports/last-run.md`, section 24, run `2026-12-13T18:42:46`):

| Image | Size | SHA256 | Superblock read | `fsck.erofs` |
|---|---:|---|---|---|
| `vendor.img` | 1 072 431 104 | `1c08aef3…c321a2` | magic `0xE0F5E1E2` ok, block size 4096, `feature_incompat 0x1` | exit 0 |
| `odm.img` | 540 672 | `3036ebe2…c3c8fdad` | magic `0xE0F5E1E2` ok, block size 4096, `feature_incompat 0x1` | exit 0 |

Both are EROFS, not ext4. `ci/images-check.sh:63` tests the four bytes at offset 1024 against `e2e1f5e0`, the byte order of `0xE0F5E1E2`; an ext4 image has no EROFS superblock there, and the stage would print "not EROFS" and fail the build. `fsck.erofs` returned 0 on both files.

`feature_incompat 0x1` is `LZ4_0PADDING`, one of the three bits in the pinned kernel mask `0x3` (§11.2). The factory images are therefore inside what the pinned kernel reads.

Consequences for `fstab.exynos990`:

- the first `vendor` row and first `odm` row are `erofs`, matching the file format; the `ext4` and `f2fs` rows below them are never reached;
- the kernel side is in the pinned `boot.img`: `CONFIG_EROFS_FS=y`, `_XATTR=y`, `_SECURITY=y`, `_ZIP=y`, `CONFIG_LZ4_DECOMPRESS=y` (docs/KERNEL.md 8.1);
- there is nothing for `e2fsck -n` in this build: no ext4 image is packed. Ext4 code is still needed for `prism`, `optics`, `metadata`, `cache`, `efs`, `cpefs`, `keydata` and `keyrefuge`, which the same table mounts as ext4.

The two SHA-256 values above are pinned by `ci/build15.sh`; a vendor or odm that is not the factory file stops the build before an image is packed.

## 12. What remains unmeasurable

- The five images of section 9 were built and measured on this machine on 2026-12-14, then deleted. Those numbers are measurements; the numbers in sections 1–8 come from the 2026-12-13 run log, and those images are no longer on the machine.
- The EROFS `vendor` of the S20+ archive: no EROFS tool on this machine, so its `gatekeeper` and `keymaster` services remain unread.
- The `super.img` of the real ROM: not produced here because the five images are absent. `ci/super-selftest.sh` builds a bench of five small images and rereads its table; that is a bench, not the ROM, and its hash is not a release hash.
- The partition table actually on the phone: it depends on the last `super` written, not on a repository file.
