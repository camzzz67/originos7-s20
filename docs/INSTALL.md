# Installing OriginOS 7 on your S20 — the guide

This guide is for you, on your phone, in TWRP. It gives two routes: with a
microSD card or USB stick, and without a microSD card with a PC over USB. At
every step it says what you must see, and what to do if you do not see it.

Other languages: [Français](INSTALL-FR.md) · [Español](INSTALL-ES.md).

- Build numbers: see [DOWNLOAD.md](DOWNLOAD.md), written by the build.

Words used below:

- **a partition**: an area of the phone storage. Each area has a role.
- **`super`**: the large area that holds the system. It is split into
  sub-areas (`system`, `system_ext`, `product`, `vendor`, `odm`,
  `vendor_dlkm`). The zip replaces it whole.

---

## 0. Read first: the file and the state of the phone

The ROM zip is `OriginOS7-S20.zip`. Release **v4** was published on
15 December 2026:

- Release page: <https://github.com/camzzz67/originos7-s20/releases/tag/v4>
- Direct link (gofile): <https://gofile.io/d/Al1asg9Z>
- Size: **7 459 472 349 bytes** (6.95 GiB)
- SHA256: `08ff3bd76917cf9ba0632281da4271fbec96dd0b0ce625bb9a0242cec35283cc`
- MD5: `d57533ccc507f7793d268d3b59255720`

The zip is over 2 GiB, so it is not attached to the GitHub release. The release
page carries the link, the SHA256 and the MD5, and eight small assets:
`sha256.txt`, `sizes.txt`, `boot-stock.img`, `boot-magisk-v31.1.img`
(45 051 904 bytes) and four manager APKs (`Magisk-v31.1.apk`,
`KernelSU_Next_v3.4.2_33355-release.apk`,
`ReSukiSU_v4.2.0-rc3_35171-arm64-v8a-release.apk`,
`APatch_11307_6ccd02f_HEAD-release-signed.apk`).

The machine-readable record of the published zip is
[`docs/ZIP.txt`](ZIP.txt): `size`, `sha256`, `url`, `date`. `docs/DOWNLOAD.md`
§0b repeats the same lines and is rewritten by the build; when a page and
`ZIP.txt` differ, `ZIP.txt` is the reference. What the zip contains and what was
checked is in [`RELEASE-V4.md`](RELEASE-V4.md).

**The phone starts from the state left by the tests:** data formatted, TWRP
from ArtisanROM installed, and nothing else. There is no Android system to fall
back on and no Evolution X installation on the phone.

Before you flash:

- Get `OriginOS7-S20.zip` from the link above, or use a copy you already have.
- Check its size and its SHA256 against `ZIP.txt` (or §0b of
  `DOWNLOAD.md`). If the values are missing or differ, **stop**. Flash nothing,
  format nothing.

---

## 1. What you need before you start

| Item | Why | What you get if it is missing |
|---|---|---|
| `OriginOS7-S20.zip` with its size and SHA256 (`ZIP.txt`) | the ROM to install | nothing to flash |
| A microSD card or a USB stick, **or** a PC with a USB cable | the zip must survive `Format Data` | see the route that fits your hardware, section 2A or 2B |
| TWRP from ArtisanROM, already installed | the screen where everything happens | — |
| Battery above 50 % | a flash takes 10 to 20 minutes | a stop in the middle leaves one area written |
| A PC with Odin and the factory firmware `G981BXXHYB1` (CSC `BOG`) | the way back to the factory system (section 4.4) | you cannot return to stock without it |
| The Magisk app `.apk` (optional) | to put root back (section 5) | root lost until you get the app again |

Check the hash without a computer: TWRP > `Advanced` > `Terminal`.

- With a card: `sha256sum /external_sd/OriginOS7-S20.zip`
- Without a card, internal storage: `sha256sum /sdcard/OriginOS7-S20.zip`

The result must equal the `sha256` line of `docs/ZIP.txt`. If it differs, do not
flash.

### What the zip writes, and what it leaves alone

**Erased or overwritten:**

- All internal storage: your files, photos, apps and settings. `Format Data`
  erases it.
- The `super` partition: the zip writes `super.img` over it in one pass, table
  included. The image is **9 382 658 048 bytes** and holds **six** logical
  partitions: `system` (6 886 363 136 bytes), `system_ext` (351 412 224),
  `product` (588 525 568), `vendor` (1 072 431 104), `odm` (540 672) and
  `vendor_dlkm` (4 096). The `super` partition is **9 437 184 000 bytes**, so
  **52 MiB** (54 525 952 bytes) stay free at the end.
- The `boot` partition: the image inside the zip is **44 994 560 bytes**,
  SHA256 `a2b42d10a308cd720b14b54949575ddb5e9dd786a05e38f81a873e28bf1e24ff`.
- The `dtbo` partition: the image inside the zip is **8 388 608 bytes**, SHA256
  `fe86294dc505eacafa5d5a8d372f7c68853c965ab91a48896e7da2b4f3ac4699`.
- The existing root: `boot` is rewritten, so the root is gone (section 5).

The write order is: `super`, then `boot`, then `dtbo`.

**Not erased:**

- TWRP. The zip never writes the recovery, so TWRP stays available after the
  flash.
- The bootloader, `vbmeta`, the modem and the SIM information.
- A microSD card or USB stick, if you use one.
- The rest of what is on the PC.

---

## 2. The steps in TWRP

### 2A. With a microSD card or USB stick

#### 2A.1 Copy the zip to the card

Copy `OriginOS7-S20.zip` to the card (or the USB stick). Do not leave your only
copy in internal storage.

**You must see**: the file on the card, with the size shown in `ZIP.txt`.

**If it is not that**: copy it again. A file cut in the middle is the first
cause of a half-done flash.

#### 2A.2 Enter TWRP

Turn the phone off. Hold `Volume Up` + `Power` until the TWRP screen.

**You must see**: the TWRP menu with `Install`, `Wipe`, `Backup`, `Restore`,
`Mount`, `Advanced`, `Reboot`.

**If it is not that**:

- Black screen: hold `Volume Down` + `Power` for 7 seconds to turn it off, then
  try again.
- Samsung screen in a loop: hold `Volume Up` + `Power` longer.
- Blue Odin screen (`Downloading… Do not turn off target`): hold `Volume Down`
  + `Power` for 7 seconds, then do `Volume Up` + `Power` again.

#### 2A.3 Back up `boot` and `dtbo`

`Backup` > tick `Boot` and `Dtbo`, nothing else > `Storage` > `Micro SD card` >
swipe to confirm.

**You must see**: a progress line, then `Backup completed`. The files
`boot.emmc.win` and `dtbo.emmc.win` are in `TWRP/BACKUPS/<number>/<date>/`.

**If it is not that**: continue. The zip also saves `boot` and `dtbo` to
`/sdcard/OriginOS7-backup/`. Do not format the card before the end.

#### 2A.4 Format the data

`Wipe` > `Format Data` > type `yes` > confirm.

**You must see**: several format lines, then `Done.`, and the menu again.

**If you do not see `Done`**: do not reboot. Do `Wipe` > `Format Data` again. A
half-done format blocks the boot for a reason unrelated to the ROM.

After this step, stay in TWRP. Do not reboot yet.

#### 2A.5 Install the zip

`Install` > pick `OriginOS7-S20.zip` on the microSD card or USB stick > swipe to
confirm.

**You must see, in this order:**

1. A logo drawn in characters, then lines of text.
2. The model check: `SM-G980F` or `SM-G981B` accepted. Any other model stops
   before writing anything.
3. `backup of boot and dtbo to /sdcard/OriginOS7-backup`, then `backup done`.
   This is the installer's own backup of `boot` and `dtbo`. A copy also goes to
   the microSD card when one is mounted.
4. `running check-super.sh`, then the `super` size check:
   `super size check: partition 9437184000 bytes, image 9382658048 bytes`, then
   `super size check: ok, 52 MiB stay free`.
5. `running install-logical.sh`, then the write and read-back of `super.img`:
   `writing super.img to /dev/block/by-name/super`, `read back ok: super,
   9382658048 bytes`. The image holds the six logical partitions listed in
   section 1.
6. `writing boot.img (44994560 bytes)`, `writing dtbo.img (8388608 bytes)`, then
   `read back ok: boot, 44994560 bytes, sha256 …` and `read back ok: dtbo,
   8388608 bytes, sha256 …`.
7. `done: super, boot and dtbo are written and read back`. Allow 10 to 20
   minutes.

The partition size and the hashes of your exact zip are also written in
`FLASH-INFO.txt` inside the zip.

During the flash: do not lock the screen, do not unplug anything, do not press
any button.

**If an error message appears**: only what comes after the failed step is
missing. TWRP answers and the backups are on the card. The code shown and the
action are in `docs/QUE-FAIRE-SI-CA-NE-DEMARRE-PAS.md`, chapter 11. Go to
section 3, then section 4.

#### 2A.6 Reboot

When the screen shows `Done` and returns the menu: `Reboot` > `System`.

**You must see**: the screen goes black. That is normal (section 3).

**If TWRP says "No OS installed"**: the zip did not finish. Do not boot, redo
2A.4 and 2A.5 after checking the hash. If it happens again, go to section 4.

### 2B. Without a microSD card: PC and USB cable

This route gives the same result. It needs a PC, a USB data cable, and TWRP's
USB transfer (`Mount` > `Enable MTP`) or `adb`.

Important: `Format Data` erases the zip from internal storage. You copy it once
to check it, then again from the PC after `Format Data`.

#### 2B.1 Enter TWRP and connect the PC

Enter TWRP as in 2A.2. Plug the phone into the PC with the USB cable. In TWRP,
use `Mount` > `Enable MTP` so the PC sees the phone's internal storage.

**You must see**: the phone's internal storage on the PC.

**If it is not that**: try another USB cable or port; in TWRP check that `Data`
and `Internal Storage` are mounted.

#### 2B.2 Copy the zip to internal storage

Copy `OriginOS7-S20.zip` from the PC to the root of internal storage:
`/sdcard/OriginOS7-S20.zip` (shown as the phone's internal storage / `Internal
storage` on the PC). With `adb`, the same command is:

```sh
adb push OriginOS7-S20.zip /sdcard/
```

**You must see**: `/sdcard/OriginOS7-S20.zip` with the size shown in `ZIP.txt`.

#### 2B.3 Verify the hash

TWRP > `Advanced` > `Terminal`:

```sh
sha256sum /sdcard/OriginOS7-S20.zip
```

**You must see**: the SHA256 of `docs/ZIP.txt`
(`08ff3bd76917cf9ba0632281da4271fbec96dd0b0ce625bb9a0242cec35283cc` for v4). If
it differs, copy the file again.

#### 2B.4 Back up `boot` and `dtbo`, then move the backup to the PC

`Backup` > tick `Boot` and `Dtbo`, nothing else > `Storage` > `Internal Storage`
> swipe to confirm. (A USB stick in OTG is also fine: choose `USB OTG`.)

**You must see**: `Backup completed`, with the files `boot.emmc.win` and
`dtbo.emmc.win` in `TWRP/BACKUPS/<number>/<date>/`.

Now copy that backup folder from the phone to the PC over USB before the next
step. With MTP: copy `TWRP/BACKUPS` from internal storage to a folder on the PC.
With `adb`:

```sh
adb pull /sdcard/TWRP/BACKUPS
```

`Format Data` erases anything left on internal storage, including this backup.
A backup that is still on the phone will not survive.

#### 2B.5 Format the data

`Wipe` > `Format Data` > type `yes` > confirm.

**You must see**: several format lines, then `Done.`, and the menu again.

This step erases all internal storage, including `/sdcard/OriginOS7-S20.zip` and
any backup left there. TWRP itself, the bootloader and `vbmeta` are not erased.

After this step, stay in TWRP. Do not choose `System`.

#### 2B.6 Reboot into recovery, then copy the zip again

`Reboot` > `Recovery` (not `System`).

**Why this reboot is needed**: `Format Data` creates a new data filesystem.
TWRP must restart to mount the new `Data` and to give the PC USB/MTP access to
it again. Without this restart, the PC usually does not see internal storage,
and the zip cannot be copied.

**You must see**: the TWRP menu again.

Then:

1. Connect the USB cable and use `Mount` > `Enable MTP`.
2. Copy `OriginOS7-S20.zip` from the PC to the root of internal storage again:
   `/sdcard/OriginOS7-S20.zip`. With `adb`: `adb push OriginOS7-S20.zip
   /sdcard/`.
3. Verify the hash again: `Advanced` > `Terminal`, then `sha256sum
   /sdcard/OriginOS7-S20.zip`. It must match `docs/ZIP.txt` again.
4. Disconnect the USB cable after the copy is complete.

#### 2B.7 Install the zip

`Install` > pick `OriginOS7-S20.zip` (in `/sdcard/`) > swipe to confirm.

**You must see**: the same messages as in 2A.5, in the same order:

1. The logo in characters and text lines.
2. Model `SM-G980F` or `SM-G981B` accepted; any other model stops before writing.
3. `backup of boot and dtbo to /sdcard/OriginOS7-backup`, `backup done`.
4. `running check-super.sh`, then `super size check: partition 9437184000
   bytes, image 9382658048 bytes`, `super size check: ok, 52 MiB stay free`.
5. `running install-logical.sh`, then `writing super.img to
   /dev/block/by-name/super`, `read back ok: super, 9382658048 bytes`.
6. `writing boot.img (44994560 bytes)`, `writing dtbo.img (8388608 bytes)`,
   `read back ok: boot, 44994560 bytes, sha256 …`, `read back ok: dtbo,
   8388608 bytes, sha256 …`.
7. `done: super, boot and dtbo are written and read back`. Allow 10 to 20
   minutes.

The write order is: `super`, then `boot`, then `dtbo`.

The installer's own backup stays in `/sdcard/OriginOS7-backup/` (`boot.img` and
`dtbo.img`). Copy it to the PC before you leave TWRP if you want a copy off the
phone.

Then reboot as in 2A.6: `Reboot` > `System`.

---

## 3. The first boot

The times below are normal ranges for a first boot of this size, not a
guarantee for this phone.

| What you see | How long it is normal |
|---|---|
| Black screen, nothing at all | 30 to 60 seconds |
| Logo, then animation | 5 to 15 minutes |
| The phone reboots once on its own | normal, once |
| Logo that stays without moving | wait 15 minutes before you worry |

Do not force a reboot before 15 minutes. Do not press buttons for no reason. Do
not remove the SD card or unplug anything while the phone is booting.

After 15 minutes without a change, you can force one reboot (`Volume Down` +
`Power` for 7 seconds, then a normal start). If the logo returns and stays, go
to section 4. TWRP is still there.

---

## 4. Getting out of a block: rollback

Do the steps in this order. Stop as soon as the phone starts normally or is back
on the factory system.

### 4.1 Get back into TWRP

Hold `Volume Down` + `Power` for 7 seconds to turn it off. Then `Volume Up` +
`Power`.

**You must see**: the TWRP menu.

**If you only see the blue Odin screen**: `Volume Down` + `Power` for 7 seconds,
then `Volume Up` + `Power` right after. Try twice.

**If the screen stays black even after holding `Volume Up` + `Power` for 20
seconds**: go to 4.4. You need a PC and Odin.

### 4.2 Restore `boot` and `dtbo` from the TWRP backup

`Restore` > pick the backup of the day > tick `Boot` and `Dtbo` only > swipe to
restore.

**You must see**: `Restore completed`.

That puts back the boot areas from before. It does not put the system back: the
`super` partition keeps the files written by the ROM. Restoring `boot` and
`dtbo` alone is not a full return to a previous system.

If you have no TWRP backup: TWRP can restore the backup made just before the
flash (step 2A.3 or 2B.4). Also, the ROM zip saved `boot.img` and `dtbo.img` in
`/sdcard/OriginOS7-backup/`. Use them with `Install` > `Install Image`, target
`Boot` for one, `Dtbo` for the other. These are the ROM images, not the ones
from before.

**Do not pick the wrong target.** `boot.img` goes to `Boot`, `dtbo.img` goes to
`Dtbo`. An image written to the wrong area damages the boot.

### 4.3 Put the partition table back: `OriginOS7-restore-super-x1s.zip`

This is for a `super` partition that is unreadable, empty or at the wrong
sizes, and for a ROM zip that refuses to install. The repository provides:
`OriginOS7-restore-super-x1s.zip`, 69 622 bytes, at
<https://gofile.io/d/kGb6kGYi>, SHA256
`7ea78178791d2817442d6e79d2ec9746275451086cb420b4e860a12f1ea4d03d`.

It puts the `super` table back as the repository defines it: five logical
partitions at their original sizes, with no data inside. It starts nothing by
itself. After it, install the ROM zip again, or use 4.4.

TWRP > `Install` > pick `OriginOS7-restore-super-x1s.zip` > swipe to confirm.

**You must see**: the model check, then the backup of `boot` and `dtbo`, then
the write of `super` and a read-back.

**After this file, there is no system at all.** The table is there, the files
are not: the phone can only start into TWRP. That is intended. Do not turn it
off thinking it is dead.

This file does not repair everything:

- It does NOT repair the phone's partition table (GPT). If TWRP no longer lists
  `boot`, `dtbo` or `super` in `Mount`, use 4.4. Do not tick `Repartition` in
  Odin without the exact PIT file.
- It never writes the recovery, the bootloader, the modem or `vbmeta`.

### 4.4 Full way back: Odin with the factory firmware `G981BXXHYB1` (CSC `BOG`)

The ROM zip never writes TWRP, so TWRP remains available after a ROM install.
Restoring the TWRP backup of `boot` and `dtbo` (4.2) reverts the boot images, but
only Odin with the factory firmware restores the factory system, `super` table
and stock recovery.

1. On a Windows PC, install the Samsung USB drivers and open Odin.
2. Download the exact factory firmware for your model: **`G981BXXHYB1`**, CSC
   **`BOG`**. Check that the model is `SM-G981B` (or `SM-G980F` if that is your
   phone) before flashing.
3. Unpack the firmware: you get `BL`, `AP`, `CP` and `CSC` files.
4. Turn the phone off. Download mode: `Volume Down` + `Power`, then `Volume Up`
   when the warning appears.
5. In Odin, tick only `Auto Reboot` and `F. Reset Time`. Untick `Nand Erase` and
   `Re-Partition`. Load `BL`, `AP`, `CP` and `CSC` in their boxes. Use `CSC`,
   not `HOME_CSC`, for a clean return.
6. Connect the phone; Odin must show a blue `ID:COM` box. Touch `Start`, wait for
   `PASS!`, and do not unplug.

The phone reboots on the factory firmware. First boot takes several minutes.
Flashing stock firmware replaces TWRP with the stock recovery; to install this
ROM again, put TWRP back with the ArtisanROM package first.

---

## 5. Root (optional, after the ROM starts)

The zip contains no root. Do not mix two root methods.

Release v4 attaches `boot-magisk-v31.1.img` (45 051 904 bytes, SHA256
`6bd7d705b85e629329bbc0f72f793ca2eaa9f54253b3110b5fe0fe2bf588b4b4`) and
`Magisk-v31.1.apk`. To install Magisk: after the ROM has started once, reboot
to TWRP > `Install` > `Install Image` > `boot-magisk-v31.1.img` > target `Boot`,
then install `Magisk-v31.1.apk`. Or let the Magisk app patch the `boot.img`
from inside the ROM zip and flash the patched file to `Boot`.

Root images are tied to the exact ROM build. Never reuse a file made for
another version. Keep a copy of the ROM zip on the phone or PC: its `boot.img`
is the rollback. Use `boot-stock.img` from the release page as another copy.

KernelSU-Next and ReSukiSU need a kernel built with their driver
(`ROOT_DRIVER=ksunext` or `ROOT_DRIVER=resukisu`); the published v4 boot images
are the unrooted build and the Magisk build. See [ROOT.md](ROOT.md).

---

## 6. What the ROM is

- It is a port: the vivo X500 system on the Samsung `x1s` hardware layer of
  ArtisanROM, not a stock Samsung build.
- The zip writes `super.img` (9 382 658 048 bytes, six logical partitions),
  `boot.img` (44 994 560 bytes) and `dtbo.img` (8 388 608 bytes). It does not
  write `vbmeta`, the bootloader, the recovery, the modem or EFS.
- The installer checks the model, the size of `super` before the first write,
  and reads back the SHA256 of `super`, `boot` and `dtbo` after writing.
- Play Store is placed in `product` at build time; it cannot be added cleanly
  after the first boot.
- The camera app is **Open Camera 1.57** in `system/priv-app/OpenCamera`.
- There is no in-place update. A new version means flashing again.

Whether the system starts, and which functions work on a given phone, depend on
the phone and are not promised by this guide.

Keep the factory firmware `G981BXXHYB1`/`BOG`, Odin and the ROM zip at hand. The
way back is section 4.

---

## 7. If you have a computer at hand: one diagnostic command

The repository has a tool that reads the phone and writes **one file** that
explains what happened. It flashes nothing, formats nothing, reboots nothing.

1. Download the repository from GitHub (green `Code` button > `Download ZIP`)
   and unpack it.
2. Plug the phone in over USB with USB debugging on.
3. Open a terminal in the unpacked folder and run:

```sh
cd originos7-s20 && sh tools/diag/diag.sh --wait 900
```

On Windows, use Git Bash or WSL, with `adb` installed.

**You get**: `runs/diag-<date>.txt`, with the conclusion at the top: what
worked, what failed, the first likely cause, and the next action. It replaces
your serial number, IMEI and address with `[MASQUE]`, so you can share it.
`--wait 900` waits up to 15 minutes for the phone.

If the report does not exist after the command finishes, the phone never
answered: read the message on screen.
