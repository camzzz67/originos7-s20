# Installer audit: what the zip writes

Goal: a zip that never blocks the owner's phone again. This document says
exactly what the zip writes, at which offset, with which size, whether the write
is bounded and checked, and what is left when it fails in the middle. It ends
with the verdict and the remaining risks.

Everything is verifiable without a phone. The partition sizes come from the
repository: `ci/build12.sh` (`BUDGET=9437184000`), `reports/last-run.md` and
`docs/BOOT-DIAG.md` (boot 61 865 984 bytes, dtbo 8 MiB). No measurement was made
on a device. The figures of `boot.img` (44 994 560 bytes, sha256 `3521f615…3652`) describe the zip of
release v2; v3 carries the pinned `boot.img` of 44 994 560 bytes (`docs/STATE.md`,
`docs/RELEASE-V3.md`).

Files concerned: `assets/updater-script`, `assets/check-super.sh`,
`ci/build12.sh`. Tools: `tools/audit/`.

## 1. One-page summary

The zip writes three partitions, at offset 0 of each: `super`, `boot`, `dtbo`.
It writes nothing else. Every write is followed by a check of the result, and a
failure stops the installation.

| Write | Offset | Size | Bounded? | Checked? |
|---|---|---|---|---|
| `super.img` → `/dev/block/by-name/super` | 0 | 9 382 658 048 | yes, size read first, refused when too small | yes, exit code |
| `boot.img` → `/dev/block/by-name/boot` | 0 | 44 994 560 | by the partition only | yes, exit code |
| `dtbo.img` → `/dev/block/by-name/dtbo` | 0 | 8 388 608 | by the partition only | yes, exit code |

The earlier defect, `update_dynamic_partitions` without a check then an
overrunning partition write, is no longer in the script. The size check
`check-super.sh` runs before the first write.

Result: a failure in the middle leaves a phone that does not boot on the system,
but whose bootloader is intact. TWRP works, and Odin still repairs. The worst
case is a boot loop, not a dead phone.

## 2. What the script does, line by line

Line numbers of `assets/updater-script`. The `ui_print` (lines 3 to 17, 20, 24,
40, 41, 45, 46, 48, 50, 53, 56, 57) write text to the screen only and are left
out.

| Line | Action | Target | Offset | Size | Failure in the middle |
|---|---|---|---|---|---|
| 1 | `getprop ro.boot.em.model` | none | — | — | `abort("E3004")`, nothing is written |
| 2 | `getprop ro.product.device` / `ro.build.product` | none | — | — | `abort("E3004")`, nothing is written |
| 21 | `mkdir -p /sdcard/OriginOS7-backup` | file system | — | — | no effect on the partitions |
| 22 | `dd` boot → `/sdcard/.../boot.img` | reads `boot` | 0 (read) | 44 994 560 | `assert`: `abort("E5001")`, nothing is written |
| 23 | `dd` dtbo → `/sdcard/.../dtbo.img` | reads `dtbo` | 0 (read) | 8 388 608 | `assert`: `abort("E5002")`, nothing is written |
| 26-31 | same copy to `/external_sd` | files | — | — | ignored, the microSD copy is missing |
| 33-38 | same copy to `/usb-otg` | files | — | — | ignored, the USB copy is missing |
| 42-44 | `/sbin/sh check-super.sh` | reads the size of `super` | — | — | code ≠ 0: `abort("E1002")`, nothing is written |
| 47 | `package_extract_file("super.img", …)` | `/dev/block/by-name/super` | 0 | 9 382 658 048 | `assert`: `abort("E1001")`, `boot` and `dtbo` are not written |
| 51 | `package_extract_file("boot.img", …)` | `/dev/block/by-name/boot` | 0 | 44 994 560 | `\|\| abort("E1001")`, `dtbo` is not written |
| 54 | `package_extract_file("dtbo.img", …)` | `/dev/block/by-name/dtbo` | 0 | 8 388 608 | `\|\| abort("E1001")`, the installation stops |

Total written to the partitions: 9 458 155 520 bytes.

### Line 42: the check that was missing

`check-super.sh` is extracted from the zip, then run by `/sbin/sh`. It reads the
real size of `/dev/block/by-name/super` (`blockdev --getsize64`, otherwise
`/sys/class/block/<name>/size`, otherwise `stat`), compares it with the value
written into the script by the build (`EXPECTED=9382658048`), and exits:

- 0: the image fits;
- 10: the partition is smaller than the image;
- 11: no `super` partition;
- 12: size unreadable.

Every code ≠ 0 stops the installation before any write to a partition. A missing
partition is therefore refused, not written into a random file.

### Line 47: the write of super

`package_extract_file` opens the destination for writing and writes the whole
file from offset 0. Three important facts:

1. **The bound is the one of the device.** A write that passes the end of a
   partition fails with `ENOSPC`; the kernel does not carry it over to the next
   partition. An overrun cannot damage `boot` or `dtbo`. The earlier danger came
   from the split into dynamic partitions: offsets computed by hand, a half
   written table, and writes that overlapped.
2. **The image is smaller than the partition.** 9 382 658 048 bytes written into
   9 437 184 000: 54 525 952 bytes (52 MiB) stay free. `lpmake` receives
   `--device super:9437184000` and the group is cut at 9 382 658 048.
3. **A failure in the middle leaves an incomplete image.** The liblp geometry is
   at offsets 4096 to 135 168: it is written first. A stop after it therefore
   leaves a valid partition table that describes incomplete data. The system
   does not boot. `boot` and `dtbo` have not been touched yet, so the backup of
   line 22 is enough to come back.

### Lines 51 and 54: boot and dtbo

Raw write of 44 994 560 and 8 388 608 bytes at offset 0. `boot.img` is exactly
the size of the partition; that is normal, ArtisanROM ships the full image. There
is **no size check and no existence check** before those two writes (see risk
R2).

### Internal offsets of super.img

| Area | Offset in the image | Size |
|---|---|---|
| liblp geometry | 4 096 | 4 magic bytes (`0x616c4467`, "gDla") then the structure |
| metadata, slot 1 | 4 096 + 65 536 × 0 | 65 536 |
| metadata, slot 2 | 4 096 + 65 536 × 1 | 65 536 |
| first logical partition | at most 1 MiB, aligned | see below |

With the default alignment of 1 MiB, the end of the five logical partitions is
at most 9 083 813 888 bytes: 8 662 MiB rounded, plus 1 MiB of start. About
285 MiB of padding remain before the cut, then 52 MiB free on the partition. No
data is in the cut part: `--deep` checks it by showing a tail of zeros at least
as big as 52 MiB.

## 3. What the zip does not touch

- `bootloader` (xbl, abl, tz, hyp, keymaster, …): never opened.
- `recovery`: never opened. TWRP stays in place after a failure.
- `vbmeta` and `vbmeta_system`: never opened.
- `modem`, `modemst1/2`, `fsg`, `efs`, `persist`, `sec_efs`: never opened.
- `userdata`: never opened. `Format Data` is a user action in TWRP, not the zip.
- `metadata`, `misc`, `param`, `dqmdbg`: never opened.

The script holds no `erase`, no `format`, no `mount`, no
`update_dynamic_partitions`, no `block_image_update`, no `map_partition`. The
analyser refuses a zip that holds one.

## 4. The tools, and the proof that they work

### `tools/audit/audit-zip.sh`: the verdict on a zip

Reads the zip, without a phone and without decompressing it in full.

- size of each file, compared with the partitions of the S20 (super
  9 437 184 000, boot 61 865 984, dtbo 8 388 608);
- refusal when a file passes its partition: "the write goes past the end";
- refusal when `super.img` is sparse or has no liblp geometry at offset 4096;
- reading of `updater-script` line by line: every write destination must be
  `/dev/block/by-name/super`, `/boot` or `/dtbo`, otherwise refusal; every write
  must check its result; the size check must run before the first write;
- `check-super.sh`: the `EXPECTED` value must be the real size of `super.img`;
- `images.sha256` and `FLASH-INFO.txt` must give the same size as the zip;
- `--deep` reads the image once and gives its SHA256 and the size of its tail of
  zeros.

Exit code: 0 PASS, 1 REFUS, 2 wrong call.

### `tools/audit/simulate-write.sh`: the simulated write

Creates the three partitions as **sparse files** (9 437 184 000 bytes apparent,
2 MiB on disk), puts a 1 MiB witness file behind each partition, then replays the
write order read in the script. The model refuses any write that passes the end
of a partition, like the kernel, and writes what fits before failing.

Nine scenarios:

| Scenario | Expected | Result |
|---|---|---|
| nominal (image = partition − 52 MiB) | everything is written | ok |
| exact-fit (image = partition) | everything is written, 0 byte free | ok |
| overflow-super / -boot / -dtbo (+1 MiB) | refusal at the last byte | refused, witnesses intact |
| mid-super / -boot / -dtbo (error at 50 %) | stop, nothing after | refused, witnesses intact |
| old-bug (write of 512 MiB at 128 MiB from the end) | refusal | refused, witnesses intact |

Measured result:

```
VERDICT: PASS - 9 scenarios, every write stayed inside its partition
super: apparent 9437184000 bytes, on disk 2048 KiB
```

### `tools/audit/selftest.sh`: the proof that the analyser decides

Builds two small zips for the device `TEST`: one safe, one that calls
`update_dynamic_partitions` and writes `vbmeta`. Checks that the first passes,
that the second is refused, that an oversized image is refused, and that the
simulation passes.

```
SELFTEST: PASS - the audit accepts a safe zip and refuses an unsafe one
```

### Example: analysing a zip of the size of the S20

Demonstration zip built with the real `assets/updater-script` and
`assets/check-super.sh` (with `EXPECTED` replaced as `build12.sh` does), a sparse
`super.img` of 9 382 658 048 bytes and the right boot/dtbo sizes. It is not the
zip of the release.

```
2. Sizes against the S20 partitions
  [ OK ]  super.img is 9382658048 bytes, fits in the super partition (9437184000), 48 MiB free
3. Shape of super.img
  [ OK ]  super.img is raw (first bytes 00000000, no sparse header)
  [ OK ]  liblp geometry magic gDla at offset 4096
  [ OK ]  liblp metadata header magic found in the metadata area
4. Install script
  [ OK ]  line 47 writes super.img to /dev/block/by-name/super at offset 0, and stops on error
  [ OK ]  line 51 writes boot.img to /dev/block/by-name/boot at offset 0, and stops on error
  [ OK ]  line 54 writes dtbo.img to /dev/block/by-name/dtbo at offset 0, and stops on error
  [ OK ]  boot backup (line 22) runs before the first write (line 47)
  [ OK ]  super size check (line 42) runs before the first write (line 47)
5. Phone-side size check
  [WARN]  check-super.sh checks super only: boot and dtbo have no size check
VERDICT: PASS - 34 check(s) passed, 1 warning(s)
```

The 34 checks pass, one warning stays: that is risk R2.

## 5. Guarantees to put in `docs/INSTALL.md`

Block to copy as it is into `docs/INSTALL.md`. I did not write it in that file:
the instruction limits the changes to `tools/audit/` and `docs/AUDIT.md`.

```markdown
## What the zip guarantees

**What it writes.** Three partitions only: `super` (a complete image, with its
partition table), `boot` and `dtbo`. Every write starts at the beginning of the
partition.

**What it does not write.** The bootloader, the recovery (TWRP), `vbmeta`, the
modem, EFS, and your personal data. An error cannot therefore stop the phone
from booting on TWRP or on Odin.

**Before the first write.** The zip backs up `boot` and `dtbo` into
`/sdcard/OriginOS7-backup/`, and also on the SD card or the USB key when one is
plugged in. If the backup fails, the flash stops without writing anything.

**Before writing `super`.** The zip reads the real size of the partition. If the
image does not fit, it stops with the message E1002 and writes nothing.

**On a failure in the middle.**
- During `super`: the phone will not boot on the system. `boot` and `dtbo` were
  not touched. Run the zip again in TWRP.
- During `boot` or `dtbo`: the system is written, but the phone does not boot.
  Restore the backup (`Install Image`), or run the zip again.
- In every case: TWRP works, and the stock firmware installs with Odin. The worst
  case is a boot loop, not a dead phone.

**What the zip will never do.** Erase a partition, format, write on a partition
other than `super`, `boot` or `dtbo`.
```

## 6. Verdict on the current zip

**The script is safe. The published file is not yet.**

The script (`assets/updater-script` + `assets/check-super.sh`) passes the audit:
three bounded writes, each one checked, a size check before the first write, a
backup before anything, no access to the bootloader. The simulation lets no
write leave its partition, even when an error is injected in the middle or the
image is too big.

But three facts of the repository stop us from saying that the distributed zip
is safe:

1. `reports/last-run.md` shows the last build with
   `super.img: 9437184000 bytes` and `0 bytes free`: the version that blocked the
   phone. The 52 MiB cut exists in `ci/build12.sh` today, but no build shows it
   applied yet.
2. `docs/INSTALL.md` and `docs/TESTING.md` announce 7 571 771 584 bytes and the
   SHA256 `48314c22…`, while the last recorded build gives 7 607 892 514 bytes
   and `dfdda660…`. A user cannot check what he downloads.
3. No zip is in the repository: the analysis covers the sources and a
   demonstration zip of the same size, not the file of the release.

So: **PASS on the script, REFUS on the published artefact as long as it is not
rebuilt and analysed again.**

## 7. Remaining risks

By order of importance. The fixes are in `ci/` and `assets/`, which this audit
does not modify.

**R1 — blocking, delivery.** The published zip is not the one of the fixed
script. Last build: `super.img` = 9 437 184 000, 0 byte free, zip 7 607 892 514,
SHA256 `dfdda660…`. Docs: 7 571 771 584, `48314c22…`. With 0 byte free, the size
check passes (the partition is exactly the size of the image) and the write goes
to the last block: that is the phone failure.
*Fix:* rebuild with `ci/build12.sh`, run
`bash tools/audit/audit-zip.sh --deep` on the produced zip, update the size and
the SHA256 in `INSTALL.md` and `TESTING.md`, and publish only after that.

**R2 — high, script.** `boot` and `dtbo` have no size check and no existence
check before the write (lines 51, 54). Two consequences: an oversized `boot`
image fails late, after `super` was replaced; and if `/dev/block/by-name/boot` is
missing, the write goes into a file in memory and the script can announce "Done"
without having written the partition.
*Fix:* extend `check-super.sh` to the three partitions (presence and size), and
call it before any write. The analyser already reports it
(`[WARN] check-super.sh checks super only`).

**R3 — medium, script.** The check compares the image (9 382 658 048) to the
partition, but the liblp geometry of the image declares 9 437 184 000 bytes
(`lpmake --device super:9437184000`). On a phone whose `super` would be between
the two, the check passes, the write passes, and the partition table points past
the end of the partition: the dynamic partitions do not mount.
*Fix:* require `REAL >= 9437184000` (or `= 9437184000`) in `check-super.sh`,
instead of `REAL >= EXPECTED`.

**R4 — medium, script.** No read-back after the write of `super`. A short write
that returns "success" leaves an incomplete image and the script shows "super
written".
*Fix:* after the write, read back 1 MiB at the start and 1 MiB at the end of
`super` and compare with the SHA256 stored in the zip.

**R5 — low, procedure.** The backup copy in `/sdcard` is in `/data`: a `Format
Data` after the flash erases it. The microSD and USB copies are conditional and
silent.
*Fix:* show at the end where the copies actually written are.

**R6 — low, build.** The 52 MiB cut assumes that `lpmake` put nothing in the last
48 MiB. That is true for the last build checked with `lpunpack`, and `--deep`
checks it again (tail of zeros ≥ 52 MiB).

**R7 — info.** The zip does not write `vbmeta`. If AVB verification is active,
the new `boot` is refused at boot. It is a repairable boot failure, not a
hardware block.

## See also

- Installation and rollback: [INSTALL.md](INSTALL.md)
- Tests on the phone: [TESTING.md](TESTING.md)
- Diagnosis of a failed boot: [BOOT-DIAG.md](BOOT-DIAG.md)
- Partition budget: [SOURCES.md](SOURCES.md)
