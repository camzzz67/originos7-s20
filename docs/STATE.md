# State of the repository

This page states what is measured, unknown, and checked against the head of `main`. Nothing here claims that the ROM boots on a phone.

The repository ports OriginOS 7 (vivo X500 `PD2609`, Android 17) to the Samsung Galaxy S20 `x1s` (SM-G980F, SM-G981B).

## 1. Fixed sizes

The numbers come from `hw/partitions/device-layout.tsv`; `docs/PARTITIONS.md` gives the sources.

| Item | Value | Origin |
|---|---|---|
| `boot` partition | 61 865 984 bytes (59 MiB) | Measured with `blockdev --getsize64` on the phone; matches `BOARD_BOOTIMAGE_PARTITION_SIZE` in the LineageOS `x1s` device tree |
| `super` partition | 9 437 184 000 bytes (9 000 MiB) | Measured the same way; matches `BOARD_SUPER_PARTITION_SIZE` |
| Maximum of the logical group | 9 432 989 696 bytes (8 996 MiB) | `BOARD_SAMSUNG_DYNAMIC_PARTITIONS_SIZE`, 4 MiB below the partition |
| `super.img` shipped | 9 437 184 000 bytes | `lpmake` writes the full super device; the table keeps a 64 MiB zero tail (`docs/REBASE-BUILD.md` §4) |
| `recovery` / `dtbo` | 69 009 408 / 8 388 608 bytes | LineageOS `BoardConfigCommon.mk` |

The phone used for these values: SM-G981B, bootloader `G981BXXSNHYB1` (Android 13), CSC `BOG`, `RP SWREV: B:23`.

The earlier size failure is settled. The `boot.img` of the ArtisanROM pack is padded to 67 108 864 bytes (64 MiB) and does not fit the partition; the v2 zip carried that image. The build now ships its own kernel: 44 994 560 bytes, SHA256 `3521f615…3652`, pinned in `kernel/boot-pinned.txt`, 16 871 424 bytes below the partition size. `assets/install-logical.sh` compares the image with the real partition and stops with code 35 before writing `boot`.

## 2. Measured and reproduced offline

| Item | Value | Where |
|---|---|---|
| Pinned `boot.img` | 44 994 560 bytes, SHA256 `3521f615…9013652` | `kernel/boot-pinned.txt`, checked by `ci/kernel-boot.sh` |
| Base zip `OriginOS7-base-x1s.zip` | 938 658 370 bytes, SHA256 `6e8dd54c…305b249f22`; its four images match `hw/base/base-images.sha256` | Asset of release `base-v1.0.0`, rebuilt from the ArtisanROM zip on 2026-12-14 |
| `super.img` table | 5 logical partitions, capacities 9 367 994 368 bytes in total | `docs/REBASE-BUILD.md` §4, `docs/PARTITIONS.md` §4 |
| First logical extent | Starts at 1 048 576 bytes | Read back in the image by `tools/super/lp-read.py` |

## 3. Published zips

No GitHub release carries the ROM zip; the zips are on gofile. Repository releases hold the base zip (`base-v1.0.0`), the `super` table (`restore-v1.0.0`), the pinned boot (`kernel-boot`) and CI reports (`ci-report`).

| Version | Bytes | SHA256 | `boot.img` inside |
|---|---|---|---|
| v10, current | 5 815 333 069 | `5c5a87a3…a712825a` | 44 883 968 bytes, fits |
| v3 | 9 436 060 681 | `1778061b…a500b5a08` | 44 994 560 bytes, fits |
| v2 | 9 458 174 874 | `4ad34409…09fadf654` | 67 108 864 bytes, refused by the installer with code 35 |

`docs/DOWNLOAD.md`, `docs/ZIP.txt`, `releases/RELEASE_NOTES.md` and `reports/VERIFY-v10.md` give the v10 fields and checks. `docs/RELEASE-V3.md` gives the entry-by-entry table of v3. No phone was used to produce v10.

The boot-only fix `OriginOS7-boot-fix-v11.zip` is published separately on GoFile (<https://gofile.io/d/xgtdXPhq>) and as release/tag `boot-fix-v11`; it is not a full ROM zip and applies over v10. Its `boot.img` is also on GoFile (<https://gofile.io/d/LVHHd241>).

On 2026-12-17 a streaming pass checked v10 from the GoFile page with no local zip, no `fsck.erofs` and no temporary files (`tools/release/verify-zip.sh https://gofile.io/d/HnabzqPZ --streaming`, 53 streaming checks passed, exit code `3`, `VERDICT: PARTIAL`). It matched the archive size, SHA-256 and MD5, all 13 zip entries (CRC-32 and decompressed SHA-256), `super.img` (9 437 184 000 bytes, liblp table, extents and last non-zero byte), `boot.img`, `dtbo.img`, `images.sha256`, `FLASH-INFO.txt` and the installer scripts. The EROFS trees, `check_content`, `check_libraries` and `check_properties` remain skipped and unverified without `fsck.erofs` and local extraction. The GoFile resolver (`tools/audit/gofile.py`) implements the current API (`POST /accounts`, `/js/wt.obf.js` with Node.js for `X-Website-Token`, `X-BL`, `Authorization`); `api.gofile.io` timed out from the test VM, so the real link used the CDN metadata fallback (direct link plus `Range: bytes=0-0` size 5 815 333 069 confirmed), while the current API responses are covered offline by `selftest-verify-release.sh` and `selftest-stream.sh`. See `reports/VERIFY-v10.md` section 6.

On 2026-12-17 a static boot review of v10 was added in `reports/BOOT-REVIEW-v10.md`. The v10 `boot.img` (`89fbedd6...`) fixes the v9 first-stage `SwitchRoot` panic by replacing `bl SwitchRoot` at `0x63888` with a NOP, but the v10 ramdisk root has no `/apex` or `/linkerconfig` directory. AOSP Android 17 second-stage `init` calls `MountExtraFilesystems()`, which fatally mounts tmpfs on both paths before `apexd` and `zygote`; on the AOSP path this is a static blocker and the revised full-boot probability is 0–2 %. The v10 `super.img` was not re-extracted in that pass; its frozen hash equals v9. No zip was rebuilt and release v10 was not changed.

On 2026-12-17 the v11 boot fix was built and published as `OriginOS7-boot-fix-v11.zip` (20 607 113 bytes, SHA-256 `1922d68d...f5fdc68e`, GoFile <https://gofile.io/d/xgtdXPhq>; release/tag `boot-fix-v11`). It adds `/apex`, `/bootstrap-apex`, `/linkerconfig` and `/tmp` to the v10 ramdisk root (mode 0755, root owner); all 17 v10 cpio entries, the kernel, the dtb and the header fields other than `ramdisk_size`/`id` are unchanged. The v11 `boot.img` is 44 883 968 bytes, SHA-256 `8174b3d5...647a591`, header `id` `965d7a5d...b710`. The SELinux policy version is compatible: AOSP 17 `init` uses `SEPOLICY_VERSION=30`, and the v11 kernel accepts policy versions 15–31. A second static pass on the five remaining risks (bootloader acceptance, SELinux v30, `/data` FBE, HAL/VINTF/VNDK, early stops) found no new static hard point on the documented `Format Data` path; blank `/data` without `Format Data` is a deterministic mount stop, and device `secilc`, FBE/keymaster/keystore2, HAL registration (including `health`) and the bootloader `id` remain unproven. On 2026-12-17 a follow-up static pass on the two remaining conditional stops (`health` and `vspflinger`/`vsp_service`) found that the v10 build record does not neutralise `/system/etc/init/*.rc`: `vspflinger.rc` (no property gate) and `vspr.rc` remain active in the v10 source tree, which adds a concrete display risk; the standard SurfaceFlinger + Samsung HIDL composer chain does not need them. `health` remains conditional (the vivo HIDL client jar and `services.jar` references are not measured) and is a real `system_server` loop only if neither HIDL nor AIDL `IHealth` answers. Both fixes are prepared for the next rebuild, not applied to the boot-only v11 zip: `hw/health/health_fix.py` (+ vendor rc/VINTF templates and `--health-jar`) and `hw/vivo/display-services-off.sh`. The revised full-boot probability is **10–20 %** (from 15–25 %). The remaining gates are the device `secilc` compile and policy load, `/data` FBE/keymaster/keystore, HAL registration (including `health`), VINTF/framework compatibility, the bootloader accepting the recomputed `id`, and the runtime effect of the active vivo services. The v10 full zip remains the ROM; v11 is boot-only and applies over v10. The full 5.8 GiB zip was not rebuilt (disk too small). See `reports/BOOT-REVIEW-v11.md` §12.

### 3.1 v11 rebuild plan

The full v11 ROM zip does not exist yet: release v10 is the ROM and `boot-fix-v11` is boot-only. The next full rebuild uses the v11 `boot.img` and the two fixes below.

Fixes on the v10 build tree (`<tree>` is the build root that holds `system/` and `vendor/`):

- vivo services: `bash hw/vivo/neutralize-boot-services.sh --tree <tree> --check`, then `--apply`. The 22 vivo services of `hw/vivo/targets/services-off.tsv` become `.rc.off`, including `vspflinger.rc` and `vspr.rc`; `--revert` puts them back.
- health: before applying, check the v10 `system` image for `/system/framework/android.hardware.health-V2.0-java.jar` (or any `*health*.jar`) and check `services.jar` for `HealthServiceWrapperHidl`; `python3 hw/health/health_fix.py --tree <tree> --check` reports both. Then `python3 hw/health/health_fix.py --tree <tree> --apply --health-jar <path>/android.hardware.health-V2.0-java.jar` writes the vendor rc/VINTF fragment from `hw/health/templates/` and installs the HIDL jar `android.hardware.health-V2.0-java.jar` in `system/framework/`; rebuild `vendor.img` and `system.img`. If `services.jar` does not name `HealthServiceWrapperHidl`, the jar is not enough: the documented alternative is an AIDL health service in `system_ext` (`docs/BOOT-DIAG.md` §17.4). `--revert` removes only what `--apply` created, after a hash check. See `hw/health/README.md` and `reports/BOOT-REVIEW-v11.md` §12.

Boot: use the v11 `boot.img`, 44 883 968 bytes, SHA-256 `8174b3d539e877defeb94b1dca3b8ca67012abe938bd8f05ac7df3d02647a591` (`out/boot-v11.img`). Do not embed the v10 boot (`89fbedd6…`).

Rebuild (full commands, expected outputs, disk per step and pitfalls: `docs/PC-REBUILD-v11.md`):

1. EROFS utils 1.8.1 with `-E legacy-compress`: `bash ci/erofs-pin.sh` pins 1.8.1 with `--file-contexts`, and the rebuilt images keep layout 1 (`feature_incompat 0`) for the 4.19 kernel. Check that `dump.erofs` is in `PATH` (`ci/build12.sh` calls it).
2. vivo services: `bash hw/vivo/neutralize-boot-services.sh --tree <tree> --check`, then `--apply` (22 files become `.rc.off`).
3. health fix: `python3 hw/health/health_fix.py --tree <tree> --check`, then `--apply --health-jar <path>/android.hardware.health-V2.0-java.jar`; `--check` must then exit 0.
4. Repack `system.img` and `vendor.img` with the pinned 1.8.1:
   `sudo mkfs.erofs -zlz4hc,12 -E legacy-compress -T 0 --all-root --mount-point=/system --file-contexts=<tree>/system/etc/selinux/plat_file_contexts out/system.img <tree>/system`,
   and the same for `/vendor` with `<tree>/vendor/etc/selinux/vendor_file_contexts`.
   Each image must read magic `e2e1f5e0` at offset 1024, `feature_incompat 0` at offset 1104, and `fsck.erofs` must exit 0.
5. `bash ci/make-super.sh` (`--dry-run` first) builds `system_ext.img` when absent and `out/super.img` (five partitions in `group_basic`, 9 437 184 000 bytes). It takes `lpmake` from `PATH` first; the printed `lpmake tool:` line must not be `ci/rehearse/bin/lpmake`.
6. `ROM_VERSION=v11 KERNEL_BOOT=out/boot-v11.img bash ci/build12.sh` packs `out/OriginOS7-S20.zip` and runs the EROFS guard against that boot image. `ROM_VERSION=v11` sets `FLASH-INFO.txt` `VERSION=v11`; without it the field is `local`.
7. `bash ci/images-fit.sh` checks that `out/super.img` fits the super partition.
8. Audit and verification: `bash tools/audit/audit-zip.sh --deep out/OriginOS7-S20.zip`, then `sh tools/docs/check-sizes.sh out/OriginOS7-S20.zip`. Generate the v11 vendor baseline and run preflight with it:
   `printf 'vendor %s %s\nodm %s %s\n' "$(stat -c%s out/vendor.img)" "$(sha256sum out/vendor.img | cut -d' ' -f1)" "$(stat -c%s out/odm.img)" "$(sha256sum out/odm.img | cut -d' ' -f1)" > work/v11-stock.conf`
   `bash tools/preflight/preflight.sh out/OriginOS7-S20.zip --tree <tree> --stock work/v11-stock.conf`
   The tracked `tools/preflight/stock-images.conf` names the factory vendor and odm; v10/v11 use the rebuilt ColorOS vendor, so C13 fails with the default conf. Then streaming verification of the uploaded copy: `bash tools/release/verify-zip.sh --streaming <GoFile link> --announced-size <bytes> --announced-sha256 <hex> --announced-md5 <hex>` until `docs/ZIP.txt` holds the v11 numbers (or `bash tools/audit/audit-zip.sh <url> --device S20 --streaming`). A full streaming pass ends with `VERDICT: PARTIAL`, exit code `3`.

Disk space: about 45 GiB free before starting. The peak is during `ci/build12.sh`, about 42.5 GB (about 39.6 GiB): five images (about 8.7 GiB), `out/super.img` (8.8 GiB), its `out/pkg` copy (8.8 GiB), the zip (5.4 GiB) and the build tree (8.2 GiB). The earlier 12 GiB figure did not count the staging copy and the zip. The project cloud disk does not hold that; run the rebuild on Matt's PC, and `rm -rf out/pkg` after a successful zip. Per-step table in `docs/PC-REBUILD-v11.md` §1.1.

Files to produce and publish: the five images in `out/` (`system.img`, `system_ext.img`, `product.img`, `vendor.img`, `odm.img`), `out/super.img`, `out/boot-v11.img`, `out/OriginOS7-S20.zip`, `reports/VERIFY-v11.md`, and updates to `docs/ZIP.txt`, `docs/DOWNLOAD.md` and `releases/RELEASE_NOTES.md`. Then upload `OriginOS7-S20.zip` to GoFile (one file, not split) and publish release/tag `v11`; keep v10 and `boot-fix-v11` unchanged.

## 4. Unknown

- No factory PIT dump for the SM-G981B is public. The sizes above rest on the phone measurement and two public device trees, not on a factory table.
- No factory `lpdump` of an `x1s` is public. The logical table above is the one this project delivers.
- No measurement of `metadata`, `userdata` or `persist`.
- No repository file establishes whether the ROM starts on the phone.

## 5. Controls

Run on the tree of this page on 2026-12-15; streaming and GoFile resolver controls on 2026-12-17.

| Control | Result |
|---|---|
| `tools/docs/selftest.sh` (runs `check-sizes.sh` and `check-route.sh`) | 54 passed, 0 failed |
| `tools/docs/check-route.sh` | Pass; every document scanned; route order found in each |
| `tools/docs/check-sizes.sh` | 54 passed, 0 failed |
| `tools/audit/selftest.sh` | Pass; the audit accepts a safe zip and refuses an unsafe one |
| `tools/audit/selftest-verify-release.sh` | Pass on 2026-12-17; GoFile current API double, CDN fallback, full synthetic archive |
| `tools/audit/selftest-stream.sh` | Pass on 2026-12-17; streaming mode, PARTIAL exit 3, GoFile double, four wrappers |
| `tools/preflight/selftest.sh` | 19 ok, 0 failed |
| `tools/install-test/run.sh` | 49 passed, 0 failed |
| `tools/docs/check-third-party.sh` | Pass; 1 vendored file matches the inventory |
| `bash -n` on every tracked `*.sh` | 0 syntax errors |
| `python3 -m py_compile` on every tracked `*.py` | 0 errors |

`check-route.sh` prints the number of scanned documents; `git ls-files '*.sh'` and `git ls-files '*.py'` give the other counts. They are not copied here.

`assets/updater-script` is edify, not shell; `bash -n` does not apply. `tools/audit/audit-zip.sh` checks its destinations.

`tools/install-test/run.sh` failed 6 of 49 cases at the start of the consolidation. Both causes were stale test expectations, fixed in the checker without weakening a check:

- The static rule forbade `/dev/block/by-name/super`, the write the super route relies on. It now forbids `lpmake` and the by-name nodes of the five logical partitions, `vbmeta`, `metadata` and `userdata`, and allows `super`, `boot` and `dtbo`.
- The bench expected refusal code 33 when a partition size could not be read, but `assets/install-logical.sh` fell back to `stat -c%s`, which reports a regular file's size. That fallback was removed: the caller already requires a block device, and `stat` reports 0 for one.

## 6. Inputs outside the repository

The build uses scripts and external inputs. The inputs are not stored here, by design (`docs/SOURCES.md`).

| Input | Source | Without it |
|---|---|---|
| vivo OTA zip, 13 180 678 179 bytes | URL in `.github/workflows/build.yml` (temporary) | `ci/build2.sh` stops |
| ArtisanROM Aether zip | pixeldrain `rdFK8ZWq` | No `dtbo.img`; `ci/build16.sh` stops |
| Odin pack | pixeldrain | No `vbmeta` and no TWRP image |
| Base zip `OriginOS7-base-x1s.zip`, 938 658 370 bytes (`vendor.img`, `odm.img`) | Asset of release `base-v1.0.0`, rebuilt from the ArtisanROM zip | `ci/build15.sh` stops and says what to do |
| Kernel source, branch `bpf111` | `github.com/Android-Artisan/android_kernel_samsung_exynos990`, cloned by `kernel/build-kernel.sh` | No kernel, no `boot.img` |
| `boot.img` of the last kernel run | Artifact of `kernel.yml`, pinned by size and SHA256 in `kernel/boot-pinned.txt` | `ci/kernel-boot.sh` refuses |
| `lpmake`, `lpunpack`, `lpdumps` | Static binaries from `Rprop/aosp15_partition_tools` | No `super.img` |
| `payload-dumper-go`, `sdat2img`, `erofs-utils`, `brotli`, `attr` | Package managers and `go install`, listed in `docs/SOURCES.md` | Extraction and images fail |

The base zip was the one input whose host was gone: its former release on `camzzz67/originos7-s20` returns 404, and no copy was found in a release, an artifact or a web archive. It was published again as an asset of `base-v1.0.0` on 2026-12-14: 938 658 370 bytes, SHA256 `6e8dd54c7eb9ad2e8906f0b5829e42f892f9a88b6303f0485e917f305b249f22`. The four images inside are byte for byte the ArtisanROM Aether 4.0.2 images of `hw/base/base-images.sha256`; `hw/base/from-artisan.sh` rebuilds them and `.github/workflows/publish-base.yml` republishes the asset. That base zip carries the padded 67 108 864-byte `boot.img`, which `check-base.sh` (code 10) and the deep audit refuse. The build does not ship it; `ci/kernel-boot.sh` puts the pinned 44 994 560-byte image in its place.

The kernel, boot packer, super builder and installer are in the repository.

## 7. Repository state

- `main` is the branch this documentation describes and the only branch the release work pushes to. `git branch -r` lists the others; on 2026-12-15 they were work branches for the run report and the camera reproduction. `third_party/` and `tools/docs/check-third-party.sh` are on `main`; the `third-party` branch is gone. `docs/BRANCHES.md` keeps the removed-branch inventory.
- Fingerprint: the HIDL 2.1 library is in `main` under `hw/fingerprint/prebuilt/`. The probe `hw/fingerprint/probe.sh` and wrapper `tools/device/fingerprint-check.sh` are in `main`. No capture on the S20 is measured.
- Removed on 2026-12-14: `patches/` (one patch already applied, one no longer applicable), the `build.yml` step that downloaded a patch from the previous repository, and the transport leftovers.

## 8. Where to read next

| Question | Page |
|---|---|
| Partition sizes and the 4 MiB gap | `docs/PARTITIONS.md` |
| Origin of each input | `docs/SOURCES.md` |
| Content of each image | `docs/IMAGES.md` |
| Installation in French, English and Spanish | `docs/INSTALL-FR.md`, `docs/INSTALL.md`, `docs/INSTALL-ES.md` |
| Flash route and way back | `docs/INSTALL.md`, `docs/RESTORE-PARTITIONS.md` |
| Published zip, checks and warnings | `docs/DOWNLOAD.md`, `docs/RELEASE-V3.md`, `reports/VERIFY-v10.md` |
| Static boot review of v10 and the `/apex` blocker | `reports/BOOT-REVIEW-v10.md` |
| Static boot review of v11 and the `/apex` fix | `reports/BOOT-REVIEW-v11.md` |
