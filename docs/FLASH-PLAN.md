# Flash plan for v9 on the SM-G981B (x1s)

This is the order to flash the published **v9** zip on one Galaxy S20
`SM-G981B` (`x1s`) in TWRP. This page does not promise that the phone starts.
The ROM has not been shown to boot on an S20. Follow the steps in order and stop
at the first mismatch or refusal.

**v8 is replaced. v9 is the only version to flash.** Do not flash v6, v7 or v8:
v6 carries the old installer, and v8 attached the `sk_dup` shim to the wrong
object (`libucsengine.so`). v9 attaches `libsk_dup_compat.so` directly to
`wpa_supplicant` and restores `libucsengine.so` to its original bytes.

## 1. The right file

| Field | Value |
|---|---|
| File | `OriginOS7-S20.zip` |
| Release | **v9** (GitHub release id `484645222`) |
| Size | **5 815 308 933 bytes** (5.42 GiB) |
| SHA-256 | `000a4b75645783ced8c206dfe30ec6e2cc4a3f3a6c55a872f47552ac90de35aa` |
| MD5 | `5de04a10b0489b42bfe3e1628f861a2f` |
| Link | <https://gofile.io/d/jbwyfjgu> |
| Release page | <https://github.com/camzzz67/originos7-s20/releases/tag/v9> |

The zip is larger than 2 GiB, so it is not attached to the GitHub release and
is not split into parts. The release page carries the GoFile link and the
hashes; the file itself is on GoFile.

Use only the zip with the size, SHA-256 and MD5 above. Its `FLASH-INFO.txt`
starts with `FORMAT=1` and `VERSION=v9`, and it lists five `PARTITION` lines.
The `super.img` inside the zip is 9 437 184 000 bytes with SHA-256
`c56e22a08fd8a11167aeffc6d6c286bc874ab97faf85ba924b9dcb5eb76dbd8d`.

## 2. Before

Check these first:

- Phone: `SM-G981B`, device `x1s`. The installer accepts `SM-G980F` and
  `SM-G981B`, but this plan is for `SM-G981B`.
- Bootloader unlocked.
- TWRP for `x1s` already installed.
- USB data cable plugged directly into the PC.
- PC with `adb` installed and in `PATH`.
- Battery above 50 %.
- No microSD card is used. The zip goes in internal storage at
  `/sdcard/OriginOS7-S20.zip`. Keep a second copy on the PC.
- At least 6 GiB free in `/sdcard` before the first copy. The zip is 5.42 GiB;
  the backup of `boot` and `dtbo` adds about 44 MiB.
- `OriginOS7-S20.zip` in the current folder on the PC.
- For rollback: a Windows PC with Odin and the exact factory firmware for
  `SM-G981B` (`G981BXXHYB1`, CSC `BOG`).

Boot the phone into TWRP, connect the cable, and run:

```sh
adb devices
adb shell getprop ro.boot.em.model
adb shell getprop ro.product.device
adb shell getprop ro.twrp.boot
```

Expected results:

- `adb devices`: one line with the serial number and `recovery`.
- `ro.boot.em.model`: `SM-G981B`.
- `ro.product.device`: `x1s`.
- `ro.twrp.boot`: `1`.

Copy the zip to internal storage and check it on the phone:

```sh
adb push OriginOS7-S20.zip /sdcard/OriginOS7-S20.zip
adb shell sha256sum /sdcard/OriginOS7-S20.zip
adb shell md5sum /sdcard/OriginOS7-S20.zip
adb shell stat -c%s /sdcard/OriginOS7-S20.zip
```

The values must be exactly:

```text
SHA-256  000a4b75645783ced8c206dfe30ec6e2cc4a3f3a6c55a872f47552ac90de35aa
MD5      5de04a10b0489b42bfe3e1628f861a2f
size     5815308933
```

If any value differs, do not flash. `Format Data` in section 3 erases this
copy. You will copy and check the zip again after the format.

## 3. During

### 3.1 TWRP screens in order

1. Enter TWRP: hold `Volume Up` + `Power` until the TWRP screen appears.
2. In TWRP: `Wipe` > `Format Data` > type `yes` > confirm. Wait for `Done`.
   This erases `/sdcard`, including the zip copy from section 2.
3. In TWRP: `Reboot` > `Recovery`. Wait for the TWRP menu again. This makes
   TWRP mount the new data and restores `adb` access.
4. On the PC, copy the zip again and check the hash, MD5 and size again:

   ```sh
   adb devices
   adb push OriginOS7-S20.zip /sdcard/OriginOS7-S20.zip
   adb shell sha256sum /sdcard/OriginOS7-S20.zip
   adb shell md5sum /sdcard/OriginOS7-S20.zip
   adb shell stat -c%s /sdcard/OriginOS7-S20.zip
   ```

   The values must again be
   `000a4b75645783ced8c206dfe30ec6e2cc4a3f3a6c55a872f47552ac90de35aa`,
   `5de04a10b0489b42bfe3e1628f861a2f` and `5815308933`.
5. In TWRP: `Install` > select `OriginOS7-S20.zip` > swipe to confirm.
6. Keep the cable connected and do not lock the screen or press buttons while
   the installer runs.
7. Unplug only after the installer prints
   `done: super, boot and dtbo are written and read back` and returns to the
   TWRP menu. All writes and read-backs are finished at that point. You may
   unplug before the reboot.
8. In TWRP: `Reboot` > `System`.

If `adb push` fails after the recovery reboot, use `Mount` > `Enable MTP` and
copy `OriginOS7-S20.zip` to the root of internal storage from the PC, then
check the hash in TWRP `Advanced` > `Terminal` with
`sha256sum /sdcard/OriginOS7-S20.zip`.

### 3.2 What the zip does alone

TWRP runs `META-INF/com/google/android/update-binary`. It does this in order:

1. Checks the model (`SM-G980F`, `SM-G981B`, or device `x1s`), finds the zip,
   checks tools, and reads `FLASH-INFO.txt`. The screen shows
   `model SM-G981B, device x1s` and
   `FLASH-INFO: format 1 version v9, super partition 9437184000 bytes, super.img 9437184000 bytes`.
2. Backs up `boot`, then `dtbo`, to `/sdcard/OriginOS7-backup/boot.img` and
   `/sdcard/OriginOS7-backup/dtbo.img`. It uses `/tmp/OriginOS7-backup` only
   when `/sdcard` is not mounted. It does not copy the backup to a microSD card
   or USB drive. The screen shows
   `backup of boot and dtbo to /sdcard/OriginOS7-backup` and `backup done`.
3. Runs `check-super.sh`. It checks the real `super` partition size
   (`9437184000` bytes), the `super.img` size, `FLASH-INFO.txt`, and the liblp
   table inside `super.img`: five partitions, `system`, `system_ext`,
   `product`, `vendor`, `odm`, in `group_basic`. It writes no partition. On
   success the screen shows
   `super size check: ok, FLASH-INFO matches the table; 0 MiB stay free`.
4. Runs `install-logical.sh`. It checks the same `FLASH-INFO.txt` fields and
   table again, backs up `boot` and `dtbo` again, writes the whole `super.img`
   to `/dev/block/by-name/super` in one pass, then reads it back and compares
   its SHA-256 with `images.sha256`. The detailed lines are in
   `/tmp/install-logical.log`; the screen shows
   `running install-logical.sh (its own log: /tmp/install-logical.log)` and
   then `super written and read back`.
5. Writes `boot.img` (`44861440` bytes), then `dtbo.img` (`1115448` bytes).
   It reads both back and compares their SHA-256 with `images.sha256`. The
   screen shows `writing boot.img (44861440 bytes)`,
   `writing dtbo.img (1115448 bytes)`,
   `read back ok: boot, 44861440 bytes, sha256 d33f057d5b65a7847910540351011340e13c41c60ba2a28133777aaa62499c8d`,
   `read back ok: dtbo, 1115448 bytes, sha256 7200573f6001679357dce0c96c23714826f84f354ef5f4cd00704db50eebceea`,
   and `done: super, boot and dtbo are written and read back`.
6. It does not write `vbmeta`, `metadata`, `userdata`, the bootloader,
   `recovery`, `modem`, `EFS`, or any other partition. TWRP remains installed.

The installer logs are `/tmp/update-binary.log` and
`/tmp/install-logical.log`. Copy them to `/sdcard` or to the PC before a reboot
if you need them later: `/tmp` may be lost on reboot. The installer prints
`format data if you have not done it, then reboot to system`; since `Format
Data` was already done before the install, do not run `Format Data` again after
the flash. It would erase `/sdcard/OriginOS7-backup` and the logs.

## 4. After

Before the reboot, you can copy the logs and the installer backup to the PC:

```sh
adb pull /tmp/update-binary.log
adb pull /tmp/install-logical.log
adb pull /sdcard/OriginOS7-backup
```

Choose `Reboot` > `System`. Wait **15 minutes** before you conclude that the
phone does not start. The screen can stay black for 30 to 60 seconds, then show
the logo and animation. One automatic reboot is normal. Do not press buttons or
unplug the phone during this wait. This page does not promise that the ROM
starts; the ROM has never booted on an S20 and its functions are unverified.

If the phone starts, record the result of each function in
[TESTING.md](TESTING.md). Do not report a function as working before you see it
work.

If the phone still loops after 15 minutes and `adb devices` shows the phone,
capture a trace with these three commands from the PC:

```sh
adb devices
adb shell dmesg > dmesg-loop.txt
adb shell logcat -d -b all > logcat-loop.txt
```

If `adb devices` shows no phone, do not wait for `adb`; go to section 5. For a
complete read-only capture, see [BOOT-DIAG.md](BOOT-DIAG.md) (TWRP collection)
and [DIAG.md](DIAG.md) (PC tool `tools/diag/diag.sh --wait 900`).

## 5. Roll back

This section needs no `adb`. Use the phone keys and TWRP menus, then download
mode and Odin if TWRP cannot restore a usable phone.

### 5.1 Restore `boot` and `dtbo` from the installer backup

The installer saved the previous images to:

```text
/sdcard/OriginOS7-backup/boot.img
/sdcard/OriginOS7-backup/dtbo.img
```

If `/sdcard` was not mounted during the install, the fallback is
`/tmp/OriginOS7-backup`; `/tmp` does not survive a reboot. Do not run
`Format Data` before this restore: it erases `/sdcard/OriginOS7-backup`.

1. Power off: hold `Volume Down` + `Power` for 7 to 10 seconds. Then hold
   `Volume Up` + `Power` until TWRP opens. If TWRP does not open, or
   `/sdcard/OriginOS7-backup` is missing, go to 5.2.
2. TWRP: `Install` > `Install Image` > select
   `/sdcard/OriginOS7-backup/boot.img` > target `Boot` > swipe to confirm.
3. TWRP: `Install` > `Install Image` > select
   `/sdcard/OriginOS7-backup/dtbo.img` > target `Dtbo` (sometimes `DTBO`) >
   swipe to confirm.
4. TWRP: `Reboot` > `System`. Wait 15 minutes.

This restores only the previous `boot` and `dtbo`. It does not restore `super`:
the five system partitions still hold the v9 files. If the phone still does not
start, go to 5.2.

### 5.2 Return to Samsung stock with Odin

1. On a Windows PC, install the Samsung USB drivers and open Odin 3.14 or newer.
2. Get the exact Android 13 firmware for `SM-G981B`. The install guide names
   `G981BXXHYB1` with CSC `BOG`; use the firmware for your phone's model and
   region. Do not flash firmware for another model.
3. Unpack the firmware: `BL`, `AP`, `CP`, `CSC`.
4. Power off. Enter download mode: hold `Volume Down` + `Power`, then press
   `Volume Up` at the warning. Connect the USB cable. If the screen stays off,
   hold `Volume Down` + `Volume Up` and plug in the USB cable.
5. Odin must show a blue `ID:COM` box.
6. In `Options`, tick only `Auto Reboot` and `F. Reset Time`. Untick `Nand
   Erase` and `Re-Partition`. Never tick `Nand Erase`: it erases `EFS`, which
   holds the IMEI. Tick `Re-Partition` only with the exact PIT for `SM-G981B`.
7. Load `BL` in `BL`, `AP` in `AP`, `CP` in `CP`, and `CSC` in `CSC` (not
   `HOME_CSC` for a clean return).
8. Check that all four boxes are filled, then press `Start`. Do not unplug.
9. Wait for `PASS!`. The phone reboots on the Samsung firmware. The first boot
   takes several minutes. Stock firmware replaces TWRP with the stock recovery.

Section 8 of [QUE-FAIRE-SI-CA-NE-DEMARRE-PAS.md](QUE-FAIRE-SI-CA-NE-DEMARRE-PAS.md)
gives the same Odin procedure and the details of what stock erases.

## 6. Refusal codes of the zip

When a check fails, the screen prints an `E` message and `REFUSED code 3`, or
another `REFUSED code N` below. Code `36` is an exit code after a failed `dd`,
with no `REFUSED` line.

| Code | Cause | What to do |
|---|---|---|
| `3` + `E3004` | Not `SM-G980F`, `SM-G981B`, or `x1s`. | No partition written. Stop: wrong phone. |
| `3` + `E3003`, `E3005`, `E1004` | Zip unreadable, recovery tool missing, or `FLASH-INFO.txt` absent/invalid or `super.img` missing or size mismatch. | No partition written. Use v9, check the SHA-256 again, and install in TWRP. |
| `3` + `E5000`, `E5001`, `E5002` | Backup folder cannot be created, or backup of `boot`/`dtbo` failed. | No partition written. Mount Internal Storage, free space in `/sdcard`, then retry. |
| `3` + `E1002` (`check-super.sh` exits `10` to `15`) | `check-super.sh` missing or refused: `super` partition missing, too small or unreadable; or `FLASH-INFO.txt`/liblp table mismatch. | No partition written. Check the zip SHA-256. If the `super` partition or table is wrong, use Odin stock (section 5.2). |
| `3` + `E1001` | `boot.img` or `dtbo.img` is absent from the zip, after `super` was written. | Do not reboot. Use a verified v9 zip; if unavailable, restore the backup or use stock. |
| `36`, `37` | Write of `boot`/`dtbo` failed (`36`), or their read-back hash differs (`37`). | `super` is already written. Do not reboot. Run the zip again once; if it fails again, use stock. |
| `39`, `40`, `41` | Backup failed (`39`), zip unreadable (`40`), or a line is missing from `images.sha256` (`41`). | For `39`/`40`, no partition written: check `/sdcard` and install through TWRP. For `41`, use a verified v9 zip; if `boot`/`dtbo` were already written, restore the backup or use stock. |
| `42`, `43`, `44` | No `super` block device, `super` size unreadable, or `super.img` larger than the partition. | No partition written. Wrong phone/firmware or partition problem; use Odin stock. |
| `45`, `46` | Write of `super.img` failed (`45`), or `super` read-back differs (`46`). | `boot`/`dtbo` not written. Read `/tmp/install-logical.log`; run the zip again once; if it fails again, use stock. |
| `47`, `48`, `49` | `FLASH-INFO.txt` invalid, sizes differ, or liblp table mismatch. | No partition written. Wrong or corrupt zip, or wrong phone. Verify the SHA-256 and use v9; do not force. |

`E1100` means `install-logical.sh` is missing from the zip, or it stopped. If
it is missing, the screen prints `REFUSED code 3`. If it stopped, the same
screen prints `REFUSED code N`, where `N` is `39` to `49` in this table. Codes
`30` to `35` and `38` belong to the per-image fallback; v9 carries `super.img`,
so it does not enter that path.
