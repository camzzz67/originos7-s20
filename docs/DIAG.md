# Diagnosing a boot from the computer

One script, `tools/diag/diag.sh`, answers one question: **why does it boot, or
why does it not boot?** It waits for the phone, says in which case it finds it,
collects all the evidence in one pass, and writes **one text file** whose
conclusion is at the top: what worked, what failed, and the first likely cause.

It runs on a PC with `adb` and a USB cable. Nothing is written, flashed,
formatted, mounted or rebooted on the phone. The file holds no personal
identifier: they are replaced by `[MASQUE]`.

## 1. The command

```sh
cd originos7-s20
sh tools/diag/diag.sh --wait 900
```

- Linux and macOS: `sh` is enough, the execute permission is not needed.
- Windows: run the same line in **Git Bash**, or in WSL. `adb` must be in the
  `PATH` (Android Platform-Tools).
- `--wait 900` waits 15 minutes. That is the useful time after a flash: the
  first boot can stay on the logo for a long time before `adb` answers.

Options:

| Option | Effect |
|---|---|
| `--wait N` | wait N seconds (default: 90) |
| `--out DIR` | write somewhere other than `tools/diag/runs/` |
| `--serial N` | choose a phone when several are plugged in |
| `--adb PATH` | use another `adb` binary |
| `--dry-run` | show what would be collected, without contacting the phone |

If the phone is in TWRP and the PC does not see `adb` in system mode, run the
same command: it detects the recovery on its own.

## 2. The three real cases

The script says its case on the `Cas detecte` line and in the conclusion. It does
not guess: it reads the property that settles it.

| Case | How it recognises it | What changes |
|---|---|---|
| `TELEPHONE DEMARRE` | `sys.boot_completed=1` | full collection, section 2 filled, no direct read |
| `BLOQUE SUR LE LOGO` | `adb` answers, `sys.boot_completed` empty or `0` | same evidence, plus the reconnection wait (the phone loses `adb` at each cycle) |
| `EN RECOVERY` | `ro.twrp.boot=1` or `ro.boot.mode=recovery` | flash log, `last_kmsg`, and a direct read of the partitions |

Five stop cases are named too, with their action: `AUCUN APPAREIL`,
`DEBOGAGE USB NON AUTORISE`, `APPAREIL HORS LIGNE`, `MODE DOWNLOAD`,
`MODE SIDELOAD`.

## 3. The file produced

One file only: `tools/diag/runs/diag-<date>.txt` (ignored by Git). `--out`
changes the folder. The script writes no other file, and it deletes its work
folder at the end.

It starts like this, as the script writes it:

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

Then the evidence, in this order:

| Section | Content |
|---|---|
| 1 | useful properties and the full `getprop` |
| 2 | version of the installed system: Android, build, hashes, `vendor` level, API level, VNDK |
| 3 | `super` and the partitions: size of each partition, mounts, liblp geometry |
| 4 | kernel: `uname`, `cmdline`, `dmesg`, kernel buffer of `logcat`, `last_kmsg`, pstore |
| 5 | `logcat`, `system` buffer |
| 6 | `logcat`, `crash` buffer, and the boot events |
| 7 | SELinux mode and `avc: denied` refusals |
| 8 | services that failed or that loop |
| 9 | installed packages |
| 10 | recovery: `recovery.log`, `last_log`, `last_install` (recovery case) |
| 11 | direct read of the partitions (recovery case) |
| annex | the `adb shell` commands sent, one per line |

Every section is capped: 2 MiB for `logcat` and the kernel, 1 MiB for the rest.

## 4. Reading the conclusion

Three lines are enough:

1. `Cas detecte`: booted, logo, recovery.
2. `Premiere cause probable`: the first explanation found in the evidence.
3. `Prochaine action`: the command or the screen to do next.

`Niveau` uses the four levels of the rest of the repository: `BLOQUANT` (enough
to stop the boot), `PROBABLE`, `A VERIFIER`, `INFO`.

`Preuve` gives the first log line that shows the pattern, with the name of the
section.

## 5. The TWRP case: direct read

When the phone stays in recovery, `tools/diag/partition-read.sh` reads the
partitions **without writing**: every `dd` goes to the PC, never to the phone.
Section 11 shows:

- the header of `boot` (Android magic, ramdisk text);
- the search for the strings `androidboot.*`, `init.rc`, `fstab`, `selinux`,
  `verity` in the first 4 MiB of `boot`;
- the header of `dtbo` (expected magic `d7 b7 ab 1e`);
- the header of `vbmeta` (magic `AVB0`) and its first 256 bytes;
- the liblp geometry of `super` at offset 4096 (magic `gDla`);
- the persistent log: `/proc/last_kmsg`, pstore, `/cache/recovery/last_log`,
  `last_install`, `/persist`, the `boot`/`dtbo` backup on `/sdcard`.

It can also be used alone, from the PC, with the phone in TWRP:

```sh
sh tools/diag/partition-read.sh
```

Limit: the ramdisk of `boot` is often compressed. The string search then finds
nothing, and the script says so instead of concluding. `last_kmsg` and
`/cache/recovery/last_log` stay the strongest evidence of that case.

## 6. What is masked

Before any write, every line goes through the same filter. It replaces with
`[MASQUE]`:

- the full serial number (properties, `getprop`, `net.hostname`);
- the IMEI, the MEID and the ICCID;
- the MAC address and the Wi-Fi SSID;
- the IP address and the e-mail address;
- the phone number;
- the Android ID;
- the passwords, secrets and tokens read in a property.

The number of replacements is shown at the end of the collection. The serial
number appears nowhere, even truncated.

## 7. `--dry-run`

```sh
sh tools/diag/diag.sh --dry-run
```

It does not call `adb`, creates no folder and writes nothing. It shows the three
cases, the exact commands that would be sent, the direct read of the recovery
case, the list of masked data and the path of the file that would be written.
That is how to check the tool before you give it to the owner.

## 8. Test without a phone

```sh
cd tools/diag
sh selftest.sh
```

The test builds a fake `adb` and seven fake phones in a temporary folder: booted,
logo with an AVB refusal, logo with a service in a loop, recovery with a failed
flash, recovery with an AVB refusal, debugging not authorised, no device. It
checks 69 points:

- the case detected and the cause named for each one;
- the single report and its conclusion at the top;
- the masking: serial number, IMEI, e-mail, MAC, IP, phone, Android ID;
- that no command sent can write: no `push`, `reboot`, `mkfs`, `wipe`, `format`,
  `dd of=`, `logcat -c`, `rm`, `mkdir`;
- that `--dry-run` does not call `adb` and writes nothing.

`KEEP=1 sh selftest.sh` keeps the work folder.

## 9. Limits

- The phone must expose `adb` for at least a few seconds. If `adbd` never
  starts, the script writes `AUCUN APPAREIL`: the recovery case then takes over,
  after `Volume Up` + `Power`.
- Without root, `dmesg` may be refused in Android. The script then reads
  `logcat -b kernel`, which holds the same content when the buffer is not yet
  overwritten. The section says what was refused.
- The likely cause is a help, not a proof. A pattern can appear for a reason
  unrelated to the block: compare with what the screen shows.
- The direct read does not decompress the ramdisk. A compressed ramdisk does not
  show its `init` files to a string search.
- The script repairs nothing. It does not replace `docs/BOOT-DIAG.md` (TWRP
  version, without a PC) or `tools/preflight` (zip check before the flash).

## See also

- Test the first boot, rollback: [TESTING.md](TESTING.md)
- Diagnosis without a computer: [BOOT-DIAG.md](BOOT-DIAG.md)
- Test and flash over USB: [PC-TEST.md](PC-TEST.md)
- Limits of the port: [FEASIBILITY.md](FEASIBILITY.md)
