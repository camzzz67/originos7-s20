# GApps and Magisk on OriginOS 7 for S20

Complete procedure to get the Play Store **at the first boot** and root **after**
a successful first boot, on SM-G980F / SM-G981B (`x1s`).

Everything written here is prepared and measured from the files. The scripts were
run on a synthetic boot image and on the real MindTheGapps zip.

Read [ROOT.md](ROOT.md) first (Magisk-only decision) and
[ETAT-DES-FONCTIONS.md](ETAT-DES-FONCTIONS.md) (`super` budget).

## 1. The decision, in one page

| Subject | Choice | Why |
|---|---|---|
| GApps | in the `product` image, before the first boot | `system_server` reads the privileged permissions at boot. An app installed later never receives them |
| Root | Magisk only, on the ArtisanROM `boot.img` | KernelSU needs a GKI 5.10+ kernel or a kernel module; this kernel is 4.19 non-GKI and Knox blocks the LKM mode |
| Order | GApps in the zip, flash, successful first boot, **then** Magisk | One unknown at a time. If the phone does not boot after Magisk, Magisk is known to be the cause |
| Partition | `product` only | `ci/build7.sh` rebuilds `product.img` with its labels; `system_ext.img` is copied as is from the vivo OTA. Writing into `system_ext` without a new `mkfs.erofs` step would change nothing |
| GApps version | Android 17, arm64 | `build.prop` of the zip: `version=37`, `arch=arm64`. The script refuses any other version |

## 2. What is measured

| Element | Value | Source |
|---|---|---|
| `super` budget of the S20 | 9 437 184 000 bytes = 9 000 MiB | measured (`blockdev`), `BOARD_SUPER_PARTITION_SIZE`; [PARTITIONS.md](PARTITIONS.md) |
| Partitions of the run of 2026-12-13 18:33 | 9 331 261 440 bytes = 8 899 MiB | `reports/last-run.md`, section 17 |
| Table of `super.img`, rounded to 1 MiB | 9 333 374 976 bytes = 8 901 MiB | `ci/make-super.sh`; detail in [IMAGES.md](IMAGES.md) §8 |
| Free margin | 99 614 720 bytes = 95 MiB | difference between the partition and the table |
| `product.img` | 587 452 416 bytes = 560.2 MiB | `reports/last-run.md`, section 17, run of 2026-12-13 18:33 |
| `product` partition of the phone | 391 098 368 bytes | `hw/partitions/device-layout.tsv`; the image produced exceeds it, see [IMAGES.md](IMAGES.md) §8 |
| `product` tree before `mkfs` | 503 MiB | section 12 |
| MindTheGapps 17.0.0 arm64 | 544 284 491 bytes = 519 MiB | release of 27 November 2026 |
| SHA256 of the zip | `3e4cbb79d9b5caf74ebbbfaacf2097a59c48ad9432eaeff4c879842fda3bbd75` | `sha256` computed on the file |
| MindTheGapps payload, `product` | 1 110 861 562 bytes = 1 059 MiB | content of the zip |
| MindTheGapps payload, `system_ext` | 19 970 418 bytes = 19 MiB | content of the zip |
| Full payload | about 1 078 MiB | sum |

The 95 MiB margin is the only one that counts. `ci/make-super.sh` rounds each
partition to 1 MiB and refuses to write a table that exceeds the partition. The
"336 MiB" figures of the next sections date from the build that wrote into the
old table: they are kept as history of the room calculation, not as available
margin.

**Honest consequence: the full MindTheGapps does not fit.** 1 078 MiB into
336 MiB of margin: impossible. A profile must be chosen. The sizes below are
those of the unpacked files; the APKs are already compressed, so
`mkfs.erofs -zlz4hc` gains almost nothing on them. Counting 1:1 is prudent.

| Profile | Content | Size | Remaining margin |
|---|---|---|---|
| `playstore` | GMS + Play Store + GSF + permissions/overlays | **244 MiB** | 92 MiB |
| `playstore`, vivo GMS already present | Play Store + GSF + permissions/overlays | **105 MiB** | 231 MiB |
| `core` | the above + PartnerSetup + two sync adapters | **251 MiB** | 85 MiB |
| `full` | everything except SetupWizard | **1 061 MiB** | **refused** |

The last build scan found in the vivo `product`:

```
apex/com.google.android.gmssystem.prodvic.apex
app/GoogleCalendarSyncAdapter/GoogleCalendarSyncAdapter.apk
app/GoogleLocationHistory/GoogleLocationHistory.apk
```

So the port may already have the GMS core. The script detects it and keeps the
existing apex by default: the `playstore` profile then falls to **105 MiB**. That
point is not checked: neither the version of that apex is known, nor whether the
Play Store of MindTheGapps accepts it. To check at the first boot (`dumpsys
apex`).

## Room decision

This section settles the budget. It replaces the "case by case" choice with one
combination: the `playstore` profile, six vivo folders removed, GCam installed,
and one keyboard kept. The tree sizes come from `reports/last-run.md`, section
11. The tree → image factor is measured twice: 10 604 → 7 315 MiB (0.69) and
10 113 → 6 922 MiB (0.68). **0.68** is taken, range 0.65 to 0.72.

### What the `playstore` profile really installs

| File | Size | Mandatory | Role |
|---|---|---|---|
| `priv-app/Phonesky/Phonesky.apk` | 102.0 MiB | yes | the Play Store app |
| `priv-app/GoogleServicesFramework/GoogleServicesFramework.apk` | 1.1 MiB | yes | Google account, tokens, GSF |
| `apex/com.google.android.gmssystem.prodvic.apex` | 139.7 MiB | yes, unless already in `product` | Play services |
| 4 GMS RRO overlays | 37.7 KiB | no, but free | GMS settings |
| permissions, sysconfig, default-permissions, `gapps.rc`, fsverity certificate | 0.06 MiB | yes | allowlist of the privileged permissions |
| `lib64/libjni_latinimegoogle.so`, dialer support jar and xml | 1.1 MiB | no | only for Gboard and the Google phone app |

Total: **244.0 MiB** with the GMS apex, **105 MiB** if the vivo apex is kept.

To open the Play Store, sign in and install an application, nothing else is
needed. `GooglePartnerSetup`, the two sync adapters, `Velvet`,
`SpeechServicesByGoogle`, `SetupWizard`, `GoogleRestore` and `Wellbeing` do not
serve that path.

**A keyboard is missing.** `ci/build6.sh` removes every folder whose name
contains `vivo`, `jovi`, `bbk`, `iqoo` or `vgame`. `priv-app/JoviIme` (171 MiB of
tree) is therefore no longer in the image. Without a keyboard, the Google
password cannot be typed. Decision: keep `JoviIme` (+116 MiB of image). If
`system_ext` already provides a keyboard, that cost disappears; the check is
`ime list -s` at the first boot.

### What is removed, and what can no longer be removed

Already removed by `ci/build6.sh` and `ci/build9.sh`, therefore **not
available**: `VivoCamera` 540, `VivoThemeRes` 159, `LiveWallpaperBoxRes` 140,
`GameCube` 110, `HiBoard` 92, `BBKAppStore` 92, `VoiceWakeup` 90, `NightPearlUI`
62, and all the `*vivo*`, `*jovi*`, `*bbk*`, `*iqoo*`, `*vgame*` folders. The
removal of `VivoCamera` cannot be counted a second time.

Removal kept (no core service, AI features only):

| Remaining folder | Tree | Image at 0.68 | What it does |
|---|---|---|---|
| `app/AIService` | 271 MiB | 184 MiB | vivo AI service |
| `app/VisionAid` | 147 MiB | 100 MiB | vision, recognition |
| `app/AIEngine` | 106 MiB | 72 MiB | AI engine |
| `priv-app/AiAgent` | 82 MiB | 56 MiB | voice agent |
| **Total** | **606 MiB** | **412 MiB** | range 394 to 436 |

Optional removal, if GCam or its configs take more than expected:
`app/Favorite` 116 MiB (79 image) and `app/GlobalSearch` 79 MiB (54 image), so
+133 MiB of image.

`HybridPlatform` (205 MiB) is kept: it hosts mini-app services and is not proven
useless. `PcSuite`, `DeviceAccessory`, `UpSlide`, `SmartAnswer` and
`ConnectCenter` (142 MiB of tree) are kept too: small, and tied to the hardware.

Duplicates: `product` already holds `GoogleCalendarSyncAdapter` (3.0 MiB) and
`GoogleLocationHistory`; they are kept, they serve the Google account and weigh
less than 5 MiB. `system_ext` is copied as is from the OTA: no gain possible
without rebuilding it, which is not planned. No measurement of the
`system`/`system_ext` duplicates exists: nothing is announced for them.

### Final combination

| Line | MiB |
|---|---|
| Free margin of the last build | 336 |
| Removal of the four AI folders | +412 |
| `JoviIme` keyboard kept | −116 |
| Play Store, vivo GMS apex kept | −105 |
| GCam `LMC8.4_R15_ruler.apk` (138 425 688 bytes, measured) | −132 |
| **Balance** | **395** |
| Safety reserve | −48 |
| **Available** | **347** |

Range with the factor 0.65 to 0.72: **329 to 371 MiB available**. If the GMS
apex is missing from `product`, remove 140 MiB: **207 MiB** are left. If
`system_ext` provides a keyboard, 116 MiB are gained: **463 MiB**.

What stays of vivo: launcher, `Settings`, `SystemUI`, `NewCall`, `Contacts`,
`Mms`, `TeleService`, `ConnBase`, `PackageInstaller`, `SetupWizard` and
`JoviIme`. What is added: `Phonesky`, `GoogleServicesFramework`, the overlays and
the configuration, then GCam in `product/app/GCam/`.

### Decision

1. Profile `playstore`. Never `core`, never `full`.
2. Keep the vivo GMS apex. If it is missing, the build stays within budget.
3. Remove `AIService`, `VisionAid`, `AIEngine` and `AiAgent` in `ci/build6.sh`,
   before the `mkfs.erofs`.
4. Keep `JoviIme`, otherwise no Google password can be typed.
5. Install GCam (132 MiB) after the removal and before the `mkfs.erofs` of
   `product`.
6. Check at the first boot: `pm list packages | grep -iE 'vending|gsf|gms'`,
   `ime list -s`, `dumpsys apex | grep -i gms`.

The exact line for the build chat:

```bash
sudo -E bash hw/gapps/gapps-inject.sh \
  --zip "$W/dl/gapps.zip" \
  --sha256 "$GAPPS_SHA256" \
  --tree "$P" --partition product \
  --profile playstore --free-mib 336 --reserve-mib 48 --apply
```

`--free-mib 336` stays the prudent value: it ignores the gain of the removals.
The final check of `ci/build12.sh` still refuses an overfull `super`.

## 3. The Google packages

### 3.1 Mandatory for the Play Store

| Package | MindTheGapps module | Size | Role |
|---|---|---|---|
| `com.google.android.gms` | `apex/com.google.android.gmssystem.prodvic.apex` | 139.7 MiB | Play services. Without it the Play Store does not run |
| `com.android.vending` | `priv-app/Phonesky` | 102.0 MiB | the Play Store itself |
| `com.google.android.gsf` | `priv-app/GoogleServicesFramework` | 1.1 MiB | Google account, GSF |
| permissions, sysconfig, overlays, `gapps.rc`, fsverity certificate | `etc/`, `overlay/` | 1.2 MiB | allowlist of the privileged permissions, GMS configuration, allowed apex |

Without the `privapp-permissions-*.xml` allowlist, the Play Store can be installed
but `system_server` refuses its `signature|privileged` permissions, and on a
`user` build it can stop at boot. That is not an option.

### 3.2 Recommended for the Google account

| Package | Module | Size | Note |
|---|---|---|---|
| `com.google.android.partnersetup` | `GooglePartnerSetup` | 1.7 MiB | some services expect the partner setup |
| `com.google.android.syncadapters.calendar` | `GoogleCalendarSyncAdapter` | 3.0 MiB | synchronisation, no interface, so no conflict |
| `com.google.android.syncadapters.contacts` | `GoogleContactsSyncAdapter` | 1.4 MiB | same |

### 3.3 Optional, but over budget

| Package | Module | Size | Why not |
|---|---|---|---|
| `com.google.android.googlequicksearchbox` | `Velvet` + `VelvetTitan` | 232 + 378 MiB | alone more than the margin |
| `com.google.android.tts` | `SpeechServicesByGoogle` | 71.5 MiB | optional |
| `com.google.android.marvin.talkback` | `talkback` | 42.4 MiB | accessibility |
| `com.google.android.apps.kids.familylinkhelper` | `FamilyLinkParentalControls` | 29.9 MiB | optional |
| `com.google.android.apps.restore` | `GoogleRestore` | 27.7 MiB | only useful at setup |
| `com.google.android.apps.wellbeing` | `Wellbeing` | 24.5 MiB | optional |
| `com.google.android.projection.gearhead` | `AndroidAutoStub` | 3.9 MiB | Android Auto |
| `com.google.android.gm.exchange` | `PrebuiltExchange3Google` | 0.5 MiB | Exchange in Gmail |
| `com.google.android.feedback` | `GoogleFeedback` | 0.5 MiB | crash reports |
| `com.google.android.setupwizard` | `SetupWizard` | 17.4 MiB | **do not install**, see below |

The real MindTheGapps offers no "core" variant: the zip is single. The profiles
are therefore a filter of the script. NikGapps publishes variants (core, basic,
omni, stock, full): the script reads the zip and applies the same filter. The
NikGapps sizes are not measured here; run `--list` on the downloaded zip before
deciding.

### 3.4 What must not be installed

- **Google `SetupWizard`**: the vivo `product` already has
  `priv-app/SetupWizard`. Two first-boot assistants compete for `HOME` and
  `BOOT_COMPLETED`. The result goes from a choice menu to a setup loop. Keep the
  vivo one.
- **A second `Velvet` or a second browser**: see the conflicts.
- **`GoogleLocationHistory`** if it is already in the vivo `product`: do not
  duplicate it.

### 3.5 What must stay signed by Google

These files are not re-signed, not modified, not recompressed differently:

| Package | Why |
|---|---|
| `com.google.android.gms` (in the apex) | signature checked by the Play Store and by the Google apps |
| `com.android.vending` | Play Integrity and automatic update |
| `com.google.android.gsf` | Google account |
| `com.google.android.partnersetup` | UID sharing with the Google apps |
| the two sync adapters | they run under `com.google.uid.shared`; another signature breaks the account |
| the GMS overlays | signed RRO, they target the Google packages |

Rule: **no Google APK is signed or modified by the build.** A different
signature breaks the shared UID `com.google.uid.shared`, the Play updates and the
attestation. If a setting must change, it is a separate overlay or a property,
not the APK.

## 4. The conflicts

### 4.1 Two copies of the same package

The real case: `product/apex/com.google.android.gmssystem.prodvic.apex` already
exists in the vivo OTA, and MindTheGapps brings a file of the same name.

The script:

- keeps the existing apex by default and installs only the Play Store, GSF and
  the configuration (`105 MiB`);
- with `--replace-gms`, backs up the old one then writes the MindTheGapps one.

Caution: `apexd` refuses to run an APEX version older than the one already
installed. If the vivo OTA is newer than MindTheGapps, the replacement can fail
at boot. Compare after the first boot:

```sh
adb shell dumpsys apex | grep -A3 gmssystem
```

A package already present with the **same APK** is ignored cleanly (the script
compares the SHA256). A package present with **another build** is kept, unless
`--on-conflict replace`, which backs up the old folder before replacing it.

Two folders with the same package name in one image are not valid:
`PackageManager` picks one and logs the other. The script refuses
`--on-conflict keep` in that case.

### 4.2 Two applications for the same job

That is the case for phone, contacts, calendar, clock, browser. The script knows
the vivo folders seen in the build reports:

| Role | Possible Google package | vivo folder seen | Effect if both are there |
|---|---|---|---|
| phone | `com.google.android.dialer` (`GoogleDialer`) | `priv-app/NewCall`, `Dialer` | two icons; the outgoing call stays on the vivo dialer (`config_defaultDialer` unchanged) |
| contacts | `com.google.android.contacts` | `priv-app/Contacts` | two interfaces; the `com.android.providers.contacts` provider stays the vivo one. An app that embeds the same `authority` breaks the sync |
| calendar | `com.google.android.calendar` | `VivoCalendar`, `BBKCalendar` | two interfaces; same remark for `com.android.providers.calendar` |
| clock | `com.google.android.deskclock` | `BBKClock`, `DeskClock` | two icons, two possible alarms |
| browser | `com.android.chrome` | `VivoBrowser` (already removed by `ci/debloat.txt`) | no conflict on this build |
| SMS | `com.google.android.apps.messaging` | `Mms` | two SMS apps; the default role stays vivo |

Default policy: **skip**. The Google app is not installed, the vivo app stays. It
is the safe choice for two reasons:

1. the vivo framework keeps its default components (`config_defaultDialer`,
   `config_defaultSms`, etc.). Installing the Google dialer does not make it
   default, so an icon is added without changing the behaviour;
2. the contacts and calendar providers are vivo system components. A second app
   that declares the same authority makes one of the two `ContentProvider`
   fail.

`--on-conflict replace` removes the vivo folder (backed up) and installs the
Google app. To do only after checking that the framework does not reference the
removed package, and with a real test. `--on-conflict keep` accepts both, with
the warning above.

Practical result: **the default profile installs none of those five conflicts.**
MindTheGapps does not contain them anyway; only NikGapps "stock" or "full" adds
them. The Play Store does not need them.

### 4.3 Case of the Play Store already present

If `product/priv-app/Phonesky` already exists (vivo global build), the script
compares the APKs. Same file: nothing to do. Different file: it keeps it, then
reports it. Replacing a vivo Play Store with the MindTheGapps one is possible with
`--on-conflict replace`, but both are Google-signed: the Play update will take
over anyway.

## 5. Why `product` and not `system_ext`

- `ci/build7.sh` unpacks `product`, then rebuilds `out/product.img` with
  `mkfs.erofs --mount-point=/product --file-contexts=product_file_contexts`. The
  files added to the tree before that line are in the image.
- `ci/build12.sh` takes `system_ext.img` from the vivo OTA. It is not the tree
  that is rebuilt. Writing into the `system_ext` tree would therefore not change
  the zip.
- MindTheGapps puts `GoogleServicesFramework` and `SetupWizard` in `system_ext`.
  The script **moves them into `product`**: a `priv-app` can live on `product`,
  and the XML allowlist is read from `product/etc/permissions`.
- `--partition system_ext` exists, but it refuses to pretend it works: it warns
  that a new `mkfs` step is needed in `ci/`. Without it, nothing reaches the
  phone.

The SELinux labels come from `product_file_contexts` at the `mkfs` time. An APK
under `product/priv-app/...` receives the general rule `u:object_r:system_file:s0`.
No `chcon` must be done by hand: the `mkfs` overwrites or ignores, and
`fsck.erofs --extract` loses the xattrs. Check by mounting the image, never by
extracting it.

## 6. GApps procedure

### 6.1 Download and check

```sh
cd /chemin/vers/originos7-s20
mkdir -p work/dl
curl -fL -o work/dl/gapps.zip \
  https://github.com/MindTheGapps/17.0.0-arm64/releases/download/MindTheGapps-17.0.0-arm64-20261127_104311/MindTheGapps-17.0.0-arm64-20261127_104311.zip
sha256sum work/dl/gapps.zip
# doit afficher :
# 3e4cbb79d9b5caf74ebbbfaacf2097a59c48ad9432eaeff4c879842fda3bbd75
```

The zip is not in the repository: it is a Google file, it is not
redistributable. `hw/gapps/known-sha256.txt` holds only the fingerprint.

### 6.2 Look at what the zip contains

```sh
bash hw/gapps/gapps-inject.sh --zip work/dl/gapps.zip --list
```

`--list` shows the modules, their class and their size, and exits without
writing anything. It does not look at the tree: the conflicts appear at the next
step. Without `--sha256`, the script reads the fingerprint from
`known-sha256.txt` (exact file name).

### 6.3 Dry run

```sh
bash hw/gapps/gapps-inject.sh \
  --zip work/dl/gapps.zip \
  --tree work/vivo/root/product \
  --profile playstore \
  --free-mib 336 --reserve-mib 48
```

The script shows:

- the Android version of the zip and that of the tree (SDK 37 expected);
- the size to write and the margin;
- each file and its destination;
- the state of the permission allowlists;
- the conflicts and the folders it would remove.

With `--profile full`, it stops with code 4 and writes nothing. That is on
purpose.

### 6.4 Write

```sh
bash hw/gapps/gapps-inject.sh \
  --zip work/dl/gapps.zip \
  --tree work/vivo/root/product \
  --profile playstore \
  --free-mib 336 --reserve-mib 48 \
  --report reports/gapps.txt \
  --apply
```

If the tree belongs to root (the build case, extraction by `sudo`), run with
`sudo -E`:

```sh
sudo -E bash hw/gapps/gapps-inject.sh ... --apply
```

The script reads each APK again after copying and compares its SHA256 with the
one in the zip. A replaced file is moved into
`work/vivo/root/gapps-backup-<date>/`, never deleted.

### 6.5 The build goes on

`ci/build7.sh` then does its usual `mkfs.erofs`. Nothing else to change in the
script, but the injection **must be called before the `mkfs.erofs` line**. The
shopping list of section 10 gives the exact block.

### 6.6 After the flash, check the Play Store

```sh
adb wait-for-device
adb shell getprop sys.boot_completed            # 1
adb shell pm list packages | grep -E 'com.android.vending|com.google.android.gms|com.google.android.gsf'
adb shell dumpsys package com.android.vending | grep -E 'versionName|firstInstallTime'
adb shell cmd package resolve-activity -a android.intent.action.MAIN -c android.intent.category.APP_MARKET
adb shell logcat -d | grep -iE 'privapp|PackageManager|Failed to scan|vending|gms'
```

Expected: three packages, an `APP_MARKET` activity that points to
`com.android.vending`, no `PrivappPermissions` line in error.

Open the Play Store, sign in with an account, install a small app. Three signs of
a problem:

| Symptom | Probable cause | Lead |
|---|---|---|
| the Play Store closes at once | missing privileged permission or incompatible GMS version | `logcat` around `vending`, complete the allowlist, consider `--replace-gms` |
| "This device is not certified" | vivo `ro.build.fingerprint` + modified boot | limit of the port, see Play Integrity |
| the phone loops after the logo | incomplete allowlist with `ro.control_privapp_permissions=enforce` | restore the image without GApps, fix the XML |

## 7. Magisk procedure

### 7.1 Build the Magisk zip

The build must run **after** `ci/build16.sh`, which puts `boot.img` in `work/art/`.

```sh
bash hw/magisk/magisk-boot.sh \
  --boot work/art/boot.img \
  --out out
```

Outputs:

```
out/magisk-boot-v31.1.zip
out/magisk-boot-v31.1.zip.sha256
```

The script:

1. refuses a `boot.img` whose SHA256 is not the one of
   `hw/magisk/boot.sha256` (measured value: `df86ef85...f7f243`, 67 108 864
   bytes);
2. downloads Magisk v31.1 and checks the SHA256 of the APK;
3. extracts `boot_patch.sh`, `util_functions.sh`, the host `magiskboot` and the
   arm64 binaries (`magisk`, `magiskinit`, `init-ld`);
4. applies the patch, then checks that `init` became `magiskinit`, that
   `overlay.d/sbin/magisk.xz`, `overlay.d/sbin/init-ld.xz` and `.backup/.magisk`
   are in the ramdisk, and that the kernel size did not change;
5. makes a zip that contains **only** `boot.img`, `boot.sha256` and `META-INF/`.
   It checks the member list and refuses any other file.

The zip does not replace the ROM one: it is a second file, flashed later.

### 7.2 Flash, after the first boot

1. Boot the ROM once, without Magisk, and check that the phone reaches the home
   screen. It is the reference point.
2. Reboot into TWRP.
3. `Install` > `magisk-boot-v31.1.zip`.
4. The built-in TWRP script checks the model (`SM-G980F` / `SM-G981B`), the name
   `x1s`, the SHA256 of `boot.img`, backs up the current boot into
   `/sdcard/OriginOS7-backup/boot-before-magisk.img`, writes `boot`, then reads
   the partition again and compares the SHA256. A mismatch stops everything
   before the reboot.
5. `Reboot` > `System`.

Check:

```sh
adb shell magisk -v          # v31.1
adb shell su -c id           # uid=0(root)
```

No module, no Zygisk, no block list at the first boot. Root is enough. The
modules are added one by one, after a successful reboot.

### 7.3 After a ROM update

The ROM zip rewrites `boot.img`: Magisk is lost. Reflash `magisk-boot-v31.1.zip`
after the first boot of the new build. Do not reuse a Magisk zip made for another
`boot.img`: the hash refuses it, and that is on purpose.

## 8. Precautions: what causes a boot loop

1. **GApps after the first boot.** `system_server` already read the permissions.
   The app runs without its privileged permissions, or the Play Store closes.
   `/data` must then be formatted and the image reflashed. The rule: GApps in the
   image, never after.
2. **Incomplete permission allowlist.** With
   `ro.control_privapp_permissions=enforce` (default of `user` builds), a
   `priv-app` that asks for a `signature|privileged` permission absent from the
   allowlist makes `system_server` fail. The phone stays on the logo. Do not
   "fix" it with `ro.control_privapp_permissions=disable`: that hides the error,
   lowers security and does not make Play Integrity better.
3. **Two boot assistants.** Google `SetupWizard` + vivo `SetupWizard` compete for
   the first screen. Do not install the Google one.
4. **Two copies of a package.** Two folders, same `package`: `PackageManager`
   ignores one and logs an error. The script refuses, unless an explicit
   replacement.
5. **Re-signing a Google APK.** Breaks `com.google.uid.shared`, the Play updates
   and the attestation. Never put a Google APK through `apksigner`, `zipalign`
   or a modification tool.
6. **Going over the `super` budget.** `ci/build12.sh` then refuses the zip, or
   `lpmake` fails. The current margin is 336 MiB. The `playstore` profile leaves
   92 MiB; keep at least 52 MiB free.
7. **Losing the SELinux labels.** `mkfs.erofs` must keep
   `--mount-point=/product` and `--file-contexts=product_file_contexts`, with the
   `/product/...` paths not rewritten. Check by mounting the image, not by
   extracting it.
8. **Magisk before the first boot.** If the phone does not boot, it is not known
   whether the ROM, the GApps or Magisk is the cause. One problem at a time.
9. **Magisk + KernelSU.** Two roots compete for SELinux and the modules. Never
   install both.
10. **A patched boot from another build.** The input hash is checked. A different
    kernel does not boot, or boots without screen.
11. **Touching `vbmeta` or relocking the bootloader.** The port uses a patched
    `vbmeta` (verification disabled). Relocking breaks the boot and can wipe the
    data. Do not flash a stock `vbmeta`.
12. **Erasing `dtbo`.** The Magisk zip writes `boot` only. `dtbo` stays the
    ArtisanROM one. An incompatible `dtbo` gives a black screen or a dead touch.
13. **Waiting too little at the first boot.** The first boot can last 10 minutes,
    with an automatic reboot. The dexopt of the Play Store takes time. Do not
    unplug.
14. **Play Integrity.** The bootloader is unlocked and the `vbmeta` patched:
    `DEVICE` and `STRONG` are not reachable. `BASIC` at best. Banking apps can
    refuse. It is not a setting to fix.

### 8.1 If it does not boot

```sh
adb devices
adb shell getprop sys.boot_completed
adb logcat -d > logcat.txt
adb shell "cat /proc/last_kmsg" > last_kmsg.txt 2>/dev/null
adb shell "cat /sys/fs/pstore/console-ramoops-0" > ramoops.txt 2>/dev/null
adb pull /tmp/recovery.log recovery.log
```

Look in the log for: `PrivappPermissions`, `Failed to scan`, `Signature
mismatch`, `apex`, `SELinux`, `avc: denied`, `vending`, `gms`.

## 9. Rollback

### 9.1 Remove Magisk

The zip saved the previous boot:

```sh
adb shell "dd if=/sdcard/OriginOS7-backup/boot-before-magisk.img of=/dev/block/by-name/boot"
adb reboot
```

Or, in TWRP: `Install` > `Install Image` > `boot-before-magisk.img` > `Boot`.
Another way: extract `boot.img` from the ROM zip and flash it the same way. No
data format is needed to remove Magisk.

### 9.2 Remove the GApps

The `product` image is rebuilt by the build: the simplest is to reflash the ROM
zip without GApps. The flash formats `/data` (the ROM script provides for it). If
the build kept a copy of `product.img` from before the injection, restoring it
avoids the full reflash:

```sh
adb shell "dd if=/sdcard/product-no-gapps.img of=/dev/block/mapper/product"
```

That command is only valid if the image size matches the partition exactly. In
practice, reflashing the zip is safer.

### 9.3 Full rollback

Stock Android 13 firmware of the exact model (SM-G980F or SM-G981B), AP + BL + CP
+ CSC, with Odin. It is the only guaranteed method. The ArtisanROM TWRP pack
(`odin/README.md`) is enough to get back a usable recovery, not to restore
Android.

## 10. Shopping list for the build chat

None of the following is in `ci/`: the build chat applies it.

| # | File | Destination in the build | When |
|---|---|---|---|
| 1 | `hw/gapps/gapps-inject.sh` | called from `ci/build7.sh` | after the removal of the vivo apps, **before** the `mkfs.erofs` of `product` |
| 2 | MindTheGapps 17 arm64 zip | `work/dl/gapps.zip`, not versioned | downloaded at the start of the build, SHA256 enforced |
| 3 | `hw/gapps/known-sha256.txt` | read by the script | nothing to copy |
| 4 | `hw/gapps/packages.tsv` | reference for the review | nothing to copy |
| 5 | `hw/magisk/magisk-boot.sh` | run after `ci/build16.sh` | input `work/art/boot.img`, output `out/magisk-boot-v31.1.zip` |
| 6 | `hw/magisk/boot.sha256` | read by the script | update it if ArtisanROM changes |
| 7 | `hw/magisk/zip/update-binary` and `updater-script` | copied into the Magisk zip by the script | do **not** go into the ROM zip |
| 8 | `out/magisk-boot-v31.1.zip` | separate artefact (release or artifact) | after `ci/build16.sh`, never in `OriginOS7-S20.zip` |
| 9 | GApps probe in `ci/build13.sh` | add `priv-app/Phonesky/Phonesky.apk` to the `check_img` of `product` | after the image build |

### 10.1 Download (in `ci/build2.sh` or at the start of `build7.sh`)

```bash
GAPPS_URL="https://github.com/MindTheGapps/17.0.0-arm64/releases/download/MindTheGapps-17.0.0-arm64-20261127_104311/MindTheGapps-17.0.0-arm64-20261127_104311.zip"
GAPPS_SHA256="3e4cbb79d9b5caf74ebbbfaacf2097a59c48ad9432eaeff4c879842fda3bbd75"

if [ ! -s "$W/dl/gapps.zip" ]; then
  curl -fL --retry 2 -o "$W/dl/gapps.zip" "$GAPPS_URL" || bad "telechargement GApps"
fi
GOT=$(sha256sum "$W/dl/gapps.zip" | cut -d' ' -f1)
[ "$GOT" = "$GAPPS_SHA256" ] || bad "SHA256 GApps: $GOT"
```

### 10.2 Injection (in `ci/build7.sh`, before the `mkfs.erofs`)

```bash
if [ -s "$W/dl/gapps.zip" ]; then
  sudo -E bash hw/gapps/gapps-inject.sh \
    --zip "$W/dl/gapps.zip" \
    --sha256 "$GAPPS_SHA256" \
    --tree "$P" \
    --partition product \
    --profile playstore \
    --free-mib 336 \
    --reserve-mib 48 \
    --report "$PWD/reports/gapps.txt" \
    --apply \
    || { echo "ECHEC: injection GApps" >> "$R"; exit 1; }
  echo "- GApps injectees, voir reports/gapps.txt" >> "$R"
fi
```

`$P` and `$R` are already defined in `ci/build7.sh`. The call must be **after**
the loop that removes the vivo apps and **before**:

```bash
sudo mkfs.erofs -zlz4hc --mount-point=/product \
  --file-contexts=/tmp/product_file_contexts.mp "$O/product.img" "$P"
```

Without `--apply`, the build only makes a report. That is useful for a first
control run.

### 10.3 Magisk (after `ci/build16.sh`)

```bash
if [ -s "$W/art/boot.img" ]; then
  bash hw/magisk/magisk-boot.sh --boot "$W/art/boot.img" --out "$O" \
    || { echo "ECHEC: zip Magisk" >> "$R"; exit 1; }
  echo "- Magisk: $(ls -l "$O"/magisk-boot-*.zip | awk '{print $5" bytes"}')" >> "$R"
fi
```

Publish `out/magisk-boot-v31.1.zip` and its `.sha256` separately. Do not add it to
`OriginOS7-S20.zip`: the ROM zip must write only what `assets/updater-script`
describes, and Magisk is flashed after the first boot.

### 10.4 Label check (in `ci/build13.sh`)

The `check_img` line of `product` must include a GApps file:

```bash
check_img "$O/product.img" product etc/build.prop etc/selinux/product_file_contexts \
  app/Contacts/Contacts.apk priv-app/Phonesky/Phonesky.apk
```

Expected: `u:object_r:system_file:s0`. That is a modification of `ci/`, so to be
done by the build chat, with a run.

## 11. What cannot work, and the alternative

| Problem | Reality | Alternative |
|---|---|---|
| full MindTheGapps | 1 078 MiB for 336 MiB of margin | `playstore` profile (244 MiB), or `105 MiB` if the vivo GMS stays |
| Google app, Talkback, TTS, Wellbeing | 500 MiB for the four | install them from the Play Store after the first boot, in `/data` |
| Google Dialer / Contacts / Calendar / Clock as default | the vivo framework keeps its default components | keep the vivo apps; or replace and test on the device |
| Play Integrity `DEVICE` / `STRONG` | unlocked bootloader, patched `vbmeta`, vivo fingerprint | none. `BASIC` at best |
| Banking apps | often refuse the attestation | nothing on the ROM side |
| OTA updates | this port has no OTA; the `addon.d` of MindTheGapps is ignored | reflash by hand |
| Doubt about the vivo GMS | version and signature unknown | start without `--replace-gms`; if the Play Store closes, try `--replace-gms` with a backup |

The most uncertain point is not the room: it is the **compatibility between the
GMS of the vivo OTA and the Play Store of MindTheGapps**. The script allows both
paths, but only a real boot will say which works.

## 12. Files of this lot

| File | Role |
|---|---|
| `hw/gapps/gapps-inject.sh` | injection, dry-run by default, hash, budget, conflicts |
| `hw/gapps/packages.tsv` | packages, classes, measured sizes |
| `hw/gapps/known-sha256.txt` | fingerprint of MindTheGapps 17 arm64 |
| `hw/gapps/README.md` | short index |
| `hw/magisk/magisk-boot.sh` | boot patch, check, zip |
| `hw/magisk/boot.sha256` | expected fingerprint of the boot image the build ships, pinned in `kernel/boot-pinned.txt` |
| `hw/magisk/zip/update-binary` | TWRP script: check, backup, write, read back |
| `hw/magisk/zip/updater-script` | presence file |
| `hw/magisk/README.md` | short index |

State: the scripts were checked on the real MindTheGapps zip (list, sizes,
budget refusals, injection into a fake tree) and on a synthetic boot image
(Magisk patch, ramdisk check, zip content). The order to follow: boot without
GApps, then GApps, then Play Store, then Magisk.
