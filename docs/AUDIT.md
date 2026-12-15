# Installer audit: what the zip writes

This audit records what the zip writes, at which offset and with which size. It records whether each write is bounded and checked, and what remains when a write fails in the middle. It ends with the verdict and the remaining risks.

All checks are reproducible without a phone. The partition sizes come from the repository: `ci/build12.sh` (`BUDGET=9437184000`), `reports/last-run.md` and `docs/BOOT-DIAG.md` (boot 61 865 984 bytes, dtbo 8 MiB). No measurement was made on a device. The 44 994 560-byte `boot.img` with SHA256 `3521f615…3652` belongs to the release v2 zip; v3 carries the pinned 44 994 560-byte `boot.img` (`docs/STATE.md`, `docs/RELEASE-V3.md`).

Files concerned: `assets/updater-script`, `assets/check-super.sh`, `ci/build12.sh`. Tools: `tools/audit/`.

## 1. Summary

The zip writes three partitions at offset 0: `super`, `boot` and `dtbo`. It writes nothing else. Every write is followed by a result check, and a failure stops the installation.

| Write | Offset | Size | Bounded | Checked |
|---|---|---|---|---|
| `super.img` → `/dev/block/by-name/super` | 0 | 9 382 658 048 | Size read first; refused when the partition is too small | Exit code |
| `boot.img` → `/dev/block/by-name/boot` | 0 | 44 994 560 | By the partition only | Exit code |
| `dtbo.img` → `/dev/block/by-name/dtbo` | 0 | 8 388 608 | By the partition only | Exit code |

The earlier defect, `update_dynamic_partitions` without a check followed by an overrunning partition write, is no longer in the script. `check-super.sh` runs before the first write.

A failure in the middle leaves a phone that does not boot the system. The bootloader remains intact, TWRP works, and Odin still repairs the phone. The worst case is a boot loop, not a dead phone.

## 2. Script actions, line by line

Line numbers refer to `assets/updater-script`. The `ui_print` calls (lines 3 to 17, 20, 24, 40, 41, 45, 46, 48, 50, 53, 56, 57) only print to the screen and are omitted.

| Line | Action | Target | Offset | Size | Failure in the middle |
|---|---|---|---|---|---|
| 1 | `getprop ro.boot.em.model` | None | — | — | `abort("E3004")`; nothing is written |
| 2 | `getprop ro.product.device` / `ro.build.product` | None | — | — | `abort("E3004")`; nothing is written |
| 21 | `mkdir -p /sdcard/OriginOS7-backup` | File system | — | — | No effect on partitions |
| 22 | `dd` boot → `/sdcard/.../boot.img` | Reads `boot` | 0 (read) | 44 994 560 | `assert`: `abort("E5001")`; nothing is written |
| 23 | `dd` dtbo → `/sdcard/.../dtbo.img` | Reads `dtbo` | 0 (read) | 8 388 608 | `assert`: `abort("E5002")`; nothing is written |
| 26-31 | Same copy to `/external_sd` | Files | — | — | Ignored; the microSD copy is missing |
| 33-38 | Same copy to `/usb-otg` | Files | — | — | Ignored; the USB copy is missing |
| 42-44 | `/sbin/sh check-super.sh` | Reads the size of `super` | — | — | Code ≠ 0: `abort("E1002")`; nothing is written |
| 47 | `package_extract_file("super.img", …)` | `/dev/block/by-name/super` | 0 | 9 382 658 048 | `assert`: `abort("E1001")`; `boot` and `dtbo` are not written |
| 51 | `package_extract_file("boot.img", …)` | `/dev/block/by-name/boot` | 0 | 44 994 560 | `\|\| abort("E1001")`; `dtbo` is not written |
| 54 | `package_extract_file("dtbo.img", …)` | `/dev/block/by-name/dtbo` | 0 | 8 388 608 | `\|\| abort("E1001")`; the installation stops |

Total written to the partitions: 9 458 155 520 bytes.

### Line 42: size check before the first write

The installer extracts `check-super.sh` from the zip and runs it with `/sbin/sh`. The script reads the real size of `/dev/block/by-name/super` with `blockdev --getsize64`, then `/sys/class/block/<name>/size`, then `stat`. It compares that size with the value written by the build (`EXPECTED=9382658048`) and exits with one of these codes:

- 0: the image fits.
- 10: the partition is smaller than the image.
- 11: there is no `super` partition.
- 12: the size cannot be read.

Every non-zero code stops the installation before any partition write. A missing partition is refused and is never replaced by a random file.

### Line 47: write of `super`

`package_extract_file` opens the destination for writing and writes the whole file from offset 0. Three facts define the limits of this write.

1. **The device provides the bound.** A write that passes the end of a partition fails with `ENOSPC`; the kernel does not carry it into the next partition. An overrun cannot damage `boot` or `dtbo`. The earlier danger came from the split into dynamic partitions: hand-computed offsets, a half-written table and overlapping writes.
2. **The image is smaller than the partition.** 9 382 658 048 bytes are written into 9 437 184 000 bytes, leaving 54 525 952 bytes (52 MiB) free. `lpmake` receives `--device super:9437184000`, and the group is cut at 9 382 658 048.
3. **A failure in the middle leaves an incomplete image.** The liblp geometry occupies offsets 4096 to 135 168 and is written first. A stop after it leaves a valid partition table that describes incomplete data. The system does not boot. `boot` and `dtbo` are not yet touched, so the backup from line 22 is enough to recover.

### Lines 51 and 54: `boot` and `dtbo`

These are raw writes of 44 994 560 and 8 388 608 bytes at offset 0. `boot.img` is exactly the size of the partition; ArtisanROM ships the full image. There is **no size check and no existence check** before these two writes (risk R2).

### Internal offsets of `super.img`

| Area | Offset in the image | Size |
|---|---|---|
| liblp geometry | 4 096 | 4 magic bytes (`0x616c4467`, "gDla"), then the structure |
| Metadata, slot 1 | 4 096 + 65 536 × 0 | 65 536 |
| Metadata, slot 2 | 4 096 + 65 536 × 1 | 65 536 |
| First logical partition | At most 1 MiB, aligned | See below |

With the default 1 MiB alignment, the five logical partitions end at most at 9 083 813 888 bytes: 8 662 MiB rounded, plus 1 MiB of start. About 285 MiB of padding remain before the cut, then 52 MiB remain free on the partition. The cut part carries no data; `--deep` verifies a tail of zeros at least as large as 52 MiB.

## 3. What the zip does not touch

- `bootloader` (xbl, abl, tz, hyp, keymaster, …): never opened.
- `recovery`: never opened; TWRP remains in place after a failure.
- `vbmeta` and `vbmeta_system`: never opened.
- `modem`, `modemst1/2`, `fsg`, `efs`, `persist`, `sec_efs`: never opened.
- `userdata`: never opened. `Format Data` is a user action in TWRP, not the zip.
- `metadata`, `misc`, `param`, `dqmdbg`: never opened.

The script contains no `erase`, `format`, `mount`, `update_dynamic_partitions`, `block_image_update` or `map_partition`. The analyser refuses a zip that contains any of them.

## 4. Tools and proofs

### `tools/audit/audit-zip.sh`

This tool reads the zip without a phone and without full decompression. It checks:

- the size of each file against the S20 partitions (`super` 9 437 184 000, `boot` 61 865 984, `dtbo` 8 388 608);
- a refusal when a file passes its partition: "the write goes past the end";
- a refusal when `super.img` is sparse or has no liblp geometry at offset 4096;
- `updater-script` line by line: every write destination must be `/dev/block/by-name/super`, `/boot` or `/dtbo`, otherwise the tool refuses; every write must check its result; the size check must run before the first write;
- `check-super.sh`: the `EXPECTED` value must equal the real size of `super.img`;
- `images.sha256` and `FLASH-INFO.txt`: both must give the same size as the zip;
- `--deep`: reads the image once and returns its SHA256 and the size of its zero tail.

Exit code: 0 PASS, 1 REFUS, 2 wrong call.

### `tools/audit/simulate-write.sh`

This tool creates the three partitions as **sparse files** (9 437 184 000 bytes apparent, 2 MiB on disk) and puts a 1 MiB witness file behind each partition. It replays the write order read from the script. The model refuses any write past the end of a partition, like the kernel, and writes what fits before failing.

Nine scenarios:

| Scenario | Expected | Result |
|---|---|---|
| Nominal (image = partition − 52 MiB) | Everything is written | Ok |
| Exact-fit (image = partition) | Everything is written, 0 byte free | Ok |
| Overflow-super / -boot / -dtbo (+1 MiB) | Refusal at the last byte | Refused; witnesses intact |
| Mid-super / -boot / -dtbo (error at 50 %) | Stop; nothing after the error | Refused; witnesses intact |
| Old bug (write of 512 MiB at 128 MiB from the end) | Refusal | Refused; witnesses intact |

Measured result:

```
VERDICT: PASS - 9 scenarios, every write stayed inside its partition
super: apparent 9437184000 bytes, on disk 2048 KiB
```

### `tools/audit/selftest.sh`

This script builds two small zips for the device `TEST`: one safe zip and one zip that calls `update_dynamic_partitions` and writes `vbmeta`. It checks that the safe zip passes, the unsafe zip is refused, an oversized image is refused, and the simulation passes.

```
SELFTEST: PASS - the audit accepts a safe zip and refuses an unsafe one
```

### Example: zip sized for the S20

This demonstration zip uses the real `assets/updater-script` and `assets/check-super.sh` (with `EXPECTED` replaced as `build12.sh` does), a sparse `super.img` of 9 382 658 048 bytes, and the boot and dtbo sizes above. It is not the release zip.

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

The 34 checks pass with one warning: risk R2.

## 5. Guarantees of the zip

The shared write guarantees are in [`INSTALL.md`](INSTALL.md#what-the-zip-writes-and-what-it-leaves-alone). The audit adds these failure rules:

- During the `super` write, `boot` and `dtbo` remain untouched; run the zip again in TWRP.
- During `boot` or `dtbo`, the system is written but does not boot; restore the backup with `Install Image` or run the zip again.
- In every case, TWRP works and the stock firmware installs with Odin. The worst case is a boot loop, not a dead phone.
- The zip does not erase a partition, format, or write to a partition other than `super`, `boot` or `dtbo`.
- The installer backs up `boot` and `dtbo` into `/sdcard/OriginOS7-backup/`, and also to the SD card or USB key when one is connected. If the backup fails, the flash stops without writing anything.
- Before writing `super`, the zip reads the real partition size. If the image does not fit, it stops with `E1002` and writes nothing.

## 6. Verdict on the current zip

**The script is safe. The published file is not yet.**

The script (`assets/updater-script` + `assets/check-super.sh`) passes the audit: three bounded writes, each checked, a size check before the first write, a backup before any write, and no access to the bootloader. The simulation keeps every write inside its partition, including with an injected error in the middle or an oversized image.

Three repository facts prevent a safe verdict on the distributed zip:

1. `reports/last-run.md` shows the last build with `super.img: 9437184000 bytes` and `0 bytes free`: the version that blocked the phone. `ci/build12.sh` now contains the 52 MiB cut, but no build shows it applied yet.
2. `docs/INSTALL.md` and `docs/TESTING.md` announce 7 571 771 584 bytes and SHA256 `48314c22…`, while the last recorded build gives 7 607 892 514 bytes and `dfdda660…`. A user cannot check the download.
3. No zip is in the repository. The analysis covers the sources and a demonstration zip of the same size, not the release file.

Verdict: **PASS on the script; REFUS on the published artefact until it is rebuilt and analysed again.**

## 7. Remaining risks

Risks are ordered by importance. The fixes belong to `ci/` and `assets/`, outside this audit.

**R1 — blocking, delivery.** The published zip does not match the fixed script. Last build: `super.img` = 9 437 184 000 bytes, 0 byte free, zip 7 607 892 514 bytes, SHA256 `dfdda660…`. Docs: 7 571 771 584 bytes, `48314c22…`. With 0 byte free, the size check passes because the partition equals the image, and the write reaches the last block; this is the phone failure.
*Fix:* rebuild with `ci/build12.sh`, run `bash tools/audit/audit-zip.sh --deep` on the produced zip, update the size and SHA256 in `INSTALL.md` and `TESTING.md`, and publish only after that.

**R2 — high, script.** `boot` and `dtbo` have no size check and no existence check before the write (lines 51, 54). An oversized `boot` image fails late, after `super` was replaced. If `/dev/block/by-name/boot` is missing, the write goes into a file in memory and the script can announce "Done" without writing the partition.
*Fix:* extend `check-super.sh` to check presence and size for all three partitions, and call it before any write. The analyser already reports `[WARN] check-super.sh checks super only`.

**R3 — medium, script.** The check compares the image (9 382 658 048 bytes) with the partition, but the liblp geometry of the image declares 9 437 184 000 bytes (`lpmake --device super:9437184000`). On a phone whose `super` is between those values, the check and the write pass, and the partition table points past the end of the partition; the dynamic partitions do not mount.
*Fix:* require `REAL >= 9437184000` (or `= 9437184000`) in `check-super.sh` instead of `REAL >= EXPECTED`.

**R4 — medium, script.** There is no read-back after the `super` write. A short write that returns "success" leaves an incomplete image and the script prints "super written".
*Fix:* after the write, read back 1 MiB at the start and 1 MiB at the end of `super` and compare with the SHA256 stored in the zip.

**R5 — low, procedure.** The `/sdcard` backup copy is in `/data`; `Format Data` after the flash erases it. The microSD and USB copies are conditional and silent.
*Fix:* show at the end where copies were actually written.

**R6 — low, build.** The 52 MiB cut assumes `lpmake` put nothing in the last 48 MiB. That holds for the last build checked with `lpunpack`, and `--deep` checks it again (zero tail ≥ 52 MiB).

**R7 — info.** The zip does not write `vbmeta`. If AVB verification is active, the new `boot` is refused at boot. This is a repairable boot failure, not a hardware block.

## See also

- Installation and rollback: [INSTALL.md](INSTALL.md)
- Tests on the phone: [TESTING.md](TESTING.md)
- Diagnosis of a failed boot: [BOOT-DIAG.md](BOOT-DIAG.md)
- Partition budget: [SOURCES.md](SOURCES.md)
