# Build reproducibility

This page records one attempt to rebuild the whole `super.img` from nothing, on
a GitHub runner, with no file from the previous build. It gives the command, the
time, the numbers that came out, and the point where the build stopped.

## 1. The command

```bash
gh workflow run build.yml --ref repro-run2 \
  -f publish=0 -f tag=repro-2026-12-14c -f mirror=
```

`publish=0` stops the publish step, so the published zip is not touched. The
`tag` input names the report release only, and `mirror` empty means no mirror.

- Run: `49423041656`, number 11, head `691a6cf`.
- Start `2026-12-14T23:48:45Z`, end `2026-12-15T00:44:42Z`: **55 min 57 s**.
- Result: **failure**, at the EROFS guard of `ci/build12.sh`, before the zip.
  The publish step found no zip and did nothing.

The runner downloads the vivo OTA and the base zip itself, checks the base zip
against its sha256, extracts both, and runs the 31 stages of the workflow in
order. No file in `out/` survives from an earlier run.

## 2. What the build wrote, against the v3 zip

The build stopped after `ci/measure.sh`, so the images exist and are hashed,
but no zip was packed. Values below come from `reports/last-run.md` of the run,
compared with `docs/IMAGES.md` and `docs/RELEASE-V3.md`.

| File | This build | v3 | Same? |
|---|---|---|---|
| `super.img` | 9 382 658 048, `210d654d…` | 9 382 658 048, `35b917fd…` | no, size only |
| `system.img` | 6 886 862 848, `f1be18eb…` | 5 524 684 800, `210b7184…` | no |
| `system_ext.img` | 357 175 296, `5b60383b…` | 350 973 952, `042c6b9e…` | no |
| `product.img` | 588 591 104, `99fb15f3…` | 391 634 944, `8c12e29e…` | no |
| `vendor.img` | 1 072 431 104, `1c08aef3…` | 1 072 431 104, `1c08aef3…` | **yes** |
| `odm.img` | 540 672, `3036ebe2…` | 540 672, `3036ebe2…` | **yes** |
| `boot.img` | 44 994 560, `a3965063…` | 44 994 560, `3521f615…` | no, size only |
| `dtbo.img` | 8 388 608, `fe86294d…` | 8 388 608, `fe86294d…` | **yes** |

Why the others differ:

- `system` and `product`: the tree is not the same. v3 was cut by 5 857 681 343
  bytes with the debloat list of `docs/DEBLOAT.md`; this run packs 6 886 862 848
  and 588 591 104 bytes, so the list and the tree have moved since.
- `system_ext`: v3 rebuilt it because the stock OTA image was refused by the
  EROFS guard; this run kept the stock image, `357 175 296`, unchanged from the
  OTA.
- `boot.img`: the kernel, second and dtb are unchanged, but the ramdisk is
  written again on each build (fstab rows, `prop.default`), so the sha differs.
- `super.img`: it is the five partitions plus the `lpmake` table, so it changes
  with any of them.

`vendor` and `odm` are byte-identical because the build copies them from the
base zip and checks their sha256.

## 3. Where the build stopped, and why

```
EROFS 4.19 compatibility check
  superblock     : magic 0xe0f5e1e2 blkszbits 12 feature_compat 0x7 feature_incompat 0x1
  FAIL: feature_incompat = 0x1 (LZ4_0PADDING): 4.19 has no feature_incompat field (reserved2[]) and ignores it; the image is in the >= 5.4 layout
RESULT: FAIL - this image will not boot on a 4.19 kernel
ERROR: system.img does not match the kernel in work/kernel/boot.img (guard rc=1), zip not written
```

The guard is right: the pinned `boot.img` carries a 4.19 kernel, and a system
image in the 5.4 layout cannot be mounted by it. The cause is the tool, not the
tree: the runner now has `erofs-utils` 1.9.1, and 1.9 ignores
`-E legacy-compress`, which is the option `ci/build9.sh` uses to write the old
layout:

```
<W> erofs: ancient !lz4_0padding layout (< Linux 5.4) is no longer supported
```

So the build cannot produce a bootable system image on this runner image. The
guardrail does its job and stops the zip.

## 4. The guardrails, as they ran

| Guard | Line from the log |
|---|---|
| `boot.img` too big | `PASS bench: refused with code 7 before lpmake ran` |
| partition sizes | `device 9437184000 bytes, image 9382658048 bytes, 52 MiB free` |
| VNDK | `VNDK .../apex/com.android.vndk.v30.apex af0c5575e50d067e46bf40a732dc27abbed87c57728d761d08e0c8e9bc6eb97b` |
| preflight | did not run: the zip was never written, so the step took the `no zip, nothing to check` branch |

The super partition guard also fired on its own bench: `ECHEC: system trop gros
pour le super du S20`.

## 5. What a rebuild on another machine needs

- Ubuntu 22.04, or a machine whose `erofs-utils` is 1.8 or older.
- `unzip zip erofs-utils erofsfuse brotli attr policycoreutils e2fsprogs
  android-sdk-libsparse-utils`, plus `lpmake`, `lpdumps` and `lpunpack` from
  `android-sdk-libsparse-utils`.
- Python 3, `curl`, `git`, and about 40 GiB of free disk.
- The base zip `OriginOS7-base-x1s.zip`, 938 658 370 bytes, sha256
  `6e8dd54c…`; `ci/build15.sh` checks it and stops on a mismatch.
- Network access to the vivo OTA host and to GitHub.
- A token with `actions:write` for the dispatch, and `contents:write` only if the
  run must push its report.

No phone was used, and no phone test is claimed here.
