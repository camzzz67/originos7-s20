# Origin OS 7 for S20 — v0.1.0-pre

**State: experimental.** The build assembles the zip, measures the five images
and reads back their SELinux labels. Values are in `reports/measure.txt`. The
installer checks the model, saves `boot` and `dtbo` to
`/sdcard/OriginOS7-backup/`, then reads every partition back.

## Download

The ROM is one zip. A zip under 2 GiB is a release asset; a larger zip is served
by the direct link on the release page. The release also holds `sha256.txt`,
`sizes.txt`, the look module when built, and the root packs:
`boot-magisk-*.img`, `boot-apatch.img` and the four manager APKs. Compare the
SHA256 with the line of `sha256.txt` that names `OriginOS7-S20.zip`. Root
methods: `docs/ROOT.md`.

The size, SHA256 and file names of the zip are written by the build in
[docs/DOWNLOAD.md](../docs/DOWNLOAD.md) and `docs/ZIP.txt`. This page does not
repeat them.

The four `OriginOS7-S20.zip.part*` files are a mirror of the same zip. Join them
only if the single link fails.

### Base step: ArtisanROM Odin pack

On a stock phone, flash this pack first. It writes TWRP and a disabled `vbmeta`.

- File: `ArtisanROM_SM-G980F_SM-G981B_20260202.tar`
- Link: <https://pixeldrain.com/u/J9kMZ5zY>
- Size: 69 021 696 bytes (65.8 MiB)
- SHA256: `654cfcb2e6ef72cfe2a1f0af6f9728711ccc61a4ec4a630173588a5f5741794d`
- Odin slot: **AP**

Steps: [odin/README.md](https://github.com/camzzz67/originos7-s20/blob/main/odin/README.md).

## What it is

vivo OriginOS 7 (`PD2609`, X500, `17.0.14.9.W10.V000L1`) on the Samsung Galaxy
S20 (`x1s`, Exynos 990). `vendor` and `odm` are the factory Samsung images for
`x1s`. `dtbo` comes from ArtisanROM Aether 4.0.2. `boot` is the kernel built by
this repository (`kernel/`, pinned in `kernel/boot-pinned.txt`).

## Measurements

Each build measures every partition and the zip and writes the values to
`reports/measure.txt` and `docs/ZIP.txt`. This page does not copy them because
they change on each build.

## Checks done in CI

- SELinux labels, all five images: every sampled file carries a `u:object_r:`
  label. `system` 120 of 120, `system_ext` 120 of 120, `product` 99 of 99,
  `vendor` 120 of 120, `odm` 10 of 10. `system` uses `zygote_exec`,
  `toolbox_exec` and `file_contexts_file` where required; `framework.jar` and
  `build.prop` carry `u:object_r:system_file:s0`. `product` matches the stock
  product image on 99 of 99 files.
- Image gate: before writing the zip, the build checks the size and SHA256 of
  every image and stops when one is missing or a copy does not match. The
  values go into `images.sha256` inside the zip.
- The installer aborts on any model except SM-G980F and SM-G981B.
- The installer saves `boot` and `dtbo` to `/sdcard/OriginOS7-backup/` before it
  writes anything.

## Known gaps

- No measurement on a phone for boot, display, touch, Wi-Fi, Bluetooth, mobile
  data, calls, sound, cameras or fingerprint. This page claims nothing about
  them.
- Removed vivo apps: every package with `vivo`, `jovi`, `bbk` or `iqoo` in its
  name, plus LiveWallpaperBoxRes, GameCube, NightPearlUI, HiBoard, VoiceWakeup,
  VivoThemeRes and BBKAppStore.

## Install

See [`docs/INSTALL.md`](../docs/INSTALL.md). Short version: TWRP > Install >
the zip > Format Data > Reboot.

## If it fails

Restore `boot.img` and `dtbo.img` from `/sdcard/OriginOS7-backup/`, then send
`recovery.log` and `/proc/last_kmsg`. Do not report a function as working until
you see it work.
