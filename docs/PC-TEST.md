# Test and flash from the computer, over USB

These tools run from the computer, with `adb` and the USB cable. They ask nothing
on the phone screen, except to accept USB debugging once.

The tool outputs and the verdict labels in this page stay in French, as the
scripts print them.

Three commands:

- `test-boot`: waits for the device, checks whether it is in system, recovery or
  download mode, collects the boot evidence, then shows a verdict in French with
  the probable cause and the next action.
- `flash-pc`: checks the zip and its SHA256, shows a summary, asks for a
  confirmation, pushes the zip to `/sdcard/`, runs `twrp install` and reads the
  result. On failure, it starts the diagnosis collection and shows the verdict.
- `recover-pc`: puts back a configuration that boots when a flash left the phone
  without a system. It checks the model, the partitions, the space and the
  hashes, writes each image, reads the partition again, then reboots and starts
  the diagnosis.

It is the PC version of [docs/BOOT-DIAG.md](BOOT-DIAG.md), which stays the TWRP
version. The two test tools share the same rule file
(`tools/pc-test/verdict.rules`), so the verdict is the same.

Nothing is sent to the Internet. `test-boot` reads and copies. `flash-pc` and
`recover-pc` write only after a `oui` typed by hand.

## 1. The three steps of the test

### Step 1 — check `adb` and the device

Plug the S20 to the computer. Open a terminal in the `originos7-s20/tools/pc-test`
folder, then:

```
adb version
adb devices
```

Expected: `Android Debug Bridge version 1.0.41` (or newer), then a line with the
serial number of the phone and the state `device`.

- If `adb` is not found: install the Android Platform-Tools
  (`https://developer.android.com/tools/releases/platform-tools`), add the
  folder to the `PATH`, then open a new terminal.
- If the state is `unauthorized`: unlock the phone and accept "Allow USB
  debugging?". Tick "Always allow".
- If `adb devices` is empty: check the cable, change the port, then
  `adb kill-server`. On the phone, `Paramètres` > `Options pour les
  développeurs` > `Débogage USB` must be on.

### Step 2 — run the test

Do this step after `Reboot > System` in TWRP, or as soon as the phone is stuck
and plugged in again.

**Windows**, in a terminal (Command Prompt or PowerShell):

```
cd C:\path\to\originos7-s20\tools\pc-test
test-boot.bat
```

**Linux or macOS:**

```
cd path/to/originos7-s20/tools/pc-test
sh test-boot.sh
```

The script waits for the device 120 seconds. That is the normal time: during a
logo loop, `adb` often answers a few seconds per cycle.

Useful options:

| Need | Windows | Linux and macOS |
|---|---|---|
| Wait longer | `test-boot.bat -Wait 240` | `sh test-boot.sh --wait 240` |
| Two phones plugged in | `test-boot.bat -Serial R58M1234` | `sh test-boot.sh --serial R58M1234` |
| Write elsewhere | `test-boot.bat -Out D:\diag` | `sh test-boot.sh --out /tmp/diag` |

The script shows the detected mode, the list of collected files, then the
verdict. Count one to three minutes: `logcat` and `dumpsys` are long.

### Step 3 — read the verdict

The verdict shows at the end and is written in
`tools/pc-test/runs/run-<date>/VERDICT-fr.txt`. The folder opens with:

| Verdict | Meaning | Next action |
|---|---|---|
| `DEMARRE CORRECTEMENT` | `sys.boot_completed=1`, Android finished booting | Do the 14 checks of [docs/TESTING.md](TESTING.md) and fill the table |
| `PLANTAGE AU DEMARRAGE` | Android did not finish booting; the probable cause is named | Do the action of the "Next action" line |
| `RECOVERY` | The phone is in TWRP, Android is not running | Read the cause; to come back: `Restore` Boot + Dtbo, `Format Data`, `Reboot > System` |
| `MODE DOWNLOAD` | The phone is on the Odin screen, no system answers | See section 6 |
| `AUCUNE TRACE` | No usable log | Reboot, wait 60 seconds, run it again; otherwise the TWRP collection |

Each finding of the `DETAIL` block gives four things: the level, the probable
cause, the log lines that show it (with the file name), and the next action.

The levels, from most serious to least serious:

| Level | Meaning |
|---|---|
| `BLOQUANT` | Enough to stop the boot. Fix first |
| `PROBABLE` | Explains the symptom in most cases. To check |
| `A VERIFIER` | The files are missing or do not allow a conclusion |
| `INFO` | State read, no problem |

## 2. Flashing from the computer

The flash is done in TWRP, but the commands are typed on the computer. The
script checks everything before writing, and it does nothing without a `oui`
typed by hand.

### What is needed before

1. The phone in TWRP: `Volume Up` + `Power`, until the TWRP screen.
2. `OriginOS7-S20.zip` on the computer, next to the script or in `Downloads`.
   Otherwise, pass the path with `--zip`.
3. The SHA256 announced for that zip. The script keeps an old default
   (`48314c2209ccaf2589ed8e84330846f6ce283d58bb801a00eeafe5eab5f7a569`) that does
   not match the published zip: pass the value of the release you downloaded
   with `--sha256` (see [DOWNLOAD.md](DOWNLOAD.md)).

### The exact command

**Windows:**

```
cd C:\path\to\originos7-s20\tools\pc-test
flash-pc.bat
```

**Linux or macOS:**

```
cd path/to/originos7-s20/tools/pc-test
sh flash-pc.sh
```

To check without installing anything:

```
flash-pc.bat --check-only
sh flash-pc.sh --check-only
```

Options:

| Need | Windows | Linux and macOS |
|---|---|---|
| Choose the zip | `flash-pc.bat -Zip D:\OriginOS7-S20.zip` | `sh flash-pc.sh --zip /path/x.zip` |
| Other hash | `flash-pc.bat -Sha256 <hex>` | `sh flash-pc.sh --sha256 <hex>` |
| Two phones | `flash-pc.bat -Serial R58M1234` | `sh flash-pc.sh --serial R58M1234` |
| Check only | `flash-pc.bat --check-only` | `sh flash-pc.sh --check-only` |

### The expected summary

Before any write, the script shows this block. The values change, the shape does
not:

```
FLASH DEPUIS LE PC - RESUME
----------------------------------------
Zip            : OriginOS7-S20.zip
Taille         : 9436060681 octets (8.79 Gio)
SHA256 calcule : 1778061b7f8ded2ebbaeda6d3d620be10498fe3136f4697e882e53af500b5a08
SHA256 annonce : 1778061b7f8ded2ebbaeda6d3d620be10498fe3136f4697e882e53af500b5a08
Modele         : SM-G980F (device x1s)
TWRP           : 3.7.0_12-1
Partitions     : 68 trouvees
                 boot:present dtbo:present vbmeta:present super:present userdata:present
Espace /sdcard : 9437184 Ko libres (9.00 Gio)
Cible          : /sdcard/OriginOS7-S20.zip

OK   zip present et conforme
OK   empreinte SHA256 identique a celle annoncee
OK   espace suffisant sur /sdcard
OK   partitions attendues presentes
OK   commande twrp disponible
```

Then the question:

```
Installer ce zip maintenant ? Taper oui pour continuer :
```

Any other answer stops everything: nothing is copied, nothing is installed.

Then the script copies the zip (the progress shows), checks the size on the
phone, runs `twrp install` with the full output on the screen, then shows the
result.

### What to do according to the result

| Result | Meaning | Next action |
|---|---|---|
| `INSTALLATION REUSSIE` | `twrp install` returned with code 0 and no error line | Answer `oui` to the reboot, wait 60 seconds, then run `test-boot` |
| `ECHEC DE L'INSTALLATION` | Code different from 0, or an error line (`E3004`, `assert failed`, space, mount) | Read the error lines shown. The diagnosis is started already and its verdict shows right after. Send the complete folder |
| `ECHEC DE LA COPIE` | The size on the phone does not match the zip | Nothing was installed. Plug the cable back and run again |
| `Verifications en echec` | Hash, space, partition or `twrp` command missing | Nothing was copied or installed. Fix the named point, then run again |
| `Mode --check-only` | All the checks pass, nothing is installed | Run again without `--check-only` to flash |

On failure, the script runs `test-boot` on the phone still in TWRP: it copies
`recovery.log`, `last_kmsg`, the partitions, then shows the verdict. The flash
folder holds `resume.txt`, `push.log`, `install.log` and `recovery-tail.txt`.

### After the flash

1. Answer `oui` to the reboot, or do `Reboot > System` in TWRP.
2. Wait 60 seconds.
3. Run `test-boot.bat` or `sh test-boot.sh`: the verdict says whether the system
   booted, and if not, why.

Do not unplug the cable during the copy or the installation. Do not lock the
phone screen.

## 3. Coming back

When a flash leaves the phone without a system, this script puts back a
configuration that boots. It runs from the computer, the phone in TWRP, and it
writes only after a `oui` typed by hand.

### Three inputs, one at a time

| Input | What it holds | When to choose it |
|---|---|---|
| Restore zip | a TWRP zip made for this port: `boot`, `dtbo`, `vbmeta`, `super` | first choice |
| Zip of the previous ROM, with its images | `EvolutionX.zip` and `boot.img`, `dtbo.img`, `vbmeta.img` | if the restore zip does not exist |
| TWRP backup folder | `boot.emmc.win`, `dtbo.emmc.win`, or their chunks `.win000` | if only the backup exists |

The restore zip is the most robust path. One file, one hash, one `twrp install`:
TWRP writes the partitions in the right order and the script writes nothing by
hand. The two other paths write the images with `dd`; it is more direct, but it
is the script that chooses the partition, so it reads each partition again and
compares the hash.

A backup folder holds in general `boot` and `dtbo` only: it puts the kernel and
the device tree back, not the system. It is not enough if `super` is damaged.

### The exact command

**Windows:**

```
cd C:\path\to\originos7-s20\tools\pc-test
recover-pc.bat -RestoreZip D:\restore-x1s.zip -Sha256 <hex>
```

**Linux or macOS:**

```
cd path/to/originos7-s20/tools/pc-test
sh recover-pc.sh --restore-zip ~/restore-x1s.zip --sha256 <hex>
```

With the previous ROM and its images:

```
recover-pc.bat -RomZip D:\EvolutionX.zip -Images D:\images -RomSha256 <hex>
sh recover-pc.sh --rom-zip ~/EvolutionX.zip --images ~/images --rom-sha256 <hex>
```

With a TWRP backup:

```
recover-pc.bat -Backup D:\TWRP\BACKUPS\R58M1234\2026-12-01--10-00-00
sh recover-pc.sh --backup ~/TWRP/BACKUPS/R58M1234/2026-12-01--10-00-00
```

The hash is mandatory for a zip. If it is missing, the script refuses and
explains how to add it: a `restore-x1s.zip.sha256` file next to the zip, or the
`--sha256` option.

### What happens, step by step

1. **Wait for TWRP.** The script waits for `adb` 120 seconds. It refuses if the
   device answers but is not in TWRP.
2. **Read the phone.** Model, TWRP version, list of partitions, free space on
   `/sdcard`.
3. **Build the plan.** For each image: size, hash, target partition, comparison
   with the size of the partition. For a zip: announced hash against computed
   hash.
4. **Checks that stop everything.** Model other than `x1s`, partition `boot`,
   `dtbo`, `vbmeta` or `super` missing, not enough space, different hash,
   `twrp` command missing, empty plan. Nothing is copied.
5. **Summary and confirmation.** The script shows the numbered plan, then asks
   `oui`. Any other answer stops everything.
6. **Write.** For each image: copy in `/sdcard/recover-pc/`, size check, `dd` on
   `/dev/block/by-name/<partition>`, then read the partition again and compare
   the SHA256. For a zip: copy, size check, `twrp install` with the full output
   on the screen.
7. **Result.** `RESTAURATION REUSSIE` if all the writes are checked and the
   installation succeeded; otherwise `RESTAURATION INCOMPLETE`, with the `ECHEC`
   lines.
8. **Reboot and diagnosis.** The script offers to reboot, then runs `test-boot`
   and says whether the phone came back.

### The expected summary

```
RETOUR EN ARRIERE - PLAN
----------------------------------------
Entree         : backup
Modele         : SM-G980F (device x1s)
TWRP           : 3.7.0_12-1
Partitions     : 68 trouvees
Espace /sdcard : 9437184 Ko libres (9.00 Gio)
A copier       : 12288 octets (0.00 Gio)

1. ecrire boot <- boot.emmc.win (8192 octets)
   sha256 4f2c...
2. ecrire dtbo <- dtbo.emmc.win (4096 octets)
   sha256 9a1b...

OK   partition boot presente
OK   partition dtbo presente
OK   partition vbmeta presente
OK   partition super presente
```

Then the question:

```
Restaurer cette configuration maintenant ? Taper oui pour continuer :
```

### What to do according to the result

| Result | Meaning | Next action |
|---|---|---|
| `RESTAURATION REUSSIE` | Each write was read again and the hash is identical; the installation returned code 0 | Answer `oui` to the reboot. The diagnosis shows after that |
| `RESTAURATION INCOMPLETE` | A copy, a write or an installation failed | Read the `ECHEC` lines. The diagnosis is started already. Send the folder |
| `ECHEC <partition> : dd a rendu le code N` | The write did not succeed | Check that the partition exists and is not mounted, then run again |
| `la relecture ne donne pas la meme empreinte` | The partition does not hold the image | Do not reboot. Run again; if it repeats, the partition is probably damaged |
| `Verifications en echec` | Model, partition, space or hash | Nothing was written. Fix the named point, then run again |
| `Le telephone est revenu` | `test-boot` saw `sys.boot_completed=1` | Do the checks of [docs/TESTING.md](TESTING.md) |
| `Le telephone n'est pas revenu` | The diagnosis saw TWRP, a crash or download mode | Read the verdict shown just above |

### If the partition table is touched

No TWRP script can recreate the partition table. If `boot`, `dtbo`, `vbmeta` or
`super` is missing, the script stops and says so: Odin and the stock firmware of
the SM-G980F are needed (`AP` + `BL` + `CP` + `CSC`). Do not tick `Repartition`
without the PIT file of the model.

## 4. What the collection holds

| Mode | Files | Content |
|---|---|---|
| System | `getprop.txt` | full `getprop` |
| System | `services.txt` | `service list` and `dumpsys -l` |
| System | `dumpsys.txt` | `dumpsys` of `activity`, `package`, `window`, `display`, `power`, `mount`, camera, audio |
| System | `kernel.txt` | `dmesg`, kernel buffer of `logcat`, `last_kmsg` |
| System | `selinux.txt` | SELinux mode and `avc: denied` refusals of the kernel buffer |
| System | `logcat.txt`, `logcat-crash.txt`, `logcat-events.txt` | full `logcat`, crash buffer, boot events |
| System | `packages.txt` | installed packages |
| System | `fingerprint.txt` | `dumpsys fingerprint`, `dumpsys biometric`, properties |
| System | `camera.txt` | `dumpsys media.camera`, properties, `/dev/video*` |
| System | `display.txt` | `dumpsys display`, `wm size`, `wm density`, screen properties |
| Recovery | `recovery.txt` | `recovery.log`, `last_log`, `last_install` |
| Recovery | `kernel.txt` | `last_kmsg`, `cmdline`, `pstore` (ramoops) |
| Recovery | `partitions.txt` | tree of `by-name`, `/proc/partitions`, mounts, free space |
| Recovery | `pulled/` | copy of `/sdcard/recovery.log`, `last_log` and of the folder `/sdcard/OriginOS7-diag` if it exists |
| All | `meta.txt` | mode, model, serial number, SELinux, reboot, interruption |

A folder weighs a few megabytes: each file is capped (4 MiB for `logcat`, 2 MiB
for `dumpsys` and `recovery`, less for the rest).

If the phone reboots during the collection, the script waits for the reconnection
60 seconds, writes `restart: oui` in `meta.txt` and goes on with what it has. If
the device does not come back, it writes `interruption: oui` and analyses the
folder anyway.

## 5. Running the analysis again without plugging in

The folder stays readable. To analyse again after changing a rule:

```
powershell -NoProfile -ExecutionPolicy Bypass -File analyze.ps1 -Folder runs\run-20261212-2100
```

```
sh analyze.sh runs/run-20261212-2100
```

Without an argument, both analysers take the last folder of `runs/`, noted in
`runs/latest.txt`.

## 6. Download mode

The script says it clearly: `MODE DOWNLOAD`. The phone screen shows the blue
warning `Downloading... Do not turn off target`, and `adb` does not answer; only
the Samsung card is visible on the USB.

What it means: the boot stopped before the kernel, and the bootloader waits for
Odin. It is not a crash of the system but a stop before the kernel, or a manual
exit to Odin.

Next action:

1. Hold `Volume Down` + `Power` for 7 seconds to leave download mode.
2. Wait 60 seconds.
3. Plug the cable back and run `test-boot.bat` or `sh test-boot.sh`.

If the screen comes back to download mode, the bootloader stops before the
kernel. Flash `boot` and `dtbo` of the ArtisanROM `x1s` pack again with Odin,
then reboot. Do not tick `Repartition`, do not load a PIT file.

## 7. Checking the tool without a phone

```
sh selftest.sh
```

The test builds a fake `adb` and fake phones in a temporary folder, then checks
74 points: collection of the four modes, verdicts, flash refusals (hash, space,
outside TWRP, answer `non`, incomplete copy), successful installation, failure
followed by the diagnosis, and `--check-only`. For the rollback: zip, ROM with
images, TWRP backup, wrong hash, missing partition, wrong model, answer `non`,
and failing `dd`. It also compares the verdicts of `analyze.sh` and `analyze.ps1`,
and the two versions of the flash and of the rollback, when PowerShell is
present. `KEEP=1 sh selftest.sh` keeps the working folder for inspection.

## 8. If the tool itself fails

| Symptom | Cause | Solution |
|---|---|---|
| `adb : commande introuvable` | Platform-Tools absent from the `PATH` | Install the Platform-Tools, open a new terminal |
| `DEBOGAGE USB NON AUTORISE` | Window not accepted on the phone | Unlock, accept, tick "Always allow" |
| `APPAREIL HORS LIGNE` | `adb` lost control of the device | Unplug, plug back, `adb kill-server`, run again |
| `AUCUN APPAREIL DETECTE` | Cable, port, or phone in download | Check the cable and the port; read section 6 |
| `Aucune collecte possible dans ce mode` | Sideload or unknown mode | Come back to the system from TWRP, then run again |
| `n'est pas dans TWRP` | The phone booted, or it is in download | `Volume Up` + `Power` to enter TWRP, then run again |
| `la commande 'twrp' est absente` | That recovery has no command line | Do `Install` in TWRP, then run `test-boot` after the reboot |
| `ni sha256sum, ni shasum` | No hash tool on the PC | Install `coreutils` or `perl`, or check the hash by hand |
| The script stays on "Waiting for the device" | No `adb` during the loop | Wait 15 minutes, then enter TWRP and run [docs/BOOT-DIAG.md](BOOT-DIAG.md) |
| `Fichier de regles absent` | Scripts apart from `verdict.rules` | Keep the files of `tools/pc-test/` together |

## 9. Limits

- The phone must expose `adb` at least a few seconds. If the system never
  reaches `adbd`, no check from a PC is possible: the TWRP collection of
  [docs/BOOT-DIAG.md](BOOT-DIAG.md) takes over.
- Without root, `dmesg` and the SELinux refusals of the kernel can be refused.
  The script then writes `logcat -b kernel`, which holds the same when the buffer
  is not overwritten yet.
- The flash goes through the `twrp install` command. If that TWRP does not have
  it, the script stops before writing and points to the `Install` screen.
- The script does not check the signature of the zip, only its SHA256. A zip
  signed by another key but with the right hash would be accepted: the hash is
  what counts.
- `recover-pc` cannot recreate the partition table. If `boot`, `dtbo`, `vbmeta`
  or `super` is missing, it stops and points to Odin and the stock firmware.
- `recover-pc` writes the images with `dd` and reads the partition again. That
  read asks for `sha256sum` in the recovery; if it is missing, the script says so
  and the write is not checked.
- A TWRP backup folder holds in general `boot` and `dtbo` only: it does not put
  the system back. For `super`, the restore zip or the complete ROM is needed.
- The screen and camera properties are read by `dumpsys`: they say what the
  framework knows, not whether the panel or the sensor works. The real check is
  done in [docs/TESTING.md](TESTING.md).
- The verdict is a helper, not a proof. A pattern can appear for a reason
  unrelated to the block. Cross it with what the screen shows.

## See also

- Test the first boot and come back: [docs/TESTING.md](TESTING.md)
- Diagnosis without a computer, from TWRP: [docs/BOOT-DIAG.md](BOOT-DIAG.md)
- What is realistic on this port: [docs/FEASIBILITY.md](FEASIBILITY.md)
