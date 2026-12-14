# First-boot diagnosis — new base PD2609 + x1s factory vendor

This document replaces yesterday's diagnosis. The base changed: the system is
still OriginOS 7 `PD2609` (Android 17), but `vendor` and `odm` are now the
factory ones of the `x1s` (Android 11, `target-level` 4,
`ro.vndk.version=30`). The kernel is Artisan `4.19.325-cip119-st3-ArtisanKRNL-v4.0.1`,
`system` is in EROFS LZ4, and the installer writes the logical partitions one
by one.

The goal does not change: when the phone does not boot, have the cause written
on the SD card, without a PC and without guessing.

Three scripts, one readable file for the flash and one for the boot:

| Script | Where | When | File written |
|---|---|---|---|
| `diag-avant-flash.sh` | TWRP | before the flash | `/external_sd/ORIGINOS7-DIAG.txt` (section AVANT) |
| `diag-apres-flash.sh` | TWRP | after the flash, without rebooting | the same file (section APRES) |
| `premier-demarrage.sh` | Android or TWRP | when the boot fails | `/external_sd/ORIGINOS7-JOURNAL-<date>.txt` |

The flash file holds both sections. Send it once. The measurements on the
kernel, the EROFS mount and the limits of this work are in
[`DIAGNOSTIC-PREMIER-BOOT-KERNEL.md`](DIAGNOSTIC-PREMIER-BOOT-KERNEL.md), with
the exact SHA256 of the scripts.

## 0bis. Read where it stops, in this order

Four commands, each answering a different question. `tools/diag/diag.sh`
already writes the last two as the sections `hals` and `logcat-boot`.

```sh
# 1. quels services vivent
lshal | grep -vE '^\s*$'

# 2. ce que le framework a demandé et n'a pas obtenu
logcat -d -b all | grep -iE 'Waiting for service|waitForService|is not declared in the vintf'

# 3. les quatre processus qui décident entre logo et écran d'accueil
for t in init vold keystore2 system_server; do echo "== $t"; logcat -d -b all | grep -i "$t" | tail -n 200; done

# 4. le détail d'un refus
logcat -d -b all | grep -iE 'failed to mount /data|vold.*metadata|keystore2.*(KeyMint|keymaster)|gatekeeper|avc: denied' | tail -n 300
```

### The three points to look at first

| Point | What you read | What it means |
|---|---|---|
| Mount of `/data` | `failed to mount /data`, `vold` in a loop, `keystore2` silent | `vold` does not get the FBE key: `keystore2` or `keymaster` does not answer. Nothing starts without `/data`. |
| `gatekeeper` | `Waiting for service android.hardware.gatekeeper` | No screen lock, and `LockSettingsService` can block the boot. HAL present on the vendor side (`VENDOR-GAPS.md` §10). |
| `composer` | `lshal` without `android.hardware.graphics.composer`, or `Cannot get composer` | SurfaceFlinger has no screen to drive: logo, then black, while `system_server` runs. |

The journal written on the SD card by `tools/diag/diag.sh` holds `lshal`, the
named services, the requested interfaces, and the lines of `init`, `vold`,
`keystore2` and `system_server`. No computer needed: `Advanced` > `Terminal`
in TWRP, then `sh /external_sd/diag.sh --wait 900`.

## 0. What changes for the diagnosis

| Item | Old base | New base | Consequence |
|---|---|---|---|
| `system` | EROFS | EROFS **LZ4** | Checked on `boot.img`: EROFS, LZ4 and `incompat 0x1` are supported (appendix §4). |
| `vendor`, `odm` | recent ArtisanROM | **factory x1s, Android 11**, `target-level` 4 | The HALs are in VNDK 30. An Android 17 system expects a precise VINTF compatibility. |
| VNDK | — | `ro.vndk.version=30`, `mapping/30.0.cil`, `com.android.vndk.v30.apex` | A missing apex or mapping blocks the linker and the services. |
| Kernel | Artisan v5 | Artisan **v4.0.1**, `4.19.325-cip119-st3` | `pstore` and `last_kmsg` are present (appendix §4). |
| Installer | `super` table rebuilt | logical partitions **one by one**, `super` table untouched | A failed flash can leave a new `system` and an old `vendor`. Check each partition, not only the table. |
| TWRP | Artisan | Artisan | `lpdump`, `lpdumpd`, `sha256sum` are in the ramdisk (checked). |

The verdict can no longer be satisfied with "the super table is good". It must
name the partition whose bytes are not those of the zip. That is the job of
`diag-apres-flash.sh`.

## 1. Before the flash

The script reads the reference state: model, `super` table, mappers, sizes,
expected fingerprints, last known flash log. It writes nothing on the
partitions.

From a Windows PC, in the folder that holds the script:

```
adb devices
adb push diag-avant-flash.sh /tmp/
adb shell sh /tmp/diag-avant-flash.sh
```

Without a PC, copy the script to the SD card, then in TWRP
`Advanced` > `Terminal`:

```
sh /external_sd/diag-avant-flash.sh
```

To read the expected fingerprints directly from the zip:

```
sh /external_sd/diag-avant-flash.sh --zip /external_sd/OriginOS7-S20.zip
```

The script extracts `images.sha256` and `FLASH-INFO.txt` from the zip. It does
not hash the 7 GiB of the zip.

What the file holds:

- `modele`: `ro.boot.em.model`, then `/proc/cmdline`, then `/proc/bootconfig`.
  Expected on this phone: `SM-G980F` or `SM-G981B`.
- Full `lpdump` and `lpdump -s`. `lpdump` is a client: it talks to the service
  `lpdumpd`. If the service is not started in TWRP, the script starts
  `/system/bin/lpdumpd`, waits two seconds and tries again. Both exit codes
  are written.
- `ls -l /dev/block/mapper`, the name and size of each `dm-N`.
- The physical sizes of `boot`, `dtbo`, `vbmeta`, `super`, `userdata`,
  `metadata`, `persist`, read from `/sys/class/block/*/size`.
- The sum of the logical partitions against the `super` budget of
  `9 437 184 000` bytes (9 000 MiB). `boot` must be 61 865 984 bytes
  (59 MiB), `dtbo` 8 MiB.
- `images.sha256`: three columns, `sha256  octets  nom`.
- The last lines of the previous flash, if `/tmp/recovery.log` exists.

End of the file:

```
== RESULTAT ==
flash: pas encore execute dans cette session
etat: reference enregistree
sortie: /external_sd/ORIGINOS7-DIAG.txt
```

## 2. After the flash

Do not reboot. In the same TWRP, with the same cable:

```
adb push diag-apres-flash.sh /tmp/
adb shell sh /tmp/diag-apres-flash.sh --zip /external_sd/OriginOS7-S20.zip
```

The script adds the section APRES to the same file. It reads `lpdump`,
`lpdump -s`, the mappers and the sizes again, then computes the SHA256 of the
seven written images: `system`, `system_ext`, `product`, `vendor`, `odm`,
`boot`, `dtbo`. That reads about 8.6 GiB, so count 1 to 4 minutes. It writes
`calcul sha256: system (<taille> Mio)...` before each image.

For each partition, the line is:

```
system|7258865664|<sha256>|<sha256 du zip>|identique
vendor|1072431104|<sha256>|aucune|sans_reference
product|0|ABSENT||absent
```

The final verdict is one of these five sentences:

| Verdict | Meaning | Action |
|---|---|---|
| `FLASH: COMPLET - 7 images, 7 empreintes identiques` | The seven partitions are present and their bytes are those of the zip. | The boot problem is not the write. Go to the first-boot log. |
| `FLASH: DIFFERENT - N empreinte(s) differente(s)` | One or more partitions do not hold the bytes of the zip. | Flash the zip again. If the same partition still differs, it is written wrong or the zip is damaged. |
| `FLASH: INCOMPLET - N image(s) absente(s)` | A mapper is missing. The `super` table lacks the partition, or the mapping failed. | Read `lpdump`: is the partition in the table? If not, flash again. If yes, the mapper was not created. |
| `FLASH: ECHEC - E1001 ...` | The flash log holds an error code. | The code names the step. `E1001 system failed`, `E3004` wrong model, `E5001` backup of `boot` impossible. |
| `FLASH: ECHEC - voir JOURNAL DU FLASH` | The log holds `failed`, `Failed` or `Error` without a known code. | Read the last 100 lines of the section `JOURNAL DU FLASH`. |

If `images.sha256` is absent, the script still hashes the partitions but cannot
compare: the verdict is `PARTIEL`. Pass `--manifest` or `--zip` to compare.
`--no-hash` skips the 8.6 GiB, and then the verdict says nothing about the
written bytes.

## 3. The first boot: three cases

`premier-demarrage.sh` picks its mode by itself: `getprop ro.twrp.version` not
empty = TWRP, else Android. Forcing works with `--twrp` or `--android`.

It writes one text file. The logs are truncated: 8 MiB for `logcat`, 4 MiB for
`dmesg`, 2 MiB for `last_kmsg`, 200 KiB per entry of `dropbox`, `tombstone` or
`ANR`. The rare `*.enc.z` files of `pstore` are copied raw next to the log, to
be decompressed on the PC.

### Case (a) — Android `adbd` answers on USB

```
adb devices
```

The line must end with `device`, not `unauthorized` or `offline`. If it says
`unauthorized`, accept the USB key on the screen. If the screen is black, this
is case (b).

```
adb push premier-demarrage.sh /sdcard/
adb shell sh /sdcard/premier-demarrage.sh
adb pull /sdcard/ORIGINOS7-JOURNAL-20261213-153000.txt .
```

Replace the date with the one shown at the end of the script. The script
collects:

- Full `getprop`, `ro.boot.em.model`, `ro.vndk.version`,
  `sys.boot_completed`, `ro.boot.bootreason`, `ro.boot.verifiedbootstate`.
- `/proc/version`, `/proc/cmdline`, `/proc/bootconfig`.
- `dmesg`, then `logcat -b kernel` if `dmesg` is empty. Without root, `dmesg`
  can be refused; the script tries `su -c` (KernelSU) with a 20 s timeout, so it
  does not block when the screen is black and the root request cannot be
  accepted.
- `logcat -b all` and `logcat -b events`, end only.
- `service list`, `ps -A`, `lshal`, `dumpsys activity services`,
  `dumpsys window` (focus, locked screen).
- `dropbox`, `tombstones`, `ANR`, `pstore`, `last_kmsg`.
- The VNDK 30 state: `/system/apex`, `/vendor/etc/selinux/mapping`, the first
  40 lines of `30.0.cil`.

By hand, if the script cannot run:

```
adb shell getprop
adb shell dumpsys activity services
adb shell service list
adb shell logcat -d -b all -v threadtime
adb shell su -c dmesg
```

`logcat` shows the Java services that die, the SELinux refusals and the link
errors. `dmesg` shows the kernel, the EROFS mounts and the drivers. `getprop`
shows the boot properties. `service list` shows which Binder services are
registered.

### EROFS alert in the log

`premier-demarrage.sh` looks for EROFS mount errors in the whole log. If it
finds some, it puts a block `>>> ALERTE PRIORITAIRE : MONTAGE EROFS / SYSTEM` at
the head of the file, before the rest. The exact texts are in appendix §4.5.

### Case (b) — Android `adbd` does not answer, but TWRP starts

This is the important case: the system is not alive enough for `adbd`, the
recovery is.

1. Power off, then `Volume Up` + `Power` until the TWRP logo.
2. Plug the cable. `adb devices` must show a line that ends with `recovery`.
3. Push and run the script:

```
adb push premier-demarrage.sh /tmp/
adb shell sh /tmp/premier-demarrage.sh
```

Without a PC: copy the script to the SD card, then `Advanced` > `Terminal`:

```
sh /external_sd/premier-demarrage.sh
```

The script mounts what is missing and formats nothing:

```
mount /data
mount /persist
mount /metadata
```

`/data` is essential for `dropbox`, `tombstones` and `ANR`. `/persist` keeps the
calibration data and a few logs. `/metadata` serves encryption and the update;
it is read, not modified.

Files read:

| Path | What it holds |
|---|---|
| `/data/system/dropbox/` | Crash reports and system logs, often in gzip. The script decompresses them. |
| `/data/tombstones/` | Tombscones of the native processes: crash address, stack, faulty library. |
| `/data/anr/` | "Application Not Responding" traces: the service that blocks the boot. |
| `/persist/` | Calibration, carrier configuration, small logs. The script extracts the text. |
| `/cache/recovery/last_log`, `/tmp/recovery.log` | Flash and recovery log. |
| `/sys/fs/pstore/` | Kernel log of the previous boot, if a panic wrote it. |
| `/proc/last_kmsg` | Kernel log of the previous boot, clear text, 2 MiB. The main source. |

`/proc/last_kmsg` and `pstore` give the kernel of the failed boot, its mount
messages, its driver errors and the panic if there is one. TWRP has its own
kernel: its `dmesg` describes TWRP, not the failed boot. The failed boot is
`last_kmsg` or `pstore`, never the `dmesg` of TWRP.

Two traps:

- If `/data` is encrypted and TWRP does not decrypt it, `dropbox`,
  `tombstones` and `ANR` are unreadable. TWRP asks for the password or the
  pattern at start. Do not format for that: the evidence would be lost.
- TWRP can reuse the region `log_kernel`. Look at the first lines of
  `last_kmsg` (kernel version, date): if they speak of TWRP, the log is
  already overwritten.

To read the ROM properties without a system, mount `System` and `Vendor` in
TWRP, then:

```
cat /system/build.prop | grep -E 'ro.build.version.release|ro.vndk.version'
cat /vendor/build.prop | grep -E 'ro.vndk.version|ro.build.version.release'
ls -l /system/apex | grep vndk
ls -l /vendor/etc/selinux/mapping
head -40 /vendor/etc/selinux/mapping/30.0.cil
```

This is the direct check of the new base: Android 17 on one side, Android 11
vendor and VNDK 30 on the other.

### Case (c) — nothing starts

Neither Android `adbd`, nor TWRP: no kernel runs, so no log is readable.
`last_kmsg` and `pstore` are in RAM, they survive a forced reset, but a kernel
(TWRP) is needed to read them. Without TWRP, there is nothing to send.

What can still be done:

1. Forced reset: `Volume Down` + `Power` for 10 seconds. Do not remove the
   battery: that would erase the RAM and the traces.
2. Try TWRP again: `Volume Up` + `Power`. If it starts, go back to case (b).
3. Download mode: `Volume Down` + `Power`, then `Volume Up` to confirm. If
   Odin sees the phone, the bootloader lives; the kernel or the system is at
   fault. It is the only signal available.
4. If download mode does not answer either, the phone is stuck at the
   bootloader: stock firmware with Odin, or the service center. No log to
   retrieve.

Do not erase `EFS`, `persist` or `metadata` to "see". These partitions do not
always rebuild themselves.

## 4. Short procedure in seven steps

1. **Format nothing, erase nothing.** Note what the screen shows (black,
   Samsung logo, vivo logo, animation, reboot) and how long you waited before
   forcing TWRP.
2. **Plug the cable and test `adb`.** On the PC: `adb devices`. If the line ends
   with `device`, this is case (a): `adb push premier-demarrage.sh /sdcard/`,
   then `adb shell sh /sdcard/premier-demarrage.sh`, then `adb pull`.
3. **If `adb` does not see Android**, power off and force TWRP:
   `Volume Up` + `Power`. Plug again. `adb devices` must show `recovery`.
4. **In TWRP**, push the script and run it: `adb push premier-demarrage.sh
   /tmp/` then `adb shell sh /tmp/premier-demarrage.sh`. Without a PC, copy the
   script to the SD card and type `sh /external_sd/premier-demarrage.sh`.
5. **Retrieve the file.** It is in `/external_sd/ORIGINOS7-JOURNAL-...txt`,
   else in `/tmp`. On the PC:
   `adb pull /external_sd/ORIGINOS7-JOURNAL-20261213-153000.txt .`
6. **If TWRP does not start**, go to download mode (`Volume Down` + `Power`,
   then `Volume Up`). If Odin sees the phone, the bootloader lives but there is
   no log: this is case (c). Do not erase `EFS`, `persist` or `metadata`.
7. **Send the file** and answer four questions: what the screen shows, the wait
   time, the exact flash order, and whether `Format Data` was done. Do not send
   a screenshot instead of the log.

Next: [`DIAGNOSTIC-PREMIER-BOOT-KERNEL.md`](DIAGNOSTIC-PREMIER-BOOT-KERNEL.md)
for the kernel, the EROFS measurements, the limits and the SHA256 of the three
scripts.
