# Install

**No build has booted on a phone yet.** These steps describe the method. The
first people to try it are testers, not users.

Version française, pour le propriétaire du téléphone, sans ordinateur :
[docs/INSTALL-FR.md](INSTALL-FR.md). Versión española:
[docs/INSTALL-ES.md](INSTALL-ES.md).

## Before you start

- Galaxy S20 SM-G980F or SM-G981B only, Exynos 990. `assets/updater-script`
  stops with `E3004` on any other model or device name, before the installer
  writes a byte. The installer itself then checks the size and the name of
  each partition.
- Bootloader unlocked (`OEM unlock` in developer settings).
- TWRP for `x1s` already flashed.
- Battery above 50 %.
- A microSD card or a USB OTG drive. The zip goes there, because the next step
  erases the internal storage.
- The Android 13 stock firmware for your model, kept on a PC, in case you must
  go back.

## What the zip writes

The installer writes `super`, then `boot`, then `dtbo`, and nothing else:

| Order | Write | Bytes written | Content |
|---|---|---|---|
| 1 | `super` | 9 382 658 048 | the whole super partition in one file: its table and the five partitions |
| 2 | `boot` | 67 108 864 | the kernel this repository builds, `kernel/out/<tag>/boot.img` |
| 3 | `dtbo` | 8 388 608 | ArtisanROM dtbo image |

The table inside `super.img` holds these five partitions, each size taken from
its image and rounded up to 1 MiB:

| Partition in the table | Content |
|---|---|
| `system` | OriginOS 7 system |
| `system_ext` | OriginOS 7 system_ext |
| `product` | OriginOS 7 product |
| `vendor` | factory Samsung vendor of `x1s` |
| `odm` | factory Samsung odm of `x1s` |

The super partition of the S20 holds 9 432 989 696 bytes; 48 MiB stay free
after the image. The installer writes the file in one pass, then reads the
partition back and compares it with `images.sha256`; it does the same for
`boot` and `dtbo`. It does **not** write the bootloader, the recovery,
`vbmeta`, `metadata`, the modem, EFS or any other partition.

The zip holds `FLASH-INFO.txt`, the same list with the exact byte size of every
write, and `images.sha256`, the size and SHA256 of every image file.

## Camera app

The system image carries **Open Camera 1.57**, a free app under GPLv3, in
`system/priv-app/OpenCamera/OpenCamera.apk`. It uses the standard Camera2 API, so
it goes through the Samsung `vendor` camera HAL. The vivo camera app is neither
removed nor replaced. Where the APK comes from, its sha256, and what depends on
the HAL: [CAMERA.md](CAMERA.md).

## Root

The zip carries **no root**. Pick one method after the flash, one only:

| Method | File to flash | Documented in |
|---|---|---|
| Magisk 31.1 | `boot-magisk-v31.1.img` | [ROOT.md](ROOT.md) §1 |
| APatch (KernelPatch) | `boot-apatch.img` | [ROOT.md](ROOT.md) §2 |
| KernelSU-Next 3.4.2 | the `boot.img` built with `ROOT_DRIVER=ksunext` | [ROOT.md](ROOT.md) §3 |
| ReSukiSU 4.2.0-rc3 | the `boot.img` built with `ROOT_DRIVER=resukisu` | [ROOT.md](ROOT.md) §4 |

Two roots on one `boot` partition fight over SELinux and the modules: install
one. To go back, flash `out/boot-stock.img` (or the copy the installer writes to
`/sdcard/OriginOS7-backup/`) on `Boot`, then uninstall the manager app.

## Step 1: download one file

The release gives **one** zip, no part, no join step. A zip over 2 GiB is served
by a direct link from the release page.

The publication `rom-v1` is in preparation: its link is not published yet.
The size and the SHA256 of the zip are written by the build in
[DOWNLOAD.md](DOWNLOAD.md) and in `docs/ZIP.txt`, and nowhere else.

- Build numbers: see [DOWNLOAD.md](DOWNLOAD.md), written by the build.

Optional check, in Termux:

```sh
sha256sum OriginOS7-S20.zip
```

The value must match the SHA256 line above.

## Step 2: put the zip on microSD or USB OTG

Copy `OriginOS7-S20.zip` to the microSD card or the USB OTG drive. Do not keep
the only copy in the internal storage: step 3 erases it.

## Step 3: Format Data first

1. Reboot to recovery: hold `Volume Up` + `Power`.
2. `Wipe` > `Format Data`, type `yes`.
3. Go back to the main menu. Do not reboot.

## Step 4: flash with TWRP

1. `Install`, select `OriginOS7-S20.zip` on the microSD or the USB drive.
2. Swipe to confirm.
3. The script does everything:
   - checks the model (SM-G980F / SM-G981B),
   - prints "Format Data already done? The boot and dtbo backup starts now.",
   - saves your current `boot` and `dtbo` to `/sdcard/OriginOS7-backup/`, and
     also to `/external_sd/OriginOS7-backup/` or `/usb-otg/OriginOS7-backup/`
     when that storage is mounted,
   - checks the real size of the `super` partition against `super.img`, before
     the first write,
   - writes `super.img` in one pass, then reads the partition back and compares
     its SHA256 with `images.sha256`,
   - writes `boot.img`, then `dtbo.img`, and reads both back,
   - prints `done: super, boot and dtbo are written and read back`.
4. When it ends, `Reboot` > `System`. That is the only reboot of the whole
   procedure.

The flash takes 10 to 20 minutes. First boot can take 10 minutes. The phone
may reboot once by itself. Do not unplug or lock the screen.

If the flash stops with an error, only what comes after the failed step is
missing. `super` is written first; `boot` and `dtbo` come last. The code and
the gesture for each case are in
[QUE-FAIRE-SI-CA-NE-DEMARRE-PAS.md](QUE-FAIRE-SI-CA-NE-DEMARRE-PAS.md),
chapter 11. The backups are already on the storage, and TWRP is still there.

## Rollback

The script saves these files before it writes anything:

```
/sdcard/OriginOS7-backup/boot.img
/sdcard/OriginOS7-backup/dtbo.img
/external_sd/OriginOS7-backup/        (when a microSD is mounted)
/usb-otg/OriginOS7-backup/            (when a USB drive is mounted)
```

To return to the previous boot:

1. TWRP > `Install` > `Install Image` > `boot.img` > target `Boot`.
2. Same with `dtbo.img` > target `Dtbo`.
3. `Wipe` > `Format Data`.
4. `Reboot` > `System`.

This restores the previous boot and dtbo. The system partitions keep the files
this ROM wrote.

To put the `super` table back to its stock sizes, flash
`OriginOS7-restore-super-x1s.zip` (69 622 bytes, https://gofile.io/d/kGb6kGYi).
It writes one file of 67 108 864 bytes and nothing else: the table comes back
with the five stock partitions and no data in them. The phone then has no
system and starts only TWRP, so reinstall `OriginOS7-S20.zip` over it. It does
not repair a `boot`, a `dtbo` or a `vendor` that was already overwritten.

For a full return, flash the Android 13 stock firmware for your exact model
(AP + BL + CP + CSC) with Odin: it rewrites the stock recovery and `vbmeta`
too, which this zip never touches.

## If it does not boot

- Nothing on screen: restore `boot.img` and `dtbo.img` from the backup.
- Samsung logo loop: SELinux labels or props. Save `recovery.log` from TWRP.
- vivo logo, then black: the vendor layer does not match the system.
- Send `recovery.log` and `/proc/last_kmsg` with the report.

Do not report a function as working until you use it on the phone.
