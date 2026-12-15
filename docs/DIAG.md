# Diagnosing a boot from the computer

`tools/diag/diag.sh` identifies why the phone boots or fails to boot. It waits for
the phone, detects its state, collects evidence in one pass, and writes one text
file with the conclusion at the top: what worked, what failed, and the first
likely cause.

It runs on a PC with `adb` and a USB cable. It writes, flashes, formats, mounts
and reboots nothing on the phone. It replaces personal identifiers with
`[MASQUE]`.

## 1. Command

```sh
cd originos7-s20
sh tools/diag/diag.sh --wait 900
```

- Linux and macOS: `sh` is sufficient; execute permission is not required.
- Windows: run the same line in **Git Bash** or WSL. `adb` must be in `PATH`
  (Android Platform-Tools).
- `--wait 900` waits 15 minutes. A first boot can stay on the logo for a long
  time before `adb` answers.

| Option | Effect |
|---|---|
| `--wait N` | wait N seconds (default: 90) |
| `--out DIR` | write somewhere other than `tools/diag/runs/` |
| `--serial N` | select a phone when several are connected |
| `--adb PATH` | use another `adb` binary |
| `--dry-run` | show what would be collected without contacting the phone |

If the phone is in TWRP and the PC does not see `adb` in system mode, run the
same command. It detects recovery.

## 2. Cases

The script reports its case on the `Cas detecte` line and in the conclusion. It
reads the property that settles the case.

| Case | Detection | Effect |
|---|---|---|
| `TELEPHONE DEMARRE` | `sys.boot_completed=1` | full collection, section 2 filled, no direct read |
| `BLOQUE SUR LE LOGO` | `adb` answers; `sys.boot_completed` is empty or `0` | same evidence, plus the reconnection wait |
| `EN RECOVERY` | `ro.twrp.boot=1` or `ro.boot.mode=recovery` | flash log, `last_kmsg`, direct partition read |

Five stop cases are named with their action: `AUCUN APPAREIL`,
`DEBOGAGE USB NON AUTORISE`, `APPAREIL HORS LIGNE`, `MODE DOWNLOAD`,
`MODE SIDELOAD`.

## 3. Output file

The script writes only `tools/diag/runs/diag-<date>.txt` (ignored by Git).
`--out` changes the folder. It deletes its work folder at the end.

The report starts as follows, as the script writes it:

```
ORIGINOS7 - DIAGNOSTIC DE DEMARRAGE
===================================
Cas detecte      : BLOQUE SUR LE LOGO (adb repond, demarrage non termine)
Modele           : SM-G980F (x1s)
Numero de serie  : [MASQUE]

CONCLUSION
----------
Ce qui a marche  : 9 controle(s) sur 11
   OK       proprietes utiles
   OK       super, partitions et montages
   ...
Ce qui a echoue  : 2
   KO       paquets installes : aucune sortie
Premiere cause probable : Verification AVB refusee au demarrage : ...
Niveau                  : BLOQUANT
Preuve                  : section 4 : avb_slot_verify: Error verifying vbmeta ...
Prochaine action        : Reflashe le vbmeta du pack ArtisanROM ...
```

| Section | Content |
|---|---|
| 1 | useful properties and full `getprop` |
| 2 | installed system version: Android, build, hashes, `vendor` level, API level, VNDK |
| 3 | `super` and partitions: size, mounts, liblp geometry |
| 4 | kernel: `uname`, `cmdline`, `dmesg`, kernel `logcat` buffer, `last_kmsg`, pstore |
| 5 | `logcat`, `system` buffer |
| 6 | `logcat`, `crash` buffer, boot events |
| 7 | SELinux mode and `avc: denied` refusals |
| 8 | failed or looping services |
| 9 | installed packages |
| 10 | recovery: `recovery.log`, `last_log`, `last_install` (recovery case) |
| 11 | direct partition read (recovery case) |
| annex | `adb shell` commands sent, one per line |

Section size caps: 2 MiB for `logcat` and the kernel, 1 MiB for the rest.

## 4. Reading the conclusion

Read three lines first:

1. `Cas detecte`: booted, logo or recovery.
2. `Premiere cause probable`: the first explanation found in the evidence.
3. `Prochaine action`: the next command or screen.

`Niveau` uses four levels: `BLOQUANT`, `PROBABLE`, `A VERIFIER` and `INFO`.
`Preuve` gives the first log line that shows the pattern and the section name.

## 5. TWRP case: direct read

In recovery, `tools/diag/partition-read.sh` reads partitions without writing.
Every `dd` writes to the PC, never to the phone. Section 11 contains:

- the `boot` header (Android magic, ramdisk text);
- the strings `androidboot.*`, `init.rc`, `fstab`, `selinux` and `verity` in the
  first 4 MiB of `boot`;
- the `dtbo` header (expected magic `d7 b7 ab 1e`);
- the `vbmeta` header (magic `AVB0`) and its first 256 bytes;
- the liblp geometry of `super` at offset 4096 (magic `gDla`);
- persistent logs: `/proc/last_kmsg`, pstore, `/cache/recovery/last_log`,
  `last_install`, `/persist`, and the `boot`/`dtbo` backup on `/sdcard`.

Standalone use from a PC with the phone in TWRP:

```sh
sh tools/diag/partition-read.sh
```

The `boot` ramdisk is often compressed. A string search then finds nothing, and
the script reports that instead of concluding. `last_kmsg` and
`/cache/recovery/last_log` remain the strongest evidence in this case.

## 6. Masked data

Before any write, one filter replaces these values with `[MASQUE]`:

- full serial number (properties, `getprop`, `net.hostname`);
- IMEI, MEID and ICCID;
- MAC address and Wi-Fi SSID;
- IP address and e-mail address;
- phone number;
- Android ID;
- passwords, secrets and tokens read from a property.

The script prints the number of replacements at the end. The serial number never
appears, even truncated.

## 7. `--dry-run`

```sh
sh tools/diag/diag.sh --dry-run
```

This mode does not call `adb`, creates no folder and writes nothing. It shows the
three cases, the commands that would be sent, the direct read for recovery, the
masked data list and the output path.

## 8. Test without a phone

```sh
cd tools/diag
sh selftest.sh
```

The test builds a fake `adb` and seven fake phones in a temporary folder:
booted, logo with AVB refusal, logo with a looping service, recovery with a
failed flash, recovery with AVB refusal, debugging not authorised, and no
device. It checks 69 points:

- the detected case and named cause for each phone;
- the single report and its conclusion at the top;
- masking of serial number, IMEI, e-mail, MAC, IP, phone and Android ID;
- that no command can write on the phone: no `push`, `reboot`, `mkfs`, `wipe`,
  `format`, `dd of=`, `logcat -c`, `rm` or `mkdir`;
- that `--dry-run` does not call `adb` and writes nothing.

`KEEP=1 sh selftest.sh` keeps the work folder.

## 9. Limits

- The phone must expose `adb` for at least a few seconds. If `adbd` never starts,
  the script reports `AUCUN APPAREIL`; use recovery after
  `Volume Up` + `Power`.
- Without root, Android may refuse `dmesg`. The script then reads
  `logcat -b kernel`, which holds the same content until the buffer is
  overwritten. The section reports the refusal.
- The likely cause is guidance, not proof. A pattern can appear for an unrelated
  reason; compare it with the screen.
- The direct read does not decompress the ramdisk. A compressed ramdisk hides its
  `init` files from a string search.
- The script repairs nothing. It does not replace [`BOOT-DIAG.md`](BOOT-DIAG.md)
  (TWRP procedure without a PC) or `tools/preflight` (zip check before flash).

## See also

- Test the first boot and rollback: [TESTING.md](TESTING.md)
- Diagnosis without a computer: [BOOT-DIAG.md](BOOT-DIAG.md)
- Test and flash over USB: [PC-TEST.md](PC-TEST.md)
- Limits of the port: [FEASIBILITY.md](FEASIBILITY.md)
