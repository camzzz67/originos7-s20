# State of the repository

This page is the entry point. It says what is proven, what is measured, what is
unknown, which controls pass, and what the build still needs. It is written
against the head of `main`; `git log -1 -- docs/STATE.md` gives that commit.

The repository ports OriginOS 7 (vivo X500 `PD2609`, Android 17) to the
Samsung Galaxy S20 `x1s` (SM-G980F, SM-G981B). Nothing here says that the
result boots on a phone.

## 1. Fixed sizes

These numbers come from `hw/partitions/device-layout.tsv`; `docs/PARTITIONS.md`
gives the sources.

| Item | Value | Origin |
|---|---|---|
| `boot` partition | 61 865 984 bytes (59 MiB) | measured with `blockdev --getsize64` on the phone, and equal to `BOARD_BOOTIMAGE_PARTITION_SIZE` in the LineageOS device tree of `x1s` |
| `super` partition | 9 437 184 000 bytes (9 000 MiB) | measured the same way, and equal to `BOARD_SUPER_PARTITION_SIZE` |
| maximum of the logical group | 9 432 989 696 bytes (8 996 MiB) | `BOARD_SAMSUNG_DYNAMIC_PARTITIONS_SIZE`, exactly 4 MiB under the partition |
| `super.img` the build cuts | 9 382 658 048 bytes | `ci/build12.sh`: the partition less a 52 MiB margin |
| `recovery` / `dtbo` | 69 009 408 / 8 388 608 bytes | LineageOS `BoardConfigCommon.mk` |

The phone these values were read on: SM-G981B, bootloader `G981BXXSNHYB1`
(Android 13), CSC `BOG`, `RP SWREV: B:23`.

The earlier size failure is settled. The `boot.img` of the ArtisanROM pack is
padded to 67 108 864 bytes (64 MiB) and does not fit the partition; the v2 zip
carried that image. The build now ships its own kernel: 44 994 560 bytes,
sha256 `3521f615…3652`, pinned in `kernel/boot-pinned.txt`, 16 871 424 bytes
under the partition. `assets/install-logical.sh` compares the image with the
real partition and stops with code 35 before it writes `boot`.

## 2. Measured, and reproduced offline

| Item | Value | Where |
|---|---|---|
| pinned `boot.img` | 44 994 560 bytes, sha256 `3521f615…9013652` | `kernel/boot-pinned.txt`, checked by `ci/kernel-boot.sh` |
| base zip `OriginOS7-base-x1s.zip` | 938 658 370 bytes, sha256 `6e8dd54c…305b249f22`; its four images match `hw/base/base-images.sha256` | asset of release `base-v1.0.0`, rebuilt from the ArtisanROM zip on 2026-12-14 |
| table of `super.img` | 5 logical partitions, 9 080 111 104 bytes in total | `docs/IMAGES.md`, `docs/BASE.md` |
| first logical extent | starts at 1 048 576 bytes | read back in the image by `tools/super/lp-read.py` |

## 3. The zip that is published

No GitHub release carries the ROM zip; the zips live on gofile. The releases of the repository hold the base zip (`base-v1.0.0`), the `super` table (`restore-v1.0.0`), the pinned boot (`kernel-boot`) and CI reports (`ci-report`).

| Version | Bytes | SHA256 | `boot.img` inside |
|---|---|---|---|
| v3, current | 9 436 060 681 | `1778061b…a500b5a08` | 44 994 560 bytes, fits |
| v2 | 9 458 174 874 | `4ad34409…09fadf654` | 67 108 864 bytes, refused by the installer with code 35 |

`docs/RELEASE-V3.md` gives the entry-by-entry table and the gofile link; it is
the page to read for what was checked and what was not. No phone was used to
produce it.

## 4. What is unknown

- No factory PIT dump for the SM-G981B is public. The sizes above rest on the
  phone measurement and on two public device trees, not on the factory table.
- No factory `lpdump` of an `x1s` is public. The logical table quoted above is
  the one of the ROM this project delivers.
- No measurement of `metadata`, `userdata` or `persist`.
- Whether the ROM starts on the phone is not established by anything in this
  repository. No such claim is made here.

## 5. Controls

Run on the tree of this page, on 2026-12-15.

| Control | Result |
|---|---|
| `tools/docs/selftest.sh` (runs `check-sizes.sh` and `check-route.sh`) | 54 passed, 0 failed |
| `tools/docs/check-route.sh` | pass, every document scanned, route order found in each |
| `tools/docs/check-sizes.sh` | 54 passed, 0 failed |
| `tools/audit/selftest.sh` | pass; the audit accepts a safe zip and refuses an unsafe one |
| `tools/preflight/selftest.sh` | 19 ok, 0 failed |
| `tools/install-test/run.sh` | 49 passed, 0 failed |
| `tools/docs/check-third-party.sh` | pass, 1 vendored file matches the inventory |
| `bash -n` on every tracked `*.sh` | 0 syntax error |
| `python3 -m py_compile` on every tracked `*.py` | 0 error |

The counts of scanned documents, scripts and Python files belong to the run:
`check-route.sh` prints the number of documents, and `git ls-files '*.sh'`
and `git ls-files '*.py'` give the other two. They are not copied here, so that
the page cannot drift from the tree.

`assets/updater-script` is an edify script, not shell: `bash -n` does not apply
to it. Its destinations are checked by `tools/audit/audit-zip.sh`.

`tools/install-test/run.sh` failed 6 of 49 cases at the start of this
consolidation. Both causes were stale test expectations, and both are fixed in
the checker, not by weakening a check:

- the static rule forbade `/dev/block/by-name/super`, which is the write the
  whole super route is built on. It now forbids `lpmake` and the by-name nodes
  of the five logical partitions, `vbmeta`, `metadata` and `userdata`, and
  allows `super`, `boot` and `dtbo`;
- the bench expected refusal code 33 when a partition size cannot be read, but
  `assets/install-logical.sh` fell back to `stat -c%s`, which reports the size
  of a regular file. That fallback is gone: the caller has already required a
  block device, and `stat` reports 0 for one.

## 6. Inputs the repository does not hold

The build is a set of scripts. These inputs come from outside and are not
stored here, by design (`docs/SOURCES.md`).

| Input | Where it comes from | What happens without it |
|---|---|---|
| vivo OTA zip, 13 180 678 179 bytes | the URL in `.github/workflows/build.yml` (temporary) | `ci/build2.sh` stops |
| ArtisanROM Aether zip | pixeldrain `rdFK8ZWq` | no `dtbo.img`; `ci/build16.sh` stops |
| Odin pack | pixeldrain | no `vbmeta` and no TWRP image |
| base zip `OriginOS7-base-x1s.zip`, 938 658 370 bytes (`vendor.img`, `odm.img`) | asset of release `base-v1.0.0` of this repository, rebuilt from the ArtisanROM zip | `ci/build15.sh` stops at once and says what to do |
| kernel source, branch `bpf111` | `github.com/Android-Artisan/android_kernel_samsung_exynos990`, cloned by `kernel/build-kernel.sh` | no kernel, no `boot.img` |
| `boot.img` of the last kernel run | artifact of `kernel.yml`, pinned by size and sha256 in `kernel/boot-pinned.txt` | `ci/kernel-boot.sh` refuses |
| `lpmake`, `lpunpack`, `lpdumps` | static binaries from `Rprop/aosp15_partition_tools` | no `super.img` |
| `payload-dumper-go`, `sdat2img`, `erofs-utils`, `brotli`, `attr` | package managers and `go install`, listed in `docs/SOURCES.md` | extraction and images fail |

The base zip was the one input whose host was gone: its former release lived
on `florojidfj/originos7-s20`, which answers 404, and no copy was found in a
release, an artifact or a web archive. It is published again as the asset of
`base-v1.0.0` of this repository on 2026-12-14: 938 658 370 bytes, sha256
`6e8dd54c7eb9ad2e8906f0b5829e42f892f9a88b6303f0485e917f305b249f22`. The four
images inside are byte for byte the ArtisanROM Aether 4.0.2 images of
`hw/base/base-images.sha256`; `hw/base/from-artisan.sh` rebuilds them and
`.github/workflows/publish-base.yml` rebuilds and republishes the asset. That
base zip carries the padded 67 108 864-byte `boot.img` of the pack, which
`check-base.sh` (code 10) and the deep audit refuse; the build does not ship
it, and `ci/kernel-boot.sh` puts the pinned 44 994 560-byte image in its place.
The kernel, the boot packer, the super builder and the installer are in the
repository.

## 7. Repository state

- Branches: `main` is the branch the documentation describes, and the only one
  the release work pushes to. `git branch -r` lists the others; on 2026-12-15
  they were work branches for the run report and the camera reproduction.
  `third_party/` and `tools/docs/check-third-party.sh` are on `main`; the
  `third-party` branch is gone. `docs/BRANCHES.md` keeps the inventory of the
  removed branches.
- Fingerprint: the HIDL 2.1 library is in `main`, under
  `hw/fingerprint/prebuilt/`. The probe `hw/fingerprint/probe.sh` and the
  wrapper `tools/device/fingerprint-check.sh` are in `main`. The capture on the
  S20 is still not measured.
- Removed on 2026-12-14: `patches/` (one patch already applied, one that no
  longer applied), the step of `build.yml` that downloaded a patch from the
  previous repository, and the transport leftovers.

## 8. Where to read next

| Question | Page |
|---|---|
| the partition sizes, and the 4 MiB gap | `docs/PARTITIONS.md` |
| where each input comes from | `docs/SOURCES.md` |
| what each image contains | `docs/IMAGES.md` |
| how to install, in French, English and Spanish | `docs/INSTALL-FR.md`, `docs/INSTALL.md`, `docs/INSTALL-ES.md` |
| the flash route and the way back | `docs/INSTALL.md`, `docs/RESTORE-PARTITIONS.md` |
| the published zip, its checks and its warnings | `docs/RELEASE-V3.md` |
