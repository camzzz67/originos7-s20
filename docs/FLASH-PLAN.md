# Flash plan for v10 on the SM-G981B (x1s)

This is the order to flash the published **v10** zip on one Galaxy S20
`SM-G981B` (`x1s`) in TWRP. This page does not promise that the phone starts.
The ROM has not been shown to boot on an S20. Follow the steps in order and stop
at the first mismatch or refusal.

**v10 is the only version to flash.** It replaces v9. The v9 zip carries two
blockers: its old `check-super.sh` and `install-logical.sh` use 32-bit shell
arithmetic and falsely refuse sizes above 2 GiB (code 13 or 47 before any
write), and its `boot.img` (`d33f057d...`) stops at the first-stage root switch
(section 7). v10 carries the corrected scripts and the corrected `boot.img`
(`89fbedd6...`). The older v9 and `boot-fix-v9` releases and tags stay on
GitHub for history and are not deleted; do not flash them on a phone.

## 1. The right file

| Field | Value |
|---|---|
| File | `OriginOS7-S20.zip` |
| Release | **v10** |
| Size | **5 815 333 069 bytes** (5.42 GiB) |
| SHA-256 | `5c5a87a3ca8431f9f1435e6a07fc7cafe361c4a3be690dd72a78047fa712825a` |
| MD5 | `f6ffdc1bc3302923033fde9227460d44` |
| Link | <https://gofile.io/d/HnabzqPZ> |
| Release page | <https://github.com/camzzz67/originos7-s20/releases/tag/v10> |

The zip is larger than 2 GiB, so it is not attached to the GitHub release and
is not split into parts. The release page carries the GoFile link and the
hashes; the file itself is on GoFile.

Use only the zip with the size, SHA-256 and MD5 above. Its `FLASH-INFO.txt`
starts with `FORMAT=1` and `VERSION=v10`, and it lists five `PARTITION` lines.
The `super.img` inside the zip is unchanged from v9: 9 437 184 000 bytes with
SHA-256 `c56e22a08fd8a11167aeffc6d6c286bc874ab97faf85ba924b9dcb5eb76dbd8d`.
The `dtbo.img` is unchanged: 1 115 448 bytes, SHA-256
`7200573f6001679357dce0c96c23714826f84f354ef5f4cd00704db50eebceea`.

| Entry | Size (bytes) | SHA-256 |
|---|---:|---|
| `super.img` | 9 437 184 000 | `c56e22a08fd8a11167aeffc6d6c286bc874ab97faf85ba924b9dcb5eb76dbd8d` |
| `boot.img` | 44 883 968 | `89fbedd6959af25f6e2fd2eaeeccac913ccda44eaf50163420fe117bd4ef202a` |
| `dtbo.img` | 1 115 448 | `7200573f6001679357dce0c96c23714826f84f354ef5f4cd00704db50eebceea` |
| `META-INF/com/google/android/update-binary` | 8 735 | `0c23c8e2a4ce567792a60f9ab977e78110bfa7cb6495369f56e0036dc46e40d5` |
| `META-INF/com/google/android/updater-script` | 3 931 | `fae8ef212f0ec2d888e940b2022d35f16418506708fcc73d1064359358b47524` |
| `install-logical.sh` | 16 675 | `52fb3e74be3abaaa64d1ecec7d1e541c15b9ee41429a4ca39fbb76ccc40fec6b` |
| `check-super.sh` | 10 709 | `07fa370119c4e7cca75830359e47509cdc5f0eec779cf581bb2fd25e89cbef9b` |
| `images.sha256` | 257 | `5480a33f42bc6f663f460a7f9122695fef0adfbef452b5f4222540b98cf7e492` |
| `FLASH-INFO.txt` | 2 019 | `abe8ba13d6c404754d2959c89706b5e3ce444168946d6e8dd0f47196499d20ec` |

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
SHA-256  5c5a87a3ca8431f9f1435e6a07fc7cafe361c4a3be690dd72a78047fa712825a
MD5      f6ffdc1bc3302923033fde9227460d44
size     5815333069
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
   `5c5a87a3ca8431f9f1435e6a07fc7cafe361c4a3be690dd72a78047fa712825a`,
   `f6ffdc1bc3302923033fde9227460d44` and `5815333069`.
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
   `FLASH-INFO: format 1 version v10, super partition 9437184000 bytes, super.img 9437184000 bytes`.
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
5. Writes `boot.img` (`44883968` bytes), then `dtbo.img` (`1115448` bytes).
   It reads both back and compares their SHA-256 with `images.sha256`. The
   screen shows `writing boot.img (44883968 bytes)`,
   `writing dtbo.img (1115448 bytes)`,
   `read back ok: boot, 44883968 bytes, sha256 89fbedd6959af25f6e2fd2eaeeccac913ccda44eaf50163420fe117bd4ef202a`,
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
the five system partitions still hold the v10 files. If the phone still does not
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
| `3` + `E3003`, `E3005`, `E1004` | Zip unreadable, recovery tool missing, or `FLASH-INFO.txt` absent/invalid or `super.img` missing or size mismatch. | No partition written. Use v10, check the SHA-256 again, and install in TWRP. |
| `3` + `E5000`, `E5001`, `E5002` | Backup folder cannot be created, or backup of `boot`/`dtbo` failed. | No partition written. Mount Internal Storage, free space in `/sdcard`, then retry. |
| `3` + `E1002` (`check-super.sh` exits `10` to `15`) | `check-super.sh` missing or refused: `super` partition missing, too small or unreadable; or `FLASH-INFO.txt`/liblp table mismatch. | No partition written. Check the zip SHA-256 and use v10. If the `super` partition or table is wrong, use Odin stock (section 5.2). |
| `3` + `E1001` | `boot.img` or `dtbo.img` is absent from the zip, after `super` was written. | Do not reboot. Use a verified v10 zip; if unavailable, restore the backup or use stock. |
| `36`, `37` | Write of `boot`/`dtbo` failed (`36`), or their read-back hash differs (`37`). | `super` is already written. Do not reboot. Run the zip again once; if it fails again, use stock. |
| `39`, `40`, `41` | Backup failed (`39`), zip unreadable (`40`), or a line is missing from `images.sha256` (`41`). | For `39`/`40`, no partition written: check `/sdcard` and install through TWRP. For `41`, use a verified v10 zip; if `boot`/`dtbo` were already written, restore the backup or use stock. |
| `42`, `43`, `44` | No `super` block device, `super` size unreadable, or `super.img` larger than the partition. | No partition written. Wrong phone/firmware or partition problem; use Odin stock. |
| `45`, `46` | Write of `super.img` failed (`45`), or `super` read-back differs (`46`). | `boot`/`dtbo` not written. Read `/tmp/install-logical.log`; run the zip again once; if it fails again, use stock. |
| `47`, `48`, `49` | `FLASH-INFO.txt` invalid, sizes differ, or liblp table mismatch. | No partition written. Wrong or corrupt zip, or wrong phone. Verify the SHA-256 and use v10; do not force. |

`E1100` means `install-logical.sh` is missing from the zip, or it stopped. If
it is missing, the screen prints `REFUSED code 3`. If it stopped, the same
screen prints `REFUSED code N`, where `N` is `39` to `49` in this table. Codes
`30` to `35` and `38` belong to the per-image fallback; v10 carries `super.img`,
so it does not enter that path.

### 6.1 Old v9 false refusal (fixed in v10)

Published v9 used a 32-bit shell test for byte sizes above 2^31 and could stop
before writing with `super size check: FLASH-INFO PARTITION system is zero`
(code 13) or the same message from `install-logical.sh` (code 47). v10 carries
the corrected `assets/check-super.sh` and `assets/install-logical.sh`, which
compare byte sizes with 64-bit `awk`. The v9 zip itself was not modified.

## 7. Boot fix included in v10 (non-SAR init)

Published v9 installs (after the size-check fix), but the phone dies at the
first-stage root switch. The pstore log shows:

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

### 7.2 Byte comparison of `d33f057d` (v9 boot) and `89fbedd6` (v10 boot)

Both files were read section by section with the header v2 offsets of AOSP
`bootimg.h` (header 1660 bytes on a 2048-byte page):

| Point | `d33f057d` | `89fbedd6` | Difference |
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
  dtb are byte for byte the same; the ramdisk holds the added root rc files,
  `prop.default` `ro.sf.lcd_density=600`, the logical fstab rows and the
  four-byte `init` patch of section 7.1.
- Trailing area: neither image has one. No `SEANDROIDENFORCE`, no `AVB0` and no
  `AVBf` footer in either file. The 4096 alignment of the DTB also changes
  (44 519 424 is 4096-aligned, 44 541 952 is 2048 mod 4096); it is not a
  bootloader requirement: the ArtisanROM 4.0.2 `x1s` `boot.img` has its DTB at
  44 587 008 (2048 mod 4096) and boots.
- Header `id`: the v9 boot keeps the stale id `742977c2...` inherited from the
  ColorOS boot. The mkbootimg SHA-1 of the five sections is `96acc7ea...` for
  `d33f057d` and `ae77aa00...` for `89fbedd6`. The rebuilt v10 boot writes the
  recomputed `ae77aa00...` id and differs from `eff708af...` only in the 20
  useful bytes of `id` (offset 576..595). The v9 boot with a stale id did not
  prove that the bootloader validates `id`; the red `Entering fastboot mode`
  screen is still to check on a phone.

The two images contain no invalid or missing section and no AVB difference.
The red `Entering fastboot mode` screen is not an AVB refusal; on this
bootloader it also appears when Volume Down is held at power-on or after a
failed start (kernel panic). That point still needs a phone check.

### 7.3 Correction in v10

The v10 zip replaces `boot.img` with `89fbedd6959af25f6e2fd2eaeeccac913ccda44eaf50163420fe117bd4ef202a`
(44 883 968 bytes), replaces `META-INF/com/google/android/update-binary` with
`assets/update-binary` (8 735 bytes), replaces `install-logical.sh` with
`assets/install-logical.sh` (16 675 bytes), replaces `check-super.sh` with
`assets/check-super.sh` rendered with `EXPECTED=9437184000` (10 709 bytes),
updates the `boot.img` line of `images.sha256`, and updates `FLASH-INFO.txt` to
`VERSION=v10` and boot size `44883968`. The `super.img`, `dtbo.img` and
`updater-script` are byte-for-byte the v9 entries, with the same CRC and
SHA-256. The separate `OriginOS7-boot-fix-v10.zip` (`5bf80ea1...`) and
`boot.img` (<https://gofile.io/d/bWtbXtyy>) remain published; v10 already
contains the same `boot.img`.

The repository tool `hw/boot/lib/bootimg_ramdisk.py` was corrected to read the
header v2 fields at the `bootimg.h` offsets (`recovery_dtbo_size` 1632,
`recovery_dtbo_offset` 1636, `header_size` 1644, `dtb_size` 1648, `dtb_addr`
1652, `id` 576..608), write all five sections in canonical order zero-padded to
the page, rebuild the size fields and recompute the mkbootimg SHA-1 `id`.
`ramdisk_edit.py` applies the section 7.1 edit and writes the rebuilt header.
The build boot pin in `kernel/boot-pinned.txt` pins another image
(`b80e14d2...`) and was not changed for this zip.

### 7.4 What was checked for v10, and what was not

- Recomputed in streaming against the GoFile upload of v10, without writing the
  5.8 GiB zip to local disk: total size and Content-Range, full-zip SHA-256
  and MD5, 13 central-directory entries and names, ZIP64 offsets/sizes/CRC,
  local headers, CRC and decompressed SHA-256 of every entry. All passed.
- `super.img`, `dtbo.img`, `updater-script` and the four directory entries are
  identical to v9 (same CRC/SHA-256/bytes). `boot.img` equals `89fbedd6...`.
  The small files equal the repository copies: `update-binary` `0c23c8e2...`,
  `install-logical.sh` `52fb3e74...`, `check-super.sh` `07fa3701...` (with
  `EXPECTED=9437184000`), `images.sha256` `5480a33f...`, `FLASH-INFO.txt`
  `abe8ba13...`.
- `sh -n` passed for `install-logical.sh` and `check-super.sh`.
- Preflight controls `check_table` (liblp table of the 16 MiB `super.img`
  prefix), `check_boot` and `check_installer` passed against the verified
  entries. `check_content` and `check_libs` need full EROFS trees and were not
  run.
- The local `audit-zip.sh --deep`, `tools/release/verify-zip.sh` and
  `verify-release.sh` were not run on the 5.8 GiB zip: the project disk has
  only 3.3 GiB free and `fsck.erofs` is absent. Their streaming equivalents
  (zip hashes, entry hashes, liblp metadata, installer and boot checks) passed
  above. `zip -T` was not run on the full remote file; the central directory
  parsed with `zipfile` and `unzip -l` on a sparse mirror of the exact layout.
- `versions/` archives and the EROFS trees were not re-extracted; file contents
  inside `system`, `vendor` and the other logical partitions were not re-read
  this turn. They are the v9 bytes, whose frozen hashes were verified here and
  whose earlier v9 audit/verify-release results are recorded in
  [DOWNLOAD.md](DOWNLOAD.md).

### 7.5 What remains to prove on the S20

No phone test was run for v10. The boot fix is supported by the pstore trace,
the ramdisk/header comparison and static checks, not by a boot on a phone.
Still unproven after flashing v10:

- that the corrected first-stage `init` completes the root switch on the real
  EROFS `system` and reaches the Android 17 `init`;
- that the bootloader starts `89fbedd6...` without the red fastboot screen;
- boot, display, touch, Wi-Fi, Bluetooth, mobile data, calls, sound, cameras
  and fingerprint, and the stability of `super` after the one-pass write.

A flash is not requested here; record each result in [TESTING.md](TESTING.md)
only after it is observed on the phone.

### 7.6 v11 boot fix (2026-12-17)

The v10 ramdisk root lacks `/apex`, `/bootstrap-apex`, `/linkerconfig` and
`/tmp`. AOSP 17 second-stage `init` calls `MountExtraFilesystems()`, which
fatally mounts tmpfs on `/apex`, `/bootstrap-apex` (when
`NeedsTwoMountNamespaces()` is true) and `/linkerconfig` before `apexd` and
`zygote`; `init.rc` early-init mounts tmpfs on `/tmp` before `apexd-bootstrap`.
The v11 `boot.img` adds those four root directories (mode 0755, root owner) and
changes nothing else: all 17 v10 cpio entries, the kernel, the dtb and the
header fields other than `ramdisk_size`/`id` are unchanged.

- `boot.img`: 44 883 968 bytes, SHA-256
  `8174b3d539e877defeb94b1dca3b8ca67012abe938bd8f05ac7df3d02647a591`,
  header `id` `965d7a5d3a7bac668ba60f9dc5d579199206b710` — <https://gofile.io/d/LVHHd241>
- `OriginOS7-boot-fix-v11.zip`: 20 607 113 bytes, SHA-256
  `1922d68d3d794f06f74f067b0faaf61b47da757cc5cfb7905e7c2f70f5fdc68e`,
  MD5 `87b741c7c80cba68d8c727912bc621b4` — <https://gofile.io/d/xgtdXPhq>
- Release/tag `boot-fix-v11`; the v10 release and tag stay visible.
- Checks: `check_boot` PASS, `check-boot-fstab.py` PASS, `check-sizes.sh`
  58 passed / 0 failed, `check-route.sh` OK. See
  [reports/BOOT-REVIEW-v11.md](../reports/BOOT-REVIEW-v11.md).
- The full 5.8 GiB zip was not rebuilt (disk too small). v11 is boot-only and
  applies over v10; a future full rebuild must pack this v11 `boot.img`.
- Revised full-boot probability: **10–20 %** after the 2026-12-17 follow-up (`reports/BOOT-REVIEW-v11.md` §12): v10 keeps the ungated `vspflinger.rc` active and the `health` path is still conditional; both fixes are prepared for the next rebuild (`hw/health/health_fix.py`, `hw/vivo/display-services-off.sh`), not in the boot-only v11 zip. No static hard point is proven on the documented `Format Data` path.
