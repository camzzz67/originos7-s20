# `hw/ref/`: files from the S20+ reference port (`y2s`)

This folder contains **text** files only, extracted from the port published for the S20+ 5G by "redminote11tech". No binary, image or APK. Files that cannot be stored as text (kernel, ramdisk, images) remain outside the repository; they are measured in [docs/REFERENCE-PORT-S20PLUS.md](../../docs/REFERENCE-PORT-S20PLUS.md).

## 1. Source

| Item | Value |
|---|---|
| Page | <https://pixeldrain.com/u/Ue82KWZf> |
| API | `https://pixeldrain.com/api/file/Ue82KWZf` |
| File | `OriginOS7_A17_y2s_S20Plus_Exynos990_by_redminote11tech.zip` |
| Size | 5 920 663 078 bytes |
| SHA256 | `fa4b7f4ccb4f55ad0094588c01babb159315d6ab31ed7f9d7846a7f363cb21e1` |
| Publication date | 2026-12-07 |

Read with HTTP Range requests on the ZIP64 central directory. The zip was never downloaded in full. `boot.img` was read in full (61 865 984 bytes, `stored`). `vendor.img.gz` was streamed to 720 MiB of 1 005.4 MiB. `system.img.gz` was read up to 1 GiB of 7 061 MiB.

## 2. Files in this folder

| File | Size | SHA256 | Origin in the port |
|---|---|---|---|
| `fstab.exynos990.s20plus` | 2 549 | `846a760272af8df02f98e3eac8c8ffd7f94d4fee2cd8cc18c332598368a322b1` | `images/boot.img` -> gzip ramdisk -> `cpio` -> `fstab.exynos990` |
| `prop.default.s20plus` | 22 | `40621d78500fb421e1a44700f026dbb54a5acb69213e3446837b577c031ec699` | same ramdisk -> `prop.default` |
| `vendor-default.prop.s20plus` | 845 | `26888a0a4ec25bd12534a7b77702cd45be9aaaa670d7a29904c7ebccb5a51861` | `images/vendor.img.gz` -> EROFS -> `/default.prop` (inline data, uncompressed) |
| `vendor-plat_sepolicy_vers.txt` | 5 | `166983be04e2ab397fc7a70bb60a516b1cfd42a5ec6dd356df01ae63a8500ec0` | `images/vendor.img.gz` -> EROFS -> `/etc/selinux/plat_sepolicy_vers.txt` |
| `fstab.exynos990.x1s-artisan` | 2 493 | `31e10181c213af25bad8f01aedb7dc62ab7b46c1f4b31a4b3b131e6b94e4c579` | ArtisanROM Aether 4.0.2 `x1s` `boot.img` (<https://pixeldrain.com/u/rdFK8ZWq>), for comparison |

The first four files are the port's bytes, unmodified: written with `cp` or a direct extractor redirect, then read back with `sha256sum`. The fifth is not in the port; it is our reference, without which the `fstab` diff has no meaning.

## 3. What these files show

### `fstab.exynos990.s20plus`

The port's `fstab` is the ArtisanROM `x1s` one with two changes:

```diff
+system	/system	ext4	ro	wait,logical,first_stage_mount
 system	/system	erofs	ro	wait,logical,first_stage_mount
-product	/product	erofs	ro	wait,logical,first_stage_mount
+product	/product	erofs	ro	nofail,logical,first_stage_mount
```

The `ext4` line exists because the port's `system` **is** an ext4 image. `nofail` on `product` exists because the port does not write a `product` partition.

The key point for this project: **there is no `system_ext` line**, neither in this `fstab` nor in ArtisanROM's. A `system_ext` image written in `super` is therefore mounted by nothing.

### `prop.default.s20plus`

```
ro.sf.lcd_density=600
```

22 bytes, one line. This file does not exist in the ArtisanROM `boot.img`; the port added it to the ramdisk.

### `vendor-default.prop.s20plus`

845 bytes. It carries `ro.vndk.version=30`, the only place where the value was read in the port, together with `plat_sepolicy_vers.txt`, then the SurfaceFlinger and bionic properties of an Android 11 vendor.

### `vendor-plat_sepolicy_vers.txt`

```
30.0
```

This is the SELinux mapping version the vendor declares. `init` uses it to select `/system/etc/selinux/mapping/30.0.cil`. If this file is absent on the vivo system side, policy compilation fails and `init` stops with `FATAL`.

### `fstab.exynos990.x1s-artisan`

The file the current zip flashes, since it takes the ArtisanROM `boot.img` as is. `system` uses `erofs`; `product` uses `wait`.

## 4. Not present here, and why

| Port file | Reason |
|---|---|
| `init.rc`, `init.environ.rc`, `init.exynos990.rc`, `init.recovery.*` | **They do not exist.** The port ramdisk has only 8 entries: `debug_ramdisk/`, `dev/`, `fstab.exynos990`, `init`, `mnt/`, `proc/`, `prop.default`, `sys/`. The port provides no `init.rc`: configuration comes from `/system/etc/init/hw/init.rc` and the image's `init.vivo*.rc` files, which were not read |
| `vendor/build.prop` | 5 696 bytes, stored in compacted LZ4 pclusters. No block of the read window (720 MiB) decompresses it: `ro.vendor.build.version.sdk` and `ro.vendor.build.fingerprint` remain unknown |
| `vendor/etc/vintf/manifest.xml` | 17 795 bytes, same situation: the port's `target-level` was not read |
| `vendor/etc/vintf/compatibility_matrix.xml` | 3 423 bytes, read **in clear** and quoted in `docs/REFERENCE-PORT-S20PLUS.md` section 4, but not copied here: a manual copy of 3.4 KiB XML would not prove the bytes |
| `vendor/etc/selinux/vendor_sepolicy_version` | 211 bytes, read in clear, quoted in section 4 of the same document (`VE=SEPF_SM-G986B_12_0001`, `BD=Thu Feb 27 10:17:41 2025`) |
| `system/build.prop` | 21 689 bytes, written in the ext4 image beyond the 1 GiB window. One line was read: `ro.sf.lcd_density=600` |
| Kernel, `dtb`, `vendor.img`, `system.img` | Binaries and images: excluded by project rule (`.gitignore` rejects `*.img`, `*.zip`) |

## 5. Reproduce the measurement

The tools are not in the repository (about 200 lines, used once). The method that worked:

1. Read the ZIP64 central directory with Range requests; record each entry's offset (`PK\x01\x02`, extra field 0x0001).
2. `boot.img`: v2 header at offset 0, kernel at `page_size`, ramdisk at `page_size + round_up(kernel, 2048)`, `dtb` after the ramdisk (address `0x10000000` is a load address, not an offset); ramdisk = gzip of `cpio` `newc`.
3. `vendor.img.gz`: stream and **keep** the first 720 MiB; the EROFS superblock is at offset 1024, `root_nid` in the superblock, 32-byte inodes at `meta_blkaddr * 4096 + nid * 32`.
4. `system.img.gz`: stream, keep 1 GiB, then read the ext4 superblock (magic `0xEF53` at 1080), the group table at block 1, 256-byte inodes, and inode dates: `i_mtime` at offset 16. vivo files carry `2009-01-01 00:00`, so anything dated 2026 was touched by the porter.

## See also

- [`docs/REFERENCE-PORT-S20PLUS.md`](../../docs/REFERENCE-PORT-S20PLUS.md): full measurement, differences and changes to make.
- [`docs/BOOT-DIAG.md`](../../docs/BOOT-DIAG.md): evidence collection on the phone, the only way to conclude on the boot loop.
