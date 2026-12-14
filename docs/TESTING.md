# Test the first boot

Guide for the owner of the phone. It needs no computer: everything is done from
the S20. Nothing has been flashed yet. This document also describes the rollback,
to read **before** flashing.

If the phone does not boot, go straight to section 5.

Menu names are quoted as the French interface shows them.

## 1. Before flashing

### The backup to make

To do in TWRP, once, **before** the ROM zip:

1. TWRP > `Backup`.
2. Tick `Boot` and `Dtbo`. Nothing else.
3. Choose `Storage` > `Micro SD card` when a card is present, otherwise
   `Internal Storage`.
4. Swipe to back up.

TWRP writes `boot.emmc.win`, `dtbo.emmc.win` and `.info` files in
`TWRP/BACKUPS/<serial number>/<date>/`. That is the safety copy. Do not delete
it, do not format the SD card before the end of the tests.

If you do not have TWRP yet: it installs with the Odin pack, and the Odin pack
needs a computer. Do that step before you go on.

### What you need at hand

| Item | Where | Why |
|---|---|---|
| `OriginOS7-S20.zip` | SD card or USB key | the ROM to flash |
| TWRP backup `Boot` + `Dtbo` | SD card if possible | rollback |
| The ArtisanROM Odin pack | on a computer, or kept aside | reinstall TWRP when the recovery breaks |
| Stock firmware of the exact model | on a computer | full rollback, the only guaranteed method |
| Battery above 50 % | — | a flash cuts the power |
| About 8 GiB free | SD card or USB key | the zip plus the working margin |

Without a computer, you can flash and come back with TWRP. You cannot reinstall
TWRP nor go back to the stock firmware. So keep the Odin pack and the stock
firmware accessible from another device.

### Check the SHA256 from Android

The figures of the zip come out of the build, never from a hand: they are in
`docs/DOWNLOAD.md` and in `docs/ZIP.txt`, and `tools/release/verify-zip.sh`
compares them with the zip before publishing.

- Figures of the build: see [DOWNLOAD.md](DOWNLOAD.md), written by the build.

Two methods, without a PC:

- In TWRP: `Advanced` > `Terminal`, then
  `sha256sum /external_sd/OriginOS7-S20.zip` (or the path of the USB key)
- In Android: a hash app from the Play Store, or Termux when you have it already,
  then the same command on the path of the file.

If the value differs, do not flash. Download the zip again. An incomplete zip
installs halfway and leaves the phone without a system.

## 2. The flash and the first boot

The order counts: **Format Data first, the zip after**. The format erases the
internal storage, so the zip must be on the SD card or on the USB key.

1. Copy `OriginOS7-S20.zip` to the SD card or the USB key.
2. Power the phone off.
3. Hold `Volume Up` + `Power` until the TWRP screen.
4. `Wipe` > `Format Data` > type `yes`. Stay in TWRP, do not reboot.
5. `Install`, choose `OriginOS7-S20.zip` on the SD card or the USB key, swipe to
   confirm.
6. Watch the messages. The screen shows the ASCII logo, then
   `Format Data already done? The boot and dtbo backup starts now.`, then the
   lines of `super`, of `boot` and of `dtbo`. The backup of `boot` and of `dtbo`
   is made at that moment, before any write.
7. When the flash is over: `Reboot` > `System`.

The order of the writes is set by the installer: `super`, then `boot`, then
`dtbo`. `super` is written in one block, table included, then read back. `boot`
and `dtbo` follow, each one read back and compared with `images.sha256`.

### What is normal to wait for

| Moment | Normal duration | Remark |
|---|---|---|
| Flash in TWRP | 10 to 20 minutes | do not lock, do not unplug |
| Black screen after the reboot | 30 to 60 seconds | the kernel starts, the screen is not ready yet |
| Logo then animation | 5 to 15 minutes | an automatic reboot is possible |
| Logo loop | watch it | wait 15 minutes before concluding a failure |

During the first boot: do not press the buttons without a reason, do not force a
reboot before 15 minutes, do not remove the SD card.

If the phone shows nothing after 15 minutes, or loops without end: go to section
4 for the logs, then to section 5 for the rollback.

The flash writes `super`, `boot` and `dtbo` only. It does not touch the
bootloader, the recovery nor `vbmeta`. The worst case is a boot loop, and TWRP
stays usable. The exact list is in `FLASH-INFO.txt` inside the zip.

## 3. Checks after the first boot

Do the tests in this order. Note the result in the table of section 6. A feature
is "OK" only after a real use.

| Order | Point | What to look at | Where | If it does not work, note |
|---|---|---|---|---|
| 1 | Mobile network | the SIM card is detected, the signal bars move, the data goes up | `Paramètres` > `À propos` > SIM state, notification shade | carrier, exact text of the error, `Paramètres` > `Réseau` > APN |
| 2 | Calls | a call goes out and a call comes in, the sound passes both ways | phone app, call to another number | call error, no sound, carrier name, `logcat` |
| 3 | SMS | an SMS goes out and arrives | Messages app | error code, name of the message centre |
| 4 | VoLTE | the VoLTE icon appears, the call stays in 4G | notification shade, `Paramètres` > `Réseau` | carrier, option missing or refused |
| 5 | Wi-Fi | the phone sees the networks, connects, loads a page | `Paramètres` > `Wi-Fi` | 2.4 or 5 GHz band, error message, SSID |
| 6 | Bluetooth | a headset or a speaker pairs and is heard | `Paramètres` > `Bluetooth` | device name, step that fails |
| 7 | Camera | a camera app opens, the viewfinder shows, a photo is taken | camera app present on the system | app missing, black screen, closing message |
| 8 | Fingerprint | the enrolment of a finger starts and goes to the end | `Paramètres` > `Sécurité` > `Empreinte` | expected: likely failure (see `docs/FINGERPRINT.md`). Note the message |
| 9 | Torch | the tile lights up, the LED shines | notification shade | tile missing, LED that does not light |
| 10 | Sound | ringtone, media, speaker and earpiece | `Paramètres` > `Son`, playing a video, a call | output concerned, volume, crackles |
| 11 | Touch | the whole panel answers, the edges too, multi-touch | the whole interface, pinch to zoom | dead zone, shifted coordinates |
| 12 | 120 Hz | the frequency option exists and applies | `Paramètres` > `Affichage` > `Mouvement` | option missing, back to 60 Hz, heat |
| 13 | USB | the cable charges, an OTG key is read | charger, USB OTG key | cable type, device not recognised |
| 14 | Play Store | the app is present and opens | app drawer | the Play Store is injected at build, never run (see `docs/GAPPS-MAGISK.md`) |

After each test, note also: the time, what you touched, and whether the phone
rebooted on its own.

## 4. Get the logs without a PC

Every file goes to `/sdcard/`, then to the SD card.

### `recovery.log`

It is the log of the flash. It is in TWRP.

1. `Advanced` > `Copy Log`.
2. TWRP writes `/sdcard/recovery.log`.
3. To send it later: `Mount`, tick `Micro SD card`, then in `Advanced` >
   `Terminal`: `cp /sdcard/recovery.log /external_sd/` (the path of the card can
   be `/sdcard1`; `ls /` to find it).

### `last_kmsg` or ramoops

It is the kernel log, the one that says why the boot stops.

In TWRP > `Advanced` > `Terminal`:

```
cp /proc/last_kmsg /sdcard/last_kmsg.txt
```

If the file does not exist:

```
cp /sys/fs/pstore/console-ramoops-0 /sdcard/ramoops.txt
```

Then copy to the SD card as above.

### `logcat`

It exists only when Android boots. Without a PC, the simplest method is the
built-in bug report:

1. `Paramètres` > `À propos du téléphone` > touch `Numéro de build` 7 times.
2. `Options pour les développeurs` > `Générer un rapport de bug`.
3. Wait for the end, then share the file from the notification to a mail or an
   online storage.

The report holds `logcat`. If the phone does not boot, `logcat` is not reachable
without a PC: `last_kmsg` and `recovery.log` are enough for a first diagnosis.

### Send the files

- If the phone boots: `Fichiers` > select the files > share to a mail or an
  online storage.
- If it does not boot: copy to the SD card, then read the card from another
  device and send the files.
- Name the files with the date: `recovery-2026-12-12.log`.

Do not attach a screenshot in place of a log: it does not hold the error code.

## 5. Rollback

To do as soon as the phone does not boot, or to come back to the state before.

1. Power off, then `Volume Up` + `Power` to enter TWRP.
2. `Restore`, choose the backup of the day, tick `Boot` and `Dtbo` only.
3. Swipe to restore.
4. `Wipe` > `Format Data` > type `yes`.
5. `Reboot` > `System`.

If the backup does not show: `Install` > `Install Image`, choose `boot.emmc.win`,
target `Boot`. Do it again with `dtbo.emmc.win`, target `Dtbo`. Then format the
data and reboot.

The script of the zip also creates `/sdcard/OriginOS7-backup/boot.img` and
`dtbo.img`, plus a copy on `/external_sd` or `/usb-otg` when those storages are
mounted. `Install` > `Install Image` works with those two files too.

Full return to the stock firmware: computer, Odin, firmware of the exact model
(AP + BL + CP + CSC). It is the only guaranteed method.

### What you must not do

- Do not flash `boot.emmc.win` on a partition other than `Boot`, nor
  `dtbo.emmc.win` anywhere but on `Dtbo`.
- Do not restore a `System` backup on the dynamic partitions of this port.
- Do not tick `Repartition` in Odin, and do not load a PIT file.
- Do not flash the `.tar` of the Odin pack in TWRP, nor a ROM zip in Odin.
- Do not format the internal storage before the zip and the backup are copied to
  the SD card.
- Do not relock the bootloader.
- Do not flash a firmware of another model.
- Do not chain flashes: read the logs first.

## 6. Results of the first boot

To fill after the checks. `État`: OK, KO, partial, or to do.

| Feature | État | Remark |
|---|---|---|
| Boot | | |
| Mobile network | | |
| Calls | | |
| SMS | | |
| VoLTE | | |
| Wi-Fi | | |
| Bluetooth | | |
| Camera | | |
| Fingerprint | | |
| Torch | | |
| Sound | | |
| Touch | | |
| 120 Hz | | |
| USB | | |
| Play Store | | |
| Other | | |

## See also

- Installation and rollback: [docs/INSTALL.md](INSTALL.md)
- Limits of the port: [docs/ETAT-DES-FONCTIONS.md](ETAT-DES-FONCTIONS.md)
- Root, GApps and Play Integrity: [docs/ROOT-GMS.md](ROOT-GMS.md)
- State of the features: [docs/STATUS.md](STATUS.md)
