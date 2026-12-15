# What to do if it does not boot

This page is for when the phone does not boot after the flash. It says what to
look at, what to do in TWRP, how to put the previous kernel back, and how to
return to Samsung stock with Odin.

It needs no computer for the rollback through TWRP. The full return to stock,
though, needs a Windows PC with Odin.

> **Important.** Format nothing before you copy the log. A format erases the
> evidence and the photos. The log is the first thing to save.

> **Before the flash.** The installer backs up `boot` and `dtbo` at the start of
> the flash. You can also do `Backup` > `Boot` and `Dtbo` in TWRP. Check that the
> `OriginOS7-backup` folder is on the SD card too after the flash. Copy your
> photos: a `Format Data` erases them. If your TWRP offers `Backup` > `EFS`, do
> that backup on the SD card as well.

## 1. The words of this page

| Word | What it is, plainly |
|---|---|
| `boot` | The small program that starts the phone: the kernel. |
| `dtbo` | The description of the hardware (screen, touch) that goes with the kernel. |
| Bootloader | The program that starts before Android and gives the download mode. |
| `BL`, `AP`, `CP` | The firmware files: bootloader, system, radio. |
| `ro.boot.em.model` | The internal model name: `sm80` = SM-G980F, `sm81` = SM-G981B. |
| `vbmeta` | The file that checks the signature of the boot images. |
| `adb` | A USB tool to talk to the phone from a PC. |
| exFAT, FAT32 | Two SD card formats. TWRP often reads FAT32; exFAT depends on the version. |
| `super` | The large container that holds the system partitions. |
| `system` | Android itself: the applications and the framework. |
| `vendor`, `odm` | The drivers and files of the Samsung hardware. |
| `product`, `system_ext` | Parts of the system, shipped with the ROM. |
| TWRP | The rescue menu (the "recovery"). |
| Odin | The Samsung program on Windows that reinstalls the phone. |
| Download mode | The special screen that talks to Odin. |
| `EFS` | The partition that holds the IMEI and the network identity. |
| `persist` | The factory settings of the sensors, of Wi-Fi, of the radio. |
| `metadata` | The encryption and update data. |
| `sha256` | A fingerprint of a file. Two identical files have the same fingerprint. |
| `Nand Erase` | An Odin box that erases **all** the memory, the IMEI included. |
| `PIT` | The plan of the partition table. A wrong `PIT` can block the phone. |
| `CSC` | The Odin file that sets the phone back to zero (it erases `/data`). |
| `HOME_CSC` | The same file, but it keeps `/data`. |
| Format Data | Erases all internal data: photos, applications, settings. |

## 2. What you see, and the first move

| What you see | What it means | First move |
|---|---|---|
| Black screen, no vibration, the PC sees nothing | The phone does not start at all. | Force a reboot, then try TWRP. |
| Samsung logo or vivo logo in a loop | The kernel starts, but the system does not finish. | Wait 10 minutes, then force TWRP. |
| TWRP opens, then reboots on its own | The recovery or the kernel is unstable. | Try TWRP again, then copy the log. |
| Nothing at all, not even charging | Empty battery or hardware failure. | Charge 30 minutes, change the cable, then a Samsung service centre. |
| Black screen, but the PC sees the phone | The system may be running, the screen does not light up. | Read the log with `adb`. |
| "Download mode" screen | The bootloader lives. | Go through Odin. |

A first boot can be long. Wait **10 minutes** before you conclude. The phone
may also reboot once on its own: that is normal. If it reboots several times,
or if it loops after 15 minutes, act.

## 3. Case 1: black screen, no vibration

1. Plug in the original charger. Wait 30 minutes. The battery may be too empty
   to start.
2. Unplug it. Hold `Volume Down` + `Power` for 10 seconds. The phone must
   vibrate or turn off. That is a forced reset.
3. Hold `Volume Up` + `Power`. As soon as the logo appears, release `Power` but
   keep `Volume Up`. You must reach TWRP.
4. If TWRP opens: **format nothing**. Go to chapter 6 to copy the log. Then go
   to chapter 7 to put `boot` and `dtbo` back.
5. If TWRP does not open: try the download mode.
   - Turn the phone off.
   - Hold `Volume Down` + `Power`.
   - When the warning appears, press `Volume Up`.
   - Plug in the USB cable. If Odin sees the phone, go to chapter 8.
6. If the download mode does not open either: change the cable and the USB port,
   charge 30 minutes, try again. If nothing changes, it is the Samsung service
   centre. Do not open the phone: the battery is not made to be removed without
   a tool.

### Black screen, but the PC sees the phone

1. On the PC, type `adb devices`. The line must end with `device`.
2. If the script is on the phone:
   `adb shell sh /sdcard/premier-demarrage.sh`.
3. Get the log: `adb pull /sdcard/ORIGINOS7-JOURNAL-<date>.txt .`
4. If `adb` sees nothing, apply case 1.

## 4. Case 2: logo in a loop

The Samsung logo or the vivo logo comes back without end. The kernel starts, but
the system does not go to the end.

1. Wait 10 minutes. Note whether the logo changes, whether the screen goes
   black, or whether the phone reboots.
2. Hold `Volume Up` + `Power` for 10 seconds. Release `Power` at the logo, keep
   `Volume Up`. TWRP should open.
3. If TWRP opens: **format nothing**. Copy the log (chapter 6).
4. If the flash was just done, put `boot` and `dtbo` back (chapter 7). That puts
   the previous kernel back. If the phone starts, the problem was the kernel or
   the `dtbo`.
5. If the logo still loops after the return of `boot` and `dtbo`, the problem is
   in `system`, `vendor`, `odm`, `product` or `system_ext`. Those partitions are
   not in the backup. The full stock is needed (chapter 8).

## 5. Case 3: TWRP opens then reboots

1. Try 2 or 3 times. Hold `Volume Up` **before** you press `Power`, then release
   `Power` at the logo.
2. If TWRP stays open long enough, go straight to `Advanced` > `Terminal`. Type:

```
cp /tmp/recovery.log /external_sd/recovery.log
```

   If `/external_sd` does not exist, type:

```
cp /tmp/recovery.log /sdcard/recovery.log
```

3. Mount the SD card (chapter 6.1), then copy the file to the card.
4. If TWRP reboots every time, the recovery or the `boot` is damaged. The return
   to stock with Odin is the solution (chapter 8).

## 6. The log: where it is, how to copy it

The log says what failed. Copy it **before** any format.

### 6.1 Mount the SD card in TWRP

1. In TWRP, touch `Mount`.
2. Tick `Micro SD card`. Tick `Internal Storage` too if you want to read the
   internal storage.
3. Go back to the menu. In `Advanced` > `Terminal`, type:

```
ls /external_sd
```

If the card is mounted, you see its content. Otherwise:

```
mkdir -p /external_sd
mount /external_sd
```

If that fails, look for the name of the card:

```
cat /proc/partitions
```

You will see a line with a size close to the one of your card, for example
`mmcblk1` or `sdcard`. Try:

```
mount -t vfat /dev/block/mmcblk1p1 /external_sd
```

If the card is in exFAT:

```
mount -t exfat /dev/block/mmcblk1p1 /external_sd
```

If the path is different, replace `mmcblk1p1` with the one you see in
`/proc/partitions`. For a USB stick, the path is often `/dev/block/sda1` and the
folder `/usb-otg`.

### 6.2 The files to send

- First boot log: `/external_sd/ORIGINOS7-JOURNAL-<date>.txt` (or `/sdcard`, or
  `/tmp` if the SD card is not mounted).
- Flash log: `/sdcard/OriginOS7-diag/ORIGINOS7-DIAG.txt`, or
  `/external_sd/ORIGINOS7-DIAG.txt` if you gave that folder to the script.
- TWRP log: `Advanced` > `Copy Log` writes `/sdcard/recovery.log`.
- If the scripts are not there: `Advanced` > `Terminal`, then:

```
cp /proc/last_kmsg /external_sd/last_kmsg.txt
cp /tmp/recovery.log /external_sd/recovery.log
```

Send the file as it is. Do not take a photo of the screen: a photo does not
contain the exact text of the error.

## 7. Put the previous kernel back (`boot` and `dtbo`)

### 7.1 What this return does, and what it does not do

**First, a question.** Did the phone already mount `system` before the flash? If
the log shows `Failed to mount /system` or `unidentified incompatible feature`,
the problem is in `system`, not in `boot`. Putting `boot` and `dtbo` back will
not repair it. In that case, go straight to stock (chapter 8), or restore a
backup of `system` made before.

The installer backs up `boot` and `dtbo` **before** it writes. Here, the original
`boot` is the ArtisanROM one:

```
df86ef85803f3baabf005d69143351b1aa046e8086b79748a0165b06f7f7f243
```

This return puts those two partitions back. It does **not** put `system`,
`vendor`, `odm`, `product` or `system_ext` back. The `dd` commands do not erase
your data. It does not repair the `super` table.

If the phone still does not start after this return, the problem is in the
system partitions. You can first try `Format Data` (section 7.6), which erases
`/data`. If that is not enough, the full stock is needed (chapter 8).

### 7.2 Where the backup is

The installer writes:

```
/sdcard/OriginOS7-backup/boot.img
/sdcard/OriginOS7-backup/dtbo.img
```

And, if the SD card or the USB stick was mounted:

```
/external_sd/OriginOS7-backup/boot.img
/external_sd/OriginOS7-backup/dtbo.img
/usb-otg/OriginOS7-backup/boot.img
/usb-otg/OriginOS7-backup/dtbo.img
```

The copy on the SD card is the safest one: a `Format Data` erases `/sdcard`.
Check that it exists:

```
ls -l /external_sd/OriginOS7-backup
```

If it is missing, copy it from internal storage:

```
mkdir -p /external_sd/OriginOS7-backup
cp /sdcard/OriginOS7-backup/boot.img /external_sd/OriginOS7-backup/
cp /sdcard/OriginOS7-backup/dtbo.img /external_sd/OriginOS7-backup/
sync
```

### 7.3 Check the backup before you write it

In `Advanced` > `Terminal`:

```
sha256sum /external_sd/OriginOS7-backup/boot.img
sha256sum /external_sd/OriginOS7-backup/dtbo.img
```

You must see the boot hash:

```
df86ef85803f3baabf005d69143351b1aa046e8086b79748a0165b06f7f7f243  /external_sd/OriginOS7-backup/boot.img
```

For the `dtbo`, the release gives:

```
fe86294dc505eacafa5d5a8d372f7c68853c965ab91a48896e7da2b4f3ac4699  /external_sd/OriginOS7-backup/dtbo.img
```

If the hash of `boot.img` is not `df86...`, **do not write it**: the backup is
not the expected Artisan boot. Note the hash and ask before you go on. If the
`dtbo` hash is not `fe86...`, it is not necessarily an error: it may be the
original `dtbo` of your phone. Keep that hash to compare it after the write.

### 7.4 Restore with the TWRP buttons

1. Check the log. If you see `Failed to mount /system` or
   `unidentified incompatible feature`, stop: this return is not enough. The
   problem is in `system`; go to chapter 8.
2. Main menu > `Install`.
3. Bottom right, touch `Install Image`. If the button is not visible, scroll the
   list or touch the folder icon.
4. Pick `Micro SD card` > `OriginOS7-backup` > `boot.img`. If the backup is in
   internal storage, pick `Internal Storage`.
5. TWRP asks for the target. Pick `Boot`.
6. Swipe the `Swipe to confirm Flash` slider.
7. Do it again: `Install` > `Install Image` > `Micro SD card` >
   `OriginOS7-backup` > `dtbo.img` > target `Dtbo` (sometimes `DTBO`) > swipe.

The rest is in section 7.6: `Reboot` > `System`.

If `Install Image` does not exist in your TWRP, use the commands of section 7.5.

### 7.5 Restore without a button, with the terminal

In `Advanced` > `Terminal`:

```
dd if=/external_sd/OriginOS7-backup/boot.img of=/dev/block/by-name/boot bs=1M
dd if=/external_sd/OriginOS7-backup/dtbo.img of=/dev/block/by-name/dtbo bs=1M
sync
```

Then check what is really written:

```
dd if=/dev/block/by-name/boot bs=1M count=64 2>/dev/null | sha256sum
dd if=/dev/block/by-name/dtbo bs=1M count=8 2>/dev/null | sha256sum
```

The `boot` hash must be `df86...`. The `dtbo` hash must be the same as the one
of your backup (`fe86...` if your original `dtbo` was the one of the release).
If one of the two is different, do not reboot: try once more. If the hash is
still different, the partition or the file is damaged; go to stock (chapter 8).

If `/dev/block/by-name/boot` does not exist, type `ls -l /dev/block/by-name` and
replace the path with the one shown.

If the terminal is not available, you can use a Windows PC with adb: plug the
phone in TWRP, open a command prompt, type `adb devices`, then `adb shell`, and
run the same `dd` commands.

### 7.6 After the return

1. `Reboot` > `System`.
2. Wait 10 minutes. The first boot can be long.
3. If the phone starts: the kernel was the problem. Do not flash again straight
   away; note what was flashed and send the log.
4. If the phone does not start: the kernel was not the cause. The problem is in
   the system partitions. Before stock, you can try `Wipe` > `Format Data` >
   type `yes` > swipe. **That erases `/data`**: photos, applications, settings.
   Copy the log and the photos to the SD card first. Do not format `EFS`,
   `persist` or `metadata` by hand.
5. After `Format Data`, `Reboot` > `System`. If the phone starts, stop.
6. If it still does not start, the full stock is needed (chapter 8).

## 8. Return to Samsung stock with Odin

### 8.1 When it is necessary

- TWRP no longer starts.
- The phone still loops after the return of `boot` and `dtbo`.
- The `super` table is damaged.
- You want a clean phone, as it came out of the shop.

### 8.2 What the stock erases

| Item | Erased? | Note |
|---|---|---|
| `/data`: photos, applications, accounts, settings | **Yes**, with `CSC` | Back up your photos first if you can. |
| `system`, `vendor`, `odm`, `product`, `system_ext` | **Yes**, replaced by the stock | The phone goes back to Samsung. |
| The `super` table | **Yes**, replaced by the one of the stock | The logical partitions become the Samsung ones again. |
| `EFS` (IMEI, network) | **No**, if `Nand Erase` is unticked | Never tick `Nand Erase`. |
| `persist` (calibration) | **No**, if `Nand Erase` is unticked | Never format it. |
| `metadata` | Rebuilt at the first stock boot | Do not format it by hand. |
| SD card | No | Remove the card before, to be safe. |

`CSC` erases `/data`. `HOME_CSC` keeps `/data`. For a full reset, take `CSC`.

### 8.3 The order in Odin

1. On the Windows PC, install the Samsung USB drivers and open Odin (version
   3.14 or newer, compatible with the S20).
2. Find the exact model. In TWRP: `Advanced` > `Terminal`, type
   `getprop ro.boot.em.model`. On Android: `adb shell getprop
   ro.boot.em.model`.
   - `sm80`: SM-G980F (S20 4G).
   - `sm81`: SM-G981B (S20 5G).
   If the value is neither `sm80` nor `sm81`, stop and ask: do not guess the
   model.
3. Download the **exact** firmware of that model, Android 13. Take the original
   region if possible. Do not take a firmware of another model.
4. Unpack the firmware. You get `BL`, `AP`, `CP` and `CSC` files.
5. Turn the phone off. Download mode: `Volume Down` + `Power`, then `Volume Up`
   when the warning appears. If the screen does not come, hold `Volume Down` +
   `Volume Up`, then plug in the USB cable.
6. Odin must show a blue `ID:COM` box.
7. In Odin, `Options` tab: tick only `Auto Reboot` and `F. Reset Time`. **Untick
   everything else.**
8. Load the files:
   - `BL` in the `BL` box;
   - `AP` in the `AP` box (it is the largest, it takes time);
   - `CP` in the `CP` box;
   - `CSC` in the `CSC` box (not `HOME_CSC` for a reset).
9. Check that the four boxes are filled. Touch `Start`.
10. Wait for `PASS!`. Do not unplug, do not close Odin.
11. The phone reboots. The first boot takes 5 to 10 minutes.
12. Check the IMEI: dial `*#06#`. If it is empty, go to a Samsung service
    centre.

### 8.4 What must never be ticked

- **`Nand Erase` / `Nand Erase All`**: never. That box erases all the memory,
  `EFS` included. `EFS` holds the IMEI and the network calibration. Without a
  backup, the phone no longer connects to the network. No setting repairs that
  at home.
- **`Re-Partition`**: never without the exact `PIT` file of your model. A wrong
  `PIT` can make the partition table unreadable. Tick that box only if an
  official guide gives you the `PIT` of your `SM-G980F` or `SM-G981B`.
- Never flash a firmware of another model. Odin may refuse, or worse.
- Do not unplug during `Start`. A cut can leave the phone half flashed.

### 8.5 After the stock

The phone is Samsung again. Do not touch the bootloader lock: leave it as it is.
The stock `vbmeta` has the check on: that is normal for a stock phone.

If you want to flash the OriginOS port again later, you will have to put the
ArtisanROM pack back (TWRP + `vbmeta` disabled, 9 936 bytes) with Odin, then
install the ROM through TWRP. Do not do that before you have checked that the
phone starts on stock.

## 9. The rule in three lines

1. **Before you flash**: back up `boot` and `dtbo` to the SD card. The installer
   does it; check the `OriginOS7-backup` folder.
2. **Never format** `EFS`, `persist` or `metadata`, and never tick `Nand Erase`
   in Odin.
3. **If it fails**: the log is in `/external_sd/ORIGINOS7-JOURNAL-<date>.txt` or
   in `/sdcard/OriginOS7-diag/ORIGINOS7-DIAG.txt`. Send it before you format.

## 10. Limits of this page

- The TWRP menus change with the version. The names `Install Image`,
  `Micro SD card` and `Advanced` > `Terminal` are the most common, but may be
  placed differently.
- The SD card path may be `/external_sd`, `/sdcard1` or `/usb-otg`. Use `ls /`
  and `cat /proc/partitions` to find it.
- The hashes `df86...` and `fe86...` come from the `base-v1.0.0` release. The
  backup on your phone has not been read here.
- Odin and the firmware depend on your exact model and your region. Take the
  firmware of the `SM-G980F` or of the `SM-G981B`, nothing else.
- The commands on this page are standard Android and Samsung tools. Check every
  hash before you reboot.

## 11. The error codes of the flash

There are two sources. `assets/updater-script` writes the six `E` codes below.
`assets/install-logical.sh` writes the internal codes 30 and 32 to 46; the
diagnostic tools print them from `E1030` to `E1041`
(`tools/boot-diag/premier-demarrage.sh`, pattern `E103[0-9]|E104[01]`).

The log of the logical installer is `/tmp/install-logical.log`. The TWRP one is
`/sdcard/recovery.log`, or `/external_sd/recovery.log` after `Advanced` >
`Copy Log`.

### 11.1 The six codes of the `updater-script`

| Code | Meaning | Action |
|---|---|---|
| `E3004` | The model or the device is neither `SM-G980F`, nor `SM-G981B`, nor `x1s`. | Nothing was written. Check the model (chapter 8.3). |
| `E5001`, `E5002` | The backup of `boot` or of `dtbo` failed. | Nothing was written. Check `/sdcard`, then start again. |
| `E1100` | The logical installer refused, or did not finish. | Read `/tmp/install-logical.log` and section 11.2. Boot and `dtbo` are backed up; nothing was written after the refusal. |
| `E1002` | The `super` partition is too small for this image, or it cannot be read. | Nothing was written. Check the zip and the `super` table; put the base or the stock back (chapter 8). |
| `E1001` | Writing `boot` or `dtbo` failed. | The five partitions are already written. Flash `boot` and `dtbo` again (chapter 7). |

### 11.2 The internal codes 30 and 32 to 46

Each code is also written in clear in `/tmp/install-logical.log`, as
`REFUSED code NN`.

| Code | Cause | Action |
|---|---|---|
| 30 | A logical partition is missing from the `super` table. | The table is not the expected one. Put the base or the stock back (chapter 8). |
| 32 | The resolved path is not a block device. | Same cause as 30. |
| 33 | The partition size cannot be read. | Same cause as 30. |
| 34 | An image is missing from the zip, or it is empty. | The zip is incomplete. Rebuild it from the source and compare its SHA256. |
| 35 | The image is larger than its partition. | Wrong zip or wrong `super` table. Put the base or the stock back (chapter 8). |
| 36 | `dd` failed during the write. | Write error. Try once more, then go to stock (chapter 8). |
| 37 | The hash read back differs from the build one. | The write is corrupted. Try once more, then go to stock (chapter 8). |
| 38 | Zeroing the tail of `vendor` or `odm` failed. | Some partitions are already written, `boot` and `dtbo` are not. Try again, then go to stock. |
| 39 | The backup of `boot` and `dtbo` failed. | Nothing was written. Check `/sdcard`, or the SD card. |
| 40 | `$ZIPFILE` is not set or not readable. | Start the zip through `Install` in TWRP, not the script alone. |
| 41 | `images.sha256` has no line for that image. | The zip is incomplete. Rebuild it from the source and compare its SHA256. |
| 42 | This phone has no `super` partition, or it is not a block device. | Nothing was written. This zip needs the `super` partition of the `x1s`. |
| 43 | The size of the `super` partition cannot be read. | Nothing was written. Check the `super` partition (chapter 8). |
| 44 | `super.img` is larger than the `super` partition. | Nothing was written. Wrong zip: rebuild it from the source and compare its SHA256. |
| 45 | The write of `super.img` failed. | Read `/tmp/install-logical.log`, then run the zip again. |
| 46 | The read-back of `super` differs from `images.sha256`. | The write failed. Read the log, then run the zip again. |

Codes 30 to 35 and 39 to 44 happen before the first write. Codes 36 to 38, 45
and 46 happen after a write: read the log to see which partitions are already
written.
