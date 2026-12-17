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
- **Five-point review of the remaining risks: no new static hard point.**
  Sections 7–10 check bootloader acceptance, SELinux v30, `/data` FBE,
  HAL/VINTF/VNDK/APEX and the other early stops. The v11 header is a valid v2
  image; the kernel accepts policy versions 15–31 and AOSP 17 builds init with
  `SEPOLICY_VERSION=30`; the ColorOS vendor CIL compiles on the host with the
  vivo platform policy and `mapping/30.0.cil`; the 24 vendor executables have
  no unresolved `NEEDED`; and the 60 vendor HAL domains are permissive while
  the platform domains stay enforcing. The five runtime gates remain
  unproven (device `secilc` and policy load, `/data` FBE/keymaster/keystore2,
  HAL registration including `health`, framework compatibility, bootloader
  accepting the recomputed `id`).
- **Revised full-boot probability: 10–20 %** (15–25 % after the five-point
  review, lowered by the 2026-12-17 follow-up in §12). No deterministic stop
  is proven, but the v10 build record does not cut the vivo `.rc` set:
  `vspflinger` (no property gate) and `dcdiming` are still active, a concrete
  display risk; `health` remains a conditional `system_server` loop and its
  fix is prepared. The vivo `system/bin/init` binary was not disassembled; the
  AOSP 17 default `SEPOLICY_VERSION=30` is the evidence used here.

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

## 7. Static review of the five remaining risks

Date: 2026-12-17, second static pass on v11. No phone, no flash, no full zip
rebuilt, no `super.img` re-extraction. The v10 `super.img` is frozen at
`c56e22a08fd8a11167aeffc6d6c286bc874ab97faf85ba924b9dcb5eb76dbd8d`; the facts
about its files come from the v9/v10 build and verification records cited
below. The local v11 artifacts were read directly: `out/boot-v11.img`
(SHA-256 `8174b3d5...`) and `out/OriginOS7-boot-fix-v11.zip`
(SHA-256 `1922d68d...`). The v11 zip is boot-only: its 10 entries are
`boot.img`, `boot.sha256`, `images.sha256`, `FLASH-INFO.txt`, four directories,
`META-INF/com/google/android/updater-script` and `update-binary`. It contains
no SELinux policy, no `secilc`, no `super.img` and no `dtbo.img`.

### 7.1 Acceptance of the v11 `boot.img` by the bootloader

Local header read of `out/boot-v11.img`:

| Field | v11 value |
|---|---|
| File size / SHA-256 | 44,883,968 B / `8174b3d539e877defeb94b1dca3b8ca67012abe938bd8f05ac7df3d02647a591` |
| Header | v2, page 2048, header_size 1660 |
| Kernel / ramdisk / second / recovery_dtbo / DTB | 43,821,072 / 714,997 / 0 / 0 / 340,940 B |
| Addresses | kernel `0x10008000`, ramdisk `0x11000000`, tags `0x10000100`, DTB `0x10000000` |
| Board name / cmdline | `SRPSI19A018KU` / `androidboot.hardware=exynos990 loop.max_part=7` |
| `os_version` | `0x20000198` (Android 16.0.0, 2025-08), same as v9/v10 |
| Header `id` | `965d7a5d3a7bac668ba60f9dc5d579199206b710`; equals the mkbootimg SHA-1 calculated by `python3 hw/boot/lib/bootimg_ramdisk.py info out/boot-v11.img` |
| Section offsets | kernel 2,048; ramdisk 43,825,152; DTB 44,541,952; end 44,882,892 plus 1,076 zero bytes |
| Tail / AVB | no `AVB0`, no `AVBf`, no `SEANDROIDENFORCE` |
| Fit | 16,982,016 B below the 61,865,984 B `boot` partition |

Comparison with the previous images:

| Image | Size (B) | Ramdisk (B) | Header `id` | Phone observation in the repository |
|---|---:|---:|---|---|
| ColorOS 16.0.5 original `84215db8...` | 44,861,440 | 693,602 | inherited | ColorOS port reported running (community report, not a boot log here) |
| v9 `d33f057d...` | 44,861,440 | 692,944 | stale `742977c2...` | pstore trace: kernel and first-stage `init` ran (`docs/FLASH-PLAN.md` §7) |
| v10 `89fbedd6...` | 44,883,968 | 714,934 | recomputed `ae77aa00...` | none in the repository |
| v11 `8174b3d5...` | 44,883,968 | 714,997 | recomputed `965d7a5d...` | none in the repository |

The v9 pstore trace is the strongest repository fact: it proves that this
bootloader accepted a v2/page-2048 image, without AVB/SEANDROIDENFORCE footer,
with the same kernel, DTB, board name and command line, and ran the kernel and
first-stage init. v11 is 22,528 B larger than v9 and still well below the boot
partition; its DTB offset 44,541,952 is 2048 mod 4096, like v10. The ArtisanROM
4.0.2 boot image has its DTB at 44,587,008 (also 2048 mod 4096) and boots
(`docs/FLASH-PLAN.md` §7.2), so that alignment is not a bootloader
requirement. v11 differs from v10 only in `ramdisk_size` (+63 B) and the
recomputed `id`.

The open point is the `id`: v9 passed with a stale id, which shows the
bootloader did not refuse that header, but does not prove whether it validates
`id`. No repository file shows a v10 or v11 flash; the statement that v10 was
flashed without refusal is external to this repository. If it was observed on
the phone, it confirms that a recomputed mkbootimg `id` is accepted, and v11
uses the same header layout. **Verdict: acceptance probable, no static hard
point.**

### 7.2 SELinux v30: compiled policy, compiler, domains and conflicts

- **What is in the v11 zip.** None: no policy file and no `secilc`. The 21
  ramdisk entries are 9 directories (`debug_ramdisk`, `dev`, `mnt`, `proc`,
  `sys`, `apex`, `bootstrap-apex`, `linkerconfig`, `tmp`) and 12 files
  (`init`, `fstab.exynos990`, `prop.default`, the four root rc files and five
  `.gitkeep`). The policy is in the v10 `super.img`: `system`, `system_ext`,
  `product` and `vendor` CIL files. The compiler is `/system/bin/secilc`,
  403,848 B, mode 0700, a separate binary in the vivo `system` image
  (`docs/BOOT-PATH.md` §3.1; `docs/BOOT-DIAG.md` §13.2), not in the boot zip
  and not embedded in `init`.
- **Boot-time compile.** `init` is the vivo Android 17 `/system/bin/init`
  (3,876,048 B, SHA-256 `4de76423...`, `docs/BOOT-PATH.md` §1.1). The v10
  partitions hold the inputs: `plat_sepolicy.cil` 3,306,109 B (line 13
  `(policycap functionfs_seclabel)` removed for the host check, original
  3,306,141 B), `mapping/30.0.cil` 123,876 B (`006abf97...`),
  `30.0.compat.cil` 2,759 B (`b4801a3a...`), `product_sepolicy.cil` empty,
  `plat_pub_versioned.cil` 954,205 B, `vendor_sepolicy.cil` 1,473,020 B with
  the 60 `(typepermissive ...)` statements, and `plat_sepolicy_vers.txt` =
  `30.0`. `system_ext` is the 65,536 B minimal image with five files and no
  `system_ext_sepolicy.cil` or mapping. There is no precompiled policy
  candidate: the ColorOS vendor has none and the 8,192 B ColorOS odm carries
  no policy (`docs/REBASE-BUILD.md` §3.4, §3.6; `docs/REBASE-AUDIT.md` §1.2).
  `genfs_labels_version.txt` is absent from the vendor tree and image.
- **Version and kernel acceptance.** `init` passes `-m -M true -G -N -c
  SEPOLICY_VERSION` to `secilc`; AOSP 17 `android17-release`
  `system/sepolicy/Android.bp` sets `selinux_policy_version` to
  `-DSEPOLICY_VERSION=30`, and `system/core/init/selinux.cpp` passes
  `SEPOLICY_VERSION` after `-c`. The raw v11 kernel contains `e2 01 80 52`
  (`mov w2, #0xf`) and `e3 03 80 52` (`mov w3, #0x1f`) at kernel offset
  `0x4a53ec` (boot file offset `0x4a5bec`), in the `policydb` error path next
  to the `does not match my version range` string. It accepts policy versions
  **15–31**; version 30 is inside. The `-c 33` option in `docs/BOOT-PATH.md`
  is a host test option, not the device constant; its risk row R5 wording is
  a documentation error. The vivo `init` binary was not disassembled, so a
  vivo-specific override of the version is the only residual unknown.
- **Host compile evidence.** With host AOSP `secilc` (libsepol 3.7, options
  `-m -M true -G -N -c 33`), as recorded in `docs/BOOT-PATH.md` §3.2:
  row B (with `30.0.compat.cil` and `system_ext_sepolicy.cil`) exits 0 and
  writes 1,553,770 B; row C (without compat) exits 0; row D (without
  `system_ext_sepolicy.cil`) exits 0 and writes 1,306,834 B; row F (row B plus
  the 60 permissive statements) exits 0 and writes 1,553,866 B. No domain or
  attribute is missing. Row E fails only when
  `plat_sepolicy_genfs_202604.cil` is added: genfs conflict at
  `vendor_sepolicy.cil:69` vs the platform file. On the real path that file is
  not loaded: `genfs_labels_version.txt` is absent, `init` falls back to
  `202404`, and the vivo system has no `plat_sepolicy_genfs_202404.cil`
  (`docs/BOOT-PATH.md` §3.2). Do not copy the stock file. The actual v10
  input is row D plus the 60 permissive statements (the minimal `system_ext`
  has no policy); rows D and F pass separately, and the permissive block
  introduces no new type. The combined run is not recorded in the repository.
- **Critical domains.** The 60 permissive statements cover vendor HAL domains
  only (`docs/BOOT-PATH.md` §1.3–1.4, Appendix A), including `hal_audio`,
  `hal_camera`, `hal_keymaster`, `hal_gatekeeper`, `hal_health`, `hal_wifi`,
  `hal_bluetooth`, `hal_sensors`, `hal_graphics_*`, `rild`, `hal_radio` and
  the other Samsung/vendor domains. None is declared as a type in the vivo
  `plat_sepolicy.cil`. `init`, `vendor_init`, `hwservicemanager`,
  `vndservicemanager`, `vold`, `zygote`, `system_server` and app domains are
  not in the list and remain enforcing. The kernel command line has no
  `androidboot.selinux=permissive`, so the default mode is enforcing
  (`docs/BOOT-DIAG.md` §11.2 row 7). `bpfloader` is not measured anywhere.
- **Conflicts with the Samsung/ColorOS vendor.** Host compile shows no type,
  attribute or genfs conflict on the real input set. The only packed-policy
  change is the removal of the `functionfs_seclabel` policycap; it is not a
  type or rule. The genfs conflict is real only if someone adds
  `genfs_labels_version.txt`; the v10 vendor does not have it. Runtime `avc:
  denied` from enforcing platform clients toward vendor services, or any
  device-side `secilc` failure, remain unmeasured. **Verdict: compile and
  policy load probable, no static hard point.**

### 7.3 `/data` FBE, fstab and first boot with blank or formatted userdata

The v11 ramdisk `fstab.exynos990` (SHA-256 `05f59d1d...`) carries:

```text
/dev/block/by-name/userdata /data f2fs noatime,nosuid,nodev,discard,usrquota,grpquota,fsync_mode=nobarrier,reserve_root=32768,resgid=5678 latemount,wait,check,quota,reservedsize=128M,checkpoint=fs,length=-20480
/dev/block/by-name/metadata /metadata ext4 ... wait,first_stage_mount,formattable,check
```

- `<type>` is **f2fs** for `/data`; the row has **no `formattable`** flag and
  no `fileencryption`, `forceencrypt` or `keydirectory` option. `/data` is
  `latemount` (mounted later by `vold`, not by the first-stage mount), with
  quota, reserved size and checkpoint flags. `/metadata` is ext4,
  first-stage, `formattable`, `check`. This is the same `/data` row as the
  ColorOS 16.0.5 boot fstab and `hw/ref/fstab.exynos990.x1s-artisan`.
- Neither the v10 zip nor the v11 boot-only zip writes `userdata` or
  `metadata` (`docs/DOWNLOAD.md` §0d; `docs/FLASH-PLAN.md` §3.1). The install
  procedure requires `Format Data` before flashing. The zip does not format
  `/data`.
- **Blank, never-formatted userdata.** Because `/data` has no `formattable`
  flag, `fs_mgr`/`vold` does not format it. A blank or foreign-filesystem
  partition cannot be mounted as f2fs; `/data` stays unavailable, so
  `vold`, `keystore2` and the FBE setup cannot run and nothing reaches
  `boot_completed`. This is a deterministic stop **only if `Format Data` is
  skipped**; it is outside the documented install path. Blank `/metadata` is
  different: its `formattable` flag lets first-stage `fs_mgr` format it.
- **Userdata formatted by TWRP `Format Data`.** The repository says `Format
  Data` creates a new filesystem (`docs/FLASH-PLAN.md` §3.1,
  `docs/INSTALL-FR.md`), but it does not record the filesystem type TWRP
  creates; the fstab requires f2fs. When it is f2fs, the same fstab row works
  on the ColorOS base, so mounting is probable. FBE/keymaster: the Samsung
  Android 11 vendor declares HIDL `keymaster` 4.0 and `gatekeeper` 1.0
  (`docs/VENDOR-LEVEL.md` §2, `docs/HAL-HIDL-ET-AIDL.md` §2), accepted by the
  framework matrix 7; `keystore2` on Android 17 uses `km_compat` for a
  legacy Keymaster 4.x HAL (`docs/FINGERPRINT.md` §9E, risk Low). The
  vendor closures of the keymaster/gatekeeper services are resolved
  (`reports/hidl-closure.md`). If keymaster or `keystore2` fails, `vold`
  loops and nothing starts (`docs/DIAGNOSTIC-PREMIER-BOOT.md` §1). No file in
  the repository proves the runtime FBE state or keymaster/keystore2 answer.
  **Verdict: no static hard point on the documented `Format Data` path;
  probable risk, runtime unproven.**

### 7.4 HAL, VINTF, VNDK and APEX

The v10 `vendor.img` is **1,234,194,432 B, SHA-256 `c9b92277...`**, the
rebuilt ColorOS 16.0.5 `x1s` vendor with the 60 permissive domains and the
`sk_dup` shim (`libsk_dup_compat.so`, patched `wpa_supplicant`); it is not the
factory 1,072,431,104 B vendor `1c08aef3...` (`reports/BOOT-REVIEW-v10.md`,
`docs/DOWNLOAD.md` §0c). The README credits line still says "factory vendor"
and is stale. The ColorOS vendor manifest has 48 entries in `manifest.xml`
(46 HIDL, 2 AIDL: face v4 and Samsung snap) and 35 fragments with 44 entries
(38 HIDL, 6 AIDL) (`docs/BOOT-PATH.md` §2.1); `target-level="4"`, VNDK 30.

Critical HALs requested by the review (base manifest measured in
`docs/VENDOR-LEVEL.md` §2–3 and `docs/HAL-HIDL-ET-AIDL.md` §1–2; ColorOS
counts in `docs/BOOT-PATH.md` §2.1):

| HAL | Declared in vendor | Framework/matrix path | Static state |
|---|---|---|---|
| audio | HIDL 6.0 + audio.effect 6.0 | matrix 7 accepts HIDL 6.0; system libraries present | probable, not observed |
| camera | `camera.provider` HIDL 2.6 + Samsung 4.0 | matrix 7 accepts HIDL 2.4–7; provider closure fixed (2.4–2.6 libs); vivo camera app removed, Camera2 app present | probable; not a boot gate |
| display | composer HIDL 2.3; mapper HIDL 2.1 passthrough; allocator HIDL 2.0 | AOSP 17 `ComposerHal.cpp` uses AIDL only if declared; vendor declares no composer3; `HidlComposerHal.cpp` keeps 2.2–2.4; `Gralloc2Mapper`/allocator 2.0 | probable; needs VNDK 30 and service start |
| RIL | radio HIDL 1.5/1.2 + config 1.1; Samsung extensions | vivo `telephony-common.jar` has V1_4/V1_5/V1_6; `RIL.java` tries HIDL before AIDL; `rild` closure fixed | not a boot gate; calls/data probable, VoLTE hard |
| sensors | HIDL 2.0 multihal | matrix 7 accepts HIDL 1.0/2.0–2.1 | probable, not observed |
| Wi-Fi | HIDL 1.4; hostapd 1.2; supplicant 1.3 | matrix 7 accepts HIDL 1.3–6; vivo Java service keeps HIDL classes; native AIDL supplicant conflict; `wpa_supplicant` patched | runtime uncertain; not a boot gate |
| health | HIDL 2.0/2.1 + Samsung 2.0 | AOSP 17 `HealthServiceWrapperHidl` fallback exists; `android.hardware.health-V2.0-java` in vivo framework not measured; if neither AIDL nor HIDL answers, `BatteryService` fails and `system_server` loops (`docs/BOOT-DIAG.md` §17.3) | probable gate, not proven |
| keymaster/gatekeeper | keymaster HIDL 4.0; gatekeeper HIDL 1.0 | matrix 7 accepts; `keystore2` `km_compat`; closures fixed | FBE/keymaster gate, runtime unproven |

VINTF: the vendor declares `target-level="4"`; the vivo system ships
matrices 7, 8, 202404, 202504 and 202604 (`docs/VENDOR-LEVEL.md` §4) and has
no level-4 matrix; `compatibility_matrix.4.xml` is absent from both sources
and was not fabricated (`docs/REBASE-BUILD.md` §3.1). `init` does not link
`libvintf` and no `checkvintf` runs at boot (`docs/VENDOR-GAPS.md` §6,
`docs/BOOT-DIAG.md` §11.2 row 17); the `y2s` reference boots at level 4. A
hand-run `checkvintf` will fail; that is not a boot gate. `ro.vendor.api_level`
absence (measured on the factory vendor, `docs/VENDOR-LEVEL.md` §1) is not a
boot gate either.

VNDK/APEX: the vendor requires VNDK 30; `system/apex/com.android.vndk.v30.apex`
is 114,761,728 B, SHA-256 `af0c5575...` (`docs/REBASE-BUILD.md` §3.1,
`docs/VNDK-APEX.md`). 48 HIDL/AIDL client libraries are staged in `system`
(45 arm64 + 3 arm, 11,044,792 B); 47 of 48 are VNDK 30 names, only
`liboemcrypto.so` is outside; 24/24 vendor executables and 367/367 direct
`DT_NEEDED` edges resolve (`docs/REBASE-BUILD.md` §3.2–3.3,
`reports/hidl-closure.md`). The minimal `system_ext` (65,536 B) has five
files including `bin/hwservicemanager` (136,760 B) and its rc; the vivo
`system` has `libhidlbase.so` and `libhwbinder.so` (`docs/BOOT-CERTAINTY.md`
§3), and `/system/bin/hwservicemanager` is a symlink to the `system_ext`
binary (`docs/BOOT-PATH.md` §2.5). AOSP order mounts APEX before
`linkerconfig` generates its file (`docs/VNDK-APEX.md` §12). Runtime `libc`
symbol availability remains unproven (`reports/hidl-closure.md` §7).
**Verdict: no static hard point; HAL registration and the `health` fallback
remain unknown until the phone runs.**

### 7.5 Other early stops before `boot_completed`

- **Root directories.** v11 has all root directories used before `apexd` and
  `zygote`: the v10 five plus `/apex`, `/bootstrap-apex`, `/linkerconfig`,
  `/tmp` (verified in the 21-entry cpio; sections 3 and 4). No other static
  root stop is visible in the repository.
- **fstab.** Logical rows match the v10 super table: `system`, `vendor`,
  `odm` wait; `product` and `system_ext` `nofail`; `system_ext` is appended
  at the end and is still `first_stage_mount`. No `vendor_dlkm` row (absent
  from the table), no `slotselect`. `/metadata` is ext4 formattable; `/misc`
  is emmc; `/prism`, `/optics`, `/keydata`, `/keyrefuge` are `nofail`; vold
  rows cover sdcard and USB. `/data` remains the only row whose blank state
  stops the mount (section 7.3).
- **Init handoff.** The ramdisk `init` is the Android 11 first-stage binary
  with the `SwitchRoot` call NOPped (SHA-256 `17134fc8...`, section 4); it
  executes `/system/bin/init selinux_setup`. The four root rc files are in
  the ramdisk; missing imports and the absent `/second_stage_resources` are
  tolerated (`reports/BOOT-REVIEW-v10.md` §4.2, §3.1).
- **Vendor rc and properties.** On the factory Android 11 `x1s` vendor, 89
  rc files use 23 commands, all present in Android 17 `init`, and the three
  commands removed since Android 11 are unused; 15 `setprop` lines are
  refused without stopping the action (`docs/VENDOR-INIT.md` §2–4). The
  refused properties are `wifi.interface`, `ro.telephony.default_network`,
  `ro.crypto.fde_algorithm`, `ro.crypto.fuse_sdcard`, the GMS flag, three
  `apexd.config.*` timeouts and recovery-only properties; none is required
  for the screen or boot. This measurement is on the factory vendor; the
  ColorOS vendor used in v10 was not re-extracted in this pass, though it
  shares the Samsung Android 11 base (`docs/BOOT-PATH.md` §2.1).
- **AVB and fstab mismatch.** The boot ramdisk fstab has no `avb` flags. The
  vendor fstab uses `avb=vbmeta`, but it is not the fstab used by the boot
  first stage; the zip writes no `vbmeta`. Verification is disabled by the
  unlocked `vbmeta` from the ArtisanROM pack, a documented requirement. No
  static stop when that requirement is met; ColorOS and v9 ran without an AVB
  footer.
- **APEX and HIDL manager.** `/apex`, `/bootstrap-apex`, `/linkerconfig` and
  `/tmp` exist; the vivo system carries 36 APEX and the injected VNDK 30
  APEX; the minimal `system_ext` carries no APEX, so there is no duplicate
  VNDK name. `/system/bin/hwservicemanager` resolves to
  `/system/system_ext/bin/hwservicemanager` through the vivo symlink; the
  `system_ext` row mounts it in first stage. No static missing binary is
  visible in the repository.
- **Vivo display services.** `docs/REBASE-BUILD.md` §2–3 cuts only the 92
  bloat paths, three media files and fonts; it records no
  `neutralize-boot-services.sh` run and no `/system/etc/init/*.rc` removal.
  The v10 source tree therefore keeps `vspflinger.rc` (class `main`, no
  property gate) and `vspr.rc` (class `main`, gate
  `persist.vivo.vspservice=1`) active. `vspflinger` is the second vivo display
  flinger; `docs/VIVO-SERVICES.md` §4 expects a black screen or flicker when
  it runs on the Samsung composer. `vspr` (`vsp_service`, vivo VSP renderer)
  is gated off unless the property is `1`; no measured property sets it
  (`docs/VIVO-BOOT-MIN.md` §7). Details and the prepared cut are in §12.2.
  This is a runtime display risk, not a proven static stop.

## 8. Proven / probable / unproven matrix

| Point | Proven in repository files | Probable | Unproven / no file decides | Static hard point? |
|---|---|---|---|---|
| 1. Bootloader accepts v11 | v11 header v2/page 2048/header_size 1660, sections, size 44,883,968 B, `id` matches mkbootimg SHA-1, no AVB footer; v9 pstore shows kernel + first-stage init ran; ArtisanROM DTB alignment boots | v11 starts on the same bootloader; recomputed `id` is not a gate; fit and layout match v9/v10 | v10/v11 flash observation in repo; bootloader's treatment of `id`; red fastboot screen | None proven |
| 2. SELinux v30 | No policy/`secilc` in v11 zip; `/system/bin/secilc` in system; CIL/mapping/60 permissive in v10; kernel accepts 15–31 (bytes at kernel `0x4a53ec`); AOSP 17 sets `SEPOLICY_VERSION=30`; host rows B/D/F exit 0, no missing type/attribute; platform domains not in permissive list; genfs conflict only with absent `genfs_labels_version.txt` | device `secilc` compiles the policy at version 30; no fatal compile conflict; enforcing platform default | vivo init constant not disassembled; device compile/load; runtime `avc: denied`; combined row D + permissive not run | None proven |
| 3. `/data` FBE | fstab `/data` f2fs `latemount`, no `formattable`/`fileencryption`; `/metadata` ext4 `formattable`; zips do not write userdata; vendor keymaster 4.0/gatekeeper 1.0 declared; km_compat note | formatted f2fs `/data` mounts; keymaster/keystore2 answer; ColorOS base boots with same row | filesystem type produced by TWRP Format Data; actual FBE state; runtime keymaster/keystore2 | None on the documented Format Data path; **blank userdata without Format Data is a stop** |
| 4. HAL / VINTF / VNDK | ColorOS vendor manifest 48/44 entries, target-level 4; matrices 7/8/202404/202504/202604; accepted HIDL versions for audio/camera/composer/RIL/sensors/Wi-Fi/keymaster/gatekeeper; 48 libs closure 24/24; VNDK 30 APEX; hwservicemanager + libhidlbase/libhwbinder; health HIDL fallback code path; ColorOS vendor health binary present with closure (`reports/hidl-closure.md` §1) | HALs register and link; display/audio/camera/sensors/Wi-Fi have an accepted path; VINTF level is not a boot gate; health succeeds if HIDL `IHealth` answers and the system HIDL jar exists | vivo `android.hardware.health-V2.0-java` jar and `services.jar` health-client references; ColorOS vendor rc/VINTF health text; HAL runtime start and registration; composer/SurfaceFlinger; Wi-Fi supplicant conflict; framework compatibility; `checkvintf` failure | None proven; **health can loop `system_server` if no IHealth answers**; fix prepared in §12.1 |
| 5. Other early stops | v11 root dirs present (21 entries); logical fstab rows match super; init NOP; root rc files; 89 vendor rc commands supported; 15 property refusals non-fatal; AVB fstab mismatch not used; APEX order; hwservicemanager path present; v10 build record does not neutralise `/system/etc/init/*.rc` (`docs/REBASE-BUILD.md` §2–3) | first stage reaches Android 17 init, APEX and zygote; rc/props do not stop boot; display chain uses SurfaceFlinger + Samsung HIDL composer 2.3 independently of the vivo display services | ColorOS vendor rc re-extraction; vivo-specific init behavior; runtime denials; `bpfloader`; actual behaviour of active `vspflinger`, `vspr` and `dcdiming` on the phone | None proven; **`vspflinger.rc` stays active in v10** and is an expected display risk |

## 9. Hard points and corrections

- **No static hard point is proven by the files for v11 on the documented
  install path** (v10 `super.img` + v11 boot-only zip + `Format Data`). The
  earlier v10 `/apex` hard point is fixed by v11 and was re-verified.
- Conditional stops, not proven on the documented path:
  1. **Blank `/data` without `Format Data`**: `/data` has no `formattable`
     flag, so it is not formatted automatically; the mount fails before
     `vold`/FBE and boot stops. This is the only deterministic stop found in
     the fstab.
  2. **`health` with neither HIDL nor AIDL `IHealth`**: if the vivo framework
     lacks the HIDL Java client (`android.hardware.health-V2.0-java`) and no
     AIDL health service answers, `BatteryService` throws and `system_server`
     loops (`docs/BOOT-DIAG.md` §17.3). No repository file measures that jar.
     Minimal fix prepared: `hw/health/health_fix.py` with vendor rc/VINTF
     templates and `--health-jar` (§12.1); the vendor HIDL service already
     exists in the ColorOS vendor image.
  3. **Device `secilc` failure or policy refusal**: host compile succeeds and
     the kernel range accepts 30, but the vivo `secilc` was not run and the
     vivo `init` binary was not disassembled.
  4. **Bootloader refusal of the recomputed `id`**: no file shows the
     bootloader validates `id`; v9 passed with a stale id. This is unlikely
     but not observed for v11.
  5. **Active vivo display services in the v10 system tree**: the v10 build
     record does not cut `/system/etc/init/*.rc`; `vspflinger` starts at boot
     without a property gate and is expected to interfere with the Samsung
     display stack, while `vspr` is property-gated and `dcdiming` waits on
     SurfaceFlinger (`docs/VIVO-SERVICES.md` §3–4). This is a runtime risk,
     not a deterministic init stop; the reversible cut is prepared in §12.2.
- Documentation inconsistencies found during the pass (not blockers):
  `docs/BOOT-PATH.md` R5 still describes `-c 33` as the option in `init`
  (host test choice); the README/credits say "factory vendor" while v10 uses
  the rebuilt ColorOS vendor `c9b92277...`; the host rows B/F include
  `system_ext_sepolicy.cil`, while the v10 minimal `system_ext` has none (the
  actual path is row D + the 60 permissive statements); and the repository has
  no record of a v10/v11 flash, only the v9 pstore trace.

## 10. Revised probability

**Full boot of v10 + `OriginOS7-boot-fix-v11.zip` on `x1s`: 10–20 %.**

This replaces the 15–25 % of the five-point review. No deterministic static
stop is proven: the `/apex` stop is fixed in v11, the host policy compile and
vendor closure pass, and the HAL families have an accepted path. The range
is lowered because the 2026-12-17 follow-up (§12) shows the v10 build record
never ran `neutralize-boot-services.sh`: the vivo `/system/etc/init` set is
still active, including the ungated second display flinger `vspflinger` and
`dcdiming`; the health HAL path also remains conditional. The upper bound
stays low because no runtime step is observed: device `secilc` compile and
policy load, `/data` FBE/keymaster/keystore2, HAL registration (especially
`health`), framework compatibility, the bootloader accepting the recomputed
`id`, and the actual effect of the active vivo services remain phone-only
facts. The fixes for both follow-up points are prepared but not applied to
the boot-only v11 zip.

## 11. What a phone must still settle

- Acceptance of the v11 `id` and the absence of the red fastboot screen.
- Device `secilc` exit status and policy load in kmsg.
- `/data` mount after `Format Data` and keymaster/keystore2 answers.
- Presence of `android.hardware.health-V2.0-java` and registration of
  `android.hardware.health@2.1::IHealth/default` (or an AIDL service).
- Registration and start of the composer, audio, camera, sensors, Wi-Fi and
  RIL services; then `surfaceflinger`, `zygote`, `system_server` and
  `sys.boot_completed=1`.
- Whether `/system/framework` has `android.hardware.health-V2.0-java.jar` and
  whether `services.jar` names `HealthServiceWrapperHidl`; then `lshal | grep
  health` and `getprop init.svc.vendor.health`.
- Actual behaviour of the active vivo display services (`vspflinger`, `vspr`,
  `dcdiming`) on the Samsung display stack (`lshal`, `logcat`, `init.svc.*`).

## 12. Follow-up 2026-12-17: `health` and vivo display services

Static only: no phone, no flash, no image rebuilt. The 5.8 GiB images and the
vivo jars are not on the project disk, so the new checks were not run on the
v10 tree this pass; they run on the next extracted tree or through
`tools/device/read-images.sh` on the phone image.

### 12.1 `health`: real condition, not proven; minimal fix prepared

What the files prove:

- Android 17 `BatteryService.onStart()` calls `HealthServiceWrapper.create`.
  It tries AIDL `IHealth` first, then HIDL
  `android.hardware.health.V2_0.IHealth.getService("default", true)` through
  `HealthServiceWrapperHidl`. Only when neither answers does it throw and
  `system_server` restart in a loop (`docs/BOOT-DIAG.md` §17.3, §17.6). A
  working HIDL 2.x service is sufficient; an AIDL service is not required.
- Vendor side: the ColorOS 16.0.5 `vendor` image has
  `bin/hw/android.hardware.health@2.1-service-samsung` with resolved closure
  (`reports/hidl-closure.md` §1, `docs/REBASE-BUILD.md` §3.3). The Android 11
  factory vendor declares `android.hardware.health` HIDL 2.0 and the
  `@2.1::IHealth/default` fragment, and has the 194-byte unit
  `android.hardware.health@2.1-service-samsung.rc` (`docs/VENDOR-LEVEL.md`
  §2–3, `docs/VENDOR-INIT.md` line 64; run check name `init.svc.vendor.health`
  in `docs/FIRST-BOOT-CHECK.md` #12). The ColorOS vendor's own rc and manifest
  text were not re-extracted into the repository; only its binary and closure
  are recorded.
- System side: no repository file measures whether the vivo framework has
  `/system/framework/android.hardware.health-V2.0-java.jar` or whether its
  `services.jar` names `HealthServiceWrapperHidl`. The earlier
  `docs/VENDOR-GAPS.md` §10.1 row only reflects a matrix without a HIDL health
  client; it does not measure the jar. `tools/device/read-images.sh` already
  prints this jar, the vendor binary and the rc when run on an image.

What is not proved: that the jar is absent (the loop condition), that the
ColorOS vendor unit starts on this kernel, and whether the vivo framework
uses an AIDL health service instead. **Verdict: conditional risk, real if
and only if neither HIDL nor AIDL `IHealth` answers; fix ready, not applied.**

Minimal fix prepared:

- `hw/health/health_fix.py` (`--check` / `--apply` / `--revert`) on the next
  build tree, with `hw/health/templates/`:
  - vendor unit `vendor/etc/init/android.hardware.health@2.1-service-samsung.rc`
    (`service vendor.health /vendor/bin/hw/android.hardware.health@2.1-service-samsung`,
    `class hal`, `user system`, `group system`), and VINTF fragment
    `vendor/etc/vintf/manifest/android.hardware.health@2.1-samsung.xml` (HIDL
    2.0/2.1, `@2.1::IHealth/default`); both are `vendor.img` files and are
    copied only when the vendor binary is present and the entry is missing;
  - system client `system/framework/android.hardware.health-V2.0-java.jar`
    from `--health-jar`, verified to contain the V2_0 or V2_1 `IHealth` class
    in `classes*.dex`; a `system.img` file. The intended source is the Samsung
    `G981BXXSNHYB1` system image or an AOSP 17 prebuilt; its presence there
    was not measured here.
- If `services.jar` does not name `HealthServiceWrapperHidl`, the tool prints
  a note; then adding the jar is not enough and the alternative is the AIDL
  `android.hardware.health-service.example` in `system_ext`
  (`docs/BOOT-DIAG.md` §17.4), whose binary is not in the repository.
- The tool was tested on a synthetic tree (vendor binary present, rc/VINTF/jar
  absent; apply then revert), not on the vivo jars.

### 12.2 `vspflinger` / `vsp_service`: what they are, effect, and cut

| Service (rc) | Role | Start condition | If it does not start |
|---|---|---|---|
| `vspflinger` (`vspflinger.rc`) | Second vivo display flinger; Samsung `surfaceflinger` + HIDL composer already drive the S20 panel | class `main`, **no property gate**; active in the v10 source tree | The standard display chain is unaffected: panel/DDIC → `hwcomposer.exynos990` → composer HIDL 2.3 → `SurfaceFlinger` (vivo) → `DisplayManager` (`docs/DISPLAY.md` §1, `docs/AFFICHAGE-HIDL.md`: AOSP 17 accepts HIDL composer 2.2–2.4; no `composer3` is declared). If present, `docs/VIVO-SERVICES.md` §4 expects a black screen or flicker |
| `vsp_service` (`vspr.rc`) | vivo VSP render engine, no vivo pipeline on Samsung | class `main`, `persist.vivo.vspservice=1` only | Expected failure with logs, not a display dependency; the property is not found in measured props (`docs/VIVO-BOOT-MIN.md` §7) |

The vivo framework calls some vivo display HALs (`IVivoDispColorAdapter` is
listed from `services.jar` strings, `docs/VIVO-SERVICES.md` §4), but no file
shows that `vspflinger` or `vsp_service` implements them. A missing
`getService` logs and continues; only `addService` of an undeclared name is
fatal for `servicemanager` (`docs/VIVO-BOOT-MIN.md` §3), and the four
measured undeclared AIDL services are `aisealhostservice`, `customcenter`,
`hidservice` and `virtual_camera`, not `vspflinger`. **Verdict: conditional
runtime risk, but the active state in v10 makes it concrete; display can work
without them, and the cut is ready.**

Build state: `docs/REBASE-BUILD.md` §2 cuts exactly 92 bloat paths (apps,
media, fonts) and §3–4 applies libraries, permissive policy and branding; no
step runs `hw/vivo/neutralize-boot-services.sh` or removes
`/system/etc/init/*.rc`. The old `reports/stage-1.log` lines 22–23 are an
earlier CI run, not the v10 recipe; the reference port (`docs/REFERENCE-IMAGE.md`
§5) already lacks `vspflinger.rc` and keeps `vspr.rc` gated. Therefore the
v10 `system` tree carries both `.rc` active, and the rest of
`hw/vivo/targets/services-off.tsv` (including `dcdiming`, which waits for
`surfaceflinger` and restarts on its changes) also remains active unless the
tree was changed outside the documented recipe.

Minimal cut prepared for the next `system`/`super` rebuild (not possible from
the boot-only v11 zip):

```sh
bash hw/vivo/display-services-off.sh --tree work/rebuild/system --check
bash hw/vivo/display-services-off.sh --tree work/rebuild/system --apply
# exact rollback: --revert
```

It renames only `vspflinger.rc` and `vspr.rc` to `.rc.off` in
`system/etc/init` (init ignores `.off`, reversible, absent file tolerated for
ports that already removed it) and refuses a non-vivo tree. `vspr` would also
stay off through the absent `persist.vivo.vspservice=1`; `vspflinger` has no
property gate, so renaming its rc is the only simple disable. For a complete
cut, the existing `bash hw/vivo/neutralize-boot-services.sh --tree <tree>
--apply` applies the 22-row list; the two-service script is the minimal
display-specific fix. Both scripts were tested on a synthetic vivo-marked
tree only.

### 12.3 Files prepared in this pass

| File | Use |
|---|---|
| `hw/health/health_fix.py` | check/apply/revert health vendor rc/VINTF and system HIDL jar; test on next tree |
| `hw/health/templates/vendor/etc/init/android.hardware.health@2.1-service-samsung.rc` | minimal HIDL health unit |
| `hw/health/templates/vendor/etc/vintf/manifest/android.hardware.health@2.1-samsung.xml` | minimal HIDL 2.0/2.1 VINTF declaration |
| `hw/health/README.md` | evidence, limits and exact commands |
| `hw/vivo/display-services-off.sh` | check/apply/revert the two display `.rc` files |
