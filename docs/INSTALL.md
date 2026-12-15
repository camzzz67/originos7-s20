# Installing OriginOS 7 on your S20 — the guide

This guide is for you, on your phone, in TWRP. It needs no computer. At every
step it says what you must see, and what to do if you do not see it.

Other languages: [Français](INSTALL-FR.md) · [Español](INSTALL-ES.md).

- Build numbers: see [DOWNLOAD.md](DOWNLOAD.md), written by the build.

Two words used everywhere below:

- **a partition**: an area of the phone storage. Each area has a role.
- **`super`**: the large area that holds the system. It is split into
  sub-areas (`system`, `product`, `vendor`…). This is the one that broke last
  time. Section 4 explains how to put it back.

---

## 0. Read first: where the ROM file comes from

The ROM zip is called `OriginOS7-S20.zip`. No release of this repository
carries it: the releases carry the base (`base-v1.0.0`), the `super` table
(`restore-v1.0.0`), the kernel (`kernel-boot`), the reports of CI (`ci-report`,
`content-report`) and `framework-patch-v1`. The last compiled zip and its
numbers are written by the build in [`DOWNLOAD.md`](DOWNLOAD.md) §0b: the link,
the total size and the SHA256. Those three lines describe the zip the build
produced, not a promise.

So:

- Take `OriginOS7-S20.zip` from the link of `DOWNLOAD.md` §0b, or use a copy
  you already have, and check its SHA256 against that page.
- If the measures are missing or differ, **stop here**. Flash nothing, format
  nothing. Your phone stays as it is, on Evolution X.

What that zip contains, what was checked and what was not is in
[`RELEASE-V3.md`](RELEASE-V3.md).

---

## 1. What you need before you start

| Item | Why | What you get if it is missing |
|---|---|---|
| `OriginOS7-S20.zip`, with the size of the last build (`Taille totale` in [`DOWNLOAD.md`](DOWNLOAD.md)) | the ROM to install | nothing to flash |
| Its hash: the `SHA256` line of [`DOWNLOAD.md`](DOWNLOAD.md) | proves the file is complete | a damaged zip installs halfway and leaves the phone without a system |
| A microSD card or a USB stick | the zip must live there, not in the phone | the format of step 2.4 erases the zip |
| TWRP from ArtisanROM, already installed | it is the screen where everything happens | — |
| Battery above 50 % | a flash takes 10 to 20 minutes | a stop in the middle leaves one area written |
| The Evolution X zip on the card | to go back (section 4) | you cannot go back without a computer |
| The Magisk app (the `.apk` file) on the card | to put root back (section 5) | root lost until you find the app again |

The hash can be checked without a computer: TWRP > `Advanced` > `Terminal`,
then `sha256sum /external_sd/OriginOS7-S20.zip`. It must be exactly the
`SHA256` line of `DOWNLOAD.md`. If it differs, do not flash.

### What will be erased, and what will not

**Erased:**

- All internal storage: your files, your photos, your apps, the settings. You
  have nothing to keep there, so this is no loss.
- The `boot` area (the one that starts the phone) and the `dtbo` area (the one
  that sets the screen and the touch). `boot` gets the kernel built by this
  repository (`kernel/`, pinned hash), `dtbo` gets the one from ArtisanROM.
- The whole old `super`: the zip writes a new image over
  it, sub-area table included. The five sub-areas start from zero: `system`,
  `system_ext` and `product` get the vivo system, `vendor` and `odm` the Samsung
  layer.
- The existing root: the `boot` area is rewritten, so Magisk and KernelSU are
  gone (section 5).

**Not erased:**

- TWRP. The zip never writes the recovery, so you always keep a way back.
- The bootloader (the first step of the boot) and the `vbmeta` area (the one
  that checks signatures). That is why a failure leaves a phone that loops but
  answers, not a dead phone.
- The microSD card.
- The modem and the SIM card information.

---

## 2. The steps in TWRP, one by one

At every step: what you do, what you must see, and what to do otherwise.

### 2.1 Copy the zip to the microSD card

Copy `OriginOS7-S20.zip` to the card (or the USB stick). Do not leave it in
internal storage.

**You must see**: the file on the card, when you read the card from another
device, with the size of `DOWNLOAD.md`.

**If it is not that**: copy it again. A file cut in the middle is the first
cause of a half-done flash.

### 2.2 Enter TWRP

Turn the phone off. Hold `Volume Up` + `Power` until the TWRP screen.

**You must see**: the TWRP menu, with the `Install`, `Wipe`, `Backup`,
`Restore`, `Mount`, `Advanced`, `Reboot` buttons.

**If it is not that**:

- Black screen: hold `Volume Down` + `Power` for 7 seconds to turn it off, then
  try again.
- Samsung screen in a loop: hold `Volume Up` + `Power` longer.
- Blue Odin screen (`Downloading… Do not turn off target`): hold `Volume Down`
  + `Power` for 7 seconds, then do `Volume Up` + `Power` again.

### 2.3 Back up the boot area (1 minute, do not skip it)

`Backup` > tick `Boot` and `Dtbo`, nothing else > `Storage` > `Micro SD card` >
swipe to confirm.

**You must see**: a progress line, then `Backup completed`. The files
`boot.emmc.win` and `dtbo.emmc.win` are created in `TWRP/BACKUPS/<number>/<date>/`.

**If it is not that**: go on anyway. The ROM zip makes its own backup before it
writes. But do not format the SD card before the end.

### 2.4 Format the data

`Wipe` > `Format Data` > type `yes` > confirm.

**You must see**: several format lines going by, then `Done.`, and the menu
again.

**If you do not see `Done`**: do not reboot. Do `Wipe` > `Format Data` again. A
half-done format blocks the boot for a reason that has nothing to do with the
ROM.

After this step, stay in TWRP. Do not reboot yet.

### 2.5 Install the zip

`Install` > pick `OriginOS7-S20.zip` on the microSD card or the USB stick >
swipe to confirm.

**You must see, in this order:**

1. A logo drawn in characters, then lines of text going by.
2. The model check: `SM-G980F` or `SM-G981B` accepted. Any other model stops
   everything, without writing anything.
3. The line `Format Data already done? The boot and dtbo backup starts now.` It
   means the backup of `boot` and `dtbo` starts now. It goes to
   `/sdcard/OriginOS7-backup/`, and to the card as well.
4. The `super` size check: `super size check: partition <partition bytes>, image
   <image bytes>`, then `writing super.img to …`, then `read back ok: super,
   <image bytes>` and `done: super written in one pass, the five partitions
   are in its table`. The expected partition size is not written on this page:
   the installer takes it from the build and prints it in `FLASH-INFO.txt`
   inside the zip, as `holds <partition bytes> octets`. Read it there. The same
   file carries the size and the SHA256 of each image of that build, so it is
   the only place where the numbers of your zip are written.
5. The order written is:

   `super`, then `boot`, then `dtbo`

   Each one is read back and compared with its hash: `read back ok: boot,
   <size> bytes, sha256 …` and `read back ok: dtbo, <size> bytes, sha256 …`.
   The size of `boot` is the size of the image of that build (44 994 560 bytes
   for the pinned kernel of 2026-12-14), not the 64 MiB of the old base image.
6. A progress bar that moves. Allow 10 to 20 minutes.

In the meantime: do not lock the screen, do not unplug anything, do not press
any button.

**If an error message appears**: only what comes after the failed step is
missing. TWRP always answers and the backups are on the card. The code shown and
the action to take are in `docs/QUE-FAIRE-SI-CA-NE-DEMARRE-PAS.md`, chapter 11.
Go to section 3, then section 4.

### 2.6 Reboot

When the screen shows `Done` and gives the menu back: `Reboot` > `System`.

**You must see**: the screen goes black. That is normal (section 3).

**If TWRP says "No OS installed"**: the zip did not install in full. Do not
reboot, do 2.4 and 2.5 again, after checking the hash. If it comes back, go to
section 4.

---

## 3. The first boot

The times below are estimates, not measurements.

| What you see | How long it is normal |
|---|---|
| Black screen, nothing at all | 30 to 60 seconds |
| Logo, then animation | 5 to 15 minutes |
| The phone reboots once on its own | normal, once |
| Logo that stays without moving | wait 15 minutes before you worry |

What is normal and does not mean it is lost: the black screen at the start, the
automatic reboot, a logo that does not move for ten minutes, a warm phone.

What is already a problem: more than 30 minutes on the logo, or a
"logo → black → logo" cycle that never stops.

While you wait: do not force a reboot before 15 minutes, do not press the
buttons for no reason, do not remove the SD card.

From when to worry: after 15 minutes without a change, you can force one reboot
(`Volume Down` + `Power` for 7 seconds, then a normal start). If the logo comes
back and stays, go to section 4. You lost nothing: TWRP is still there.

---

## 4. Getting out of a block, without a computer

Do the steps in this order. Stop as soon as the phone starts normally. Every
step says when to stop.

### 4.1 Get back into TWRP

Hold `Volume Down` + `Power` for 7 seconds to turn it off. Then `Volume Up` +
`Power`.

**You must see**: the TWRP menu.

**If TWRP shows, you lost nothing.** Everything below is repaired from here.

**If you only see the blue Odin screen**: `Volume Down` + `Power` for 7 seconds,
then `Volume Up` + `Power` right after. Try twice.

**If the screen stays black even with `Volume Up` + `Power` held 20 seconds**:
stop there. This case needs a computer and the stock firmware of your model. Do
not flash anything at random.

### 4.2 Put your backup back first, if you have one

`Restore` > pick the backup of the day > tick `Boot` and `Dtbo` only > swipe to
restore.

**You must see**: `Restore completed`.

That puts the boot area of before back. It does not put the system back: the
areas written by the ROM keep their files. So if the phone still does not start
after that, it is not a failure, it is normal. Carry on with 4.4 (Evolution X
puts everything back).

If you have no backup: the ROM zip wrote `boot.img` and `dtbo.img` into
`/sdcard/OriginOS7-backup/`. Use them with `Install` > `Install Image`, target
`Boot` for one, `Dtbo` for the other. Careful: these are the images of the ROM,
not the ones from before.

**Do not pick the wrong target.** `boot.img` goes to `Boot`, `dtbo.img` goes to
`Dtbo`. An image put on the wrong area damages the boot.

### 4.3 Put the partition table back

This is the case where the `super` area is unreadable, empty, or at the wrong
sizes, and where the ROM zip refuses to install. The repository ships a file
for it (`tools/restore/`): `OriginOS7-restore-super-x1s.zip`:
https://gofile.io/d/kGb6kGYi — a zip of 69 622 bytes, sha256
`7ea78178791d2817442d6e79d2ec9746275451086cb420b4e860a12f1ea4d03d`.

It is also the way back when an installation stops in the middle: this file
puts the `super` table back as the phone had it, with its five sub-areas at
their original sizes and no file inside. It starts nothing by itself: after it,
you install the ROM zip again.

Those five sizes are the rom-v1 sizes, the table read in this repository. It is
not the proven factory table: to get the real one, run `lpdump
/dev/block/by-name/super` in the TWRP terminal before flashing, and keep the
output.

TWRP > `Install` > pick `OriginOS7-restore-super-x1s.zip` > swipe to confirm.

**You must see**: the model check, then a line saying the backup of `boot` and
`dtbo` starts, then the writing of `super`, then a read-back and a comparison.

**After this file, there is no system at all.** The table is there, the files
are not: the phone can only start into TWRP. That is intended, it is not a
second failure. Do not turn it off thinking it is dead.

This file does not repair everything:

- It puts the `super` table back at the five original sizes, with no data. It
  does **not** put the partition table of the phone back. If TWRP no longer
  lists `boot`, `dtbo` or `super` in `Mount`, that table is the one hit: stop,
  you need a computer, the stock firmware of your model and Odin. Do not tick
  "Repartition".
- It never writes the recovery, the bootloader, the modem or `vbmeta`.

### 4.4 Reinstall Evolution X

`Wipe` > `Format Data` > `yes`. Then `Install` > pick your Evolution X zip on
the card > swipe to confirm. Then `Reboot` > `System`.

**You must see**: the Evolution X installer, then its own reboot and its own
logo.

This step is the one that puts a complete system back: Evolution X writes its
own `boot`, its `dtbo` and its own `super` table. That is why it comes last, and
why it is enough in most cases. (Not verified: nobody has done this return on
this phone yet. It is the method the repository describes.)

**If Evolution X refuses to install** with a message about a missing partition
or about `super`: go back to 4.3, then do 4.4 again. The order 4.3 then 4.4 is
the right one in that case.

**If Evolution X installs but the phone loops**: you are back at the starting
point of the problem, no further. Go back into TWRP, do 4.3 again, then 4.4.

### When to stop

- TWRP opens: you can repair everything, go on.
- Evolution X reboots: it is over, you are back on your phone of before.
- None of that works, or the screen stays black: stop. You need a computer, the
  stock firmware of your exact model and Odin. Do not flash a file found
  elsewhere.

---

## 5. Keeping root

### What is possible, and what is not

- **Magisk: yes, but by hand.** The `boot` area is rewritten by the ROM, so root
  is gone. It comes back after a successful first boot.
- **KernelSU-Next and ReSukiSU: yes, if the kernel is built for it.** This
  kernel is 4.19, non-GKI: the driver is built in the tree, with
  `ROOT_DRIVER=ksunext` or `ROOT_DRIVER=resukisu`. The build checks that the
  driver is in the resolved `.config` before it ships the image. See
  [ROOT.md](ROOT.md).
- **Both together: never.** Two roots fight over the same ground. The result is
  a phone that does not start.
- **The root images are published with the release**: `boot-magisk-v31.1.img`
  and, when the build has the owner key, `boot-apatch.img`. The patch that makes
  them runs on the build machine, not on the phone; the management apps
  (Magisk, APatch, KernelSU-Next, ReSukiSU) are attached and their hash is
  checked.

### Where what is

- **The Magisk app**: it is an application, so it lives in internal storage.
  `Format Data` erases it. Copy its `.apk` file to the SD card before you start,
  or you will have to download it again.
- **The KernelSU app**: same thing, it goes with the format. And it will not be
  able to take root on this ROM (see above).
- **Magisk modules** (what you had installed before): lost with the format, to
  install again one by one after.

### Putting root back, only after a successful first boot

Do not mix two problems. First the ROM starts and reaches the home screen. Then,
only then, root.

**The shortest way:** flash the published image (`boot-magisk-v31.1.img` or
`boot-apatch.img`) to `Boot`, then install the matching app. The paragraph below
is the method with no published file.

1. Get `boot.img` from inside `OriginOS7-S20.zip` (an app that opens zip files
   is enough, on the phone).
2. Open the Magisk app > `Install` > `Select and Patch a File` > pick `boot.img`.
3. Magisk writes a `magisk_patched-….img` file. Copy it to the SD card.
4. Reboot into TWRP: `Install` > `Install Image` > pick that file > target
   **`Boot`** > swipe to confirm.
5. `Reboot` > `System`. The phone starts normally, then Magisk is there.

**If a boot loop starts after that**, it is root, not the ROM:

1. TWRP: `Install` > `Install Image` > the original `boot.img` (the one from the
   ROM zip) > target `Boot`.
2. `Reboot` > `System`. The phone starts without root. Root goes back later,
   without formatting anything.
3. Do not flash the ROM zip again for this: it is not needed and it erases your
   data again.

Never reuse a Magisk file made for another version of the ROM.

---

## 6. What the ROM does, and what it does not do yet

Said plainly, without a detour.

**What is certain today:**

- It is not a complete Android system made for your phone: it is the system of a
  vivo phone laid on the Samsung hardware layer of ArtisanROM. That mix is what
  makes the result uncertain.
- Play Store is injected into `product` at build time, never launched. It cannot
  be installed cleanly afterwards: it must be in the system before the first
  boot.
- The camera is **Open Camera 1.57**: a free app (GPLv3), placed in
  `system/priv-app/OpenCamera`, which goes through the Camera2 API. On this
  port the camera provider the vendor serves is the AIDL
  `android.hardware.camera.provider.ICameraProvider/internal/0`, measured in
  [`BOOT-DIAG.md`](BOOT-DIAG.md) §19.2. The vivo camera app is neither removed
  nor replaced by this addition.
- KernelSU root does not take on this ROM.
- There is no update. A new version means flashing again.

**What is likely but not proven:** the screen, the touch, Wi-Fi, Bluetooth,
120 Hz (in normal definition only), the camera with a third-party app, USB.

**What is hard, so may very well not work:** calls, SMS, 4G, VoLTE, the
fingerprint, the always-on display.

**What will not work:** banking apps and some Google apps, which refuse a phone
with an unlocked bootloader. That is not a setting to fix, it is a limit.

Plainly: you are trying a test ROM, not a finished system. Keep your Evolution X
zip on the card.

---

## 7. If you have a computer at hand: one command

The repository contains a tool that looks at your phone and writes **one file**
that explains what happened. It flashes nothing, formats nothing, reboots
nothing. It only reads.

1. Download the repository from GitHub (green `Code` button > `Download ZIP`)
   and unpack it.
2. Plug the phone in over USB, with USB debugging on.
3. Open a terminal in the unpacked folder and run:

```sh
cd originos7-s20 && sh tools/diag/diag.sh --wait 900
```

On Windows, use Git Bash or WSL, with `adb` installed.

**What you get**: a text file, `runs/diag-<date>.txt`, with the conclusion at
the top: what worked, what failed, the first likely cause, and the next action.
The file also says whether the phone started, whether it is stuck on the logo
or whether it is in TWRP. It replaces your serial number, your IMEI and your
address with `[MASQUE]`, so you can share it.

`--wait 900` means: wait for the phone up to 15 minutes, because a looping
phone loses the connection for a few seconds at each cycle.

If the report does not exist when the command has finished, the phone never
answered: read the message on screen, it says what to check.

---

## What this guide marks as not verified

Read again before trusting a line of this document:

1. **The link and the numbers of the zip come from the build.** They are in
   `DOWNLOAD.md` §0b and were not re-read here; the upload itself was not
   replayed.
2. **The first boot has never happened.** The times of section 3 are estimates.
3. **The exact message shown during the flash** comes from the documentation of
   the repository, not from a capture on this phone.
4. **The way back through Evolution X (section 4.4) has never been done on this
   device.** It is the method the repository describes, not a trial.
5. **Putting root back (section 5) has never been observed on a phone.** The
   `boot-magisk-*.img` and `boot-apatch.img` images are produced and checked by
   the build machine, and the four management apps are checked by their hash;
   whether a root takes over on this device depends on the kernel, on Knox and
   on RKP, and is read in the log after the flash.
6. **The root packs are on the release page**, not in the ROM zip: see
   [ROOT.md](ROOT.md) for the exact file and the rollback.
7. **The functions of section 6 are forecasts of the repository.** "Likely" and
   "hard" describe what the files say, not a result.
