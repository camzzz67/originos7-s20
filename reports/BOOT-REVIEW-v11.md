# Static boot review of v11 boot fix on Galaxy S20 `x1s`

Date: 2026-12-17. Scope: static review and local build only. No phone, no flash,
no partition write. This report does not claim that the ROM boots.

## 1. Verdict

- **The v10 `/apex` blocker is fixed.** The v11 `boot.img` adds `/apex`,
  `/bootstrap-apex`, `/linkerconfig` and `/tmp` to the ramdisk root. The first
  three are the tmpfs mount points of AOSP 17 `MountExtraFilesystems()`, which
  uses `CHECKCALL` (`PLOG(FATAL)`) before `apexd` and `zygote`. `/tmp` is the
  tmpfs mount point of the `init.rc` early-init block that runs before
  `apexd-bootstrap`.
- **Nothing else in the v10 ramdisk changed.** All 17 v10 cpio entries are byte
  for byte identical, including the NOP at `init` offset `0x63888`, the fstab,
  `prop.default` and the four root rc files. The kernel, second, recovery_dtbo
  and dtb sections are byte for byte identical. The header page differs only in
  `ramdisk_size` and the recomputed mkbootimg `id`.
- **No other root directory is required before `apexd` on this path.** `/mnt`
  is already in the v10 ramdisk. `/system`, `/vendor`, `/odm`, `/product`,
  `/system_ext` and `/metadata` are created by AOSP 11 `fs_mgr` `__mount()`
  (`mkdir(target, 0755)`, `fs_mgr.cpp:764`). `/system/bin/init` is in the
  mounted system image, not in the ramdisk. `/second_stage_resources` is not
  mounted by the AOSP 11 first stage used by v10, and AOSP 17 second stage
  tolerates its absence (`LoadPropertiesFromSecondStageRes` checks `ENOENT`;
  `UmountSecondStageRes` only logs an error).
- **The SELinux policy version is compatible with the v10 kernel.** AOSP 17
  `init/Android.bp:491` and `system/sepolicy/Android.bp:47` set
  `-DSEPOLICY_VERSION=30`. The v10 `boot.img` kernel (`4.19.325-cip119-st3`,
  `43 821 072` bytes) has the `policydb` range 15–31: at file offset `0x4a53e0`
  the error path loads `w2 = 0xf` and `w3 = 0x1f` before printing
  `SELinux:  policydb version %d does not match my version range %d-%d`.
  Policy version 30 is inside that range. The `-c 33` in `docs/BOOT-PATH.md`
  was a host `secilc` test choice, not the device constant.
- **New full-boot probability: 10–25 %.** The deterministic ramdisk-root stop
  is removed. The remaining gates are unproven: device `secilc` compile and
  policy load, `/data` FBE/keymaster/keystore, HAL registration, VINTF and
  framework compatibility, and the bootloader accepting the recomputed `id`.
  The vivo `system/bin/init` binary was not disassembled; the AOSP 17 default
  `SEPOLICY_VERSION=30` is the evidence used here.

## 2. Files and measurements

| Item | Value |
|---|---|
| Source v10 `boot.img` | 44 883 968 bytes, SHA-256 `89fbedd6959af25f6e2fd2eaeeccac913ccda44eaf50163420fe117bd4ef202a` |
| v11 `boot.img` | 44 883 968 bytes, SHA-256 `8174b3d539e877defeb94b1dca3b8ca67012abe938bd8f05ac7df3d02647a591` |
| v11 header | v2, page 2048, header_size 1660, kernel 43 821 072, ramdisk 714 997, second 0, recovery_dtbo 0, dtb 340 940 |
| v11 header `id` | `965d7a5d3a7bac668ba60f9dc5d579199206b710` (matches the mkbootimg SHA-1 of the five sections) |
| v10 header `id` | `ae77aa00aa557e20539cb451ed5660754d10ab5d` |
| v11 ramdisk | 21 cpio entries, 714 997 bytes gzipped (v10: 17 entries, 714 934 bytes) |
| v11 zip | `OriginOS7-boot-fix-v11.zip`, 20 607 113 bytes, SHA-256 `1922d68d3d794f06f74f067b0faaf61b47da757cc5cfb7905e7c2f70f5fdc68e`, MD5 `87b741c7c80cba68d8c727912bc621b4` |
| GoFile zip | <https://gofile.io/d/xgtdXPhq> |
| GoFile `boot.img` alone | <https://gofile.io/d/LVHHd241> (44 883 968 bytes, SHA-256 `8174b3d5...`, MD5 `a3e5f2f866ebccce8f8def54cd6e73db`) |

The v11 `boot.img` has the same total size as v10 because the 63 extra gzipped
ramdisk bytes fit in the existing 2048-byte section padding.

## 3. What was added to the ramdisk

The four new entries are appended after the 17 v10 entries. Each is a root
directory with mode `040755` (0755), uid 0, gid 0, nlink 2, mtime 0 and an
empty body.

| Entry | Why | Code evidence |
|---|---|---|
| `/apex` | `MountExtraFilesystems()` mounts tmpfs on `/apex`; `CHECKCALL` is `PLOG(FATAL)`. | `system/core/init/init.cpp` (android17-release) lines 884–902 |
| `/bootstrap-apex` | Same function mounts tmpfs on `/bootstrap-apex` when `NeedsTwoMountNamespaces()` is true. | `system/core/init/init.cpp` lines 892–896 |
| `/linkerconfig` | Same function mounts tmpfs on `/linkerconfig`; `init.rc` early-init then creates `bootstrap/` and `default/` inside it. | `system/core/init/init.cpp` lines 898–900; `init.rc` lines 56–57 |
| `/tmp` | `init.rc` early-init runs `mount tmpfs tmpfs /tmp`, then `restorecon`, `chown shell shell` and `chmod 0771` on it, before `exec_start apexd-bootstrap`. | `init.rc` lines 91 and 108–111 |

### 3.1 Other root paths checked and not added

| Path | State | Evidence |
|---|---|---|
| `/mnt` | Already present in the v10 ramdisk (`mnt`, `mnt/.gitkeep`). | v10 cpio list |
| `/dev`, `/proc`, `/sys`, `/debug_ramdisk` | Already present in the v10 ramdisk. | v10 cpio list |
| `/system`, `/vendor`, `/odm`, `/product`, `/system_ext` | Created by AOSP 11 `fs_mgr` `__mount()` with `mkdir(target, 0755)`. | `system/core/fs_mgr/fs_mgr.cpp` (android11-release) line 764 |
| `/metadata` | Same `fs_mgr` `__mount()` creates the target before mounting the ext4 row. | `fs_mgr.cpp:764`; v10 fstab `/metadata` row |
| `/system/bin/init` | In the system image, not the ramdisk. AOSP 11 first stage execs `/system/bin/init selinux_setup` after `/system` is mounted. | `first_stage_init.cpp` (android11-release) lines 321–327 |
| `/second_stage_resources` | AOSP 17 first stage would mount it, but the v10 first stage is AOSP 11 and does not. AOSP 17 second stage tolerates its absence: `LoadPropertiesFromSecondStageRes` checks `access()` and accepts `ENOENT`; `UmountSecondStageRes` only logs an error. | `first_stage_init.cpp` (android17-release) lines 402–405; `property_service.cpp` lines 838–847; `init.cpp` lines 878–882 |
| `/linkerconfig/bootstrap`, `/linkerconfig/default` | Created by `init.rc` early-init after `/linkerconfig` is mounted tmpfs. | `init.rc` lines 56–57 |
| `/dev/boringssl`, `/dev/sys`, `/dev/fscklogs`, `/metadata/apex` | Created by `init.rc` after the parent tmpfs or `/metadata` is mounted. | `init.rc` early-init and `on post-fs-data` blocks |

## 4. Checks run

| Check | Result |
|---|---|
| `python3 hw/boot/lib/ramdisk_root_dirs.py --boot /tmp/v10-boot.img --out out/boot-v11.img --diff out/boot-v11-proof.txt` | Exit 0. Kernel, second, recovery_dtbo and dtb byte for byte identical; header page differs only in `ramdisk_size` and `id`; 17 existing entries identical; 4 added; no entry removed. |
| `python3 hw/boot/lib/bootimg_ramdisk.py info out/boot-v11.img` | Header v2, page 2048, kernel 43 821 072, ramdisk 714 997, dtb 340 940; `id` `965d7a5d...` equals the calculated SHA-1. |
| Full cpio comparison (`out/cpio-v11.txt`) | 21 entries; all 17 v10 entries `IDENTICAL`; `/apex`, `/bootstrap-apex`, `/linkerconfig`, `/tmp` present with mode `40755`, uid 0, gid 0, nlink 2, mtime 0, size 0. |
| `python3 tools/preflight/check-boot-fstab.py out/OriginOS7-boot-fix-v11.zip` | `PASS  C16  boot fstab mounts /system_ext and /product in nofail, first stage` |
| `sh tools/audit/originos-preflight.sh out/OriginOS7-boot-fix-v11.zip /nonexistent` | `PASS 6 boot: header v2 page=2048 fstab=fstab.exynos990 kernel_erofs=yes cmdline='androidboot.hardware=exynos990 loop.max_part=7'`. The other 7 controls fail by design on a boot-only zip (no `super.img`, `dtbo.img`, `install-logical.sh`); this is not a ROM zip. |
| `sh tools/docs/check-sizes.sh` | 58 passed, 0 failed (without the full ROM zip). |
| `bash tools/docs/check-route.sh` | `ROUTE: OK`, 183 documents scanned. |
| `unzip -t out/OriginOS7-boot-fix-v11.zip` | No errors; 10 entries: `boot.img`, `boot.sha256`, `images.sha256`, `FLASH-INFO.txt`, four `META-INF` directories, `updater-script`, `update-binary`. |
| `images.sha256` and `FLASH-INFO.txt` | `images.sha256` line `8174b3d5... 44883968 boot.img`; `FLASH-INFO.txt` `VERSION=v11`, `BOOT_IMAGE=44883968`, `BOOT_SHA256=8174b3d5...`. |
| `sh -n hw/boot/zip/update-binary`, `bash -n hw/boot/build-boot-fix.sh`, `python3 -m py_compile hw/boot/lib/ramdisk_root_dirs.py` | All pass. |
| Zip `boot.img` equals `out/boot-v11.img` | Yes, 44 883 968 bytes, SHA-256 `8174b3d5...`. |

## 5. What remains open

- No phone was used. The bootloader accepting the recomputed `id`, the device
  `secilc` compile and policy load, `/data` FBE/keymaster/keystore, HAL
  registration, VINTF and framework compatibility are not runtime proven.
- The vivo `system/bin/init` binary was not disassembled. The SELinux policy
  version conclusion uses the AOSP 17 default `SEPOLICY_VERSION=30`; a
  vivo-specific change to that constant would need a phone log.
- The full 5.8 GiB ROM zip was not rebuilt: the project disk has about 3.2 GiB
  free. `OriginOS7-boot-fix-v11.zip` is boot-only and applies over the published
  v10 ROM. A future full rebuild must pack this v11 `boot.img` instead of the
  v10 one.
- The v10 full zip and its `super.img`/`dtbo.img` are unchanged. The v10
  release and tag stay visible.

## 6. Next steps

1. Flash `OriginOS7-boot-fix-v11.zip` over v10 in TWRP. The installer checks the
   model, device and SHA-256, backs up the current boot to
   `/sdcard/OriginOS7-backup/boot-before-bootfix.img`, writes `boot`, reads it
   back and compares the hash.
2. If it fails, capture pstore/`last_kmsg` and the `init` lines. The expected
   next stop, if any, is after `MountExtraFilesystems()` (SELinux compile/load,
   `/data` FBE, or a HAL/framework gate), not the v10 `/apex` mount failure.
3. When disk allows, rebuild the full ROM zip with the v11 `boot.img` and update
   `docs/ZIP.txt` and `docs/DOWNLOAD.md` for that full zip.
