# Origin OS 7 for S20 — v0.1.0-pre

**State: experimental.** The build assembles the zip, the five images are
measured and their SELinux labels are read back; the values are in
`reports/measure.txt`. The installer checks the model, saves `boot` and `dtbo`
to `/sdcard/OriginOS7-backup/`, then reads every partition back.

## Download

The size, the SHA256 and the file names are at the top of this page: they are
read from the uploaded file, not copied by hand.

The ROM is **one file, nothing to join**. A zip under 2 GiB is a release asset;
a bigger one is served by the direct link printed at the top of this page.
This release also holds `sha256.txt` and `sizes.txt`, the look module when one
was built, and the root packs: `boot-magisk-*.img`, `boot-apatch.img` and the
four manager APKs. Compare the SHA256 with the line of `sha256.txt` that names
`OriginOS7-S20.zip`. Root methods: `docs/ROOT.md`.

### Base step: ArtisanROM Odin pack

On a stock phone, flash this pack first. It writes TWRP and a disabled `vbmeta`.

- File: `ArtisanROM_SM-G980F_SM-G981B_20260202.tar`
- Link: <https://pixeldrain.com/u/J9kMZ5zY>
- Size: 69 021 696 bytes (65.8 MiB)
- SHA256: `654cfcb2e6ef72cfe2a1f0af6f9728711ccc61a4ec4a630173588a5f5741794d`
- Odin slot: **AP**

Steps: [odin/README.md](https://github.com/florojidfj/originos7-s20/blob/main/odin/README.md).

## What it is

vivo OriginOS 7 (`PD2609`, X500, `17.0.14.9.W10.V000L1`) on the Samsung Galaxy
S20 (`x1s`, Exynos 990). `vendor` and `odm` are the factory Samsung images for
`x1s`; `dtbo` comes from ArtisanROM Aether 4.0.2; `boot` is the kernel this
repository builds, pinned in `kernel/boot-pinned.txt`.

## Measurements

Every size comes from the build that made the zip: `reports/measure.txt` lists
the images, the trees and the budget, and `docs/ZIP.txt` holds the size and the
SHA256 of the zip. This page quotes no number of its own.

## Checks done in CI

- SELinux labels: the built `system.img` mounts with `mount -t erofs -o loop`
  and `getfattr` returns typed labels: `bin/app_process64` →
  `u:object_r:zygote_exec:s0`, `bin/toybox` → `u:object_r:toolbox_exec:s0`,
  `etc/selinux/plat_file_contexts` → `u:object_r:file_contexts_file:s0`,
  `framework/framework.jar` and `build.prop` → `u:object_r:system_file:s0`.
  The stock vivo image mounts the same way.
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
