# Origin OS 7 for S20 — v0.1.0-pre

**State: experimental.** The build assembles the zip, the five images are
measured and their SELinux labels are read back; the values are in
`reports/measure.txt`. The installer checks the model, saves `boot` and `dtbo`
to `/sdcard/OriginOS7-backup/`, then reads every partition back.

## Download

One file, flash it in TWRP, reboot.

The size, the SHA256 and the file names of the zip are written by the build
in [docs/DOWNLOAD.md](docs/DOWNLOAD.md) and in `docs/ZIP.txt`. This page does
not repeat them.

The four `OriginOS7-S20.zip.part*` files are a mirror of the same zip. Join
them only if the single link fails.

## What it is

vivo OriginOS 7 (`PD2609`, X500, `17.0.14.9.W10.V000L1`) on the Samsung Galaxy
S20 (`x1s`, Exynos 990). `vendor` and `odm` are the factory Samsung images for
`x1s`; `dtbo` comes from ArtisanROM Aether 4.0.2; `boot` is the kernel this
repository builds (`kernel/`, pinned in `kernel/boot-pinned.txt`).

## Measurements

The size of every partition and of the zip is measured at each build and
written in `reports/measure.txt` and `docs/ZIP.txt`. No value is copied here:
a number in this page went stale on the next build.

## Checks done in CI

- SELinux labels, all five images: every sampled file carries a
  `u:object_r:` label. `system` 120 of 120, `system_ext` 120 of 120,
  `product` 99 of 99, `vendor` 120 of 120, `odm` 10 of 10. `system` uses
  `zygote_exec`, `toolbox_exec` and `file_contexts_file` where they belong,
  and `product` matches the stock product image on 99 of 99 files.
- Image gate: before the zip is written, the build checks the size and SHA256
  of every image and stops with a clear message when one is missing or a copy
  does not match. The values go into `images.sha256` inside the zip.
- The installer aborts on any model except SM-G980F and SM-G981B.
- The installer saves `boot` and `dtbo` to `/sdcard/OriginOS7-backup/` before
  it writes anything.

## Known gaps

- No measurement on a phone: boot, display, touch, Wi-Fi, Bluetooth, mobile
data, calls, sound, cameras, fingerprint. This page claims nothing about them.
- Removed vivo apps: every package with `vivo`, `jovi`, `bbk`, `iqoo` in its
  name, plus LiveWallpaperBoxRes, GameCube, NightPearlUI, HiBoard,
  VoiceWakeup, VivoThemeRes, BBKAppStore.

## Install

See `docs/INSTALL.md`. Short version: TWRP > Install > the zip > Format Data >
Reboot.

## If it fails

Restore the `boot.img` and `dtbo.img` from `/sdcard/OriginOS7-backup/`, then
send `recovery.log` and `/proc/last_kmsg`. Do not report a function as working
until you see it work.
