# Project handoff: OriginOS 7 for the Samsung Galaxy S20 (x1s)

Updated 2026-12-17 against `main` at `5a77fd59146fc0b9cf8583c85e74b70c374f1f35`. This page replaces the 2026-12-12 handoff. It is written for the local AI agent on Matt's PC and for any operator who continues the project. Each fact names a repository source. No file in this repository proves that the ROM boots on a phone.

## 0. Short brief for the PC agent

- **Published full ROM: v10.** `OriginOS7-S20.zip`, 5,815,333,069 bytes (5.42 GiB), SHA-256 `5c5a87a3ca8431f9f1435e6a07fc7cafe361c4a3be690dd72a78047fa712825a`, MD5 `f6ffdc1bc3302923033fde9227460d44`. GoFile: <https://gofile.io/d/HnabzqPZ>. Release/tag: `v10`. Sources: [DOWNLOAD.md](DOWNLOAD.md) §0b, [ZIP.txt](ZIP.txt), [STATE.md](STATE.md) §3.
- **Published boot-only fix: v11.** `OriginOS7-boot-fix-v11.zip`, 20,607,113 bytes, SHA-256 `1922d68d3d794f06f74f067b0faaf61b47da757cc5cfb7905e7c2f70f5fdc68e`, MD5 `87b741c7c80cba68d8c727912bc621b4`. GoFile: <https://gofile.io/d/xgtdXPhq>. Release/tag: `boot-fix-v11`. Its `boot.img` is 44,883,968 bytes, SHA-256 `8174b3d539e877defeb94b1dca3b8ca67012abe938bd8f05ac7df3d02647a591` (also <https://gofile.io/d/LVHHd241>). It applies over v10 in TWRP and writes `boot` only. Sources: [DOWNLOAD.md](DOWNLOAD.md) §0b-bis, [BOOT-REVIEW-v11.md](../reports/BOOT-REVIEW-v11.md) §2, §4.
- **No full v11 ROM zip exists.** The full v11 rebuild was not done in the cloud: [STATE.md](STATE.md) §3.1 requires about 45 GiB free (peak about 42.5 GB for `ci/build12.sh`); the cloud disk had about 3.2 GiB free on `/workspace` and 583 MiB on `/` ([VERIFY-v10.md](../reports/VERIFY-v10.md) §3; [BOOT-REVIEW-v11.md](../reports/BOOT-REVIEW-v11.md) §5). The full rebuild is the first task on Matt's PC (section 5).
- **Boot probability: 10–20 % full boot** for v10 + boot-fix v11, from static review only. No deterministic static stop is proven on the documented `Format Data` path, but no runtime step has been observed. Never state that it boots or that a function works without device evidence. Sources: [BOOT-REVIEW-v11.md](../reports/BOOT-REVIEW-v11.md) §10, §11.
- **v9 panic and v11 fix.** v9 panicked at the first-stage root switch: `SwitchRoot` tried `MS_MOVE` on `/dev` and got `ENOENT`, because the v9 EROFS root came from the inner tree and had no `/dev` target. v10 replaced `bl SwitchRoot` with a NOP so the Android 11 first-stage init stays on the ramdisk root and executes `/system/bin/init selinux_setup`; it did not change `super.img` (same bytes as v9). v10 still had a static AOSP 17 blocker: its ramdisk root lacks `/apex`, `/bootstrap-apex`, `/linkerconfig` and `/tmp`, which `MountExtraFilesystems()` and early-init `init.rc` mount as tmpfs with fatal checks. v11 adds those four root directories and changes nothing else in the ramdisk, kernel or DTB except the header `id`. Section 3.
- **Unproven gates.** Bootloader acceptance of the recomputed header `id`; device `secilc` compile and policy load; `/data` FBE/keymaster/keystore2; `health` HIDL jar/service (otherwise `system_server` loops); the 22 active vivo services in v10 (notably ungated `vspflinger`, plus `vspr` and `dcdiming`); HAL/VINTF/VNDK and framework compatibility. Fixes for the two conditional stops are prepared in the repository but are **not** in v10 and **not** in the boot-only v11 zip. Section 4.
- **Phone (owner report, 2026-12-17; not recorded in repository files).** The S20 `SM-G981B` is currently in TWRP, `boot` has been restored to stock, `super` contains v10, and `/data` was formatted on 2026-12-16. **Do not flash anything without Matt's explicit agreement.** `Format Data` is required before the boot test; the v11 installer backs up the current `boot` before writing; on failure collect pstore/dmesg/logcat and check the gates in section 6.
- **Rules.** Section 1. No secrets or keys in the repository. Documentation in English. Every code fix must finish in a ROM zip; a boot-only zip cannot carry `system`/`vendor` fixes.

## 1. Goal, repository, rules

**Goal.** Port OriginOS 7 (vivo X500 `PD2609`, Android 17, source build `17.0.14.9.W10.V000L1`) to the Samsung Galaxy S20 `x1s` (Exynos 990, `SM-G980F` / `SM-G981B`). The build uses the ColorOS 16.0.5 `x1s` hardware base and firmware `G981BXXHYB1` (CSC `BOG`). Sources: [REBASE-BUILD.md](REBASE-BUILD.md) §1, [DOWNLOAD.md](DOWNLOAD.md) §0c.

- Repository: <https://github.com/camzzz67/originos7-s20>
- Supported models: SM-G980F and SM-G981B only; the installer refuses all other models.
- Branding: `Origin OS 7 for S20 by camzzz | TikTok: flobrg59`; `ro.product.model=S20`.
- Release format: one zip, flashed in TWRP. A zip larger than 2 GiB is on GoFile, not attached to GitHub releases ([DOWNLOAD.md](DOWNLOAD.md) §1).

**Rules.**

1. Never claim that the ROM boots, or that a function works, without evidence from a real S20. No boot is recorded in the repository. Fill [TESTING.md](TESTING.md) only after a boot that reaches the home screen, and only for functions you actually saw work. Root [TESTING.md](../TESTING.md) gives the phone procedure.
2. Every code fix must finish in a ROM zip. A boot-only zip can carry only `boot`. The v11 health and vivo-service fixes live in `system`/`vendor` and therefore require a full v11 rebuild and zip.
3. Do not invent a result, a measurement or a hash. Do not copy stale numbers from old docs; use the measured values in `reports/`, `docs/ZIP.txt` and the published artifacts.
4. Do not flash anything on the phone without Matt's explicit agreement. Do not flash v6–v9 or `boot-fix-v9`. Keep v10 and `boot-fix-v11` releases and tags unchanged.
5. Documentation is in English.
6. No secret or key in the repository: no token, password, signing key, private key or GoFile credential. Do not commit local credential files.
7. Keep the SELinux `file_contexts` path prefixes (`/system/`, `/product/`, `/system_ext/`). Check labels by mounting the image, not with `fsck.erofs --extract`, which drops xattrs ([REBASE-BUILD-RECIPE.md](REBASE-BUILD-RECIPE.md) §4.1).
8. Run one build at a time; `reports/last-run.md` is shared.
9. Keep one ROM zip for the owner; do not split it.

## 2. Published state (2026-12-17)

### 2.1 Full ROM: v10

| Field | Value |
|---|---|
| File | `OriginOS7-S20.zip` |
| Version | v10; `FLASH-INFO.txt` has `FORMAT=1` and `VERSION=v10` |
| Size | 5,815,333,069 bytes (5.42 GiB) |
| SHA-256 | `5c5a87a3ca8431f9f1435e6a07fc7cafe361c4a3be690dd72a78047fa712825a` |
| MD5 | `f6ffdc1bc3302923033fde9227460d44` |
| GoFile | <https://gofile.io/d/HnabzqPZ> |
| Release/tag | `v10` (<https://github.com/camzzz67/originos7-s20/releases/tag/v10>) |
| `boot.img` inside | 44,883,968 bytes; SHA-256 `89fbedd6959af25f6e2fd2eaeeccac913ccda44eaf50163420fe117bd4ef202a` (v10 boot, not the v11 fix) |
| `super.img` inside | 9,437,184,000 bytes; SHA-256 `c56e22a08fd8a11167aeffc6d6c286bc874ab97faf85ba924b9dcb5eb76dbd8d` (same bytes as v9, liblp table lists five logical partitions) |
| `dtbo.img` inside | 1,115,448 bytes; SHA-256 `7200573f6001679357dce0c96c23714826f84f354ef5f4cd00704db50eebceea` |

- Sources: [DOWNLOAD.md](DOWNLOAD.md) §0b–§0d, [ZIP.txt](ZIP.txt), [STATE.md](STATE.md) §3, [RELEASE_NOTES.md](../releases/RELEASE_NOTES.md), [FLASH-PLAN.md](FLASH-PLAN.md) §1.
- The v10 zip has 13 entries. Its installer writes `super.img` in one piece, then `boot`, then `dtbo`. It does not write `vbmeta`, `metadata`, `userdata`, `bootloader`, `recovery`, `modem`, `misc`, `persist`, `EFS` or `param` ([DOWNLOAD.md](DOWNLOAD.md) §0d; [FLASH-PLAN.md](FLASH-PLAN.md) §3.2). `super.img` carries the five logical partitions `system`, `system_ext`, `product`, `vendor`, `odm` inside its own liblp table ([DOWNLOAD.md](DOWNLOAD.md) §0c).
- v10 is the only full ROM to use. v9 has the old 32-bit size checks (false refusal codes 13/47) and the old boot that panics (section 3); v10 carries the corrected scripts and the v10 boot.
- v10 was published on 2026-12-16. The ROM zip is on GoFile; the GitHub release carries the fields, not the 5.8 GiB file ([DOWNLOAD.md](DOWNLOAD.md) §0, §0b).

### 2.2 Boot-only fix: v11

| Field | Value |
|---|---|
| Zip | `OriginOS7-boot-fix-v11.zip`, 20,607,113 bytes |
| SHA-256 (zip) | `1922d68d3d794f06f74f067b0faaf61b47da757cc5cfb7905e7c2f70f5fdc68e` |
| MD5 (zip) | `87b741c7c80cba68d8c727912bc621b4` |
| GoFile (zip) | <https://gofile.io/d/xgtdXPhq> |
| Release/tag | `boot-fix-v11` (<https://github.com/camzzz67/originos7-s20/releases/tag/boot-fix-v11>) |
| `boot.img` | 44,883,968 bytes; SHA-256 `8174b3d539e877defeb94b1dca3b8ca67012abe938bd8f05ac7df3d02647a591` |
| Header `id` | `965d7a5d3a7bac668ba60f9dc5d579199206b710` |
| GoFile (`boot.img` alone) | <https://gofile.io/d/LVHHd241> (MD5 `a3e5f2f866ebccce8f8def54cd6e73db`) |

- Sources: [DOWNLOAD.md](DOWNLOAD.md) §0b-bis, [STATE.md](STATE.md) §3, [ZIP.txt](ZIP.txt), [BOOT-REVIEW-v11.md](../reports/BOOT-REVIEW-v11.md) §2, §4.
- It is **boot-only**: 10 zip entries (`boot.img`, `boot.sha256`, `images.sha256`, `FLASH-INFO.txt`, four directories, `updater-script`, `update-binary`); no `super.img`, no `dtbo.img`, no SELinux policy ([BOOT-REVIEW-v11.md](../reports/BOOT-REVIEW-v11.md) §4, §7).
- It **applies over v10 in TWRP**: the installer checks model `SM-G980F`/`SM-G981B`, device `x1s` and the `boot.img` SHA-256; backs up the current `boot` to `/sdcard/OriginOS7-backup/boot-before-bootfix.img`; writes `boot` only; reads it back and compares the hash ([DOWNLOAD.md](DOWNLOAD.md) §0b-bis; `hw/boot/zip/update-binary`).
- It is not a full ROM zip. No full v11 zip exists yet ([STATE.md](STATE.md) §3.1).

### 2.3 Verification status, missing docs and artifacts

- **v10 streaming pass (2026-12-17):** 53 streaming checks passed, exit code `3`, `VERDICT: PARTIAL`. The pass matched the archive size, SHA-256 and MD5, all 13 entries (CRC-32 and decompressed SHA-256), `super.img` (9,437,184,000 bytes, liblp table, extents, last non-zero byte), `boot.img`, `dtbo.img`, `images.sha256`, `FLASH-INFO.txt` and the installer scripts. The EROFS trees, `check_content`, `check_libraries` and `check_properties` were skipped and remain unverified without `fsck.erofs` and local extraction ([STATE.md](STATE.md) §3; [VERIFY-v10.md](../reports/VERIFY-v10.md) §6; [DOWNLOAD.md](DOWNLOAD.md) §5).
- **v11 boot-only static checks:** `check_boot` PASS, `check-boot-fstab.py` PASS, `check-sizes.sh` 58 passed / 0 failed (run without the full ROM zip), `check-route.sh` OK; no phone was used ([BOOT-REVIEW-v11.md](../reports/BOOT-REVIEW-v11.md) §4).
- **No boot on a phone:** [TESTING.md](TESTING.md) has no result filled; root [TESTING.md](../TESTING.md) says no zip has booted on a phone. Every runtime statement remains unknown.
- **`docs/VBMETA-CHECK.md` is not present** in `main` at `5a77fd5`. The vbmeta/AVB facts are in [BOOT-REVIEW-v11.md](../reports/BOOT-REVIEW-v11.md) §7.1, §7.5 and [BOOT-DIAG.md](BOOT-DIAG.md) §5: the v10/v11 boot images have no AVB footer; the ROM zip does not write `vbmeta`; the bootloader must be unlocked with the ArtisanROM `vbmeta` (verification disabled), as required in [README.md](../README.md). For an AVB refusal or a total black screen, reflash `vbmeta` from the ArtisanROM pack (see [odin/README.md](../odin/README.md) and [BOOT-DIAG.md](BOOT-DIAG.md) §5); do not relock the bootloader.
- **Handoff archive:** `handoff/OriginOS7-S20-handoff.zip` is a 2026-12-12 snapshot built by [`.github/workflows/handoff.yml`](../.github/workflows/handoff.yml). Dispatch **Actions > Build handoff pack** to regenerate it from `main` (it packs the repository without `handoff/` and copies `handoff/GET-THE-ROM.txt` to the root). The current handoff text is this file and [handoff/HANDOFF.md](../handoff/HANDOFF.md).

## 3. Boot history: v9 panic and v11 fix

### 3.1 Why v9 panicked

The v9 phone pstore trace ([FLASH-PLAN.md](FLASH-PLAN.md) §7):

```text
init: [libfs_mgr]__mount(source=/dev/block/dm-0,target=/system,type=erofs)=0: Success
init: Swapping root to '/system'
init: Unable to move mount at '/dev': No such file or directory
[init] trap before init(1) group exit, exit_code: 32512
Kernel panic - not syncing: Attempted to kill init task group! exitcode=0x00007f00
```

- The v9 `boot.img` (`d33f057d...`) carries the Android 11 first-stage `init` (sha256 `cbc52ccc...`, API 30). It mounts the EROFS `system` at `/system`, then `TrySwitchSystemAsRoot()` calls `SwitchRoot("/system")`. `FirstStageMain()` had mounted tmpfs on `/dev`. `SwitchRoot` walks `/proc/mounts`, tries `mkdir("/system" + path, 0755)` for each mount point; the `mkdir` fails on the read-only EROFS image and its error is ignored; `mount(path, new_path, NULL, MS_MOVE, NULL)` then fails with `ENOENT` on `/dev` ([FLASH-PLAN.md](FLASH-PLAN.md) §7.1; [BOOT-REVIEW-v10.md](../reports/BOOT-REVIEW-v10.md) §3).
- Root cause in the build: v9 packed the inner `system/system` tree as the EROFS root instead of the outer system-as-root tree. The inner root has no `dev`, `proc`, `sys`, `mnt`, `metadata`, `misc` or `system` directory; after `chroot`, `/system/bin/init` would not resolve either ([FLASH-PLAN.md](FLASH-PLAN.md) §7.1). The v10 fix does not rebuild that EROFS root; it bypasses the root switch (section 3.2), and v10 `super.img` has the same SHA-256 as v9 ([DOWNLOAD.md](DOWNLOAD.md) §0b).
- v9 also had a separate installer bug: 32-bit shell comparisons for sizes above 2 GiB falsely refused with code 13 or 47 before any write; v10 fixes the scripts ([FLASH-PLAN.md](FLASH-PLAN.md) §6.1).

### 3.2 What v10 fixed (retained in v11)

- The v10 `boot.img` (`89fbedd6...`, 44,883,968 bytes) replaces `bl SwitchRoot` at `init` offset `0x63888` with a NOP, adds the root rc files, `prop.default` `ro.sf.lcd_density=600`, logical fstab rows and the rebuilt header `id` `ae77aa00...`. The first-stage `init` continues with the ramdisk root and runs `/system/bin/init selinux_setup`; `/dev` stays the tmpfs mounted by `FirstStageMain()`, so the v9 `ENOENT` panic cannot occur ([FLASH-PLAN.md](FLASH-PLAN.md) §7.2–7.3; [BOOT-REVIEW-v10.md](../reports/BOOT-REVIEW-v10.md) §4.1–4.2).
- v10 still had a static blocker: its ramdisk root has no `/apex`, `/bootstrap-apex`, `/linkerconfig` or `/tmp`. AOSP 17 second-stage `init` calls `MountExtraFilesystems()`, which mounts tmpfs on `/apex`, `/bootstrap-apex` (when `NeedsTwoMountNamespaces()` is true) and `/linkerconfig` with `CHECKCALL` (`PLOG(FATAL)`); early-init `init.rc` mounts tmpfs on `/tmp` before `apexd-bootstrap`. `mount()` returns `ENOENT` when the target directory is absent, so `init` dies before `apexd` and `zygote`. The v10 static review gave 0–2 % full boot ([STATE.md](STATE.md) §3; [BOOT-REVIEW-v10.md](../reports/BOOT-REVIEW-v10.md) §5, §7; [DOWNLOAD.md](DOWNLOAD.md) §0b-bis).

### 3.3 What v11 fixes

- The v11 `boot.img` adds the four root directories (`/apex`, `/bootstrap-apex`, `/linkerconfig`, `/tmp`; mode 0755, root owner) to the v10 ramdisk. All 17 v10 cpio entries are byte-identical; the kernel, DTB, second and recovery_dtbo sections are identical; the header page differs only in `ramdisk_size` and the recomputed `id` `965d7a5d...`. Ramdisk: 21 entries, 714,997 bytes gzipped (v10: 17 entries, 714,934 bytes). The image size is unchanged at 44,883,968 bytes because the 63 extra bytes fit in section padding ([BOOT-REVIEW-v11.md](../reports/BOOT-REVIEW-v11.md) §1–4).
- SELinux policy version: AOSP 17 `init` uses `SEPOLICY_VERSION=30`, and the v11 kernel accepts policy versions 15–31 (bytes at kernel offset `0x4a53ec`; [BOOT-REVIEW-v11.md](../reports/BOOT-REVIEW-v11.md) §1, §7.2).
- **Honest estimate: 10–20 % full boot** for v10 + boot-fix v11, static only ([BOOT-REVIEW-v11.md](../reports/BOOT-REVIEW-v11.md) §10). No deterministic static stop is proven on the documented `Format Data` path, but no runtime step has been observed. Do not turn this estimate into a claim.

## 4. Open risks and unproven points

No static hard point is proven by the files for v11 on the documented path (v10 `super.img` + v11 boot-only zip + `Format Data`). The only deterministic stop found in the fstab is a blank or foreign `/data` without `Format Data` (section 6). The following points are conditional or unproven; none is proven to work and none is proven to fail at runtime ([BOOT-REVIEW-v11.md](../reports/BOOT-REVIEW-v11.md) §7–§12; [STATE.md](STATE.md) §3).

| Point | What the files show | Still unproven / condition |
|---|---|---|
| Bootloader accepts v11 header `id` | Header v2, page 2048, header_size 1660, sections and size 44,883,968; recomputed `id` matches mkbootimg SHA-1; no AVB footer; v9 pstore shows kernel and first-stage init ran with a stale id; ArtisanROM DTB alignment boots | No v10/v11 flash recorded in the repository; bootloader's treatment of a recomputed `id`; red fastboot screen. Acceptance is probable, not observed. |
| Device `secilc` compile and policy load | v11 zip has no policy and no `secilc`; `/system/bin/secilc` (403,848 B) is in the vivo system; v10 `super.img` has CIL/mapping and 60 vendor permissive statements; kernel accepts versions 15–31; AOSP 17 uses `SEPOLICY_VERSION=30`; host compile rows B/D/F exit 0; platform domains stay enforcing; genfs conflict only with an absent `genfs_labels_version.txt` | Vivo `init` constant not disassembled; device compile exit status and policy load; combined row D + 60 permissive statements not recorded; runtime `avc: denied`. |
| `/data` FBE, keymaster, keystore2 | `/data` row: f2fs, `latemount`, no `formattable`/`fileencryption`; `/metadata` ext4 `formattable`; zips do not write `userdata`; ColorOS/Samsung vendor declares keymaster HIDL 4.0 and gatekeeper 1.0; keystore2 uses `km_compat`; closures fixed | Filesystem type that TWRP `Format Data` creates; actual FBE state; runtime keymaster/keystore2 answers; `vold` loop if they fail. Blank or foreign `/data` without `Format Data` is a deterministic mount stop. |
| `health` HIDL/jar | Android 17 `BatteryService` tries AIDL `IHealth` first, then HIDL `HealthServiceWrapperHidl`; if neither answers, `system_server` restarts in a loop. ColorOS vendor has `bin/hw/android.hardware.health@2.1-service-samsung` with resolved closure; Android 11 factory vendor declares HIDL 2.0/2.1 and `@2.1::IHealth/default` | Vivo `/system/framework/android.hardware.health-V2.0-java.jar` and `*health*.jar` presence; whether `services.jar` names `HealthServiceWrapperHidl`; ColorOS vendor rc/manifest text; that the service starts and registers. Fix prepared in `hw/health/health_fix.py` + templates; `--apply --health-jar <jar>` writes the vendor rc/VINTF fragment and installs the HIDL jar. The jar source (Samsung `G981BXXSNHYB1` system or AOSP 17 prebuilt) is not measured. If `services.jar` lacks `HealthServiceWrapperHidl`, the jar is not enough; the documented alternative is an AIDL health service in `system_ext` ([BOOT-DIAG.md](BOOT-DIAG.md) §17.4; its binary is not in this repository). Not applied to v10 or boot-only v11. |
| 22 active vivo services | The v10 build record never ran `neutralize-boot-services.sh`; all 22 rows of `hw/vivo/targets/services-off.tsv` stay active in `/system/etc/init`. This includes `vspflinger.rc` (second vivo display flinger; class `main`, no property gate; expected black screen or flicker; the standard SurfaceFlinger + Samsung HIDL composer 2.3 chain does not need it), `vspr.rc` (`vsp_service`; gated by `persist.vivo.vspservice=1`; no measured property sets it) and `dcdiming.rc` (waits for SurfaceFlinger, restarts on changes) | Actual effect of these services on the Samsung display stack. Fix prepared: `bash hw/vivo/neutralize-boot-services.sh --tree <tree> --check|--apply|--revert` renames the 22 `.rc` files to `.rc.off`; a minimal display-only cut is `bash hw/vivo/display-services-off.sh --tree <tree> --apply` (only `vspflinger.rc` and `vspr.rc`). Not applied to v10 or boot-only v11. |
| HAL / VINTF / VNDK / framework | v10 vendor: ColorOS 16.0.5 rebuilt vendor, manifest 48 entries (46 HIDL, 2 AIDL) + 35 fragments (44 entries), target-level 4; vivo system ships matrices 7/8/202404/202504/202604; `init` does not link libvintf; `checkvintf` is not a boot gate; VNDK 30 APEX present; 48 HIDL/AIDL libraries staged; 24/24 vendor executables resolve NEEDED; `hwservicemanager` present | Runtime HAL registration and linking, libc symbol availability; composer/SurfaceFlinger, audio, camera, sensors, Wi-Fi and RIL; framework compatibility; expected failure of a hand-run `checkvintf`. `health` can loop `system_server`; a missing radio HAL logs and costs calls/data, not boot ([BOOT-DIAG.md](BOOT-DIAG.md) §17.5). |
| Other early stops | v11 root has all directories used before `apexd`/`zygote` (21 cpio entries); logical fstab rows match the v10 super table; init NOP; root rc files; 89 vendor rc commands supported; property refusals non-fatal; AVB fstab mismatch not used on the documented path | ColorOS vendor rc re-extraction (measurements were on the factory vendor); vivo-specific init behavior; runtime denials; `bpfloader`; actual behavior of active `vspflinger`, `vspr` and `dcdiming`; bootloader acceptance of the header `id`. |

## 5. Cloud limits and full v11 rebuild on Matt's PC

### 5.1 What was not done in the cloud, and why

- No phone and no flash were used. No image or zip was downloaded in this cloud task.
- The full v11 ROM zip was not rebuilt. The cloud disk had about 3.2 GiB free on `/workspace` and 583 MiB on `/` ([VERIFY-v10.md](../reports/VERIFY-v10.md); [BOOT-REVIEW-v11.md](../reports/BOOT-REVIEW-v11.md) §5). [STATE.md](STATE.md) §3.1 now asks for about **45 GiB free**: the peak during `ci/build12.sh` is about 42.5 GB (about 39.6 GiB), because the five images, `out/super.img`, the `out/pkg` staging copy (8.8 GiB), the zip (5.4 GiB) and the build tree (8.2 GiB) coexist. The exact step-by-step recipe, expected outputs, per-step disk and pitfalls are in [PC-REBUILD-v11.md](PC-REBUILD-v11.md).
- Size facts behind the limit: the v10 five logical partitions total 9,367,994,368 bytes (8.72 GiB; capacities in [DOWNLOAD.md](DOWNLOAD.md) §0c); `super.img` is 9,437,184,000 bytes (8.79 GiB); the v10 zip is 5,815,333,069 bytes (5.42 GiB). [REBASE-BUILD.md](REBASE-BUILD.md) §1.2 records that the 8.8 GB `work/rebuild/{system,vendor}` trees were removed after packing.
- The v10 streaming pass did not close the EROFS-content checks: `check_content`, `check_libraries` and `check_properties` and the EROFS trees remain skipped and unverified ([STATE.md](STATE.md) §3; [VERIFY-v10.md](../reports/VERIFY-v10.md) §6). No runtime proof exists at all.

### 5.2 Prerequisites to check on Matt's PC

- Repository on `main`, clean working tree (`git status`, `git log -1`).
- Disk: at least about 45 GiB free for the v11 build and audit ([STATE.md](STATE.md) §3.1; [PC-REBUILD-v11.md](PC-REBUILD-v11.md) §1.1); remove `out/pkg` after a successful zip to get about 8.8 GiB back. A build from raw source inputs needs more: [BUILD.md](BUILD.md) names 60 GB free and [BUILD-REPRODUCIBILITY.md](BUILD-REPRODUCIBILITY.md) about 40 GiB, plus the OTA inputs listed in [SOURCES.md](SOURCES.md).
- Tools: Linux/Ubuntu with `mkfs.erofs` 1.8.1 via `bash ci/erofs-pin.sh` (the script builds it from its pinned tarball if needed), `lpmake`/`lpdump`, `fsck.erofs`, `dump.erofs`, `brotli`, `payload-dumper-go`, `zip`, `unzip`, `python3`, `sha256sum`, `sudo` ([BUILD.md](BUILD.md), [STATE.md](STATE.md) §6).
- v10 build tree `<tree>` (the build root that holds `system/` and `vendor/`): not shipped in the repository. [REBASE-BUILD.md](REBASE-BUILD.md) §1.2 says the 8.8 GB `work/rebuild/{system,vendor}` trees were removed after packing. If Matt's PC has no v10 tree and `out/` images, recreate them first (from the published v10 zip or the recipe in [REBASE-BUILD-RECIPE.md](REBASE-BUILD-RECIPE.md)). Do not apply the two fixes to a non-v10 tree.
- Images in `out/`: at minimum `system.img`, `system_ext.img`, `product.img`, `vendor.img`, `odm.img`. The v10 `system_ext.img` can be reused; if it is absent, `ci/make-super.sh` rebuilds it from `work/vivo/root/system_ext` ([ci/make-super.sh](../ci/make-super.sh)). `ci/build12.sh` also needs `work/art/dtbo.img` with the v10 `dtbo` (1,115,448 bytes, SHA-256 `7200573f...`) ([ci/build12.sh](../ci/build12.sh); [DOWNLOAD.md](DOWNLOAD.md) §0c).
- v11 boot: `out/boot-v11.img`, 44,883,968 bytes, SHA-256 `8174b3d539e877defeb94b1dca3b8ca67012abe938bd8f05ac7df3d02647a591`. Get it from GoFile <https://gofile.io/d/LVHHd241>, or rebuild it from the v10 boot (`89fbedd6...`) with `python3 hw/boot/lib/ramdisk_root_dirs.py --boot <v10-boot.img> --out out/boot-v11.img --diff out/boot-v11-proof.txt` and confirm the SHA-256 ([BOOT-REVIEW-v11.md](../reports/BOOT-REVIEW-v11.md) §4). Do not pack the v10 boot.
- Health HIDL jar: obtain `/system/framework/android.hardware.health-V2.0-java.jar` from the intended source (Samsung `G981BXXSNHYB1` system image or AOSP 17 prebuilt; its presence in either is not measured in this repository; [hw/health/README.md](../hw/health/README.md)). Without it, `health_fix.py --apply` cannot install the client; use the documented AIDL alternative if `services.jar` lacks `HealthServiceWrapperHidl`.

### 5.3 Rebuild steps (from STATE §3.1, with script-verified notes)

Commands run from the repository root. `<tree>` is the v10 build root (holds `system/` and `vendor/`). `ci/build12.sh` takes the `FLASH-INFO.txt` version from `ROM_VERSION`, then `GITHUB_REF_NAME`, then `local`; set `ROM_VERSION=v11` locally so the zip records `VERSION=v11` ([ci/build12.sh](../ci/build12.sh) line 26).

1. **Pin EROFS 1.8.1.** Run `bash ci/erofs-pin.sh`. It requires `mkfs.erofs` 1.8.1 with `--file-contexts`, probes a real image and expects magic `e2e1f5e0` and `feature_incompat 00000000` (layout 1, readable by the 4.19 kernel). erofs-utils 1.9 is refused ([ci/erofs-pin.sh](../ci/erofs-pin.sh); [STATE.md](STATE.md) §3.1).
2. **Neutralise the 22 vivo services.**
   ```sh
   bash hw/vivo/neutralize-boot-services.sh --tree <tree> --check
   bash hw/vivo/neutralize-boot-services.sh --tree <tree> --apply
   # exact rollback: --revert
   ```
   The 22 rows of [hw/vivo/targets/services-off.tsv](../hw/vivo/targets/services-off.tsv) become `.rc.off` in `<tree>/system/etc/init`, including `vspflinger.rc`, `vspr.rc` and `dcdiming.rc`. The script's guard requires the vivo SDK 37 fingerprint. `--check` writes nothing and reports active/neutralised services. The display-only alternative `bash hw/vivo/display-services-off.sh --tree <tree> --apply` renames only `vspflinger.rc` and `vspr.rc`; the STATE plan uses the 22-service script ([BOOT-REVIEW-v11.md](../reports/BOOT-REVIEW-v11.md) §12.2; [STATE.md](STATE.md) §3.1).
3. **Health HAL fix.**
   ```sh
   python3 hw/health/health_fix.py --tree <tree> --check
   python3 hw/health/health_fix.py --tree <tree> --apply \
     --health-jar <path>/android.hardware.health-V2.0-java.jar
   # exact rollback: python3 hw/health/health_fix.py --tree <tree> --revert
   ```
   `--check` reports whether `/system/framework/*health*.jar` and the `services.jar` health references are present. `--apply` copies the vendor rc/VINTF template from `hw/health/templates/` into the vendor tree and the HIDL jar into `system/framework/`; it checks that the jar contains the `V2_0` or `V2_1` `IHealth` class, stops if the vendor binary is absent and never overwrites a file. If `services.jar` does not name `HealthServiceWrapperHidl`, the jar is not enough: the documented alternative is an AIDL health service in `system_ext` ([BOOT-DIAG.md](BOOT-DIAG.md) §17.4; its binary is not in this repository). Rebuild `vendor.img` and `system.img` after `--apply` ([STATE.md](STATE.md) §3.1; [hw/health/README.md](../hw/health/README.md); [BOOT-REVIEW-v11.md](../reports/BOOT-REVIEW-v11.md) §12.1).
4. **Repack the changed images.** Rebuild `system.img` and `vendor.img` (and any other partition changed by a fix) with the pinned EROFS 1.8.1 as root/sudo, using `-E legacy-compress`, the right `--mount-point` and `--file-contexts` for each partition. Exact commands (`-zlz4hc,12 -E legacy-compress -T 0 --all-root`, `--mount-point=/system|/vendor`, `--file-contexts=<tree>/system/etc/selinux/plat_file_contexts` or `<tree>/vendor/etc/selinux/vendor_file_contexts`) are in [PC-REBUILD-v11.md](PC-REBUILD-v11.md) §2 step 4 and [REBASE-BUILD.md](REBASE-BUILD.md) §3.6. Every rebuilt image must stay at layout 1 with `feature_incompat 0` (`e2e1f5e0` at offset 1024, `0` at offset 1104), or the 4.19 kernel refuses the mount. `ci/make-super.sh` recomputes each table size from the actual image rounded to 1 MiB; capacities in the v10 table are not fixed limits, but the five rounded images must fit the `group_basic` maximum (9,432,989,696 bytes = device less 4 MiB) and the 9,437,184,000-byte super partition. `ci/make-super.sh --dry-run` shows the sum and margin before writing ([PC-REBUILD-v11.md](PC-REBUILD-v11.md) §2 step 4–5).
5. **Build `super.img`.** Run `bash ci/make-super.sh --dry-run` then `bash ci/make-super.sh`. It builds `out/system_ext.img` when absent (from `work/vivo/root/system_ext`; v11 does not change `system_ext`, so keeping the v10 `out/system_ext.img` avoids the CI tree layout) and writes `out/super.img` with the five partitions in `group_basic`, image size 9,437,184,000 bytes; it fails if an image is missing or too big. It takes `lpmake` from `PATH` first, then `assets/lpmake`, then `ci/rehearse/bin/lpmake`: check that the printed `lpmake tool:` line is not `ci/rehearse/bin/lpmake` ([STATE.md](STATE.md) §3.1; [ci/make-super.sh](../ci/make-super.sh)).
6. **Pack the zip with the v11 boot.**
   ```sh
   ROM_VERSION=v11 KERNEL_BOOT=out/boot-v11.img bash ci/build12.sh
   ```
   `ROM_VERSION=v11` is required in the local build so `FLASH-INFO.txt` says `VERSION=v11`; without it the field is `local`. The script checks the five images, `work/art/dtbo.img`, the boot partition limit (61,865,984 bytes) and the liblp table, writes `out/OriginOS7-S20.zip`, and runs the EROFS guard against that boot image ([STATE.md](STATE.md) §3.1; [ci/build12.sh](../ci/build12.sh)).
7. **Fit check.** Run `bash ci/images-fit.sh`; it confirms that `out/super.img` fits the 9,437,184,000-byte `super` partition ([STATE.md](STATE.md) §3.1; [ci/images-fit.sh](../ci/images-fit.sh)).
8. **Audit and verification.**
   ```sh
   bash tools/audit/audit-zip.sh --deep out/OriginOS7-S20.zip
   sh tools/docs/check-sizes.sh out/OriginOS7-S20.zip
   # v11 vendor baseline for C13 (the tracked stock-images.conf is factory-only):
   printf 'vendor %s %s\nodm %s %s\n' \
     "$(stat -c%s out/vendor.img)" "$(sha256sum out/vendor.img | cut -d' ' -f1)" \
     "$(stat -c%s out/odm.img)" "$(sha256sum out/odm.img | cut -d' ' -f1)" \
     > work/v11-stock.conf
   bash tools/preflight/preflight.sh out/OriginOS7-S20.zip \
     --tree <tree> --stock work/v11-stock.conf
   # optional full release check (needs fsck.erofs and keeps >= 15 GiB free):
   # sh tools/audit/verify-release.sh out/OriginOS7-S20.zip --size <bytes> --sha256 <hex>
   ```
   Preflight C13 compares vendor/odm with factory images by default (`1c08aef3…` / `3036ebe2…`), but v10/v11 use the rebuilt ColorOS vendor (`c9b92277…` in v10, rebuilt again in v11); with the default conf C13 fails even on a correct v11 zip. Do not edit the tracked factory conf; regenerate `work/v11-stock.conf` after the v11 repack ([PC-REBUILD-v11.md](PC-REBUILD-v11.md) §2 step 8). Then verify the uploaded copy in streaming mode:
   ```sh
   bash tools/release/verify-zip.sh --streaming <GoFile link> \
     --announced-size <bytes> --announced-sha256 <hex> --announced-md5 <hex>
   # or: bash tools/audit/audit-zip.sh <url> --device S20 --streaming
   ```
   Until `docs/ZIP.txt` holds the v11 numbers, `verify-zip.sh --streaming` compares against the v10 docs values and refuses; pass the measured values with the `--announced-*` options or update the docs first ([tools/release/verify-zip.sh](../tools/release/verify-zip.sh); [PC-REBUILD-v11.md](PC-REBUILD-v11.md) §2 step 9).
   A streaming pass ends with `VERDICT: PARTIAL`, exit code `3`, because EROFS trees, `check_content`, `check_libraries` and `check_properties` are skipped without a local zip and `fsck.erofs`; record that limit honestly ([STATE.md](STATE.md) §3.1; [VERIFY-v10.md](../reports/VERIFY-v10.md) §6; [VERIFY-RELEASE.md](VERIFY-RELEASE.md)). Before publishing, also check: `python3 hw/health/health_fix.py --tree <tree> --check` exits 0; `bash hw/vivo/neutralize-boot-services.sh --tree <tree> --check` reports 22 neutralised; the packed boot SHA-256 is `8174b3d5...`, not `89fbedd6...`.
9. **Report and docs.** Write `reports/VERIFY-v11.md`. Update `docs/ZIP.txt`, `docs/DOWNLOAD.md` and `releases/RELEASE_NOTES.md` with the measured v11 zip size, SHA-256, MD5, GoFile link, v11 boot hash and check results. `tools/release/update-docs.sh --size <bytes> --sha256 <hex> --url <url>` can rewrite the size/SHA/link lines in `docs/ZIP.txt`, `docs/DOWNLOAD.md`, `docs/INSTALL.md` and `docs/TESTING.md`; each line must exist exactly once ([tools/release/update-docs.sh](../tools/release/update-docs.sh)). Then update the v11 fields/sections in [STATE.md](STATE.md), [FLASH-PLAN.md](FLASH-PLAN.md), [README.md](../README.md) and [CHANGELOG.md](../CHANGELOG.md) so no page calls v10 the latest ROM. Keep v10 and `boot-fix-v11` fields unchanged ([STATE.md](STATE.md) §3.1; [DOWNLOAD.md](DOWNLOAD.md) §0b).
10. **Publish.** Upload `out/OriginOS7-S20.zip` to GoFile as one file, not split (a 5.8 GiB zip is not a GitHub release asset). Publish release/tag `v11` with the GoFile link, size, SHA-256, MD5, v11 boot hash and the warnings. Keep v10 and `boot-fix-v11` unchanged. Run the streaming verification on the uploaded link and record it in `reports/VERIFY-v11.md` ([STATE.md](STATE.md) §3.1; [DOWNLOAD.md](DOWNLOAD.md) §1). Do not flash the phone as part of publication without Matt's approval.

### 5.4 Optional earlier phone test

The published boot-only `boot-fix-v11` zip can be tested over v10 before the full v11 rebuild; that test is separate and needs Matt's approval. The full v11 rebuild adds the two `system`/`vendor` fixes and packs the same v11 `boot.img` ([STATE.md](STATE.md) §3.1; [BOOT-REVIEW-v11.md](../reports/BOOT-REVIEW-v11.md) §6).

## 6. Phone procedure and rescue (SM-G981B / x1s)

### 6.1 Current phone state (owner report)

- Owner report, 2026-12-17: the phone is currently in TWRP; `boot` has been restored to stock; `super` contains v10; `/data` was formatted on 2026-12-16. This state is **not recorded in repository files** at `main` `5a77fd5`; treat it as live information from Matt and confirm it on the phone before any action.
- **Do not flash anything without Matt's explicit agreement.** No phone or flash is part of this cloud task.
- `Format Data` is required before the boot test ([DOWNLOAD.md](DOWNLOAD.md) §0e; [BOOT-REVIEW-v11.md](../reports/BOOT-REVIEW-v11.md) §7.3). The owner reports a format on 2026-12-16; confirm the current state and follow the documented step before the test. A blank or foreign `/data` is a deterministic mount stop because the `/data` fstab row has no `formattable` flag ([BOOT-REVIEW-v11.md](../reports/BOOT-REVIEW-v11.md) §7.3).

### 6.2 Checks and prerequisites

- Bootloader unlocked with the ArtisanROM `vbmeta` (verification disabled); TWRP for `x1s`; battery above 50 %; PC with `adb`; Odin and the exact SM-G981B Android 13 firmware (`G981BXXHYB1`, CSC `BOG`) kept on a PC for a full restore ([FLASH-PLAN.md](FLASH-PLAN.md) §2, §5.2; [README.md](../README.md)).
- On the PC: `adb devices` shows the serial with `recovery`; `ro.boot.em.model` is `SM-G981B` (or `SM-G980F`); `ro.product.device` is `x1s`; `ro.twrp.boot` is `1` ([FLASH-PLAN.md](FLASH-PLAN.md) §2).
- Check the v11 zip on the PC: size 20,607,113 bytes; `sha256sum` `1922d68d...`; `md5sum` `87b741c7...`; compare with [DOWNLOAD.md](DOWNLOAD.md) §0b-bis and [ZIP.txt](ZIP.txt). The zip's own installer checks model, device and `boot.img` SHA-256. Do not use v6–v9.
- `OriginOS7-boot-fix-v11.zip` is boot-only and applies over v10 in `super`. Do not flash the full v10 zip again unless Matt approves a full reinstall or there is doubt about the `super` contents; in that case follow [FLASH-PLAN.md](FLASH-PLAN.md) §3 with the verified v10 file and hashes.

### 6.3 TWRP order for the v11 boot fix over v10

1. **Back up `boot` before flash.** The v11 installer automatically backs up the current `boot` to `/sdcard/OriginOS7-backup/boot-before-bootfix.img` and aborts before writing if the backup fails (`hw/boot/zip/update-binary`). In addition, a TWRP `Backup` of `Boot` (and `Dtbo`) to a microSD card or USB stick survives `Format Data`; a backup on internal storage does not ([FIRST-BOOT-RUNBOOK.md](FIRST-BOOT-RUNBOOK.md) §1.3). If `Format Data` is run after the ZIP install, it erases `/sdcard/OriginOS7-backup/boot-before-bootfix.img`; copy the backup to the PC or microSD before any later format.
2. **Format Data before the boot test.** TWRP `Wipe` > `Format Data` > type `yes` > confirm > wait for `Done`. This erases internal storage, including the zip and `/sdcard` backups. If adb does not answer after the format, use TWRP `Reboot` > `Recovery` and copy the zip again; or keep the zip on microSD/USB ([FLASH-PLAN.md](FLASH-PLAN.md) §3.1; [INSTALL.md](INSTALL.md)). Skipping this on blank or foreign `/data` stops the mount ([BOOT-REVIEW-v11.md](../reports/BOOT-REVIEW-v11.md) §7.3).
3. Put `OriginOS7-boot-fix-v11.zip` on `/sdcard` (or microSD/USB) and check its size and SHA-256 in the TWRP terminal (`sha256sum /sdcard/OriginOS7-boot-fix-v11.zip`, `stat -c%s /sdcard/OriginOS7-boot-fix-v11.zip`) against the values in section 2.2.
4. TWRP `Install` > select `OriginOS7-boot-fix-v11.zip` > swipe. The installer checks `SM-G980F`/`SM-G981B` and `x1s`, verifies the `boot.img` SHA-256, backs up the current boot to `/sdcard/OriginOS7-backup/boot-before-bootfix.img`, writes `boot` only, reads it back and compares the hash. On any abort or read-back mismatch, do not reboot: restore the backup (section 6.5). It does not write `super`, `dtbo` or `vbmeta` (`hw/boot/zip/update-binary`; [DOWNLOAD.md](DOWNLOAD.md) §0b-bis).
5. Keep the logs and backup: `/tmp/update-binary.log` may be lost on reboot; copy it and `/sdcard/OriginOS7-backup/` to the PC or microSD if useful. Then `Reboot` > `System`.
6. Wait **15 minutes** before concluding that the phone does not start. The screen can stay black for 30–60 seconds, then show the logo and animation; one automatic reboot is normal. Do not press buttons or unplug the phone during the wait ([FLASH-PLAN.md](FLASH-PLAN.md) §4). If the phone starts, record results only for functions you observe in [TESTING.md](TESTING.md) (root [TESTING.md](../TESTING.md)).

### 6.4 What to collect and check on failure

- If the phone still loops after 15 minutes and `adb devices` shows the phone ([FLASH-PLAN.md](FLASH-PLAN.md) §4):
  ```sh
  adb devices
  adb shell dmesg > dmesg-loop.txt
  adb shell logcat -d -b all > logcat-loop.txt
  ```
- If `adb` shows no phone or the screen is black or looping, return to TWRP (`Volume Up` + `Power`) and collect pstore, `last_kmsg`, dmesg and the recovery logs. The manual TWRP command block in root [TESTING.md](../TESTING.md) §4 writes `/sdcard/OriginOS7-diag/manuel/` and copies `/sys/fs/pstore/*`, `/proc/last_kmsg`, `dmesg`, logs, `lpdump`, `getprop` and an error grep. Alternatively, run `sh tools/boot-diag/twrp-collect.sh` in the TWRP terminal; it writes `/sdcard/OriginOS7-diag/run-<date>/` and `VERDICT-fr.txt` ([BOOT-DIAG.md](BOOT-DIAG.md) §1–§3). From a PC with the phone in TWRP, `sh tools/device/boot-log-kit/run-pc.sh` reboots once and captures pre/post logs ([BOOT-LOG-KIT.md](BOOT-LOG-KIT.md) §1).
- Limits: `dmesg` in TWRP is the kernel log of TWRP, not the failed boot; pstore or `last_kmsg` holds the failed kernel log; a full black screen with no log means the bootloader stopped before the kernel (AVB or boot refusal) ([TESTING.md](../TESTING.md) §4; [BOOT-DIAG.md](BOOT-DIAG.md) §9). Files to send back: `pstore-*.txt`, `last_kmsg`, installer logs (`/tmp/update-binary.log`), `dmesg-twrp.txt`, `erreurs.txt`, `lpdump.txt` ([TESTING.md](../TESTING.md) §4).
- Triage checks (from [BOOT-REVIEW-v11.md](../reports/BOOT-REVIEW-v11.md) §11 and [BOOT-DIAG.md](BOOT-DIAG.md) §17):
  - Bootloader acceptance of the v11 header `id`: red fastboot screen or AVB refusal; verify the boot hash and `vbmeta` (section 2.3, section 6.5).
  - Device `secilc` compile and policy load in kmsg: `Compiling SELinux policy`, any `secilc` error, `Unable to open SELinux policy`.
  - `/data` mount after `Format Data` and keymaster/keystore2 answers: f2fs mount, `vold` loop, FBE errors.
  - `health`: `/system/framework/android.hardware.health-V2.0-java.jar` (or any `*health*.jar`) exists; whether `services.jar` names `HealthServiceWrapperHidl`; on device if adb answers, `lshal | grep health` and `getprop init.svc.vendor.health`, and check for `@2.1::IHealth/default`. If neither HIDL nor AIDL `IHealth` answers, `BatteryService` throws and `system_server` loops ([BOOT-DIAG.md](BOOT-DIAG.md) §17.3–§17.4).
  - Display and boot services: `surfaceflinger`, `zygote`, `system_server`, `sys.boot_completed=1`; HAL registration (composer, audio, camera, sensors, Wi-Fi, RIL); active vivo display services `vspflinger`, `vspr`, `dcdiming` via `lshal`, `logcat` and `init.svc.*` ([BOOT-REVIEW-v11.md](../reports/BOOT-REVIEW-v11.md) §11, §12.2).
  - `avc: denied` from enforcing platform clients; device `secilc` exit status; any runtime denial ([BOOT-REVIEW-v11.md](../reports/BOOT-REVIEW-v11.md) §7.2, §8).
- Remember: these are checks to run after a failure. Do not claim a result without the log.

### 6.5 Rollback and recovery

- **Restore the previous boot from the v11 installer backup.** Do not run `Format Data` first: it erases `/sdcard`. TWRP `Install` > `Install Image` > select `/sdcard/OriginOS7-backup/boot-before-bootfix.img` > target `Boot` > swipe; or TWRP `Restore` of the Boot backup. Restoring `boot` leaves `super` with v10 ([DOWNLOAD.md](DOWNLOAD.md) §0b-bis; [FLASH-PLAN.md](FLASH-PLAN.md) §5.1; `hw/boot/zip/update-binary`). If the phone has v10's full-installer backup instead, the files are `/sdcard/OriginOS7-backup/boot.img` and `dtbo.img` ([FLASH-PLAN.md](FLASH-PLAN.md) §5.1).
- **If TWRP cannot restore a usable phone:** return to Samsung stock with Odin. Use the exact Android 13 firmware for SM-G981B (`G981BXXHYB1`, CSC `BOG`; exact model and region), load `BL`, `AP`, `CP` and `CSC`, tick only `Auto Reboot` and `F. Reset Time`, never `Nand Erase` (it erases EFS and the IMEI), and tick `Re-Partition` only with the exact SM-G981B PIT. Full steps: [FLASH-PLAN.md](FLASH-PLAN.md) §5.2 and [QUE-FAIRE-SI-CA-NE-DEMARRE-PAS.md](QUE-FAIRE-SI-CA-NE-DEMARRE-PAS.md) §8. Stock firmware replaces TWRP with stock recovery. The Odin pack and firmware are not in the repository ([odin/README.md](../odin/README.md)).
- **AVB refusal or total black screen:** reflash `vbmeta` from the ArtisanROM pack (`Install` > `Install Image` > `vbmeta.img` > target `Vbmeta`), and check `boot` and `dtbo`; do not relock the bootloader ([BOOT-DIAG.md](BOOT-DIAG.md) §5). The ROM zip does not write `vbmeta` ([DOWNLOAD.md](DOWNLOAD.md) §0d).

## 7. Sources checked for this handoff

| Source | Use here |
|---|---|
| [STATE.md](STATE.md) §3, §3.1, §4 | Published versions, streaming status, open unknowns, full v11 rebuild plan and 45 GiB requirement |
| [PC-REBUILD-v11.md](PC-REBUILD-v11.md) | Step-by-step PC recipe: commands, order, expected outputs, disk per step, pitfalls, what remains untested without real images |
| [DOWNLOAD.md](DOWNLOAD.md) §0b, §0b-bis, §0c–§0e, §5 | v10 and v11 URLs, sizes, hashes, zip contents, TWRP install, published checks |
| [ZIP.txt](ZIP.txt) | Measured v10 and v11 fields |
| [FLASH-PLAN.md](FLASH-PLAN.md) §1–§7 | v10 file, TWRP order, rollback, refusal codes, v9 panic, v10/v11 boot details |
| [TESTING.md](TESTING.md), [TESTING.md](../TESTING.md), [FIRST-BOOT-RUNBOOK.md](FIRST-BOOT-RUNBOOK.md) | Result table, phone order, failure collection, pre-flash backup |
| [BOOT-REVIEW-v10.md](../reports/BOOT-REVIEW-v10.md), [BOOT-REVIEW-v11.md](../reports/BOOT-REVIEW-v11.md) | Boot fix details, five-risk review, 10–20 % estimate, health/display follow-up, phone checks |
| [VERIFY-v10.md](../reports/VERIFY-v10.md) §6 | v10 streaming verification and its skipped checks |
| [REBASE-BUILD.md](REBASE-BUILD.md) §1.2–§4, [REBASE-BUILD-RECIPE.md](REBASE-BUILD-RECIPE.md) §4.1, §4.7 | v10 base, removed 8.8 GB trees, EROFS 1.8.1 options, xattr rule |
| [BOOT-PATH.md](BOOT-PATH.md), [BOOT-DIAG.md](BOOT-DIAG.md) §5, §11, §17 | Host SELinux evidence, AVB/vbmeta, early-stop table, `health` HIDL/AIDL analysis |
| [BOOT-LOG-KIT.md](BOOT-LOG-KIT.md), [BOOT-DIAG.md](BOOT-DIAG.md) §1–§3 | TWRP and PC log collection |
| [hw/health/README.md](../hw/health/README.md), `hw/health/health_fix.py`, `hw/health/templates/` | Health fix, jar requirement, revert and limits |
| [hw/vivo/targets/services-off.tsv](../hw/vivo/targets/services-off.tsv) (22 rows), `hw/vivo/neutralize-boot-services.sh`, `hw/vivo/display-services-off.sh` | The 22 active vivo services and prepared cuts |
| `hw/boot/zip/update-binary`, `hw/boot/lib/ramdisk_root_dirs.py`, `hw/boot/build-boot-fix.sh` | v11 installer backup/write/read-back, v11 ramdisk-dir builder |
| `ci/erofs-pin.sh`, `ci/make-super.sh`, `ci/build12.sh`, `ci/images-fit.sh` | Rebuild commands, `KERNEL_BOOT`, `ROM_VERSION`, EROFS guard, fit check |
| `docs/VBMETA-CHECK.md` | Not present in `main` at `5a77fd5`; vbmeta facts are in the sources above |
| [handoff/GET-THE-ROM.txt](../handoff/GET-THE-ROM.txt), `handoff/OriginOS7-S20-handoff.zip`, [`.github/workflows/handoff.yml`](../.github/workflows/handoff.yml) | Handoff folder contents and its regeneration workflow |
