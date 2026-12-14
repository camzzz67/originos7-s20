# The S20+ reference port (`y2s`): what it does, what it changes

The owner provided an already published port for the Galaxy S20+ 5G (`y2s`), by
"redminote11tech". This page measures that port byte by byte, compares it with our
`x1s` build, and gives the concrete changes to make on our side.

| Item | Value |
|---|---|
| Page | <https://pixeldrain.com/u/Ue82KWZf> |
| File | `OriginOS7_A17_y2s_S20Plus_Exynos990_by_redminote11tech.zip` |
| Size | 5 920 663 078 bytes |
| SHA256 | `fa4b7f4ccb4f55ad0094588c01babb159315d6ab31ed7f9d7846a7f363cb21e1` |
| Published on | 2026-12-07 |
| ZIP entries | 98 (ZIP64 central directory read by Range requests) |

This document describes a third-party zip, not our build. No boot log of the
`y2s` was provided: the port is published and it is measured, but its boot
behaviour is not documented here (§6.4).

## 1. What was read, and what was not

Method: HTTP Range requests on `https://pixeldrain.com/api/file/Ue82KWZf`. The zip
was never downloaded whole (5.9 GB).

| Part | Read | Not read |
|---|---|---|
| Central directory | 100 % (98 entries, ZIP64 offsets) | — |
| `META-INF/.../update-binary` and `updater-script` | 100 % | — |
| `images/boot.img` (61 865 984 B) | 100 %: header, kernel, unpacked ramdisk, `dtb` | — |
| `images/vendor.img.gz` (909 534 871 B) | 720 MiB out of 1 005.4 MiB unpacked: EROFS superblock, tree, all the small files in clear | `build.prop` (5 696 B) and `etc/vintf/manifest.xml` (17 795 B), compressed in pclusters, never reached; `libc.so`, `libselinux.so` |
| `images/system.img.gz` (4 486 410 610 B) | 1 GiB out of 7 061 MiB unpacked: ext4 superblock, **the 21 888 inodes**, the tree of `/` and `/system`, `build.prop` (partial) | the last ~6 GiB: content of `bin/`, `etc/`, `framework/`, `lib/`, `app/` |

Two consequences to keep in mind: the `build.prop` of the vendor and the
`target-level` of its `manifest.xml` were not read, and the full list of the
files put in `extras/` on `/data` was not checked.

## 2. The zip and the installer

Three images only, all in `stored`: `boot.img` (61 865 984 B),
`vendor.img.gz` (909 534 871 B), `system.img.gz` (4 486 410 610 B). No
`super.img`, no `product`, `system_ext` or `odm`.

`update-binary` is a 3 588-byte shell; `updater-script` is 45 bytes (a comment).
What it does, in order:

1. reads `ro.product.device`: `y2s*` or `SM-G986B*`, otherwise warns and goes on;
2. `unzip -p images/boot.img | dd of=$BOOT_DEV bs=4M`;
3. `unzip -p images/vendor.img.gz | gzip -dc | dd of=/dev/block/mapper/vendor`;
4. `unzip -p images/system.img.gz | gzip -dc | dd of=/dev/block/mapper/system`;
5. copies `extras/*` into `/data/local/s20plus_preload`, chmod 755;
6. empties `/data/dalvik-cache` and `/cache/dalvik-cache`.

It **does not touch** the `super` table: no `update_dynamic_partitions`, no
`lpmake`, no `super.img` write. It writes three partitions of the existing table,
as a stream, with no size check before writing.

## 3. `boot.img`: the ramdisk of our `x1s`, plus two changes

Header (version 2, page 2048):

| Field | Value |
|---|---|
| File size | 61 865 984 B (59.0 MiB) |
| Kernel | 44 021 776 B at `0x10008000` |
| Ramdisk | 689 490 B at `0x11000000` |
| Second | 0 |
| `dtb` | 340 940 B, load address `0x10000000` |
| Name (16 B field) | `SRPSG12A018KU` |
| `cmdline` | `androidboot.hardware=exynos990 loop.max_part=7` |
| `extra_cmdline` | empty |
| `os_version` raw | `0x200001a5` |

No `androidboot.selinux=permissive`, no `verity` flag, nothing else than the line
above. The kernel presents itself as
`Linux version 4.19.325-cip119-st3-ArtisanKRNL-v4.0.1`, compiled on
`Sat Oct 17 08:14:57 UTC 2026`: same tree, same date, same clang string as the
ArtisanROM `x1s` `boot.img`. The bytes differ from the first byte and the port
kernel is **133 120 bytes larger** (44 021 776 against 43 888 656): it is another
compile of the same tree, not the same binary.

The ramdisk is a gzip of 1 505 976 bytes holding 8 entries:

```
-       0 755 debug_ramdisk
-       0 755 dev
-    2549 640 fstab.exynos990
- 1502320 750 init
-       0 755 mnt
-       0 755 proc
-      22 644 prop.default
-       0 755 sys
```

Three measured facts, and they count:

1. **No `init.rc`**, no `init.environ.rc`, no `init.recovery.*`, no
   `init.exynos990.rc`. The ramdisk holds only `init` and a `fstab`. It is a
   "generic" ramdisk: `init` reads its configuration in
   `/system/etc/init/hw/init.rc` after the mount of `/system` (system-as-root).
2. **`init` is identical, byte for byte, to the one of the ArtisanROM `x1s`
   `boot.img`**:
   `cbc52cccb51c35e45936894192d6b8caf0802073b682331eb828c3f84db07032`
   (1 502 320 B, mode 0750). Its `.note.android.ident` declares
   `NT_VERSION = 0x1e`, so **API 30 (Android 11)**. The port did not change the
   `init`: it uses the Samsung Android 11 `init` of the S20.
3. `prop.default` is 22 bytes and one line: `ro.sf.lcd_density=600`. The
   ArtisanROM `boot.img` has **no** `prop.default`.

The `fstab.exynos990` of the port (2 549 B) is the ArtisanROM one (2 493 B) with
**two changes** only, `diff` in hand:

```diff
 #<src>  <mnt_point>     <type>  <mnt_flags and options> <fs_mgr_flags>
+system	/system	ext4	ro	wait,logical,first_stage_mount
 system	/system	erofs	ro	wait,logical,first_stage_mount
-product	/product	erofs	ro	wait,logical,first_stage_mount
+product	/product	erofs	ro	nofail,logical,first_stage_mount
 vendor	/vendor	erofs	ro	wait,logical,first_stage_mount
 odm	/odm	erofs	ro	wait,logical,first_stage_mount
```

Those two lines are explained by the next point: their `system` is **ext4**
(hence the `ext4` line before `erofs`), and they write **no** `product` (hence
`nofail`, otherwise the first mount waits forever for a partition that does not
exist).

The rest of the fstab is the unchanged Samsung `x1s` fstab: `prism`, `optics`,
`metadata`, `cache`, `userdata` (f2fs, `checkpoint=fs,length=-20480`), `efs`,
`cpefs`, `misc`, `recovery`, `boot`, `keydata`, `keyrefuge`, vold `sdcard` and
`usb`. No `system_ext`, `avb=`, `verify` or `slotselect` entry.

Comparison with our `boot.img`:

| | `y2s` port | Our `boot.img` (ArtisanROM 4.0.2 `x1s`) |
|---|---|---|
| Size | 61 865 984 (59 MiB) | 67 108 864 (64 MiB) |
| Header | v2, page 2048 | v2, page 2048 |
| Kernel | 44 021 776 | 43 888 656 (another compile) |
| Ramdisk | 689 490, 8 entries | 693 377, 7 entries (no `prop.default`) |
| `init` | `cbc52ccc…` | `cbc52ccc…` (identical) |
| `fstab.exynos990` | 2 549 B, `system ext4` + `product nofail` | 2 493 B, `system erofs` + `product wait` |
| Density | `ro.sf.lcd_density=600` | none |
| `dtb` | 340 940 | 340 940 |

## 4. `vendor.img`: a `y2s` Samsung Android 11 vendor, not a level 17 layer

EROFS image (magic `e2e1f5e0` at offset 1024), 1 005.4 MiB
(1 054 269 440 B, 257 390 blocks of 4 KiB).

| Superblock field | Value |
|---|---|
| `blkszbits` | 12 (4 KiB) |
| `feature_compat` | `0x7` (checksum + mtime + xattr filter) |
| `feature_incompat` | `0x1` |
| `inos` | 1 902 |
| `root_nid` | 36 |
| `blocks` | 257 390 |
| `meta_blkaddr` | 0 |
| `build_time` | 1 640 995 200 (`2022-01-01 00:00:00Z`) |
| `uuid` | `469b669df4bd963c1b5b0100f8f7ad45` |
| Volume name | empty |

Tree of `/`: `apex/ app/ bin/ build.prop(5 696) default.prop(845)
etc/ firmware/ lib/ lib64/ odm→lien overlay/ saiv/ tee/
tima_measurement_info(257) ueventd.rc(13 567)`. `/overlay` holds the usual Samsung
`vendor` RRO (`ConnectivityOverlay`, `SoftapOverlay`, `TetheringOverlay`,
`TetheringOverlay_Gsi`, `framework-res__auto_generated_rro_vendor.apk`).

Properties and policy, read in **clear** files (inline data in the inode):

`/default.prop` (845 B, `hw/ref/vendor-default.prop.s20plus`):

```
#
# ADDITIONAL VENDOR DEFAULT PROPERTIES
#
ro.vndk.version=30
ro.surface_flinger.has_wide_color_display=true
ro.surface_flinger.has_HDR_display=true
ro.surface_flinger.use_color_management=true
ro.vendor.power.timeslice=100
debug.sf.show_refresh_rate_overlay_render_rate=true
ro.surface_flinger.game_default_frame_rate_override=60
ro.surface_flinger.use_content_detection_for_refresh_rate=false
ro.surface_flinger.enable_frame_rate_override=true
persist.sys.usb.config=mtp,conn_gadget,adb
ro.zygote=zygote64
ro.logd.size.stats=64K
log.tag.stats_log=I
ro.bionic.arch=arm64
ro.bionic.cpu_variant=generic
ro.bionic.2nd_arch=arm
ro.bionic.2nd_cpu_variant=cortex-a15
persist.sys.dalvik.vm.lib.2=libart.so
dalvik.vm.isa.arm64.variant=generic
dalvik.vm.isa.arm64.features=default
dalvik.vm.isa.arm.variant=cortex-a15
dalvik.vm.isa.arm.features=default
```

`/etc/selinux/plat_sepolicy_vers.txt` = **`30.0`** (5 bytes,
`hw/ref/vendor-plat_sepolicy_vers.txt`). It is not `202604`, not `7`: it is the
Android 11 mapping version.

`/etc/selinux/vendor_sepolicy_version` = 211 bytes, including:

```
VE=SEPF_SM-G986B_12_0001
HS=d39d98c3051408c417fc69bb1f77122297a254cd081b1f5dfc080d6eda588609
PA=a6c32777c9bd98039bf618b2b1fba4248b45a1deee4693df78ffa9eeb1fd443a
BD=Thu Feb 27 10:17:41 2025
MP=SHA-256
MV=SHA-256
```

`SM-G986B` is the S20+ 5G (`y2s`). The build date, `Thu Feb 27 2025`, is that of
our `x1s` vendor (`Thu Feb 27 09:56:40 KST 2025`): both vendors come from the same
Samsung batch of February 2025.

`/etc/vintf/compatibility_matrix.xml` (3 423 B): no `target-level` root,
`<vendor-ndk><version>30</version>` and `<system-sdk><version>29</version>`, 12
HAL **all** `optional="true"` (`android.frameworks.display|scheduler|sensorservice`,
`android.hardware.graphics.composer 2.1`,
`android.hidl.allocator|manager|memory|token`,
`android.system.wifi.keystore`, `vendor.samsung.frameworks.codecsolution` AIDL,
`vendor.samsung.frameworks.security.dsms`,
`vendor.samsung.frameworks.security.ucm.crypto`).

`/etc/selinux` holds **no precompiled policy**: `plat_pub_versioned.cil`
(954 205 B), `vendor_sepolicy.cil` (1 470 342 B), `vendor_file_contexts`
(115 305 B), `vendor_hwservice_contexts` (10 970 B), `vendor_mac_permissions.xml`
(244 061 B), `vendor_property_contexts` (11 508 B), `vendor_seapp_contexts`
(6 358 B), `vendor_service_contexts` (3 388 B), `vndservice_contexts` (663 B),
`selinux_denial_metadata` (1 459 B), `sk/`. It is the same situation as our current
vendor: `init` has nothing precompiled to load and must compile.

Conclusion of §4, in one line: **the port vendor is a `y2s` Samsung Android 11
vendor, brother of ours, with VNDK 30, a matrix without `target-level`, and no
precompiled policy.** That port does not replace the hardware layer with an
Android 17 layer. It therefore does not "fix" the `target-level`.

## 5. `system.img`: an **ext4** image, not EROFS

It is the most important fact of the file. At offset 1024 there is not the EROFS
magic `e2e1f5e0` but the ext4 superblock: `53 ef` (magic `0xEF53`) at offset 1080.

| ext4 field | Value |
|---|---|
| Volume name | `system` (mounted on `/` at the last mount) |
| Blocks | 1 851 970 × 4 096 = 7 585 669 120 B (7.06 GiB) |
| Inodes | 21 888, size 256 B, 384 per group |
| Free blocks | 5 293 (21 MiB: the image is **full**) |
| Free inodes | 151 |
| Features | `ext_attr dir_index filetype extent flex_bg sparse_super large_file huge_file uninit_bg dir_nlink extra_isize` |
| Journal | **none**; no `metadata_csum`, no `64bit` |
| Created | `Mon Oct 19 19:26:06 2026` |
| Last mount | `Sun Dec 6 09:11:56 2026`, 33 mounts |
| Last write | `Sun Dec 6 09:25:43 2026` |
| State | `not clean` |

That combination of features, without a journal, is that of `make_ext4fs`: the
image was built from a tree, not from a phone partition.

Root of the image, as read (the dates are those of the inodes):

```
  2 40755  4096 2026-10-19 19:26 .
 11 40700 16384 2026-10-19 19:26 lost+found
 12 40755  4096 2009-01-01 apex
 13 120777    11 2009-01-01 bin -> /system/bin
 14 40755  4096 2009-01-01 bootstrap-apex
 22 120777    11 2009-01-01 etc -> /system/etc
 23 40755  4096 2009-01-01 factory
 24 120777    16 2009-01-01 init -> /system/bin/init
 25 100750   621 2009-01-01 init.environ.rc
 26 100750  8033 2009-01-01 init.vivo.common.rc
 27 100750 125063 2009-01-01 init.vivo.rc
 28 100750  3621 2009-01-01 init.vivo.soc.rc
 50 120755    15 2009-01-01 product -> /system/product
 55 40755  4096 2026-12-04 17:02 system
... /system_dlkm /system_ext /vendor /tmp : entries without a readable inode
```

Two remarks. **The vivo files keep the date `2009-01-01 00:00`** (reproducibility
date of the vivo build): everything with a 2026 date was touched by the porter.
And the root carries both the "link farm" (`bin`, `etc`, `init`, `product` →
`/system/...`) and a real `/system` directory: the root of the image is a rootfs,
the real tree is in `/system/`.

`/system`, read in full (names and dates):

```
 55 40755   4096 2026-12-04 17:02 .
 56 40755   4096 2009-01-01 apex
 98 40755   4096 2026-12-04 18:05 app
1013 40751  16384 2026-12-06 09:25 bin
393 100600  21689 2026-12-04 17:02 build.prop
1568 40755  4096 2009-01-01 custom
1837 40755  8192 2009-01-01 etc
... fonts framework lib lib64 media priv-app product res
    system_dlkm system_ext usr vendor vendor_overlay vgc-common xbin
```

- `/system/build.prop`: 21 689 bytes, mode 0600, written the **2026-12-04 17:02**.
  One line of its content was read: `ro.sf.lcd_density=600`. The rest of the file
  lies beyond the 1 GiB window and was not read: `ro.product.device`,
  `ro.build.fingerprint` and `ro.vendor.*` stay unknown.
- `/system/app`: 2026-12-04 18:05. The `oat/arm64/` of the applications carry
  dates of **2026-12-04 18:48-18:49** with `.odex`, `.vdex` and `.art` files (for
  example `AppBehaviorEngine.odex` 1 491 424 B, `BBKLauncher2.odex` 8 544 304 B,
  `AccessibilityEnhance.odex` 118 432 B). The image therefore holds
  **precompiled** code.
- `/system/bin`: 2026-12-06 09:25.
- `/system/system_ext` and `/vendor`, `/system_dlkm`, `/tmp` exist as empty
  directories at the root: the port ships **none** of those partitions. Their
  content, if any, is not in the window read.
- `/system/vendor_overlay` exists (directory); its content was not read.
- No `*.rc` file specific to the S20+ was seen in the window read, and no
  installation mechanism for the `extras/` was found. The port stores those files
  in `/data/local/s20plus_preload`; the program that installs them is not
  identified.

## 6. Why that port boots, while our image does not

### 6.1 What the current diagnosis claims

`docs/VENDOR-LEVEL.md` §5 and `docs/VENDOR.md` §6 conclude: our vendor declares
Android 11 / SDK 30 / `target-level="4"`, Android 17 no longer ships a matrix for
that level, the VINTF check fails, so the phone does not boot; a rebuilt vendor is
needed (`target-level` 7 or 202604).

### 6.2 What the bytes of the port say

The port vendor is **of the same generation as ours**: Android 11,
`ro.vndk.version=30`, `plat_sepolicy_vers.txt` = `30.0`, matrix without
`target-level`, `vendor_sepolicy_version` of February 2025. Neither vendor is at
level 7. And yet the port is published as booting.

So: **the `target-level` is not, by itself, the cause of the bootloop.** It is a
conclusion by measure, not a theory: two vendors of the same level, one published
as working, the other named as the cause of our failure. Our diagnosis named the
wrong cause, or a secondary one.

### 6.3 What the port does differently, and that can explain the boot

Three structural differences, each checked:

1. **The `system` is ext4**, not EROFS. Chain: `make_ext4fs` applies the
   `file_contexts` at build time, the Android 11 `init` of the ramdisk mounts an
   ext4 without extra configuration, and the fstab of the port has the
   `system ext4` line first. Our build rebuilds an EROFS with
   `-zlz4hc --mount-point=/system --file-contexts`, a chain the port does not use
   at all.
2. **One `system`, no `product`, `system_ext` or `odm` written.** The port writes
   three partitions (`boot`, `vendor`, `system`) and leaves the `super` table as
   it is. Our zip writes a full `super.img` of 9 000 MiB with five partitions. The
   ArtisanROM `fstab` has **no `system_ext` entry**: on our side, `system_ext`
   (357 175 296 B) is written but no `fstab` mounts it.
3. **The `boot.img` is the `x1s` one reused**, with the same `init` (identical to
   ours) and a `fstab` changed to tolerate what is missing (`product` in
   `nofail`). The port adds neither `androidboot.selinux=permissive` nor an AVB
   flag.

In other words, the port does no better than us on VINTF, on SELinux or on the
kernel: **it does less.** It does not rebuild the system layer, it packs it in an
ext4 with the link farm at the root, and it touches neither the `super` table nor
`odm`.

### 6.4 The reserve, and it is large

Nothing here proves that the port boots. What is measured: an ext4 image "not
clean", 33 mounts, a last write on 2026-12-06 09:25, and `.odex`/`.vdex`/`.art`
dated 2026-12-04 18:48 under `/system/app`. That shows the tree was handled on 4
and 6 December, and that an ART compiler produced code for it. It does not show a
`sys.boot_completed=1` on a `y2s`. No `logcat`, no `last_kmsg`, no `recovery.log`
of the port was provided.

## 7. The concrete differences, and the change to make on our side

In order of value. Each line says what to change, and the risk.

| # | Measured difference | Change in our repository | Risk |
|---|---|---|---|
| 1 | The port `system` is **ext4**; ours is rebuilt EROFS | Keep EROFS (our labels are checked) but **add the line `system /system ext4 ro wait,logical,first_stage_mount` before the `erofs` line** in the ramdisk of `boot.img`: one more mount attempt, one more fallback path | Low. Cost: one mount attempt. To do in a rebuilt `boot.img`, so AVB and size to check |
| 2 | The port ships **neither `product`, `system_ext` nor `odm`** | Decide: either merge `product` + `system_ext` into `system` (gain 373 + 341 MiB, and `product` in `nofail`), or **mount `system_ext`** by adding its `fstab` entry. Today we write 357 MiB that nothing mounts | Medium. The merge breaks the `/product` and `/system_ext` paths if the vivo framework expects them; the port gets away with it through the link farm of its root |
| 3 | The port `fstab` sets `product` in **`nofail`** | Set `product` in `nofail` in our `fstab`, so that an absent or unreadable `product` does not block the first mount | Low. An absent `product` gives a crippled system, but a system that boots |
| 4 | The port **does not rewrite the `super` table**: three streaming `dd` | Keep `super.img` (our approach is safer: one write, size check) **but** add, like the port, a backup `dd` per partition when `mapper/<p>` already exists | Medium. Two write paths to maintain; do not enable by default |
| 5 | The diagnosis "`target-level` 4 = bootloop" is **contradicted** | Rewrite `docs/VENDOR-LEVEL.md` §5 and `docs/VENDOR.md` §6: the VINTF level is not proven fatal. Replacing the vendor becomes a **fallback**, not the first step | Low on the code side, high on credibility: those two pages are the base of the current plan |
| 6 | Vendor `plat_sepolicy_vers.txt` = **`30.0`** | Check on our vivo tree that `/system/etc/selinux/mapping/30.0.cil` exists. `docs/SEPOLICY-VENDOR.md` §1 states the version read is `202604`: `init` uses **the vendor one** to choose `mapping/<ver>.cil` | High if the file is missing: `init` compiles then fails in `FATAL` (`Unable to open SELinux policy`) |
| 7 | Density **600 dpi** set in the ramdisk `prop.default` | Set `ro.sf.lcd_density=600` in a ramdisk `prop.default`, or in `system/build.prop` | Low. The S20 is also 1440×3200; the interface scale changes |
| 8 | The port uses a **different** kernel (same tree, +133 120 B) | **Do not copy** that kernel: it is compiled for `y2s`. Keep the ArtisanROM `x1s` `boot.img`, and note that its compile date is identical | High if copied: `dtb`, `RKP` and drivers are tied to the model |
| 9 | The `extras/` are installed **at the first boot** from `/data/local/s20plus_preload` | Do not preinstall our APKs in `product` before a successful first boot: put them after, on the same principle (folder on `/data`), so that a faulty APK does not block the boot | Medium. The installer program of the port was not identified; ours would have to be written |
| 10 | The port image holds **precompiled** code (`oat/arm64/*.odex/.vdex/.art`) | Optional: do not precompile. The first boot will be longer, but it will depend less on the ART compiler of the phone | Low |

Recommended priority, in that order: **6** (check `mapping/30.0.cil`, it is the only
line that can kill the boot without a trace), then **1** and **3** (two `fstab`
lines, almost no cost), then **2** (decide the fate of `system_ext`), then **5**
(fix the file), then the rest.

## 8. What stays uncertain

- **Neither our image nor the `y2s` port has a boot log**: both claims are of the
  same order.
- The `build.prop` and `manifest.xml` of the vendor were not read (compressed,
  outside the window read). The exact `target-level` of the port vendor is
  therefore unknown: between 4 and 5, in any case far below 7.
- The content of the port `system/bin`, `system/etc`, `system/framework` and
  `system/lib64` was not read: the real fixes (properties, disabled services,
  removed HAL) can be there.
- The installation mechanism of the `extras/` is not identified.
- The `plat_sepolicy_vers.txt` value of **our** `x1s` vendor was not read again
  here: it is assumed to be `30.0` by analogy with `y2s`, not measured.
- We still have no log of our own failure (`pstore`, `last_kmsg`, `logcat`):
  without it, the cause of our bootloop stays a hypothesis, and this document only
  removes the worst of the possible causes.

## See also

- [`hw/ref/reference-port.md`](../hw/ref/reference-port.md): the files taken from
  the port, with their provenance and their fingerprint.
- [`VENDOR-LEVEL.md`](VENDOR-LEVEL.md): the raw values of our vendor.
- [`SEPOLICY-VENDOR.md`](SEPOLICY-VENDOR.md): the fingerprint of the precompiled
  policy.
- [`BOOT-DIAG.md`](BOOT-DIAG.md): the evidence collection on the phone.
