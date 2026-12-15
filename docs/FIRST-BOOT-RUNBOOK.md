# First boot runbook

The execution guide for the first flash of OriginOS 7 on the S20 (`x1s`), from a
computer. One route, from the first command to the decision after the reboot. A
person or an agent that reads this page from top to bottom does not have to guess
anything: every command is written out, and every step gives the result to
expect.

This page does not promise that the phone boots. It says what to run, what to
read, and when to stop. What depends on the phone itself is marked at the place
where it matters, in section 9.

The order the installer takes is `super`, then `boot`, then `dtbo`
(`assets/update-binary:98-101`, `assets/install-logical.sh:92-120`).

## 1. What you need, and what must be true

### 1.1 The hardware and the files

| Item | Detail |
|---|---|
| Phone | Galaxy S20 SM-G980F (`x1s`), bootloader already unlocked, TWRP installed |
| Cable | the data cable of the phone, plugged straight into the computer, no hub |
| Computer | Linux or macOS for the commands below. Windows: the same steps, with `flash-pc.bat`, `test-boot.bat` and `recover-pc.bat` instead of the `.sh` files |
| ROM | `OriginOS7-S20.zip`, and its size and SHA256 read from [`DOWNLOAD.md`](DOWNLOAD.md) at the moment of the flash |
| Free space | 8 GiB on the computer for the work directories, and the zip itself |
| Way back | the Odin pack and the stock firmware of the exact model, on the computer: [`../odin/README.md`](../odin/README.md) |
| Card | a microSD card in the phone, for the TWRP backup of section 1.3 |

### 1.2 The tools and their versions

| Tool | Version seen when this page was written | Check | Needed by |
|---|---|---|---|
| `adb` | Android Platform-Tools 35 or later | `adb version` | every step |
| `sha256sum` | GNU coreutils 9.x | `sha256sum --version` | the flash, the restore |
| `python3` | 3.8 or later | `python3 --version` | `read-images.sh`, the capture |
| `fsck.erofs` | erofs-utils 1.7.1 or later | `fsck.erofs --version` | `read-images.sh`, without root |
| `unzip` | any | `unzip -v` | reading a member of the zip |
| `zip` | any | `zip -v` | the capture writes its archive |

Install them before step 1: Debian or Ubuntu
`sudo apt install adb coreutils python3 erofs-utils unzip zip`, macOS
`brew install android-platform-tools coreutils python erofs-utils`.

### 1.3 What must be true before step 1

All five are true, or the run does not start.

| # | What | How to see it | What it must show |
|---|---|---|---|
| 1 | The phone is in TWRP, not in Android and not in download mode | `adb devices` | one line, `<serial>` then `recovery` |
| 2 | TWRP answers adb | `adb shell getprop ro.twrp.boot` | `1` |
| 3 | The model is the one this port is built for | `adb shell getprop ro.product.device` | `x1s` |
| 4 | The backup of `boot` and `dtbo` is made | `adb shell ls -l /sdcard/TWRP/BACKUPS` | one folder per backup date, from `Backup` with `Boot` and `Dtbo` ticked, on the microSD card |
| 5 | The zip is on the computer, whole | `sha256sum OriginOS7-S20.zip` | the value of [`DOWNLOAD.md`](DOWNLOAD.md), character for character |

Back up before anything else, in TWRP: `Backup`, tick `Boot` and `Dtbo` only,
`Storage` > `Micro SD card`, swipe. TWRP writes
`TWRP/BACKUPS/<serial>/<date>/boot.emmc.win` and `dtbo.emmc.win`. That folder is
the safety copy: do not delete it, do not format the card before the end.

The installer also makes its own copy, during the flash, in
`/sdcard/OriginOS7-backup/`: `boot.img`, `dtbo.img` and their hashes. Both copies
serve the rollback; the TWRP one survives a `Format Data`, the other does not.

### 1.4 The paths used below

All of them are relative to the repository root, which is the folder that holds
`README.md`.

| Path | What it is |
|---|---|
| `OriginOS7-S20.zip` | the ROM, where you put it |
| `tools/device/read-images.sh` | reads the images and compares them to the reference |
| `tools/verify/check-zip.sh` | the gate of the zip: sizes, mapping, APEX, pin, super table |
| `tools/pc-test/flash-pc.sh` | the flash, from the computer, in TWRP |
| `tools/pc-test/test-boot.sh` | waits for the phone, collects the evidence, writes a verdict |
| `tools/device/first-boot-capture.sh` | read-only collection from the phone, one zip |
| `tools/device/fingerprint-check.sh` | read-only fingerprint check on a booted phone |
| `tools/device/boot-restore.sh` | puts the saved `boot` back, and `dtbo` with `--dtbo` |
| `tools/boot-diag/twrp-collect.sh` | collection from the TWRP terminal, when Android does not answer |
| `tools/pc-test/recover-pc.sh` | the way back from the computer: restore zip, ROM zip, TWRP backup |
| `tools/pc-test/runs/` | what the PC tools write, and create: `flash-<date>/`, `run-<date>/` |

## 2. The order of operations

Do the steps in this order. Each one gives its command, the result to expect, and
its exit code.

### Step 1 — the phone answers

```
adb devices
```

Expected: one line with the serial number and `recovery`. Exit code `0`.
`unauthorized` or `offline` means the cable or the authorisation: re-plug, then
`adb kill-server` and run it again. `sideload` means the recovery waits for a
sideload: in TWRP, `Advanced` > `ADB Sideload` > `Stop`, then run it again.
Nothing else is started before this line is right.

### Step 2 — read the images, and compare them to the reference

```
sh tools/device/read-images.sh OriginOS7-S20.zip
```

Exit code `0` when the input could be read and answered, `1` when the zip or its
`super.img` cannot be read, `2` when `python3` or `sha256sum` is missing.

The exit code says what the read did, not what the images are. A run with exit
`0` can hold a verdict of `UNKNOWN` on every line, for example on a computer
without `erofs-utils`: the zip is then not proven, and step 2 is not green.

This step reads the zip only: no partition is written to, and the script pulls
nothing out of the phone. Read the `VERDICT` block at the end, and compare it
with the reference image, [`REFERENCE-IMAGE.md`](REFERENCE-IMAGE.md):

| Line of the verdict | Expected with this ROM | Why it decides the boot |
|---|---|---|
| `the 5 HIDL libraries are all in /system/lib64` | this sentence | without them, `hwservicemanager` and the vendor HALs fail at link time |
| `system_ext/etc/selinux/mapping/30.0.cil is present: nothing to add` | this sentence | without the mapping, the vendor policy does not load |
| `health, system side: the HIDL client is there` | this sentence | `system_server` gets the battery state |
| `health, vendor side: service and .rc are there` | this sentence | the service starts |
| `radio: rild and libsec-ril.so are there` | this sentence, for calls and data | a boot does not depend on it: no call, no data |

A verdict line that starts with `UNKNOWN` means a partition could not be read,
not that it is absent. Re-run it with `--keep` and read the work directory. A
`PROBLEM` or an `ABSENT` line on the five libraries or on `30.0.cil` stops the
run: the zip does not match the reference, and no write can fix that.

### Step 3 — the gate of the zip

```
bash tools/verify/check-zip.sh OriginOS7-S20.zip
```

Exit code `0` means the zip is good. The other codes each name one defect, and
each one stops the run without a write:

| Code | What the gate refused |
|---|---|
| `1` | bad usage, or an input the gate needs is missing |
| `2` | a partition is missing from the zip |
| `3` | an image is bigger than the partition it goes to |
| `4` | the SELinux mapping of the vendor is absent from the system |
| `5` | the fstab does not mount every partition |
| `6` | the VNDK APEX of the vendor is absent from the system |
| `7` | the `boot.img` of the zip is not the pinned one |
| `8` | `FLASH-INFO.txt` or `check-vendor.sh` disagrees with the images |
| `9` | the super table cannot be mounted, or a logical partition is absent |

The gate reads `super.img` with `tools/verify/check-super.sh`: the six logical
partitions `system`, `vendor`, `product`, `system_ext`, `odm`, `vendor_dlkm`
must be in its table. A zip without `system_ext` in `super` is refused with `9`.

The values it compares against are in `tools/audit/devices.conf` (partition
sizes) and `kernel/boot-pinned.txt` (the bytes and the SHA256 of `boot.img`). The
pinned `boot.img` is 44 994 560 bytes,
sha256 `3521f615624f182a12c5104c6711f33352ea6ee9857286aca359e75dd9013652`.

### Step 4 — the flash tool checks itself, and writes nothing

```
sh tools/pc-test/flash-pc.sh --zip OriginOS7-S20.zip --sha256 <the value of DOWNLOAD.md> --check-only
```

Exit code `0` when every check passes. `2` when adb is absent, when no device
answers, when the phone is not in TWRP, and when `adb devices` shows
`unauthorized`, `offline` or `sideload`: each of those stops the run before any
write and prints a message that names the state. `3` when a check fails: the zip
not found, the SHA256, the free space of `/sdcard`, a missing partition, or the
`twrp` command absent from the recovery. `1` when the run folder cannot be
written.

The summary block is the one of [`PC-TEST.md`](PC-TEST.md) section 2. Five `OK`
lines and this last line, and nothing else:

```
Mode --check-only : tout est pret. Rien n'a ete installe.
```

### Step 4b — the same four steps without a phone

Steps 1 to 4 can be replayed on the computer, with a fake `adb` and no phone, in
a temporary directory:

```
sh tools/pc-test/selftest-dry-run.sh
```

Exit code `0` when the real scripts print what this page announces: one line in
`recovery`, the verdict of `read-images.sh`, the codes of the gate, and the five
`OK` lines of `flash-pc.sh --check-only`. It also shows the stop point blocking
a zip the gate refuses, and the messages of the states where no usable phone
answers.

The fake is `tools/pc-test/fixtures/adb`. It is not adb: it answers the commands
of this page as a phone in TWRP would, it refuses every command it does not
simulate, and it never installs a zip. A passing run proves the scripts and this
page. It does not prove that a phone starts: steps 5 to 8 stay a real flash.

### Step 5 — the stop point

Read section 3. It is the last moment to stop without having written anything.
Do not go to step 6 before its three controls are green.

### Step 6 — Format Data, once

This is a TWRP menu, not a command, and the screen is on the phone. In TWRP:
`Wipe` > `Format Data` > type `yes`. It erases `/data` and `/sdcard`, so the zip
is pushed by the flash tool after this step, and the TWRP backup must be on the
microSD card.

The phone stays in TWRP. Then check it is still there: `adb devices` gives
`recovery` again, exit code `0`.

### Step 7 — the writes, one by one

One command runs the installer, and the installer writes three partitions in
this order: `super`, then `boot`, then `dtbo`. It refuses to split them: the
write of `super` carries the table of the logical partitions, and a table cut in
the middle leaves no usable `system`.

```
sh tools/pc-test/flash-pc.sh --zip OriginOS7-S20.zip --sha256 <the value of DOWNLOAD.md>
```

The tool copies the zip, checks the size on the phone, then asks:

```
Installer ce zip maintenant ? Taper oui pour continuer :
```

Type `oui` and press Enter. Any other answer writes nothing and the run stops.

Do not unplug the cable, do not lock the phone, do not open another TWRP menu
during the copy and the installation. The three writes take 10 to 20 minutes.

Exit code `0` when `twrp install` returned `0` and no error line appeared. `1`
when the answer is not `oui`, or when the installation failed. `2` when the
phone left TWRP. `3` when a check failed before the write. `4` when the copy to
the phone is incomplete: nothing was installed.

The complete output is in `tools/pc-test/runs/flash-<date>/install.log`. Read it
in this order.

#### Write 1 of 3 — `super`

What must appear in `install.log`, in this order:

```
super size check: partition 9437184000 bytes, image 9382658048 bytes
super size check: ok, 52 MiB stay free
read back ok: super, 9382658048 bytes
done: super written in one pass, the five partitions are in its table
super written and read back
```

Then prove the table, from the computer, with the phone still in TWRP:

```
adb shell blockdev --getsize64 /dev/block/by-name/super
adb shell lpdump --slot 0 /dev/block/by-name/super
```

Expected: `9437184000`, then a table that lists `system`, `system_ext`,
`product`, `vendor`, `odm` and `vendor_dlkm`, with the sizes of
[`IMAGES.md`](IMAGES.md). Both commands exit `0`; `lpdump` missing from TWRP
means an older recovery: use `adb shell ls -l /dev/block/mapper`.

A `read back ok` line absent from the log, or a size other than
`9382658048`, stops the run here: section 5, case B.

#### Write 2 of 3 — `boot`

What must appear, after the lines of `super`:

```
read back ok: boot, 44994560 bytes, sha256 …
```

The hash must be `3521f615624f182a12c5104c6711f33352ea6ee9857286aca359e75dd9013652`,
the pin of `kernel/boot-pinned.txt`. Prove it on the phone:

```
adb shell sha256sum /dev/block/by-name/boot
```

Expected: that same hash, exit code `0`. Another hash means the write did not
land: section 5, case B.

#### Write 3 of 3 — `dtbo`

What must appear, after the lines of `boot`:

```
read back ok: dtbo, 8388608 bytes, sha256 …
done: super, boot and dtbo are written and read back
```

The hash is the `dtbo` line of `images.sha256` inside the zip:

```
unzip -p OriginOS7-S20.zip images.sha256 | grep dtbo
adb shell sha256sum /dev/block/by-name/dtbo
```

Expected: the same hash on both lines, exit code `0`.

#### What must not be touched

The flash writes `super`, `boot` and `dtbo`. Nothing else is opened by the
installer. These must stay as they are, and no command of this page writes them:

| Partition or area | Why it is left alone |
|---|---|
| `vbmeta` | it carries the AVB flags of the boot chain; the port does not sign a new one |
| `recovery` | it is TWRP, the way back of every case of section 5 |
| the bootloader, the GPT table, the PIT file | a wrong write there needs Odin and the stock firmware |
| `EFS`, `persist`, `modem`, `keydata`, `prism`, `optics` | radio calibration, IMEI and keys: not restorable from the zip |
| `metadata` | the encryption state of `/data`; `Format Data` handles it |
| `super`, by hand | the installer writes it whole and reads it back; a `dd` by hand does no read-back |

### Step 8 — the reboot

Answer `oui` to the question of the tool, or in TWRP `Reboot` > `System`. Exit
code of `flash-pc.sh` is already `0` at this point; the reboot is not part of it.

The phone is not touched for 15 minutes: no button, no second reboot, no card
removed. Then go to section 4.

## 3. The stop point before the first write

Three controls, and all three green. This is the last moment where nothing has
been written.

| # | Control | Command | Green means |
|---|---|---|---|
| 1 | the zip matches the reference | `sh tools/device/read-images.sh OriginOS7-S20.zip` | exit `0`, the five library lines and `30.0.cil` as in the table of step 2 |
| 2 | the gate accepts the zip | `bash tools/verify/check-zip.sh OriginOS7-S20.zip` | exit `0` |
| 3 | the flash tool is ready | `sh tools/pc-test/flash-pc.sh --zip OriginOS7-S20.zip --sha256 <hex> --check-only` | exit `0`, five `OK` lines, `Rien n'a ete installe` |

One control not green: stop. Nothing has been written, and the phone is still
the one of before. Fix the named point, then start again at step 1. A zip that
fails control 1 or 2 is not flashed, whatever the reason to be in a hurry.

## 4. After the reboot

### 4.1 What to look at first

| Moment | What is normal | What to do |
|---|---|---|
| 0 to 60 s | black screen, then the logo | wait |
| 1 to 15 min | logo, then the boot animation | wait, no button |
| after 15 min | the lock screen or the home screen | continue below |

At 15 minutes, one of the four cases of section 5 applies. Do not decide before.

### 4.2 The collection, read-only

Run it as soon as the phone answers adb again, in Android or in TWRP:

```
sh tools/device/first-boot-capture.sh --out runs/first-boot
```

Exit code `0` when the zip is written and every item was found, `1` when the zip
is written and some items are missing (`resume.txt` lists them), `2` when adb or
a device is absent, `3` when the output directory cannot be written.

Read, in this order:

| File | What it says |
|---|---|
| `resume.txt` | `VERDICT: complete` or `VERDICT: partial`, then the list of what was found |
| `partitions.tsv` | `boot`, `dtbo` and `super`: bytes and SHA256 read from the phone |
| `text/lpdump.txt` | the six logical partitions of `super` |
| `text/logcat.txt` | `CANNOT LINK EXECUTABLE`, `FATAL EXCEPTION`, an ANR |
| `raw/pstore/` | the kernel log of the boot that failed, when the kernel wrote one |

A `VERDICT: partial` is not a failure: a phone that boots normally has no
`pstore` file, and the capture says so.

### 4.3 The fingerprint, when the home screen is reached

```
sh tools/device/fingerprint-check.sh
```

Exit code `0` when the sensor is registered and the framework answers for it,
`1` when the library is absent from `/system/lib64` or it is not the pinned file,
`2` when the library is in place and the vendor service is not registered, `3`
when the service is registered and the framework reports no sensor, `4` when the
check could not run: bad option, no adb, no device, not Android, a probe or pull
failure, or a missing pin. The one code table is in
[`FINGERPRINT-FEASIBILITY.md`](FINGERPRINT-FEASIBILITY.md), section 11.

It pushes `hw/fingerprint/probe.sh`, runs it on the phone, pulls
`/sdcard/fp-report/report.txt` into `runs/fingerprint-<date>/`, and prints a
verdict from the five blocks of the report: library, properties, `dumpsys`,
`lshal` and `logcat`. It writes on the phone only in `/sdcard/fp-report`. A
fingerprint that does not answer is a known limit of the port, not a reason to
flash again: [`FINGERPRINT.md`](FINGERPRINT.md).

### 4.4 What to capture before powering off

In this order, so nothing is lost:

1. `sh tools/device/first-boot-capture.sh --out runs/first-boot` — again, if the
   phone has been used since the first run.
2. `sh tools/device/fingerprint-check.sh` — the report.
3. The flash folder: `tools/pc-test/runs/flash-<date>/` holds `resume.txt`,
   `push.log`, `install.log`, `recovery-tail.txt`.
4. In TWRP, before any wipe: `Advanced` > `Copy Log`, then
   `sh tools/boot-diag/twrp-collect.sh` from the TWRP terminal, which copies
   `last_kmsg`, `pstore`, the table and `vbmeta` into
   `/sdcard/OriginOS7-diag/run-<date>/`.
5. Copy all of it to the computer: the run folders are already there;
   `adb pull /sdcard/OriginOS7-diag` for the TWRP collection.

Only then power off, and only if a write of section 5 is needed.

## 5. The decision tree

Four cases. Each one gives the diagnostic command, what to read, and the restore.
Nothing is written before the evidence is collected.

### Case A — black screen, no light, no logo

| | |
|---|---|
| Diagnostic | `adb devices`, then `sh tools/pc-test/test-boot.sh --wait 180` |
| What to read | the verdict of `test-boot.sh` in `tools/pc-test/runs/run-<date>/VERDICT-fr.txt`: `MODE DOWNLOAD`, `RECOVERY` or `AUCUNE TRACE` |
| Meaning | the bootloader or AVB refused `boot` and `dtbo`, or the kernel never started; a black screen leaves no log |
| Restore, step 1 | TWRP reachable: `sh tools/device/boot-restore.sh --dtbo`, exit `0` |
| Restore, step 2 | no TWRP, no adb: download mode, then Odin with the stock firmware of the exact model, [`RECOVERY.md`](../RECOVERY.md) |

### Case B — the logo loops, or the phone reboots by itself

| | |
|---|---|
| Diagnostic | TWRP terminal: `sh tools/boot-diag/twrp-collect.sh`, then `adb pull /sdcard/OriginOS7-diag` |
| What to read | `pstore-*.txt` or `last_kmsg.txt`: a kernel panic, `avc: denied`, a missing driver; `lpdump.txt`: the six partitions and their sizes |
| Meaning | the kernel starts and stops, or the vendor policy refuses `system` |
| Restore, step 1 | `sh tools/device/boot-restore.sh --dtbo`, exit `0`: the saved `boot` and `dtbo` go back, both read back and compared |
| Restore, step 2 | the table is wrong: `sh tools/pc-test/recover-pc.sh --restore-zip <zip> --sha256 <hex>`, exit `0`. That zip writes `super` alone, with the stock table |
| Restore, step 3 | nothing works: Odin and the stock firmware |

`boot-restore.sh` refuses with exit `4` when the backup is not the image this
project saved: the hash of `/sdcard/OriginOS7-backup/boot.img` must be the pinned
one, otherwise nothing is written. Exit `5` is a failed write, `6` a read-back
that differs: in both cases, run it again once, then go to step 2 of this case.

### Case C — the home screen arrives, but nothing responds

| | |
|---|---|
| Diagnostic | `sh tools/device/first-boot-capture.sh --out runs/first-boot`, then `sh tools/device/fingerprint-check.sh` |
| What to read | `text/logcat.txt`: `CANNOT LINK EXECUTABLE`, `FATAL EXCEPTION`, `ANR in`; `text/getprop.txt`: `sys.boot_completed`; `resume.txt` |
| Meaning | Android is up and one service crashes in a loop. The boot is not the problem any more; a service is |
| Restore | none at once. No write: collect, then compare with [`ETAT-DES-FONCTIONS.md`](ETAT-DES-FONCTIONS.md). Power off only after section 4.4 |

### Case D — TWRP is reachable, or it is not

| State | What it allows | Command |
|---|---|---|
| TWRP answers | `boot` and `dtbo` back, then `super` if needed | `sh tools/device/boot-restore.sh --dtbo`, then `sh tools/pc-test/recover-pc.sh --restore-zip <zip> --sha256 <hex>` |
| TWRP is gone | nothing over adb | download mode (`Volume Down` + `Power`), Odin, stock firmware |
| Android boots but TWRP is wanted | reinstall TWRP from the Odin pack | [`../odin/README.md`](../odin/README.md) |

`recover-pc.sh` exits `0` when it restored and read back every image, `1` when
the answer is not `oui` or a write failed, `2` when adb or TWRP is absent, `3`
when the file or the folder given is missing. It writes `boot`, `dtbo`,
`vbmeta` and `super` from the restore zip, nothing else.

A phone that reaches no recovery and no download mode is outside this page:
[`QUE-FAIRE-SI-CA-NE-DEMARRE-PAS.md`](QUE-FAIRE-SI-CA-NE-DEMARRE-PAS.md).

## 6. What a successful first boot looks like

Concrete signs, in the order they appear. They are the signs of a boot that
worked; none of them is promised by this page.

1. The logo, then the boot animation, then a lock screen, within 15 minutes.
2. `adb devices` gives `device`, not `recovery`, and stays so for a minute.
3. `sh tools/pc-test/test-boot.sh` prints `DEMARRE CORRECTEMENT`, and
   `VERDICT-fr.txt` holds `sys.boot_completed=1`.
4. The lock screen answers the touch, the notification shade opens, the settings
   open.
5. `sh tools/device/first-boot-capture.sh` writes `VERDICT: complete`, and
   `text/lpdump.txt` lists the six logical partitions.
6. `partitions.tsv` gives `boot` at 44 994 560 bytes with the pinned hash, and
   `super` at 9 437 184 000 bytes.
7. The SIM is seen, the Wi-Fi list fills, a sound plays on a key press.
8. The phone stays up for 10 minutes without a reboot of its own.
9. `sh tools/device/fingerprint-check.sh` exits `0`, or `1`, `2` or `3` with a
   report that names the failing layer: those codes are a known limit of the
   port, not a boot failure.

Then fill the table of [`TESTING.md`](TESTING.md), which is the list of the
features to try one by one.

## 7. Commands never to run

| Command | Why not |
|---|---|
| `dd if=super.img of=/dev/block/by-name/super` | no size check and no read-back: a cut write leaves the table half written and the phone without `system` (`E1001`). The installer writes `super` whole and reads it back |
| `adb shell dd if=... of=/dev/block/by-name/vbmeta` | `vbmeta` carries the AVB flags of the boot chain. The port does not sign a new one; a wrong write is a black screen |
| `sh hw/flash/write-partitions.sh --apply` on this first flash | it writes `boot`, `system`, `vendor`, `odm`, `system_ext`, `product`, never `super` and never `dtbo`: it is not the first-flash route, and it does not write the table |
| `fastboot flashing unlock` / `fastboot flashing lock` | the bootloader is already unlocked. A relock with a modified `boot` bricks the boot chain until Odin |
| `adb shell rm -rf /sdcard/OriginOS7-backup` | it is the backup `boot-restore.sh` reads. `Format Data` erases it too: keep the TWRP copy on the microSD card |
| `Format Data` after the flash | it erases the installer logs and its backups, the two things case B needs |
| `adb reboot bootloader` and Odin with `Repartition` or a PIT file | a wrong partition table is a stock-firmware recovery, not a zip |
| `sh tools/pc-test/flash-pc.sh` with the phone in Android | the flash needs TWRP. The tool refuses with exit `2`; do not force it |
| `adb shell su -c 'sh /sdcard/...'` on a `dd` command | root is not a check. Every write of this page reads its partition back; a hand command does not |
| `sh tools/pc-test/recover-pc.sh` without `--sha256` on a restore zip | the tool writes only a file whose hash it can compare, or it refuses |

## 8. Where the numbers come from

No size and no hash of this page is typed by hand for the flash: each one is
read from one file of the repository, and the tools compare against them.

| Value | File |
|---|---|
| `super` partition, `boot`, `dtbo`, the free margin | `tools/audit/devices.conf` |
| `boot.img` bytes and SHA256 | `kernel/boot-pinned.txt` |
| the six logical partitions of `super` | `tools/verify/check-super.sh`, and `docs/IMAGES.md` for the sizes |
| the zip size and SHA256 | `docs/DOWNLOAD.md`, written at release time |

## 9. What depends on the phone

Each line is a step that the computer cannot decide alone. Nothing else on this
page depends on the phone.

| Step | What depends on the phone | What to read instead |
|---|---|---|
| 1.3 | the serial number, the TWRP version, the backup folder name | `adb devices`, `adb shell getprop ro.twrp.version` |
| 6 | `Format Data` is a menu on the screen | `adb devices` again: `recovery` |
| 7 | the duration of the three writes, 10 to 20 minutes, and the exact progress lines | `install.log` |
| 7 | `lpdump` present or absent in the recovery | `ls -l /dev/block/mapper` when it is absent |
| 4.1 | the duration before the lock screen | `test-boot.sh --wait 180` |
| 4.3 | the fingerprint verdict | the report of `fingerprint-check.sh` |
| 5 | the state the phone is in after the reboot | `VERDICT-fr.txt` of `test-boot.sh` |

Steps 1 to 4 are the ones the computer decides alone: step 4b repeats them with
a fake phone. Steps 5 to 8, and everything after the reboot, need the phone.

## See also

- the flash from the computer, in detail: [`PC-TEST.md`](PC-TEST.md)
- the order the installer takes: [`INSTALL.md`](INSTALL.md)
- the sizes and the table: [`PARTITIONS.md`](PARTITIONS.md)
- the way back without a computer: [`../RECOVERY.md`](../RECOVERY.md)
- the pre-flash check list: [`PREFLIGHT.md`](PREFLIGHT.md)
