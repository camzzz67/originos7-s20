# Test on a real phone

This page gives the phone-only route in TWRP and the reading of installer codes.
The PC procedure is in [`docs/FIRST-BOOT-RUNBOOK.md`](docs/FIRST-BOOT-RUNBOOK.md).
No zip has booted on a phone yet; this page describes what to do and what to
read.

## 1. The order

| Step | Action | What is written | Reboot |
|---|---|---|---|
| 0 | `Wipe` > `Format Data` | nothing: erases `/data` and `/sdcard` | no |
| 1 | `Install` > `OriginOS7-restore-super-x1s.zip` | `super`, 67 108 864 B: stock table, no data | no |
| 2 | `Install` > `OriginOS7-S20.zip` | `super` 9 382 658 048 B, then `boot` 67 108 864 B, then `dtbo` 8 388 608 B | no |
| 3 | `Reboot` > `System` | nothing | yes |

Two sizes must not be confused:

| What it is | Bytes | Meaning |
|---|---|---|
| size of the `super` partition | 9 437 184 000 (9 000 MiB) | capacity of the phone; depends on the revision |
| size of the `super.img` image | 9 382 658 048 (8 948 MiB) | what the zip writes; sha256 `35b917fd…` |
| space left on the partition | 54 525 952 (52 MiB) | not written by the zip |

Keep both zips on a microSD card or an OTG USB stick: step 0 erases `/sdcard`.

Step 0 comes before the zips because `Format Data` erases `/sdcard`, where the
installers write their logs and backups. After formatting, those files stay
until the end.

The ROM zip writes `super` in full, table included
(`assets/install-logical.sh:109`), so it does not depend on the previous table.
The write order is `super`, then `boot`, then `dtbo`. The restore zip handles a
broken table (missing partition, wrong size, interrupted installation). It
writes the five sizes back, and the ROM zip writes over it.

The Odin pack is separate: it needs a PC and writes the same three images
(`super.img`, `boot.img`, `dtbo.img`).

## 2. Where this order comes from

| Installer action | File | Line |
|---|---|---|
| checks the size of `super` before any write | `assets/update-binary` | 77–80 |
| backs up `boot` and `dtbo` before any write | `assets/update-binary` | 69–73 |
| writes `super` in one pass, then reads it back | `assets/install-logical.sh` | 92–120 |
| writes `boot`, then `dtbo` | `assets/update-binary` | 98–101 |
| reads `boot` and `dtbo` back, compares to `images.sha256` | `assets/update-binary` | 103–114 |
| writes `super` alone with the stock table | `tools/restore/update-binary` | 67–71 |

`assets/update-binary` calls `install-logical.sh` before `boot` and `dtbo`. The
`super` route always runs first. `assets/install-logical.sh` exits 0 after
`super`, and the installer continues.

## 3. Check between the two zips

Stay in TWRP and do not reboot. To keep the terminal evidence:

```
cat /tmp/install-logical.log | tail -5
cat /tmp/update-binary.log  | tail -8
```

Expected after step 2, in this order:

```
super size check: partition 9437184000 bytes, image 9382658048 bytes
super size check: ok, 52 MiB stay free
read back ok: super, 9382658048 bytes
done: super written in one pass, the five partitions are in its table
super written and read back
read back ok: boot, 44994560 bytes, sha256 …
read back ok: dtbo, 8388608 bytes, sha256 …
done: super, boot and dtbo are written and read back
```

The last code must be `0`. A non-zero code means the next step did not run; see
section 6.

The `super` read-back also runs without a phone:
`sh tools/install-test/super-readback.sh` (10 checks, including a truncated
target).

Table check in the TWRP terminal:

```
lpdump /dev/block/by-name/super | grep -E 'Name|Size'
```

Expected: `system`, `system_ext`, `product`, `vendor`, `odm`, with the sizes of
[`docs/IMAGES.md`](docs/IMAGES.md). If TWRP has no `lpdump`:

```
ls -l /dev/block/mapper/
blockdev --getsize64 /dev/block/mapper/system
```

## 4. If it does not boot

In TWRP, open `Advanced` > `Terminal` and run one line at a time:

```
mkdir -p /sdcard/OriginOS7-diag/manuel
dmesg > /sdcard/OriginOS7-diag/manuel/dmesg-twrp.txt
cat /proc/last_kmsg > /sdcard/OriginOS7-diag/manuel/last_kmsg.txt 2>/dev/null || echo absent > /sdcard/OriginOS7-diag/manuel/last_kmsg.txt
ls -l /sys/fs/pstore > /sdcard/OriginOS7-diag/manuel/pstore-liste.txt 2>&1
for f in /sys/fs/pstore/*; do [ -f "$f" ] && cat "$f" > "/sdcard/OriginOS7-diag/manuel/pstore-$(basename "$f").txt"; done
cp /tmp/recovery.log /tmp/update-binary.log /tmp/install-logical.log /sdcard/OriginOS7-diag/manuel/ 2>/dev/null
cp /sdcard/recovery.log /sdcard/OriginOS7-diag/manuel/recovery-sdcard.log 2>/dev/null
dmesg | grep -iE 'avc: *denied|avb|dm-verity|EXT4-fs error' > /sdcard/OriginOS7-diag/manuel/erreurs.txt
lpdump /dev/block/by-name/super > /sdcard/OriginOS7-diag/manuel/lpdump.txt 2>&1 || ls -l /dev/block/mapper > /sdcard/OriginOS7-diag/manuel/lpdump.txt 2>&1
getprop > /sdcard/OriginOS7-diag/manuel/getprop.txt
```

Everything lands in `/sdcard/OriginOS7-diag/manuel/`. The repository also has a
collector that does more and writes a verdict:
`sh tools/boot-diag/twrp-collect.sh` (see [`docs/BOOT-DIAG.md`](docs/BOOT-DIAG.md)).

Files to send back, in this order:

| File | Purpose |
|---|---|
| `pstore-*.txt` | kernel log of the failed boot |
| `last_kmsg.txt` | kernel log when `pstore` is empty |
| `install-logical.log` and `update-binary.log` | what the flash wrote |
| `dmesg-twrp.txt` | hardware state seen by TWRP |
| `erreurs.txt` | SELinux denials, AVB, verity, file system errors |
| `lpdump.txt` | table of your phone, with sizes |

Limits of these files: `dmesg` in TWRP is the kernel log of TWRP, not of the
failed boot. A full black screen leaves no log because the bootloader stops
before the kernel. In that case, the evidence is the flash log and the state of
`vbmeta`.

To copy files to a PC: `Mount` > `Internal Storage`, connect USB and open
`OriginOS7-diag`. From the PC: `adb pull /sdcard/OriginOS7-diag`. To copy to a
microSD card: `cp -r /sdcard/OriginOS7-diag /external_sd/`.

## 5. The table of the restore zip

The restore zip carries the rom-v1 table, written in
`hw/partitions/device-layout.tsv` and read back from the image by
`tools/super/lp-read.py`. **It is not the factory table.**

A factory table shipped by the maker was looked for on 14 December 2026. The
available sources do not contain one:

| Source | What was opened | Factory table? |
|---|---|---|
| vivo OTA, 13 180 678 179 B, md5 `25eb5c90e39adee3f5e0100431f37e67` | the 19 entries of the zip; `payload.bin` (12 971 539 606 B) and its manifest (36 153 B, 42 partitions); `payload_properties.txt`; the four `oem_zip` packages (1 505 646 B, 202 805 282 B, 1 481 998 B, 1 481 989 B), opened one by one | no: no `dynamic_partitions_info.txt`, no `super_empty.img`, and the payload manifest gives no partition size (`system` carries `f19` and `f20`, no `new_partition_info`). The vivo OTA writes onto the table already present on the phone; it does not ship it |
| ArtisanROM pack (`odin/`, 69 021 696 B) | `tar -tvf`: `recovery.img`, `vbmeta.img` | no: no `super` |
| Odin pack of the repository (`odin-pack.tar`) | `tar -tf`: `super.img`, `boot.img`, `dtbo.img` | no: that `super.img` is built by `ci/make-super.sh`, with the rom-v1 table |
| S20+ port archive (pixeldrain `Ue82KWZf`) | described in [`docs/REFERENCE-PORT-S20PLUS.md`](docs/REFERENCE-PORT-S20PLUS.md) | no: it is the table of another port |
| Samsung firmware of the `x1s` | absent from the repository, which gives no download URL | no: nothing to open |

The only certain table is the one on your phone before the flash:

```
lpdump --slot 0 /dev/block/by-name/super > /sdcard/lpdump-avant-flash.txt
```

Compare the five sizes with [`docs/IMAGES.md`](docs/IMAGES.md). If a size
differs, send the file; the zip is rebuilt with those sizes using
`python3 tools/restore/make-stock-super.py`.

## 6. Reading a failure

| Code or symptom | Likely cause | Action |
|---|---|---|
| `3` | model other than SM-G980F / SM-G981B / `x1s`, or unreadable zip | nothing was written; check the model |
| `30` | a partition is missing from the table | flash the restore zip, then the ROM zip |
| `35` | an image is larger than its partition | flash the restore zip, then the ROM zip |
| `36` | writing `boot` or `dtbo` failed | run the zip again |
| `37` | `boot` or `dtbo` read back with another hash | run it again; if it returns, the write is unstable |
| `39` | backup of `boot` or `dtbo` failed | check that `/sdcard` is mounted, then run it again |
| `41` | `images.sha256` has no hash for an image | the zip is incomplete: download it again |
| `42` | no `super`, or it is not a disk | `ls -l /dev/block/by-name/super` |
| `43` | size of `super` cannot be read | `blockdev --getsize64 /dev/block/by-name/super` |
| `44` | `super.img` is larger than the partition | the table is too small: flash the restore zip first |
| `45` | writing `super` failed | run the zip again |
| `46` | `super` read back with another hash. On a correctly written `super`, this was a false positive, now fixed: the read-back used `dd … count=` in 1 MiB blocks, a short read counts as a full block, and the hash covered a shorter range than the image. Installation now continues to `boot` and `dtbo` | if the code returns, compare `read back` and `want` in `/tmp/install-logical.log`, then run it again |
| full black screen, no light | AVB refuses `boot`, `dtbo` or `vbmeta` | flash `vbmeta.img` from the ArtisanROM pack; see [`docs/BOOT-DIAG.md`](docs/BOOT-DIAG.md) |
| Samsung logo in a loop | SELinux or properties | collect and send `pstore-*.txt` |
| vivo logo, then black | `vendor` does not match `system` | flash `OriginOS7-S20.zip` again |
| phone reboots in a loop | kernel panic | `pstore-*.txt` |
| logo, then TWRP instead of the system | `boot` not written, or old `vbmeta` | run the zip again, then check `read back ok: boot` |
| does not boot after the restore zip alone | expected: the table has no system | flash `OriginOS7-S20.zip` |

Report a feature as working only after using it on the phone.
