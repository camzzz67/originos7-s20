# Installing OriginOS 7 on your S20

This guide covers installation in TWRP. It gives two routes: with a microSD card or a USB stick, and without a microSD card using a PC over USB. Each step states what you must see and what to do if the result differs.

Other languages: [Français](INSTALL-FR.md) · [Español](INSTALL-ES.md).

- Build numbers: see [DOWNLOAD.md](DOWNLOAD.md), written by the build.

Terms used below:

- **partition**: an area of the phone storage. Each area has a role.
- **`super`**: the large area that holds the system. It is divided into sub-areas (`system`, `system_ext`, `product`, `vendor`, `odm`). The zip replaces it in full.

---

## 0. Read first: the file and the state of the phone

The ROM zip is `OriginOS7-S20.zip`. The published file is recorded in [`docs/ZIP.txt`](ZIP.txt): `size`, `sha256`, `url`, `date`. The current published zip is **v7**. It carries the repository's tested installer, and its `FLASH-INFO.txt` starts with `FORMAT=1` and lists five `PARTITION` lines. The older v6 carries the old installer: do not flash v6 with this guide. If `FLASH-INFO.txt` does not start with `FORMAT=1`, stop.

The zip is larger than 2 GiB, so it is not attached to the GitHub release. The release page carries the link, the SHA256 and the MD5, plus small assets (`sha256.txt`, `sizes.txt`, `boot-stock.img`, `boot-magisk-v31.1.img` and the manager APKs).

The machine-readable record of the published zip is [`docs/ZIP.txt`](ZIP.txt). `docs/DOWNLOAD.md` §0b repeats the same lines and is rewritten by the build. When a page and `ZIP.txt` differ, `ZIP.txt` is the reference. The contents of the zip and the checks performed on it are on the release page and in `FLASH-INFO.txt`.

**The phone starts from the state left by the tests:** data formatted, TWRP from ArtisanROM installed, and nothing else. No Android system is available as a fallback, and Evolution X is not installed.

Before you flash:

- Get `OriginOS7-S20.zip` from the link above, or use a copy you already have.
- Check its size and SHA256 against `ZIP.txt` (or §0b of `DOWNLOAD.md`). If a value is missing or differs, **stop**. Flash nothing and format nothing.

---

## 1. What you need before you start

| Item | Purpose | Result if missing |
|---|---|---|
| `OriginOS7-S20.zip` with its size and SHA256 (`ZIP.txt`) | the ROM to install | nothing to flash |
| A microSD card or a USB stick, **or** a PC with a USB cable | the zip must survive `Format Data` | use route 2A or 2B according to your hardware |
| TWRP from ArtisanROM, already installed | the environment for every operation | — |
| Battery above 50 % | a flash takes 10 to 20 minutes | an interruption leaves one area written |
| A PC with Odin and factory firmware `G981BXXHYB1` (CSC `BOG`) | recovery to the factory system (section 4.4) | no return to stock firmware |
| The Magisk app `.apk` (optional) | restore root (section 5) | root remains unavailable until you get the app again |

Check the hash without a computer: TWRP > `Advanced` > `Terminal`.

- With a card: `sha256sum /external_sd/OriginOS7-S20.zip`
- Without a card, in internal storage: `sha256sum /sdcard/OriginOS7-S20.zip`

The result must equal the `sha256` line of `docs/ZIP.txt`. If it differs, do not flash.

### What the zip writes, and what it leaves alone

**Erased or overwritten:**

- All internal storage: files, photos, apps and settings. `Format Data` erases it.
- The `super` partition: the zip writes `super.img` over it in one pass, table included. The image holds **five** logical partitions: `system`, `system_ext`, `product`, `vendor` and `odm`, all in `group_basic`. The exact sizes are in `FLASH-INFO.txt` and `images.sha256`; do not use a size from an older guide. The `super` partition is **9 437 184 000 bytes**, and the group maximum is **9,432,989,696 bytes**.
- The `boot` partition: the image inside the zip is written after `super`; its size and SHA256 are in `FLASH-INFO.txt` and `images.sha256`.
- The `dtbo` partition: the image inside the zip is written after `boot`; its size and SHA256 are in `FLASH-INFO.txt` and `images.sha256`.
- Existing root: `boot` is overwritten, so root is removed (section 5).

The installer first backs up `boot` and `dtbo`, then writes `super`, then `boot`, then `dtbo`.

**Not erased:**

- TWRP. The zip never writes the recovery, so TWRP remains available after the flash.
- The bootloader, `vbmeta`, the modem and the SIM information.
- A microSD card or USB stick, when used.
- Other files on the PC.

---

## 2. The steps in TWRP

### 2A. With a microSD card or USB stick

#### 2A.1 Copy the zip to the card

Copy `OriginOS7-S20.zip` to the card or USB stick. Do not keep your only copy in internal storage.

**You must see**: the file on the card, with the size shown in `ZIP.txt`.

**If it is not that**: copy it again. A truncated file is the first cause of an incomplete flash.

#### 2A.2 Enter TWRP

Turn the phone off. Hold `Volume Up` + `Power` until the TWRP screen.

**You must see**: the TWRP menu with `Install`, `Wipe`, `Backup`, `Restore`, `Mount`, `Advanced`, `Reboot`.

**If it is not that**:

- Black screen: hold `Volume Down` + `Power` for 7 seconds to turn off the phone, then try again.
- Samsung screen in a loop: hold `Volume Up` + `Power` longer.
- Blue Odin screen (`Downloading… Do not turn off target`): hold `Volume Down` + `Power` for 7 seconds, then hold `Volume Up` + `Power` again.

#### 2A.3 Back up `boot` and `dtbo`

`Backup` > tick `Boot` and `Dtbo`, nothing else > `Storage` > `Micro SD card` > swipe to confirm.

**You must see**: a progress line, then `Backup completed`. The files `boot.emmc.win` and `dtbo.emmc.win` are in `TWRP/BACKUPS/<number>/<date>/`.

**If it is not that**: continue. The zip also saves `boot` and `dtbo` to `/sdcard/OriginOS7-backup/`. Do not format the card before the end.

#### 2A.4 Format the data

`Wipe` > `Format Data` > type `yes` > confirm.

**You must see**: several format lines, then `Done.`, and the menu again.

**If you do not see `Done`**: do not reboot. Run `Wipe` > `Format Data` again. A half-completed format blocks boot for a reason unrelated to the ROM.

After this step, stay in TWRP. Do not reboot yet.

#### 2A.5 Install the zip

`Install` > select `OriginOS7-S20.zip` on the microSD card or USB stick > swipe to confirm.

**You must see, in this order:**

1. A logo drawn in characters, then lines of text.
2. The model check: `SM-G980F` or `SM-G981B` accepted. Any other model stops before writing anything.
3. `backup of boot and dtbo to /sdcard/OriginOS7-backup`, then `backup done`. This is the installer's own backup of `boot` and `dtbo`. The installer writes only `/sdcard/OriginOS7-backup`; if `/sdcard` is not mounted it uses `/tmp/OriginOS7-backup`. It does not copy to the microSD card.
4. `running check-super.sh`, then `super size check: partition <real> bytes, image <zip> bytes`, then `super size check: ok, <n> MiB stay free`.
5. `running install-logical.sh`, then the write and read-back of `super.img`: `writing super.img to /dev/block/by-name/super`, `read back ok: super, <zip> bytes`. The image holds the five logical partitions listed in section 1.
6. `writing boot.img (<bytes> bytes)`, `writing dtbo.img (<bytes> bytes)`, then `read back ok: boot, <bytes> bytes, sha256 …` and `read back ok: dtbo, <bytes> bytes, sha256 …`.
7. `done: super, boot and dtbo are written and read back`. The flash takes 10 to 20 minutes.

`FLASH-INFO.txt` inside the zip also gives the partition size and the hashes of your exact zip.

During the flash: do not lock the screen, do not unplug anything, and do not press any button.

**If an error message appears**: only the steps after the failed step are missing. TWRP still responds and the backups are in `/sdcard/OriginOS7-backup` (or `/tmp/OriginOS7-backup`). The installer refuses before writing with codes `10`, `11`, `12` (super partition too small, missing or unreadable), `13`, `14`, `15` (FLASH-INFO or table mismatch), `47`, `48`, `49` (the same checks in `install-logical.sh`), `35` (a logical partition is too small), `36` (boot or dtbo write failed) and `39` (backup failed). On the published v9, code `13` can also be the old `check-super.sh` comparing a byte size above 2^31 in 32-bit shell arithmetic: `system=7374635008` becomes negative and prints `super size check: FLASH-INFO PARTITION system is zero`; the old `install-logical.sh` has the same bug at code `47`. Section 6.1 of `docs/FLASH-PLAN.md` explains the cause and the TWRP workaround, which does not modify the zip or `images.sha256`. Section 11 of `docs/QUE-FAIRE-SI-CA-NE-DEMARRE-PAS.md` gives the action for the code shown. Go to section 3, then section 4.

#### 2A.6 Reboot

When the screen shows `Done` and returns to the menu: `Reboot` > `System`.

**You must see**: the screen turns black. This is normal (section 3).

**If TWRP says "No OS installed"**: the zip did not finish. Do not boot. Repeat 2A.4 and 2A.5 after checking the hash. If it happens again, go to section 4.

### 2B. Without a microSD card: PC and USB cable

This route gives the same result. It needs a PC, a USB data cable, and TWRP USB transfer (`Mount` > `Enable MTP`) or `adb`.

Important: `Format Data` erases the zip from internal storage. Copy it once to check it, then copy it again from the PC after `Format Data`.

#### 2B.1 Enter TWRP and connect the PC

Enter TWRP as in 2A.2. Connect the phone to the PC with the USB cable. In TWRP, use `Mount` > `Enable MTP` so the PC sees the phone's internal storage.

**You must see**: the phone's internal storage on the PC.

**If it is not that**: try another USB cable or port. In TWRP, check that `Data` and `Internal Storage` are mounted.

#### 2B.2 Copy the zip to internal storage

Copy `OriginOS7-S20.zip` from the PC to the root of internal storage: `/sdcard/OriginOS7-S20.zip` (shown as the phone's internal storage on the PC). With `adb`, run:

```sh
adb push OriginOS7-S20.zip /sdcard/
```

**You must see**: `/sdcard/OriginOS7-S20.zip` with the size shown in `ZIP.txt`.

#### 2B.3 Verify the hash

TWRP > `Advanced` > `Terminal`:

```sh
sha256sum /sdcard/OriginOS7-S20.zip
```

**You must see**: the SHA256 from `docs/ZIP.txt`. If it differs, copy the file again.

#### 2B.4 Back up `boot` and `dtbo`, then move the backup to the PC

`Backup` > tick `Boot` and `Dtbo`, nothing else > `Storage` > `Internal Storage` > swipe to confirm. A USB stick in OTG also works: select `USB OTG`.

**You must see**: `Backup completed`, with `boot.emmc.win` and `dtbo.emmc.win` in `TWRP/BACKUPS/<number>/<date>/`.

Copy that backup folder from the phone to the PC over USB before the next step. With MTP, copy `TWRP/BACKUPS` from internal storage to a folder on the PC. With `adb`:

```sh
adb pull /sdcard/TWRP/BACKUPS
```

`Format Data` erases everything left in internal storage, including this backup. A backup left on the phone does not survive.

#### 2B.5 Format the data

`Wipe` > `Format Data` > type `yes` > confirm.

**You must see**: several format lines, then `Done.`, and the menu again.

This step erases all internal storage, including `/sdcard/OriginOS7-S20.zip` and any backup left there. TWRP, the bootloader and `vbmeta` are not erased.

After this step, stay in TWRP. Do not select `System`.

#### 2B.6 Reboot into recovery, then copy the zip again

`Reboot` > `Recovery`, not `System`.

**Reason for this reboot**: `Format Data` creates a new data filesystem. TWRP must restart to mount the new `Data` and to restore PC USB/MTP access. Without this restart, the PC usually loses access to internal storage and the zip cannot be copied.

**You must see**: the TWRP menu again.

Then:

1. Connect the USB cable and use `Mount` > `Enable MTP`.
2. Copy `OriginOS7-S20.zip` from the PC to the root of internal storage again: `/sdcard/OriginOS7-S20.zip`. With `adb`: `adb push OriginOS7-S20.zip /sdcard/`.
3. Verify the hash again: `Advanced` > `Terminal`, then `sha256sum /sdcard/OriginOS7-S20.zip`. It must match `docs/ZIP.txt`.
4. Disconnect the USB cable after the copy completes.

#### 2B.7 Install the zip

`Install` > select `OriginOS7-S20.zip` in `/sdcard/` > swipe to confirm.

**You must see**: the same messages as 2A.5, in the same order. The installer first backs up `boot` and `dtbo`, then writes `super`, then `boot`, then `dtbo`.

The installer's own backup remains in `/sdcard/OriginOS7-backup/` (`boot.img` and `dtbo.img`). Copy it to the PC before leaving TWRP if you want a copy off the phone.

Then reboot as in 2A.6: `Reboot` > `System`.

---

## 3. The first boot

The ranges below are normal first-boot times for an image of this size. They are not a guarantee for this phone.

| What you see | Normal duration |
|---|---|
| Black screen, nothing at all | 30 to 60 seconds |
| Logo, then animation | 5 to 15 minutes |
| The phone reboots once on its own | normal, once |
| Logo that stays still | wait 15 minutes before acting |

Do not force a reboot before 15 minutes. Do not press buttons without reason. Do not remove the SD card or unplug anything while the phone boots.

After 15 minutes with no change, you may force one reboot (`Volume Down` + `Power` for 7 seconds, then a normal start). If the logo returns and stays, go to section 4. TWRP is still available.

---

## 4. Getting out of a block: rollback

Follow these steps in order. Stop as soon as the phone starts normally or returns to the factory system.

### 4.1 Get back into TWRP

Hold `Volume Down` + `Power` for 7 seconds to turn the phone off. Then hold `Volume Up` + `Power`.

**You must see**: the TWRP menu.

**If you only see the blue Odin screen**: hold `Volume Down` + `Power` for 7 seconds, then `Volume Up` + `Power` immediately after. Try twice.

**If the screen stays black after holding `Volume Up` + `Power` for 20 seconds**: go to 4.4. You need a PC and Odin.

### 4.2 Restore `boot` and `dtbo` from the TWRP backup

`Restore` > select the backup of the day > tick `Boot` and `Dtbo` only > swipe to restore.

**You must see**: `Restore completed`.

This restores the previous boot areas. It does not restore the system: the `super` partition keeps the files written by the ROM. Restoring `boot` and `dtbo` alone is not a full return to a previous system.

With no TWRP backup: TWRP can restore the backup made just before the flash (step 2A.3 or 2B.4). The ROM zip also saved `boot.img` and `dtbo.img` in `/sdcard/OriginOS7-backup/`. Use them with `Install` > `Install Image`, target `Boot` for one and `Dtbo` for the other. These are the ROM images, not the previous images.

**Do not pick the wrong target.** `boot.img` goes to `Boot`; `dtbo.img` goes to `Dtbo`. An image written to the wrong area damages the boot.

### 4.3 Restore the partition table: `OriginOS7-restore-super-x1s.zip`

Use this file when the `super` partition is unreadable, empty or has the wrong sizes, or when the ROM zip refuses to install. The repository provides `OriginOS7-restore-super-x1s.zip`, 69 622 bytes, at <https://gofile.io/d/kGb6kGYi>, SHA256 `7ea78178791d2817442d6e79d2ec9746275451086cb420b4e860a12f1ea4d03d`.

It restores the `super` table as the repository defines it: five logical partitions at their original sizes, with no data inside. It starts nothing by itself. After it, install the ROM zip again or use 4.4.

TWRP > `Install` > select `OriginOS7-restore-super-x1s.zip` > swipe to confirm.

**You must see**: the model check, then the backup of `boot` and `dtbo`, then the write of `super` and a read-back.

**After this file, no system remains.** The table exists; the files do not. The phone can start only into TWRP. This is intended. Do not turn it off assuming it is dead.

This file does not repair everything:

- It does **not** repair the phone partition table (GPT). If TWRP no longer lists `boot`, `dtbo` or `super` in `Mount`, use 4.4. Do not tick `Repartition` in Odin without the exact PIT file for your model.
- It never writes the recovery, the bootloader, the modem or `vbmeta`.

### 4.4 Full return: Odin with factory firmware `G981BXXHYB1` (CSC `BOG`)

The ROM zip never writes TWRP, so TWRP remains available after a ROM install. Restoring the TWRP backup of `boot` and `dtbo` (4.2) reverts the boot images. Only Odin with the factory firmware restores the factory system, `super` table and stock recovery.

1. On a Windows PC, install the Samsung USB drivers and open Odin.
2. Download the exact factory firmware for your model: **`G981BXXHYB1`**, CSC **`BOG`**. Check that the model is `SM-G981B` (or `SM-G980F` if that is your phone) before flashing.
3. Unpack the firmware: you get `BL`, `AP`, `CP` and `CSC` files.
4. Turn the phone off. Download mode: hold `Volume Down` + `Power`, then press `Volume Up` when the warning appears.
5. In Odin, tick only `Auto Reboot` and `F. Reset Time`. Untick `Nand Erase` and `Re-Partition`. Load `BL`, `AP`, `CP` and `CSC` in their boxes. Use `CSC`, not `HOME_CSC`, for a clean return.
6. Connect the phone. Odin must show a blue `ID:COM` box. Press `Start`, wait for `PASS!`, and do not unplug.

The phone reboots on the factory firmware. First boot takes several minutes. Stock firmware replaces TWRP with the stock recovery. To install this ROM again, reinstall TWRP with the ArtisanROM package first.

---

## 5. Root (optional, after the ROM starts)

The zip contains no root. Do not mix two root methods.

The release page attaches `boot-magisk-v31.1.img` (45 051 904 bytes) and `Magisk-v31.1.apk`. To install Magisk: after the ROM has started once, reboot to TWRP > `Install` > `Install Image` > `boot-magisk-v31.1.img` > target `Boot`, then install `Magisk-v31.1.apk`. Alternatively, let the Magisk app patch the `boot.img` inside the ROM zip and flash the patched file to `Boot`.

Root images match the exact ROM build. Do not reuse a file made for another version. Keep a copy of the ROM zip on the phone or PC: its `boot.img` is the rollback. `boot-stock.img` from the release page is another copy of the original image.

KernelSU-Next and ReSukiSU require a kernel built with their driver (`ROOT_DRIVER=ksunext` or `ROOT_DRIVER=resukisu`). The published boot images are the unrooted build and the Magisk build. See [ROOT.md](ROOT.md).

---

## 6. What the ROM is

- It is a port: the vivo X500 system on the Samsung `x1s` hardware layer from ArtisanROM, not a stock Samsung build.
- The zip writes `super.img` (five logical partitions in `group_basic`), `boot.img` and `dtbo.img`. The exact sizes and SHA256 values are in `FLASH-INFO.txt` and `images.sha256`. It does not write `vbmeta`, the bootloader, the recovery, the modem or EFS.
- The installer checks the model, checks the size of `super` before the first write, and reads back the SHA256 of `super`, `boot` and `dtbo` after writing.
- Play Store is placed in `product` at build time. It cannot be added cleanly after the first boot.
- The camera app is **Open Camera 1.57** in `system/priv-app/OpenCamera`.
- There is no in-place update. A new version requires flashing again.

Whether the system starts and which functions work on a given phone depend on the phone. This guide does not guarantee either.

Keep factory firmware `G981BXXHYB1`/`BOG`, Odin and the ROM zip available. Section 4 gives the way back.

---

## 7. If you have a computer: one diagnostic command

The repository includes a tool that reads the phone and writes **one file** explaining what happened. It flashes nothing, formats nothing and reboots nothing.

1. Download the repository from GitHub (green `Code` button > `Download ZIP`) and unpack it.
2. Connect the phone over USB with USB debugging enabled.
3. Open a terminal in the unpacked folder and run:

```sh
cd originos7-s20 && sh tools/diag/diag.sh --wait 900
```

On Windows, use Git Bash or WSL with `adb` installed.

**Output**: `runs/diag-<date>.txt`, with the conclusion first: what worked, what failed, the first likely cause and the next action. It replaces your serial number, IMEI and address with `[MASQUE]`, so you can share it. `--wait 900` waits for the 15 minutes the phone needs.

If the report does not exist when the command finishes, the phone never answered. Read the message on screen.
