# Build reproducibility

This page records the rebuild of the whole ROM from the OTA and the base zip on
a GitHub runner, the green gate run, and the publish run of release v4. It
gives the commands, the times, the numbers that came out, and what did not
match between two builds.

## 1. The commands

Build check without publication:

```bash
gh workflow run build.yml --ref main \
  -f publish=0 -f tag=repro-2026-12-15j -f mirror=
```

`publish=0` stops the publish step. The `tag` input names the report release
only, and `mirror` empty means no mirror.

- Run 24: `49549311575`, head `19eb757`.
- Start `2026-12-15T13:18:44Z`, end `2026-12-15T13:57:30Z`: **38 min 46 s**.
- Result: **success**. Build success; Publish skipped (`publish disabled by the
  input`). Controls 1–7 and control 5b are green; `preflight` 20 PASS, 0 FAIL,
  4 WARN; audit `VERDICT: PASS - 36 check(s) passed, 2 warning(s)`.

Publication run, one run only, after the green check:

```bash
gh workflow run build.yml --ref main \
  -f publish=1 -f tag=v4 -f mirror=
```

- Run 25: `49557497262`, head `028881b` (the report commit of run 24).
- Start `2026-12-15T14:00:39Z`; Build `14:02:44Z`–`14:44:37Z`, Publish
  `14:44:37Z`–`14:49:56Z`, end `14:50:32Z`: **49 min 53 s**.
- Result: **success**. The zip of 7 459 472 349 bytes was uploaded to gofile as
  one file (`https://gofile.io/d/Al1asg9Z`); the upload API gave the same MD5
  `d57533ccc507f7793d268d3b59255720` and the same size as the local zip, and
  the page answered HTTP 200. The draft `v4` received the eight assets
  (`sha256.txt`, `sizes.txt`, `boot-stock.img`, `boot-magisk-v31.1.img`, four
  manager APKs). The draft check then failed because `publish-release.sh`
  looked the draft up with `releases/tags/v4`, which answers 404 for a draft;
  it printed `API try 1..5 failed` and `DRAFT: REFUS - 6 blocking problem(s)`.
  The draft was published after the assets were checked by hand against
  `sha256.txt` (`draft=false`, `prerelease=false`), and `check-release.sh`
  then returned `CHECK: OK`. `publish-release.sh` now looks a draft up by its
  numeric id and prints `url: <release page>` for the workflow.

Release v4: <https://github.com/camzzz67/originos7-s20/releases/tag/v4>.
Numbers and contents: [RELEASE-V4.md](RELEASE-V4.md).

## 2. The toolchain pin

The runner image now installs `erofs-utils` 1.9.1, which ignores
`-E legacy-compress` and sets `feature_incompat 0x1` (`LZ4_0PADDING`), which a
4.19 kernel cannot read. `ci/erofs-pin.sh` therefore builds `erofs-utils`
1.8.1 from the pinned tarball (`5dbf7b49…`), with SELinux support, and checks
its sha256 and a probe image (`magic e2e1f5e0`, `feature_incompat 0`). The
build log confirms the pinned `mkfs.erofs` 1.8.1, built with
`--file-contexts`, writes layout 1 and `feature_incompat 0x0`.

`fsck.erofs` 1.8.1 has no `--path` option: it exits with an error before
writing anything. The preflight reader therefore reads one file out of the
packed image with a read-only loop mount, then `erofsfuse`, then a whole-image
`fsck.erofs --extract`. With that reader C14 (`30.0.cil` and
`30.0.compat.cil`) and C15 (VNDK 30 apex) pass on the packed image, and the
threshold `system.img` on disk is the one read, not the tree.

## 3. Control 5: the build boot pin and the edit proof

- `kernel/boot-pinned.txt` is the boot image the build produces and the zip
  packs: 44 994 560 bytes,
  `a2b42d10a308cd720b14b54949575ddb5e9dd786a05e38f81a873e28bf1e24ff`.
- `kernel/boot-source-pinned.txt` is the source kernel boot before the ramdisk
  edit: 44 994 560 bytes,
  `3521f615624f182a12c5104c6711f33352ea6ee9857286aca359e75dd9013652`.
- `hw/boot/05-ramdisk-fstab.sh --apply` refuses an image that is not the build
  pin and writes the fstab diff; run 24 and run 25 kept the pin.
- Control 5 in `tools/verify/check-zip.sh` checks the zip's `boot.img` equals
  `a2b42d10…`. Control 5b, `tools/verify/check-boot-edit.py`, compares it with
  the source boot: kernel, second, recovery_dtbo and dtb are byte for byte the
  same; the ramdisk has 13 entries in the same order, 11 are byte-identical,
  and only `fstab.exynos990` and `prop.default` changed; the same input and
  edit rebuild `a2b42d10…`. On run 24 the fstab diff was: + `product` erofs
  `nofail`, + `system_ext` erofs `nofail`, + `vendor_dlkm` erofs `wait`, and
  the old `system` f2fs, duplicate `product` erofs/ext4/f2fs rows, `vendor`
  ext4/f2fs and `odm` ext4/f2fs rows removed.

## 4. What the two builds wrote

Run 24 and run 25 rebuilt from the OTA and the base zip, with no file from the
previous build in `out/`. Sizes are identical; the bytes of the EROFS images
and of the zip are not (generated files and metadata differ).

| File | Run 24 | Run 25 (v4) | v3 (2026-12-14) |
|---|---|---|---|
| `super.img` | 9 382 658 048, `ff642e6e…` | 9 382 658 048, `e83589b1…` | 9 382 658 048, `35b917fd…` |
| `system.img` | 6 886 363 136, `2cc57d2f…` | 6 886 363 136, `53da9318…` | 5 524 684 800, `210b7184…` |
| `system_ext.img` | 351 412 224, `7e8ec967…` | 351 412 224, `0958be6c…` | 350 973 952, `042c6b9e…` |
| `product.img` | 588 525 568, `fee5bace…` | 588 525 568, `28b3fb29…` | 391 634 944, `8c12e29e…` |
| `vendor.img` | 1 072 431 104, `1c08aef3…` | 1 072 431 104, `1c08aef3…` | 1 072 431 104, `1c08aef3…` |
| `odm.img` | 540 672, `3036ebe2…` | 540 672, `3036ebe2…` | 540 672, `3036ebe2…` |
| `vendor_dlkm.img` | 4 096 | 4 096, `62fb9588…` | — |
| `boot.img` | 44 994 560, `a2b42d10…` | 44 994 560, `a2b42d10…` | 44 994 560, `3521f615…` |
| `dtbo.img` | 8 388 608, `fe86294d…` | 8 388 608, `fe86294d…` | 8 388 608, `fe86294d…` |
| Zip | 7 460 619 612, `b6772fc4…` | 7 459 472 349, `08ff3bd7…` | 9 436 060 681, `1778061b…` |

`boot.img` is byte-stable across the two runs and equals the pin; `dtbo`,
`vendor` and `odm` are byte-stable and copied from the base inputs. The system
images differ between run 24 and run 25 while their sizes stay the same: the
build is reproducible in size and structure, not bit for bit. The 13-entry zip
of run 25 carries the installer at 9 140 bytes; run 24 carried 2 392 288 bytes
for the same entry, which explains part of the zip difference. The run 25 zip
is the one published for v4.

## 5. Where earlier attempts stopped, and why

- Run 19 (`49477575504`): control 5 failed on the old stock pin `3521f615…`
  against the build boot `a2b42d10…`. The pin was split into the build boot pin
  and the source boot pin; control 5b proves the ramdisk diff separately.
- Run 20 (`49489282579`): `05-ramdisk-fstab.sh` called `ramdisk_edit.py --diff`
  on a commit where the flag was absent; committed the working version.
- Run 21 (`49500225980`): control 6 read the `FLASH-INFO.txt` size from column
  2 (`bytes`) instead of the number before `bytes`; fixed the parser.
- Run 22 (`49514443072`): root packs expected the old stock boot hash
  `df86ef85…`; they now take `kernel/boot-pinned.txt` (`a2b42d10…`), with the
  stock hash as fallback.
- Run 23 (`49528651171`): controls 1–7, 5b and audit passed, but preflight
  C14 failed (`30.0.cil is not in system.img`) because the reader called
  `fsck.erofs --path`, which 1.8.1 does not have. The reader now uses the loop
  mount, `erofsfuse`, then whole extraction. Run 24 passed C14 and C15.

## 6. What a rebuild needs

- The GitHub runner `ubuntu-latest`, with the pinned `erofs-utils` 1.8.1 built
  by `ci/erofs-pin.sh`.
- `unzip zip erofs-utils erofsfuse brotli attr policycoreutils e2fsprogs
  android-sdk-libsparse-utils`, plus `lpmake`, `lpdumps` and `lpunpack` from
  `android-sdk-libsparse-utils`.
- Python 3, `curl`, `git`, and about 40 GiB of free disk.
- The base zip `OriginOS7-base-x1s.zip`, 938 658 370 bytes, sha256
  `6e8dd54c…`; `ci/build15.sh` checks it and stops on a mismatch.
- Network access to the vivo OTA host and to GitHub.
- A token with `actions:write` for the dispatch, and `contents:write` for the
  report push.

No phone was used, and no phone test is claimed here.
