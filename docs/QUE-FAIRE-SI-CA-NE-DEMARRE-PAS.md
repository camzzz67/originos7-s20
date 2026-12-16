# What to do if it does not boot

This page covers a phone that does not boot after the flash: what to observe,
what to do in TWRP, how to restore `boot` and `dtbo`, and how to return to
Samsung stock with Odin. TWRP rollback needs no computer. A full stock restore
needs a Windows PC with Odin.

> **Important.** Copy the log before any format. A format erases the evidence
> and the photos.

> **Before the flash.** The installer backs up `boot` and `dtbo` at the start of
> the flash. You can also use `Backup` > `Boot` and `Dtbo` in TWRP. Check that the
> `OriginOS7-backup` folder is also on the SD card after the flash. Copy your
> photos: `Format Data` erases them. If your TWRP offers `Backup` > `EFS`, back it
> up to the SD card too.

## 1. Terms

| Term | Meaning |
|---|---|
| `boot` | kernel that starts the phone |
| `dtbo` | hardware description for screen and touch that goes with the kernel |
| Bootloader | program that starts before Android and provides download mode |
| `BL`, `AP`, `CP` | firmware files: bootloader, system, radio |
| `ro.boot.em.model` | internal model name: `sm80` = SM-G980F, `sm81` = SM-G981B |
| `vbmeta` | file that checks boot image signatures |
| `adb` | USB tool to talk to the phone from a PC |
| exFAT, FAT32 | SD card formats; TWRP often reads FAT32, exFAT depends on version |
| `super` | large container holding the system partitions |
| `system` | Android applications and framework |
| `vendor`, `odm` | Samsung hardware drivers and files |
| `product`, `system_ext` | system parts shipped with the ROM |
| TWRP | rescue menu (recovery) |
| Odin | Samsung Windows program that reinstalls the phone |
| Download mode | screen that talks to Odin |
| `EFS` | partition holding the IMEI and network identity |
| `persist` | factory settings for sensors, Wi-Fi and radio |
| `metadata` | encryption and update data |
| `sha256` | fingerprint of a file; identical files have identical fingerprints |
| `Nand Erase` | Odin option that erases all memory, including the IMEI |
| `PIT` | partition table plan; a wrong `PIT` can block the phone |
| `CSC` | Odin file that resets the phone and erases `/data` |
| `HOME_CSC` | same as `CSC` but keeps `/data` |
| Format Data | erases all internal data: photos, applications, settings |

## 2. Symptom and first move

| Symptom | Meaning | First move |
|---|---|---|
| Black screen, no vibration, PC sees nothing | phone does not start | force reboot, then try TWRP |
| Samsung or vivo logo loops | kernel starts, system does not finish | wait 10 minutes, then force TWRP |
| TWRP opens then reboots | recovery or kernel unstable | try TWRP again, then copy log |
| Nothing, not even charging | empty battery or hardware failure | charge 30 minutes, change cable, then Samsung service centre |
| Black screen but PC sees phone | system may run, screen stays off | read log with `adb` |
| `Download mode` screen | bootloader works | use Odin |

First boot can take 10 minutes. One automatic reboot is normal. Act if the phone
reboots several times or still loops after 15 minutes.

## 3. Black screen, no vibration

1. Plug in the original charger. Wait 30 minutes; the battery may be too empty.
2. Unplug. Hold `Volume Down` + `Power` for 10 seconds. The phone vibrates or
   powers off.
3. Hold `Volume Up` + `Power`. Release `Power` at the logo while holding
   `Volume Up`. TWRP must open.
4. If TWRP opens, format nothing. Copy the log (section 6), then restore `boot`
   and `dtbo` (section 7).
5. If TWRP does not open, try download mode: power off, hold `Volume Down` +
   `Power`, press `Volume Up` at the warning, plug in USB. If Odin sees the
   phone, go to section 8.
6. If download mode also fails, change cable and USB port, charge 30 minutes,
   and try again. Otherwise use a Samsung service centre. Do not open the phone:
   the battery requires a tool.

### Black screen, PC sees the phone

1. On the PC, run `adb devices`. The line must end in `device`.
2. If the script is on the phone, run
   `adb shell sh /sdcard/premier-demarrage.sh`.
3. Pull the log: `adb pull /sdcard/ORIGINOS7-JOURNAL-<date>.txt .`
4. If `adb` sees nothing, apply section 3.

## 4. Logo loop

The Samsung or vivo logo repeats. The kernel starts but the system does not
finish.

1. Wait 10 minutes. Note whether the logo changes, the screen turns black, or
   the phone reboots.
2. Hold `Volume Up` + `Power` for 10 seconds. Release `Power` at the logo while
   holding `Volume Up`. TWRP should open.
3. If TWRP opens, format nothing. Copy the log (section 6).
4. Right after a flash, restore `boot` and `dtbo` (section 7). That restores the
   previous kernel. If the phone starts, the kernel or `dtbo` was the cause.
5. If the logo still loops after restoring `boot` and `dtbo`, the problem is in
   `system`, `vendor`, `odm`, `product` or `system_ext`. Those partitions are not
   in the backup. Use stock firmware (section 8).

## 5. TWRP opens then reboots

1. Try 2 or 3 times. Hold `Volume Up` before pressing `Power`, then release
   `Power` at the logo.
2. If TWRP stays open long enough, use `Advanced` > `Terminal`:

```sh
cp /tmp/recovery.log /external_sd/recovery.log
```

If `/external_sd` does not exist:

```sh
cp /tmp/recovery.log /sdcard/recovery.log
```

3. Mount the SD card (section 6.1), then copy the file to the card.
4. If TWRP reboots every time, recovery or `boot` is damaged. Return to stock
   with Odin (section 8).

## 6. Copy the log before formatting

### 6.1 Mount the SD card in TWRP

1. Touch `Mount`.
2. Tick `Micro SD card`. Tick `Internal Storage` to read internal storage.
3. In `Advanced` > `Terminal`, run `ls /external_sd`. If the card is mounted,
   its contents appear. Otherwise run:

```sh
mkdir -p /external_sd
mount /external_sd
```

If that fails, find the card in `cat /proc/partitions`. Look for a size close to
your card, for example `mmcblk1` or `sdcard`, then try:

```sh
mount -t vfat /dev/block/mmcblk1p1 /external_sd
```

For exFAT:

```sh
mount -t exfat /dev/block/mmcblk1p1 /external_sd
```

Replace `mmcblk1p1` with the device from `/proc/partitions`. A USB stick is
often `/dev/block/sda1`, mounted at `/usb-otg`.

### 6.2 Files to send

- First boot log: `/external_sd/ORIGINOS7-JOURNAL-<date>.txt`, `/sdcard`, or
  `/tmp` when the SD card is not mounted.
- Flash log: `/sdcard/OriginOS7-diag/ORIGINOS7-DIAG.txt`, or
  `/external_sd/ORIGINOS7-DIAG.txt` if the script wrote there.
- TWRP log: `Advanced` > `Copy Log` writes `/sdcard/recovery.log`.
- Without scripts, use `Advanced` > `Terminal`:

```sh
cp /proc/last_kmsg /external_sd/last_kmsg.txt
cp /tmp/recovery.log /external_sd/recovery.log
```

Send the file unchanged. A photo of the screen does not contain the exact error
text.

## 7. Restore the previous kernel (`boot` and `dtbo`)

### 7.1 Effect and limits

Check the log first. `Failed to mount /system` or `unidentified incompatible
feature` points to `system`, not `boot`. Restoring `boot` and `dtbo` will not fix
it. Use stock (section 8) or a `system` backup made before.

The installer backs up `boot` and `dtbo` before writing. The original `boot` here
is the ArtisanROM one:

```
df86ef85803f3baabf005d69143351b1aa046e8086b79748a0165b06f7f7f243
```

Restoring these two partitions does not restore `system`, `vendor`, `odm`,
`product` or `system_ext`. The `dd` commands do not erase data. They do not repair
the `super` table.

If the phone still does not start, the problem is in the system partitions. You
can first try `Format Data` (section 7.6), which erases `/data`. If that is not
enough, use full stock (section 8).

### 7.2 Backup locations

The installer writes:

```
/sdcard/OriginOS7-backup/boot.img
/sdcard/OriginOS7-backup/dtbo.img
```

If the SD card or USB stick was mounted, it also writes:

```
/external_sd/OriginOS7-backup/boot.img
/external_sd/OriginOS7-backup/dtbo.img
/usb-otg/OriginOS7-backup/boot.img
/usb-otg/OriginOS7-backup/dtbo.img
```

The SD card copy is safest because `Format Data` erases `/sdcard`. Check it:

```
ls -l /external_sd/OriginOS7-backup
```

If missing, copy from internal storage:

```
mkdir -p /external_sd/OriginOS7-backup
cp /sdcard/OriginOS7-backup/boot.img /external_sd/OriginOS7-backup/
cp /sdcard/OriginOS7-backup/dtbo.img /external_sd/OriginOS7-backup/
sync
```

### 7.3 Check the backup

In `Advanced` > `Terminal`:

```
sha256sum /external_sd/OriginOS7-backup/boot.img
sha256sum /external_sd/OriginOS7-backup/dtbo.img
```

Expected `boot` hash:

```
df86ef85803f3baabf005d69143351b1aa046e8086b79748a0165b06f7f7f243  /external_sd/OriginOS7-backup/boot.img
```

Release `dtbo` hash:

```
fe86294dc505eacafa5d5a8d372f7c68853c965ab91a48896e7da2b4f3ac4699  /external_sd/OriginOS7-backup/dtbo.img
```

If `boot.img` is not `df86...`, do not write it: the backup is not the expected
Artisan boot. Record the hash and ask before continuing. A `dtbo` different from
`fe86...` is not necessarily an error: it may be the phone's original `dtbo`.
Keep that hash for comparison after writing.

### 7.4 Restore with TWRP buttons

1. Check the log. If it shows `Failed to mount /system` or
   `unidentified incompatible feature`, stop: the problem is in `system`; go to
   section 8.
2. Main menu > `Install`.
3. Bottom right, touch `Install Image`. If not visible, scroll the list or touch
   the folder icon.
4. Choose `Micro SD card` > `OriginOS7-backup` > `boot.img`, or `Internal
   Storage` if the backup is there.
5. Choose target `Boot`.
6. Swipe `Swipe to confirm Flash`.
7. Repeat: `Install` > `Install Image` > `Micro SD card` >
   `OriginOS7-backup` > `dtbo.img` > target `Dtbo` (sometimes `DTBO`) > swipe.

Then go to section 7.6: `Reboot` > `System`. If `Install Image` is absent, use
section 7.5.

### 7.5 Restore with the terminal

In `Advanced` > `Terminal`:

```
dd if=/external_sd/OriginOS7-backup/boot.img of=/dev/block/by-name/boot bs=1M
dd if=/external_sd/OriginOS7-backup/dtbo.img of=/dev/block/by-name/dtbo bs=1M
sync
```

Check what was written:

```
dd if=/dev/block/by-name/boot bs=1M count=64 2>/dev/null | sha256sum
dd if=/dev/block/by-name/dtbo bs=1M count=8 2>/dev/null | sha256sum
```

The `boot` hash must be `df86...`. The `dtbo` hash must match your backup
(`fe86...` if it was the release `dtbo`). If either differs, do not reboot; try
once more. If it still differs, the partition or file is damaged: use stock
(section 8).

If `/dev/block/by-name/boot` does not exist, run
`ls -l /dev/block/by-name` and replace the path with the entry shown.

With a Windows PC and adb: plug the phone in TWRP, run `adb devices`, then
`adb shell`, and run the same `dd` commands.

### 7.6 After restoring

1. `Reboot` > `System`.
2. Wait 10 minutes. First boot can be long.
3. If the phone starts, the kernel was the problem. Record what was flashed and
   send the log.
4. If it does not start, the kernel was not the cause; the problem is in the
   system partitions. Before stock, try `Wipe` > `Format Data` > type `yes` >
   swipe. This erases `/data`: photos, applications and settings. Copy the log
   and photos to the SD card first. Do not format `EFS`, `persist` or `metadata`
   by hand.
5. After `Format Data`, choose `Reboot` > `System`. Stop if the phone starts.
6. If it still does not start, use full stock (section 8).

## 8. Return to Samsung stock with Odin

### 8.1 When needed

- TWRP no longer starts.
- The phone still loops after restoring `boot` and `dtbo`.
- The `super` table is damaged.
- You want a clean phone as it came from the shop.

### 8.2 What stock erases

| Item | Erased | Note |
|---|---|---|
| `/data`: photos, applications, accounts, settings | yes, with `CSC` | back up photos first if possible |
| `system`, `vendor`, `odm`, `product`, `system_ext` | yes, replaced by stock | phone returns to Samsung |
| `super` table | yes, replaced by stock table | logical partitions become Samsung ones |
| `EFS` (IMEI, network) | no, if `Nand Erase` is unticked | never tick `Nand Erase` |
| `persist` (calibration) | no, if `Nand Erase` is unticked | never format it |
| `metadata` | rebuilt at first stock boot | do not format by hand |
| SD card | no | remove it before flashing to be safe |

`CSC` erases `/data`; `HOME_CSC` keeps it. For a full reset, use `CSC`.

### 8.3 Odin order

1. Install Samsung USB drivers on the Windows PC and open Odin (version 3.14 or
   newer, compatible with S20).
2. Find the exact model. In TWRP: `Advanced` > `Terminal`, run
   `getprop ro.boot.em.model`. On Android: `adb shell getprop ro.boot.em.model`.
   - `sm80`: SM-G980F (S20 4G).
   - `sm81`: SM-G981B (S20 5G).
   If neither value appears, stop and ask; do not guess.
3. Download the exact Android 13 firmware for that model, preferably the
   original region. Do not use firmware for another model.
4. Unpack the firmware: `BL`, `AP`, `CP`, `CSC`.
5. Power off. Enter download mode with `Volume Down` + `Power`, then `Volume Up`
   at the warning. If the screen stays off, hold `Volume Down` + `Volume Up` and
   plug in USB.
6. Odin must show a blue `ID:COM` box.
7. In `Options`, tick only `Auto Reboot` and `F. Reset Time`. Untick all else.
8. Load `BL` in `BL`, `AP` in `AP` (largest, takes time), `CP` in `CP`, `CSC` in
   `CSC` (not `HOME_CSC` for a reset).
9. Check that all four boxes are filled and touch `Start`.
10. Wait for `PASS!`. Do not unplug or close Odin.
11. The phone reboots. First boot takes 5 to 10 minutes.
12. Check the IMEI: dial `*#06#`. If empty, use a Samsung service centre.

### 8.4 What never to tick

- `Nand Erase` / `Nand Erase All`: erases all memory including `EFS`, which holds
  the IMEI and network calibration. Without a backup, the phone cannot connect
  to the network and no home setting repairs it.
- `Re-Partition`: only with the exact `PIT` for your model. A wrong `PIT` can
  make the partition table unreadable. Tick it only when an official guide gives
  the `PIT` for your SM-G980F or SM-G981B.
- Never flash firmware for another model. Odin may refuse, or worse.
- Do not unplug during `Start`; a cut can leave the phone half flashed.

### 8.5 After stock

The phone is Samsung again. Leave the bootloader lock unchanged. The stock
`vbmeta` has verification enabled, as normal for stock.

To install the OriginOS port again later, put back the ArtisanROM pack (TWRP +
`vbmeta` with verification disabled, 9 936 bytes) with Odin, then install the ROM
through TWRP. Do this only after confirming that the phone starts on stock.

## 9. Key rules

1. Before flashing, back up `boot` and `dtbo` to the SD card. The installer does
   this; check the `OriginOS7-backup` folder.
2. Never format `EFS`, `persist` or `metadata`, and never tick `Nand Erase` in
   Odin.
3. If it fails, copy `/external_sd/ORIGINOS7-JOURNAL-<date>.txt` or
   `/sdcard/OriginOS7-diag/ORIGINOS7-DIAG.txt` before formatting.

## 10. Limits

- TWRP menus vary by version. `Install Image`, `Micro SD card` and `Advanced` >
  `Terminal` are common names and can be placed differently.
- SD card path can be `/external_sd`, `/sdcard1` or `/usb-otg`. Use `ls /` and
  `cat /proc/partitions` to find it.
- Hashes `df86...` and `fe86...` come from release `base-v1.0.0`. The backup on
  the phone has not been read here.
- Odin and firmware depend on exact model and region. Use SM-G980F or SM-G981B
  firmware only.
- Commands here use standard Android and Samsung tools. Check every hash before
  rebooting.

## 11. Flash error codes

Two sources write codes. `assets/updater-script` writes the six `E` codes below.
`assets/install-logical.sh` writes internal codes 30 and 32 to 46; diagnostic
tools print them from `E1030` to `E1041`
(`tools/boot-diag/premier-demarrage.sh`, pattern `E103[0-9]|E104[01]`).

The logical installer log is `/tmp/install-logical.log`. The TWRP log is
`/sdcard/recovery.log`, or `/external_sd/recovery.log` after `Advanced` > `Copy
Log`.

### 11.1 Codes from `updater-script`

| Code | Meaning | Action |
|---|---|---|
| `E3004` | model or device is not `SM-G980F`, `SM-G981B` or `x1s` | nothing written; check model (section 8.3) |
| `E5001`, `E5002` | backup of `boot` or `dtbo` failed | nothing written; check `/sdcard`, then retry |
| `E1100` | logical installer refused or did not finish | read `/tmp/install-logical.log` and section 11.2; `boot` and `dtbo` are backed up, nothing written after refusal |
| `E1002` | `super` partition too small for the image, unreadable, or `check-super.sh` refused `FLASH-INFO.txt`/the liblp table. On published v9, code 13 can also be the old 32-bit shell comparison: `system=7374635008` becomes negative and the script prints `super size check: FLASH-INFO PARTITION system is zero`. | nothing written; check zip and `super` table. For the v9 32-bit refusal, wait for the next build or use the TWRP workaround in section 6.1 of [FLASH-PLAN.md](FLASH-PLAN.md) (it does not modify the zip or `images.sha256`); otherwise restore base or stock (section 8) |
| `E1001` | writing `boot` or `dtbo` failed | five partitions are written; flash `boot` and `dtbo` again (section 7) |

On the published v9, the old `install-logical.sh` has the same 32-bit overflow
and can print `FLASH-INFO PARTITION system is zero (code 47)`. The cause is the
same as code 13 above; section 6.1 of [FLASH-PLAN.md](FLASH-PLAN.md) gives the
TWRP workaround, which does not change the zip or `images.sha256`.

### 11.2 Internal codes 30 and 32 to 46

Each code also appears in `/tmp/install-logical.log` as `REFUSED code NN`.

| Code | Cause | Action |
|---|---|---|
| 30 | logical partition missing from `super` table | table is not expected; restore base or stock (section 8) |
| 32 | resolved path is not a block device | same cause as 30 |
| 33 | partition size cannot be read | same cause as 30 |
| 34 | image missing from zip or empty | zip incomplete; rebuild from source and compare SHA256 |
| 35 | image larger than its partition | wrong zip or `super` table; restore base or stock (section 8) |
| 36 | `dd` failed during write | write error; retry once, then stock (section 8) |
| 37 | read-back hash differs from build hash | corrupted write; retry once, then stock (section 8) |
| 38 | zeroing tail of `vendor` or `odm` failed | some partitions written, `boot` and `dtbo` not; retry, then stock |
| 39 | backup of `boot` and `dtbo` failed | nothing written; check `/sdcard` or SD card |
| 40 | `$ZIPFILE` unset or unreadable | start the zip through TWRP `Install`, not the script alone |
| 41 | `images.sha256` has no line for the image | zip incomplete; rebuild from source and compare SHA256 |
| 42 | phone has no `super` partition, or it is not a block device | nothing written; zip needs the `x1s` `super` partition |
| 43 | `super` partition size cannot be read | nothing written; check `super` partition (section 8) |
| 44 | `super.img` larger than `super` partition | nothing written; wrong zip; rebuild and compare SHA256 |
| 45 | write of `super.img` failed | read `/tmp/install-logical.log`, then run the zip again |
| 46 | `super` read-back differs from `images.sha256` | write failed; read log, then run the zip again |

Codes 30 to 35 and 39 to 44 occur before the first write. Codes 36 to 38, 45 and
46 occur after a write; read the log to see which partitions are written.
