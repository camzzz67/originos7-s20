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
| `3` + `E1002` (`check-super.sh` exits `10` to `15`) | `check-super.sh` missing or refused: `super` partition missing, too small or unreadable; or `FLASH-INFO.txt`/liblp table mismatch. Code `13` in the published v9 can also be a false `is zero` refusal caused by 32-bit shell arithmetic on a partition size above 2^31 (`system=7374635008`); see section 6.1. | No partition written. Check the zip SHA-256. If the `super` partition or table is wrong, use Odin stock (section 5.2). For the v9 overflow refusal, wait for the next build or use the workaround in section 6.1. |
| `3` + `E1001` | `boot.img` or `dtbo.img` is absent from the zip, after `super` was written. | Do not reboot. Use a verified v9 zip; if unavailable, restore the backup or use stock. |
| `36`, `37` | Write of `boot`/`dtbo` failed (`36`), or their read-back hash differs (`37`). | `super` is already written. Do not reboot. Run the zip again once; if it fails again, use stock. |
| `39`, `40`, `41` | Backup failed (`39`), zip unreadable (`40`), or a line is missing from `images.sha256` (`41`). | For `39`/`40`, no partition written: check `/sdcard` and install through TWRP. For `41`, use a verified v9 zip; if `boot`/`dtbo` were already written, restore the backup or use stock. |
| `42`, `43`, `44` | No `super` block device, `super` size unreadable, or `super.img` larger than the partition. | No partition written. Wrong phone/firmware or partition problem; use Odin stock. |
| `45`, `46` | Write of `super.img` failed (`45`), or `super` read-back differs (`46`). | `boot`/`dtbo` not written. Read `/tmp/install-logical.log`; run the zip again once; if it fails again, use stock. |
| `47`, `48`, `49` | `FLASH-INFO.txt` invalid, sizes differ, or liblp table mismatch. In published v9, code `47` can also be the same 32-bit overflow in the old `install-logical.sh` (`FLASH-INFO PARTITION system is zero (code 47)`); see section 6.1. | No partition written. Wrong or corrupt zip, or wrong phone. Verify the SHA-256 and use v9; do not force. For the v9 overflow refusal, wait for the next build or use the workaround in section 6.1. |

`E1100` means `install-logical.sh` is missing from the zip, or it stopped. If
it is missing, the screen prints `REFUSED code 3`. If it stopped, the same
screen prints `REFUSED code N`, where `N` is `39` to `49` in this table. Codes
`30` to `35` and `38` belong to the per-image fallback; v9 carries `super.img`,
so it does not enter that path.

### 6.1 Published v9 and sizes above 2 GiB (code 13)

Published release **v9** was built before the 32-bit overflow fix. Its
`check-super.sh` and `install-logical.sh` compare byte sizes with a shell test
such as `[ "$v" -gt 0 ]`. TWRP's `/sbin/sh` uses 32-bit signed arithmetic, so
`system=7374635008` (7.37 GB in v9 `FLASH-INFO.txt`) becomes negative. The test
fails and v9 stops before writing anything with:

```text
super size check: FLASH-INFO PARTITION system is zero
```

followed by `E1002: check-super.sh refused the zip (...)` and `REFUSED code 3`;
`check-super.sh` itself exits with code 13. This is a false refusal: a 7 GB
`system` partition is normal. The old
`install-logical.sh` inside v9 has the same bug and would refuse with code 47
and the same message. The corrected scripts in this repository compare byte
sizes with 64-bit `awk`.

The published `OriginOS7-S20.zip` was not rebuilt and is unchanged: size
`5815308933`, SHA-256
`000a4b75645783ced8c206dfe30ec6e2cc4a3f3a6c55a872f47552ac90de35aa`, MD5
`5de04a10b0489b42bfe3e1628f861a2f`, and its `images.sha256` are unchanged. Do
not edit the zip or `images.sha256`. The release page still describes v9 as
published; the fix is in the repository for the next build.

- **Wait for the next build:** the safest option. Do not retry v9 on a phone
  where it stops with this message.
- **TWRP workaround with the corrected scripts from this repository:** this is
  a manual workaround, not a new release. Replace the `/tmp` copies before
  launching the scripts by hand. Do **not** press **Install** again after
  replacing them: v9's `update-binary` re-extracts the old `check-super.sh`
  and `install-logical.sh` from the zip and overwrites `/tmp` on every
  **Install**. It does not change the zip or `images.sha256`.

  1. On the PC, render the corrected `assets/check-super.sh` with v9's
     `SUPER_IMAGE=9437184000` (the repository file carries the
     `EXPECTED_BYTES` build placeholder), then push both corrected scripts
     over the `/tmp` copies:

     ```sh
     sed 's/^EXPECTED=EXPECTED_BYTES$/EXPECTED=9437184000/' \
       assets/check-super.sh > check-super.v9.sh
     adb push check-super.v9.sh /tmp/check-super.sh
     adb push assets/install-logical.sh /tmp/install-logical.sh
     adb shell chmod 0755 /tmp/check-super.sh /tmp/install-logical.sh
     ```

  2. In TWRP > Advanced > Terminal, run the corrected pre-write check, then
     the corrected installer. `install-logical.sh` backs up `boot` and `dtbo`
     to `/sdcard/OriginOS7-backup/`, writes `super` in one pass and reads it
     back; it does not write `boot` or `dtbo`:

     ```sh
     export ZIPFILE=/sdcard/OriginOS7-S20.zip
     sh /tmp/check-super.sh
     sh /tmp/install-logical.sh
     ```

     Wait for `super size check: ok, FLASH-INFO matches the table; 0 MiB stay
     free` and `done: super written in one pass, the five partitions are in
     its table`. Stop on any refusal; nothing was written before the check.

  3. Write and read back `boot` and `dtbo` from the verified v9 zip, then
     compare both hashes with the `boot.img` and `dtbo.img` lines of
     `images.sha256` in the zip:

     ```sh
     unzip -p "$ZIPFILE" boot.img | dd of=/dev/block/by-name/boot bs=4194304 conv=fsync,notrunc
     unzip -p "$ZIPFILE" dtbo.img | dd of=/dev/block/by-name/dtbo bs=4194304 conv=fsync,notrunc
     head -c 44861440 /dev/block/by-name/boot | sha256sum
     head -c 1115448 /dev/block/by-name/dtbo | sha256sum
     unzip -p "$ZIPFILE" images.sha256
     ```

     If a read-back hash differs, stop and restore the `boot`/`dtbo` backup
     (section 5.1). After both hashes match, reboot to System as in section 4.

## 7. Boot fix after v9 install (non-SAR init)

The published v9 zip installs, but the phone dies at the first-stage root
switch. The pstore log shows:

```text
init: [libfs_mgr]__mount(source=/dev/block/dm-0,target=/system,type=erofs)=0: Success
init: Swapping root to '/system'
init: Unable to move mount at '/dev': No such file or directory
[init] trap before init(1) group exit, exit_code: 32512
Kernel panic - not syncing: Attempted to kill init task group! exitcode=0x00007f00
```

### 7.1 Cause and proof

- The v9 `boot.img` ramdisk (`d33f057d...`) carries the Android 11 first-stage
  `init` (sha256 `cbc52ccc...`, API 30). It mounts the EROFS `system` at
  `/system`, then `TrySwitchSystemAsRoot()` calls `SwitchRoot("/system")`.
  `SwitchRoot` walks `/proc/mounts`, does `mkdir("/system" + path, 0755)` for
  each mount point, then `mount(path, new_path, NULL, MS_MOVE, NULL)`. The
  `mkdir` fails on the read-only EROFS image and its error is ignored; the
  `MS_MOVE` then fails with `ENOENT` on `/dev`.
- The v9 `system.img` EROFS root (NID 52) is flat: `apex app bin build.prop
  custom data dyn etc fonts framework lib lib64 media priv-app product(symlink)
  res ro.prop rw.prop system_ext(symlink) usr vendor(symlink) vgc-common xbin`.
  It has **no** `dev`, `proc`, `sys`, `mnt`, `metadata`, `prism`, `optics`,
  `misc`, no `system` directory, and no root `init.vivo.rc`,
  `init.environ.rc`, `init.vivo.common.rc` or `init.vivo.soc.rc`. Even past
  `/dev`, the other mount targets are missing, and after `chroot` the
  `execv("/system/bin/init")` would fail because the image root has `bin/init`,
  not `system/bin/init`.
- The cause is in the build: `ci/build9.sh` and `.github/workflows/build.yml`
  pack the inner `work/vivo/root/system/system` tree as the EROFS root instead
  of the outer SAR root. The original vivo OTA `system.img` outer root (NID 65)
  has `/dev`, `/proc`, `/sys`, `/system`, the root symlinks (`bin ->
  /system/bin`, `etc -> /system/etc`, `init -> /system/bin/init`) and the four
  root rc files (`init.environ.rc` 621 B, `init.vivo.rc` 122 732 B,
  `init.vivo.common.rc` 10 115 B, `init.vivo.soc.rc` 5 999 B).
- The vivo `system/bin/init` is Android 17 (API 37, sha256 `4de76423...`) and
  reads `/system/etc/init/hw/init.rc`; it works with `/system` mounted at
  `/system` (non-SAR). Missing imports are logged and do not stop init.

### 7.2 Byte comparison of `d33f057d` (v9 boot) and `eff708af` (v9 fix)

Both files were read section by section with the header v2 offsets of AOSP
`bootimg.h` (header 1660 bytes on a 2048-byte page):

| Point | `d33f057d` | `eff708af` | Difference |
|---|---:|---:|---|
| File size | 44 861 440 | 44 883 968 | +22 528 (+11 pages) |
| `ramdisk_size` (offset 16) | 692 944 | 714 934 | +21 990 bytes |
| Ramdisk pages (2048 B) | 339 | 350 | +11 pages |
| DTB offset | 44 519 424 | 44 541 952 | +22 528 |
| DTB size | 340 940 | 340 940 | same bytes |
| Kernel size | 43 821 072 | 43 821 072 | same bytes |
| `second_size`, `recovery_dtbo_size` | 0, 0 | 0, 0 | same |
| Header bytes after the 2 size bytes | — | — | 2046 bytes identical |

- Header: only bytes 16 and 17 (`ramdisk_size`) differ. `kernel_addr`
  `0x10008000`, `ramdisk_addr` `0x11000000`, `tags_addr` `0x10000100`,
  `dtb_addr` `0x10000000`, `page_size` 2048, `header_version` 2,
  `os_version` `0x20000198`, name `SRPSI19A018KU`, cmdline
  `androidboot.hardware=exynos990 loop.max_part=7`, `header_size` 1660 and
  `dtb_size` 340 940 are identical.
- Section order: header page, kernel, ramdisk, second (empty), recovery_dtbo
  (empty), dtb; every section is padded to 2048 bytes with zeros. Kernel and
  dtb are byte for byte the same; the ramdisk holds the five added files and
  the four-byte `init` patch of section 7.1.
- Trailing area: neither image has one. No `SEANDROIDENFORCE`, no `AVB0` and no
  `AVBf` footer in either file. The 4096 alignment of the DTB also changes
  (44 519 424 is 4096-aligned, 44 541 952 is 2048 mod 4096); it is not a
  bootloader requirement: the ArtisanROM 4.0.2 `x1s` `boot.img` has its DTB at
  44 587 008 (2048 mod 4096) and boots.
- Header `id`: both files keep the same stale id
  `742977c2...` inherited from the ColorOS boot `84215db8...`. The mkbootimg
  SHA-1 of the five sections is `96acc7ea...` for `d33f057d` and `ae77aa00...`
  for `eff708af`. `d33f057d` booted with this stale id, so the bootloader does
  not validate it; it is still recomputed by the rebuilt image below.

The two images contain no invalid or missing section and no AVB difference.
The red `Entering fastboot mode` screen is not an AVB refusal; on this
bootloader it also appears when Volume Down is held at power-on or after a
failed start (kernel panic). That point still needs a phone check.

### 7.3 Correction (boot.img rebuilt, TWRP installer fixed)

The v9 zip, `super.img` and `images.sha256` are unchanged. The repository tool
`hw/boot/lib/bootimg_ramdisk.py` had the header v2 fields at wrong offsets
(1096/1108/1112 instead of 1632/1644/1648) and copied the header page in
place. It now:

- reads the v2 header at the `bootimg.h` offsets: `recovery_dtbo_size` 1632,
  `recovery_dtbo_offset` 1636 (u64), `header_size` 1644, `dtb_size` 1648,
  `dtb_addr` 1652 (u64), `id` 576..608;
- writes all five sections in canonical order, zero padded to the page;
- rebuilds the size fields and recomputes the mkbootimg SHA-1 `id`
  (`SHA1` over kernel, ramdisk, second, recovery_dtbo and dtb, each followed by
  its little-endian u32 size, stored in the first 20 bytes of `id`).

`tools/verify/boot-pin.py`, the rehearsal boot builders and the gate fixture
were updated to the same offsets and id rule. `ramdisk_edit.py` applies the
section 7.1 edit (NOP at `0x63888`, four root rc files, `prop.default`
`ro.sf.lcd_density=600`, logical fstab rows) and now writes a rebuilt header:
the new `boot.img` is 44 883 968 bytes and differs from `eff708af` only in the
20 useful bytes of `id` (offset 576..595), now `ae77aa00...`.

`hw/boot/zip/update-binary` no longer writes to the TWRP `OUTFD` with `eval`.
It uses the main `OriginOS7-S20.zip` mechanism:
`say() { echo "$*" | tee -a "$LOG"; }` and plain stdout (no numeric file
descriptor redirection, no dynamically built command). TWRP's shell rejected
the old `>&35` with `illegal file descriptor name`. The script is 2 826 bytes,
SHA-256 `2d27269bcad5fd1e621beb5b1979e5b8011a0b4152f5ea0f3e52cf76d9caced6`.

| File | Size (bytes) | SHA-256 | Link |
|---|---:|---|---|
| `OriginOS7-boot-fix-v10.zip` | 20 606 463 | `5bf80ea105ca6a9ec39f7348ce1f6c0349f9a188e323a95bf06af6a4a260ed86` | <https://gofile.io/d/LL4fA4uN> |
| `boot.img` | 44 883 968 | `89fbedd6959af25f6e2fd2eaeeccac913ccda44eaf50163420fe117bd4ef202a` | <https://gofile.io/d/bWtbXtyy> |

The previous `OriginOS7-boot-fix-v9.zip` (`6075fa35...`) and `eff708af...`
are superseded. The build boot pin also changes because the rebuild now sets a
valid id: `kernel/boot-pinned.txt` pins 45 017 088 bytes, SHA-256
`b80e14d2b8bdae76733ff54010973c936c193317d209efd86a14624dfb002046`
(from kernel boot `3521f615...`). The images were checked statically
(cpio/ELF/boot header, id, deterministic rebuild); neither the new boot image
nor the new zip has been run on a phone here.

### 7.4 Flash on the phone (TWRP, no PC if the file is on `/sdcard`)

1. Download `OriginOS7-boot-fix-v10.zip` on the phone (or `adb push` it from a
   PC) and check its SHA-256:
   `5bf80ea105ca6a9ec39f7348ce1f6c0349f9a188e323a95bf06af6a4a260ed86`.
2. Boot TWRP, tap **Install**, select `OriginOS7-boot-fix-v10.zip`, swipe to
   confirm. The zip checks model `SM-G980F`/`SM-G981B`, device `x1s` and the
   `boot.img` SHA-256, backs up the current boot to
   `/sdcard/OriginOS7-backup/boot-before-bootfix.img`, writes `boot`, reads it
   back and compares the hash. It writes nothing else.
3. Tap **Reboot** > **System** (release all buttons: on this bootloader a held
   Volume Down enters fastboot mode before the kernel starts).

With `boot.img` alone: TWRP **Install** > **Install Image** > select
`boot.img` > **Boot** > swipe. Or in TWRP terminal:

```sh
dd if=/sdcard/boot.img of=/dev/block/by-name/boot bs=1048576 conv=fsync,notrunc
head -c 44883968 /dev/block/by-name/boot | sha256sum
```

The read-back hash must be
`89fbedd6959af25f6e2fd2eaeeccac913ccda44eaf50163420fe117bd4ef202a`.

Undo: restore `/sdcard/OriginOS7-backup/boot-before-bootfix.img` with
**Install Image** > **Boot**, or flash the v9 `boot.img` (`d33f057d...`).
