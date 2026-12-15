# First-boot diagnosis — PD2609 base and x1s factory vendor

This page covers first-boot diagnosis on OriginOS 7 `PD2609` (Android 17) with
the factory `x1s` `vendor` and `odm` (Android 11, `target-level` 4,
`ro.vndk.version=30`). The kernel is Artisan
`4.19.325-cip119-st3-ArtisanKRNL-v4.0.1`. `system` is EROFS LZ4. The current
installer writes `super.img` whole (table included), then `boot`, then `dtbo`.

The main procedures are [BOOT-DIAG.md](BOOT-DIAG.md) and
[DIAG.md](DIAG.md). This page keeps the PD2609-specific scripts, measurements
and limits. The kernel and EROFS appendix from

Three scripts write a readable file from TWRP or Android, without a PC:

| Script | Where | When | File written |
|---|---|---|---|
| `diag-avant-flash.sh` | TWRP | before flash | `/external_sd/ORIGINOS7-DIAG.txt` (section AVANT) |
| `diag-apres-flash.sh` | TWRP | after flash, before reboot | same file (section APRES) |
| `premier-demarrage.sh` | Android or TWRP | when boot fails | `/external_sd/ORIGINOS7-JOURNAL-<date>.txt` |

## 1. Read where boot stops

`tools/diag/diag.sh` writes the last two groups as sections `hals` and
`logcat-boot`.

```sh
# 1. living services
lshal | grep -vE '^\s*$'

# 2. framework requests not served
logcat -d -b all | grep -iE 'Waiting for service|waitForService|is not declared in the vintf'

# 3. the four processes between logo and home screen
for t in init vold keystore2 system_server; do echo "== $t"; logcat -d -b all | grep -i "$t" | tail -n 200; done

# 4. a refusal in detail
logcat -d -b all | grep -iE 'failed to mount /data|vold.*metadata|keystore2.*(KeyMint|keymaster)|gatekeeper|avc: denied' | tail -n 300
```

| Point | Reading | Meaning |
|---|---|---|
| `/data` mount | `failed to mount /data`, looping `vold`, silent `keystore2` | `vold` has no FBE key: `keystore2` or `keymaster` does not answer. Nothing starts without `/data`. |
| `gatekeeper` | `Waiting for service android.hardware.gatekeeper` | No screen lock; `LockSettingsService` can block boot. The HAL exists on the vendor side (`VENDOR-GAPS.md` §10). |
| `composer` | `lshal` has no `android.hardware.graphics.composer`, or `Cannot get composer` | SurfaceFlinger has no display: logo, then black screen while `system_server` runs. |

`tools/diag/diag.sh --wait 900` writes a journal with `lshal`, named services,
requested interfaces, and the lines of `init`, `vold`, `keystore2` and
`system_server`. On the phone alone, use TWRP `Advanced` > `Terminal`:
`sh /external_sd/diag.sh --wait 900`.

## 2. Changes in this base

| Item | Old base | New base | Consequence |
|---|---|---|---|
| `system` | EROFS | EROFS **LZ4** | Checked on `boot.img`: EROFS, LZ4 and `incompat 0x1` are supported (§7.2). |
| `vendor`, `odm` | ArtisanROM | **factory x1s, Android 11**, `target-level` 4 | HALs are in VNDK 30; Android 17 expects exact VINTF compatibility. |
| VNDK | — | `ro.vndk.version=30`, `mapping/30.0.cil`, `com.android.vndk.v30.apex` | A missing apex or mapping blocks the linker and services. |
| Kernel | Artisan v5 | Artisan **v4.0.1**, `4.19.325-cip119-st3` | `pstore` and `last_kmsg` are present (§7.3). |
| Installer | `super` table rebuilt | `super.img` whole, then `boot`, then `dtbo` | A failed write can leave mixed partitions. Check each partition. |
| TWRP | Artisan | Artisan | `lpdump`, `lpdumpd`, `sha256sum` are in the ramdisk. |

A valid `super` table is not sufficient. The verdict must name any partition
whose bytes differ from the zip. `diag-apres-flash.sh` checks this.

## 3. Before flash

The script reads the reference state and writes nothing on partitions.

From a Windows PC:

```
adb devices
adb push diag-avant-flash.sh /tmp/
adb shell sh /tmp/diag-avant-flash.sh
```

Without a PC, from TWRP `Advanced` > `Terminal`:

```
sh /external_sd/diag-avant-flash.sh
```

To read expected fingerprints from the zip:

```
sh /external_sd/diag-avant-flash.sh --zip /external_sd/OriginOS7-S20.zip
```

The script extracts `images.sha256` and `FLASH-INFO.txt`; it does not hash the
7 GiB zip.

Recorded data:

- `modele`: `ro.boot.em.model`, then `/proc/cmdline`, then `/proc/bootconfig`.
  Expected: `SM-G980F` or `SM-G981B`.
- Full `lpdump` and `lpdump -s`. `lpdump` talks to `lpdumpd`. If TWRP has not
  started the service, the script starts `/system/bin/lpdumpd`, waits two
  seconds and retries. Both exit codes are written.
- `ls -l /dev/block/mapper`, plus the name and size of each `dm-N`.
- Physical sizes of `boot`, `dtbo`, `vbmeta`, `super`, `userdata`, `metadata`
  and `persist`, read from `/sys/class/block/*/size`.
- Sum of logical partitions against the `super` budget of `9 437 184 000` bytes
  (9 000 MiB). `boot` must be 61 865 984 bytes (59 MiB); `dtbo` is 8 MiB.
- `images.sha256`: three columns, `sha256  octets  nom`.
- Last lines of the previous flash, if `/tmp/recovery.log` exists.

End of file:

```
== RESULTAT ==
flash: pas encore execute dans cette session
etat: reference enregistree
sortie: /external_sd/ORIGINOS7-DIAG.txt
```

## 4. After flash

Do not reboot. In the same TWRP session:

```
adb push diag-apres-flash.sh /tmp/
adb shell sh /tmp/diag-apres-flash.sh --zip /external_sd/OriginOS7-S20.zip
```

The script adds section APRES to the same file. It reads `lpdump`, `lpdump -s`,
mappers and sizes again, then computes the SHA256 of seven images: `system`,
`system_ext`, `product`, `vendor`, `odm`, `boot` and `dtbo`. This reads about
8.6 GiB and takes 1 to 4 minutes. It prints
`calcul sha256: system (<taille> Mio)...` before each image.

Per-partition line:

```
system|7258865664|<sha256>|<sha256 du zip>|identique
vendor|1072431104|<sha256>|aucune|sans_reference
product|0|ABSENT||absent
```

| Verdict | Meaning | Action |
|---|---|---|
| `FLASH: COMPLET - 7 images, 7 empreintes identiques` | Seven partitions present; bytes match the zip. | The write succeeded; continue with the first-boot log. |
| `FLASH: DIFFERENT - N empreinte(s) differente(s)` | One or more partitions differ from the zip. | Flash the zip again. If the same partition differs, the write or the zip is damaged. |
| `FLASH: INCOMPLET - N image(s) absente(s)` | A mapper is missing. | Check `lpdump`. If the partition is absent from the table, flash again. If present, the mapper was not created. |
| `FLASH: ECHEC - E1001 ...` | Flash log contains an error code. | Read the code: `E1001 system failed`, `E3004` wrong model, `E5001` backup of `boot` impossible. |
| `FLASH: ECHEC - voir JOURNAL DU FLASH` | Log contains `failed`, `Failed` or `Error` without a known code. | Read the last 100 lines of `JOURNAL DU FLASH`. |

Without `images.sha256`, the script still hashes partitions but cannot compare:
the verdict is `PARTIEL`. Pass `--manifest` or `--zip` to compare. `--no-hash`
skips the 8.6 GiB and the verdict says nothing about written bytes.

## 5. First boot

`premier-demarrage.sh` selects TWRP when `getprop ro.twrp.version` is non-empty,
otherwise Android. `--twrp` or `--android` forces the mode.

It writes one text file. Limits: 8 MiB for `logcat`, 4 MiB for `dmesg`, 2 MiB
for `last_kmsg`, and 200 KiB per `dropbox`, `tombstone` or `ANR` entry. Rare
`*.enc.z` files in `pstore` are copied raw for decompression on the PC.

### 5.1 Android `adbd` answers on USB

`adb devices` must end with `device`, not `unauthorized` or `offline`. For
`unauthorized`, accept the USB prompt on the screen. A black screen is case 5.2.

```
adb push premier-demarrage.sh /sdcard/
adb shell sh /sdcard/premier-demarrage.sh
adb pull /sdcard/ORIGINOS7-JOURNAL-20261213-153000.txt .
```

Replace the date with the one printed by the script. Collected data:

- Full `getprop`, `ro.boot.em.model`, `ro.vndk.version`,
  `sys.boot_completed`, `ro.boot.bootreason`, `ro.boot.verifiedbootstate`.
- `/proc/version`, `/proc/cmdline`, `/proc/bootconfig`.
- `dmesg`, then `logcat -b kernel` if `dmesg` is empty. Without root, `dmesg`
  may be refused. The script tries `su -c` (KernelSU) with a 20 s timeout so it
  does not block on a black screen.
- `logcat -b all`, `logcat -b events`, end only.
- `service list`, `ps -A`, `lshal`, `dumpsys activity services`,
  `dumpsys window` (focus, locked screen).
- `dropbox`, `tombstones`, `ANR`, `pstore`, `last_kmsg`.
- VNDK 30 state: `/system/apex`, `/vendor/etc/selinux/mapping`, first 40 lines
  of `30.0.cil`.

Manual fallback:

```
adb shell getprop
adb shell dumpsys activity services
adb shell service list
adb shell logcat -d -b all -v threadtime
adb shell su -c dmesg
```

`logcat` shows dying Java services, SELinux refusals and link errors. `dmesg`
shows the kernel, EROFS mounts and drivers. `getprop` shows boot properties.
`service list` shows registered Binder services.

If the script finds EROFS mount errors in the log, it puts
`>>> ALERTE PRIORITAIRE : MONTAGE EROFS / SYSTEM` at the head of the file.

### 5.2 Android `adbd` does not answer, TWRP starts

1. Power off, then hold `Volume Up` + `Power` until the TWRP logo.
2. Plug the cable. `adb devices` must end with `recovery`.
3. Push and run:

```
adb push premier-demarrage.sh /tmp/
adb shell sh /tmp/premier-demarrage.sh
```

Without a PC, copy the script to the SD card and run from TWRP
`Advanced` > `Terminal`:

```
sh /external_sd/premier-demarrage.sh
```

The script mounts what is missing and formats nothing:

```
mount /data
mount /persist
mount /metadata
```

`/data` is required for `dropbox`, `tombstones` and `ANR`. `/persist` holds
calibration data and small logs. `/metadata` serves encryption and updates; it
is read, not modified.

| Path | Content |
|---|---|
| `/data/system/dropbox/` | Crash reports and system logs, often gzip; the script decompresses them. |
| `/data/tombstones/` | Native crash address, stack and faulty library. |
| `/data/anr/` | Application-not-responding traces; shows the service blocking boot. |
| `/persist/` | Calibration, carrier configuration, small logs; the script extracts text. |
| `/cache/recovery/last_log`, `/tmp/recovery.log` | Flash and recovery log. |
| `/sys/fs/pstore/` | Kernel log of the previous boot after a panic. |
| `/proc/last_kmsg` | Previous boot kernel log, clear text, 2 MiB; primary source. |

`/proc/last_kmsg` and `pstore` hold the failed boot's kernel, mount messages,
driver errors and panic. TWRP `dmesg` describes TWRP, not the failed boot.

Two limits:

- If `/data` is encrypted and TWRP cannot decrypt it, `dropbox`, `tombstones`
  and `ANR` are unreadable. Do not format: that erases the evidence.
- TWRP can reuse the `log_kernel` region. Check the first lines of `last_kmsg`
  for kernel version and date; if they name TWRP, the log was overwritten.

Read ROM properties in TWRP after mounting `System` and `Vendor`:

```
cat /system/build.prop | grep -E 'ro.build.version.release|ro.vndk.version'
cat /vendor/build.prop | grep -E 'ro.vndk.version|ro.build.version.release'
ls -l /system/apex | grep vndk
ls -l /vendor/etc/selinux/mapping
head -40 /vendor/etc/selinux/mapping/30.0.cil
```

### 5.3 Nothing starts

No Android `adbd` and no TWRP means no kernel log is readable. `last_kmsg` and
`pstore` are in RAM and survive a forced reset, but reading them requires a
kernel (TWRP).

1. Forced reset: hold `Volume Down` + `Power` for 10 seconds. Do not remove the
   battery; that erases RAM and traces.
2. Retry TWRP: hold `Volume Up` + `Power`. If it starts, use case 5.2.
3. Download mode: `Volume Down` + `Power`, then `Volume Up`. If Odin sees the
   phone, the bootloader runs; the kernel or system is at fault.
4. If download mode does not answer, the phone is stuck at the bootloader. Use
   stock firmware with Odin or a service center. No log is available.

Do not erase `EFS`, `persist` or `metadata`; these partitions do not always
rebuild themselves.

## 6. Seven-step procedure

1. **Format and erase nothing.** Record the screen state (black, Samsung logo,
   vivo logo, animation, reboot) and how long you waited before forcing TWRP.
2. **Plug the cable and test `adb`.** If `adb devices` ends with `device`, push
   and run `premier-demarrage.sh` as in 5.1, then pull the journal.
3. **If Android is not seen**, power off and force TWRP with
   `Volume Up` + `Power`. `adb devices` must end with `recovery`.
4. **In TWRP**, push and run `premier-demarrage.sh` as in 5.2, or use the SD
   card path `sh /external_sd/premier-demarrage.sh`.
5. **Retrieve the file** from `/external_sd/ORIGINOS7-JOURNAL-...txt`, else
   `/tmp`:
   `adb pull /external_sd/ORIGINOS7-JOURNAL-20261213-153000.txt .`
6. **If TWRP does not start**, enter download mode as in 5.3. If Odin sees the
   phone, the bootloader runs but no log exists. Do not erase `EFS`, `persist`
   or `metadata`.
7. **Send the file** with four facts: screen state, wait time, exact flash order,
   and whether `Format Data` was done. Do not send a screenshot instead of the
   log.

## 7. Kernel, EROFS and scripts appendix

### 7.1 Kernel of `boot.img`

Only `boot.img` was downloaded from `OriginOS7-base-x1s.zip` (release
`base-v1.0.0`) by HTTP `Range` requests. The zip entry is deflated
(20 580 947 bytes); the extracted file is 67 108 864 bytes.

| Check | Value read | Repository reference | Result |
|---|---|---|---|
| `boot.img` size | 67 108 864 bytes | `reports/last-run.md` line 302, `images.sha256` of the release | identical |
| `boot.img` SHA256 | `df86ef85803f3baabf005d69143351b1aa046e8086b79748a0165b06f7f7f243` | same line and `images.sha256` | identical |
| Header name | `SRPSI19A018KU` | `kernel/build-kernel.sh`, `docs/KERNEL.md` | identical |
| Kernel size | 43 888 656 bytes | no separate value in the repository | computed |
| Kernel SHA256 | `3ca643d8e76e0d680875565acf5985f231eed635e64c4b5d39b201506e9bd9e9` | no separate value in the repository | computed |
| Kernel version | `4.19.325-cip119-st3-ArtisanKRNL-v4.0.1` | `docs/KERNEL.md`, base `x1s` | identical |

The repository pins the `boot.img` hash, not a separate kernel hash.
`kernel/verify-boot.py` checks that the kernel section is the compiled `Image`.
Header version 2, 2 048-byte pages, cmdline
`androidboot.hardware=exynos990 loop.max_part=7`, kernel at offset 2 048, build
string `Android (8490178, based on r450784d) clang version 14.0.6`.

Check the installed boot in TWRP:

```
dd if=/dev/block/by-name/boot bs=1M count=64 | sha256sum
```

The hash must be `df86ef85803f3baabf005d69143351b1aa046e8086b79748a0165b06f7f7f243`.

### 7.2 EROFS and LZ4

Embedded kernel configuration (`IKCONFIG`):

```
CONFIG_EROFS_FS=y
CONFIG_EROFS_FS_XATTR=y
CONFIG_EROFS_FS_POSIX_ACL=y
CONFIG_EROFS_FS_SECURITY=y
CONFIG_EROFS_FS_ZIP=y
CONFIG_EROFS_FS_PCPU_KTHREAD=y
CONFIG_EROFS_FS_PCPU_KTHREAD_HIPRI=y
CONFIG_LZ4_COMPRESS=y
CONFIG_LZ4_DECOMPRESS=y
```

`CONFIG_EROFS_FS_ZIP` selects `LZ4_DECOMPRESS` in EROFS `Kconfig`; both options
are also set directly. `LZ4_COMPRESS` serves compression, not mounting. There is
no `CONFIG_EROFS_FS_ZIP_LZMA`; this 4.19 branch supports LZ4 for EROFS only.

`fs/erofs/erofs_fs.h` defines `EROFS_FEATURE_INCOMPAT_LZ4_0PADDING` as
`0x00000001`, and `EROFS_ALL_FEATURE_INCOMPAT` as that bit unioned with
`EROFS_FEATURE_INCOMPAT_COMPR_CFGS` and
`EROFS_FEATURE_INCOMPAT_BIG_PCLUSTER`. `fs/erofs/super.c` refuses only unknown
bits with `unidentified incompatible feature %x, please upgrade kernel version`.
The `0x1` bit is known. `fs/erofs/decompressor.c` calls
`LZ4_arm64_decompress_safe` or `LZ4_arm64_decompress_safe_partial` on the
`support_0padding` path.

Blocks of 4 KiB pass: the superblock uses `blkszbits = 12`, `super.c` refuses
only values above `PAGE_SHIFT`, and the kernel has `CONFIG_ARM64_4K_PAGES=y`
(`PAGE_SHIFT` is 12). Xattr, security and ACL options are enabled, so labels
from `mkfs.erofs --file-contexts` are read.

Conclusion: this kernel mounts a valid EROFS LZ4 image with 4 KiB blocks and
`incompat 0x1`. Failure can still come from the image (magic, checksum, another
`incompat` bit), the logical partition (missing mapper, size, no `system` entry
in `super`) or the written file (truncation, another hash).

### 7.3 Mount failure lines

Prefix in `dmesg` and `last_kmsg`: `erofs: (device dm-N):`.

| Exact text | Meaning |
|---|---|
| `unidentified incompatible feature 1, please upgrade kernel version` | Kernel does not know `0x1`; must not occur here. |
| `cannot read erofs superblock` | Superblock read failed: mapper or size. |
| `cannot find valid erofs superblock` | Invalid magic or superblock. |
| `try to load compressed fs when compression is disabled` | Kernel lacks `CONFIG_EROFS_FS_ZIP`. |
| `try to load compressed fs with unsupported algorithms 1` | LZ4 algorithm absent. |
| `failed to decompress ...` | Damaged LZ4 block or truncated image. |
| `blkszbits 12 isn't supported on this platform` | Block size incompatible with page size. |
| `init: Failed to mount /system: Invalid argument` | Line of `first_stage_mount.cpp`. |
| `Failed to mount /system` | Same message in `logcat`, tag `init` or `fs_mgr`. |

The mount occurs before `logcat`; read `dmesg` and `last_kmsg` first.
`premier-demarrage.sh` puts matches in
`>>> ALERTE PRIORITAIRE : MONTAGE EROFS / SYSTEM` at the head of the file.

`pstore` is wired by `lib/debug-snapshot-pstore.c`: `ramoops` on region
`log_pstore`, `record_size = mem_size / 2`, `pmsg_size = mem_size / 2`, no
`console_size`. Kernel options: `CONFIG_PSTORE=y`, `CONFIG_PSTORE_RAM=y`,
`CONFIG_PSTORE_CONSOLE=y`, `CONFIG_PSTORE_PMSG=y`, `CONFIG_PSTORE_COMPRESS=y`,
`CONFIG_PSTORE_COMPRESS_DEFAULT="deflate"`, `CONFIG_DEBUG_SNAPSHOT=y`,
`CONFIG_SEC_DEBUG_LAST_KMSG=y`, `CONFIG_IKCONFIG=y`, `CONFIG_IKCONFIG_PROC=y`.

| Expected file | Content |
|---|---|
| `/proc/last_kmsg` | Previous boot log, clear text, from `log_kernel`; read first. |
| `/sys/fs/pstore/dmesg-ramoops-0` | Kernel log written on panic or oops; can be `.enc.z`. |
| `/sys/fs/pstore/pmsg-ramoops-0` | `pmsg` messages; can be `.enc.z`. |
| `/sys/fs/pstore/console-ramoops-0` | Absent: this driver has no console region. |

An empty `pstore` does not mean no log. The bootloader may disable
`log_pstore`, or the failed boot may not panic (a service loop does not panic).

To read the configuration on the PC, use markers `IKCFG_ST` and `IKCFG_ED`,
`zlib.decompressobj(31)`, and filter on `CONFIG_EROFS`, `CONFIG_LZ4`,
`CONFIG_PSTORE`, `CONFIG_DEBUG_SNAPSHOT`, `CONFIG_IKCONFIG` and
`CONFIG_SEC_DEBUG_LAST_KMSG`. This produced the lines in §7.2.

### 7.4 Checked, and not checked

Checked:

- `boot.img` of `base-v1.0.0`: size, SHA256, name `SRPSI19A018KU`, kernel of
  43 888 656 bytes, version `4.19.325-cip119-st3-ArtisanKRNL-v4.0.1`.
- EROFS/LZ4/pstore configuration, `incompat 0x1` support in source and binary.
- `lpdump`, `lpdumpd`, `lptools`, `sha256sum`, `getprop`, `gzip` and `unzip` in
  the TWRP ramdisk.
- Script syntax (`dash -n`) and behavior on a fake TWRP root (seven dummy images,
  identical fingerprints then deliberate mismatches, EROFS alert).

Not checked:

- No run on a real S20. The real case with `lpdumpd`, KernelSU and encrypted
  `/data` was not tried.
- `system.img` (about 7.5 GiB) was not downloaded. The fields `-zlz4hc`, 4 KiB
  blocks and `incompat 0x1` come from the description; the kernel is proven,
  the image superblock is not.
- Real mount on the phone and `/data` decryption by TWRP.
- Real `lpdump -s` output in this TWRP.
- New installer markers: the script looks for `E1001`, `E3004`, `E500x`,
  `Flashing`, `Done` and `failed`, then copies the last 100 lines.
- Bootloader activation of `log_pstore`. No kernel hash exists in the repository;
  it pins the `boot.img` hash.

### 7.5 Script hashes

| Script | Bytes | Lines | SHA256 |
|---|---:|---:|---|
| [`diag-avant-flash.sh`](../tools/boot-diag/diag-avant-flash.sh) | 8 201 | 285 | `1684849248460f6dc2b787c06e3eba0188135003e7f8d7c123b2b13111411e92` |
| [`diag-apres-flash.sh`](../tools/boot-diag/diag-apres-flash.sh) | 13 371 | 436 | `cecfcf040d2b088db184a1019263cf1007a0d8c92f564763d23ba848a6d8171a` |
| [`premier-demarrage.sh`](../tools/boot-diag/premier-demarrage.sh) | 16 880 | 586 | `22f8fba25e8bf5817d777761c1d2c1490fc398ebbd958d79a2ac09fda6c15174` |
| [`analyze-diag.sh`](../tools/boot-diag/analyze-diag.sh) | 18 086 | 405 | `89ed279bd75060281e397c71374055b83c86e6584bd91901a51aab219c16c6b2` |

The scripts keep French comments and printed labels: `ERREUR`, `modele`,
`ETAT_SUPER`, `== IDENTITE ==`, `== RESULTAT ==`, `FLASH: COMPLET`,
`FLASH: DIFFERENT`, `FLASH: INCOMPLET`, `FLASH: ECHEC`, `PARTIEL` and
`>>> ALERTE PRIORITAIRE`.
