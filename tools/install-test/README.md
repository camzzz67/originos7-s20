# Test bench for `assets/install-logical.sh`

This bench runs the real logical installer without a phone. It builds a
simulated root directory, a fake `$ZIPFILE`, fake block devices and fake tools
around it. It checks the exit code of every case and, for refusals that occur
before the first write, checks that nothing was written.

## Run

```sh
sh tools/install-test/run.sh        # exits 0 when all cases pass
KEEP=1 sh tools/install-test/run.sh # keeps the working directory
CC=gcc sh tools/install-test/run.sh # selects the C compiler
```

Prerequisites: Linux, `sh` (dash), `cc`, `unzip`, `zip`, `sha256sum`, `dd`. No
root rights are required. The bench writes only to a temporary directory
(`mktemp -d`), unless `KEEP=1` is set.

Bench exit codes: `0` all cases pass, `1` at least one case fails, `2` the bench
cannot run (no compiler, blocked `LD_PRELOAD`).

## Test setup

- `fake-root.c` is compiled to `fake-root.so` and loaded with `LD_PRELOAD`. It
  redirects `/dev/block`, `/external_sd`, `/sdcard`, `/usb-otg` and the log
  `/tmp/install-logical.log` into a simulated root directory. It also makes
  files under `/dev/block/mapper/` and `/dev/block/by-name/` report as block
  devices (`stat` returns `S_IFBLK`), because real block nodes need root and the
  installer tests `[ -b ... ]`.
- The five "partitions" are regular files filled with `O`, so writes are
  visible. Sentinels cover `mapper/super`, `by-name/super`, `by-name/vbmeta`,
  `by-name/metadata` and `by-name/userdata`.
- `$ZIPFILE` is built in place: five `.img` files with recognizable content and
  a header, plus `images.sha256`.
- Three fake tools are placed first in `PATH`:
  - `dd` logs every write to a mapper, can fail a write (case 36) or corrupt a
    read-back (case 37), then calls the real `dd` for the rest;
  - `blockdev` returns the file size, or nothing at all (case 33);
  - `mkdir` creates one component at a time, because coreutils `mkdir -p` loses
    the simulated directory.
  `unzip`, `sha256sum`, `head` and `tee` remain the real tools.

The script is neither copied nor rewritten: `assets/install-logical.sh` runs
with the same absolute paths as on the phone.

## Cases covered

| Case | Expected | Setup | Additional checks |
|---|---|---|---|
| zip missing or unreadable | 40 | empty `ZIPFILE=`, then a nonexistent path | — |
| logical partition missing | 30 | `odm` removed from the mapper | no write, no `starting the writes` in the log, no `dd` to a mapper |
| partition size unreadable | 33 | `blockdev` silent for `product`, no `/sys` | same |
| image missing from zip | 34 | `product.img` removed from the zip | same |
| image larger than partition | 35 | `product` image of 200 KiB, partition of 64 KiB | same |
| digest missing | 41 | `images.sha256` without a `product.img` line | same |
| read-back digest differs | 37 | fake `dd` changes one byte in the `system` read-back | log shows `got` and `want` |
| `dd` fails | 36 | fake `dd` fails while writing `vendor` | log shows the failure and `dd` received the write |
| happy path | 0 | five images, five partitions, five digests | each partition holds its image byte for byte, `vendor` and `odm` tails are zero, sentinels are intact, log ends with the success line |
| static read | — | script with comments removed | no `lpmake`, no `by-name/` of a logical partition, `vbmeta`, `metadata` or `userdata`; `by-name/super`, `boot` and `dtbo` are allowed |

A refusal "before write" is proven in three ways: the fake devices keep their
SHA256, the log does not contain `starting the writes`, and the `dd` write log
is empty.

## Result on 2026-12-13

The bench reports **49 checks out of 49** and returns **0**. The happy path
writes and reads back the five partitions. The `vendor` and `odm` tails are
zero, and the `super`, `vbmeta`, `metadata` and `userdata` sentinels remain
intact.

### History: defect 38, found and fixed

The first bench version found a real defect. The happy path returned **38**:
the installer zeroed the `vendor` and `odm` tails with
`dd ... oflag=seek_bytes,notrunc`, but `notrunc` is a `conv=` flag, not an
`oflag`. Both tested `dd` versions refused:

- GNU coreutils 9.4: `invalid output flag: 'notrunc'`;
- BusyBox 1.35.0: `invalid argument 'notrunc' to 'oflag'`.

On a phone, all five partitions were written and read back, then the script
failed with code 38. `updater-script` stopped with `E1100` before writing `boot`
and `dtbo`. The abort message "nothing was written" did not apply to that case.

`main` fixed the flag in `0e313f2` (`oflag=seek_bytes conv=notrunc`). The bench
then passed 49 out of 49.

### Bench note: the `od` false negative

The first rerun after the fix gave a false failure: "the vendor or odm tail is
not zeroed". The cause was in the bench, not the installer. `od` compresses
repeated lines with `*`, so `od -An -tx1` returned `000…0*` and the check saw a
non-zero character. The bench now uses `od -v -An -tx1`. This false negative
does not change what the test checks.

## What the bench proves

- Refusals 30, 33, 34, 35 and 41 occur before the first write, and the log shows
  it.
- No write targets `super`, `vbmeta`, `metadata` or `userdata` in the played
  cases, including the happy path (sentinels intact).
- Writes go only to the five `/dev/block/mapper/<name>` paths.
- The read-back content matches the image and the digests in the zip.
- A failed `dd` and a different read-back digest are detected (36, 37).
- A missing zip or missing digest is refused (40, 41).

## What the bench does not prove

- **It does not run TWRP.** TWRP, `update-binary` and edify are not executed.
  The bench replays the script commands with its own tools.
- **`$ZIPFILE` from TWRP is not proven.** The bench sets the variable itself. If
  TWRP exports another name or none, the bench does not see it.
- **TWRP's `busybox` is not proven.** The bench uses `dash` and the machine's
  coreutils, not the TWRP shell or applets. BusyBox-specific behaviour (`dd`,
  `blockdev`, `readlink -f`, `awk` options) may differ.
- **Real block devices are not proven.** Partitions are regular files disguised
  by `LD_PRELOAD`. The kernel, `dm-verity`, SELinux permissions, I/O errors,
  real `fsync` and geometry are not exercised.
- **The real `super` table is not read.** The five partitions are invented, with
  sizes chosen by the bench.
- **Case 35 sizes are reduced.** The bench uses 200 KiB against 64 KiB, not the
  sizes of a 7.8 GB zip.
- **The release zip is not replayed here.** It is 7.8 GB; `check-release-zip.sh`
  reads it statically.
- **The setup can lie.** `fake-root.so` is a bench tool: a defect in the shim
  can hide a problem or create a false one.

## `super` read-back (code 46)

```sh
sh tools/install-test/super-readback.sh
```

This bench extracts the read-back block of `assets/install-logical.sh` and runs
it on files: image written at offset 0 (must pass), short write (must return
46), wrong byte (46), target of image size (0). It also shows the replaced
expression on a stream of short reads: `dd … count=` loses bytes, `head -c` does
not. It runs 10 checks and returns 0 when all pass.

## Verify the release zip

```sh
sh tools/install-test/check-release-zip.sh /path/to/OriginOS7-S20.zip
```

The check is static and runs nothing from the zip. It checks:

1. the five `.img` files;
2. `images.sha256` with exactly five lines and a 64-character SHA256 for each
   image;
3. `install-logical.sh` present, non-empty and starting with `#!/sbin/sh`;
4. the `updater-script` that extracts `install-logical.sh`, sets mode 0755 and
   runs it with `/sbin/sh`;
5. the sum of the five images below 9 437 184 000 bytes.

As of 2026-12-13, no complete zip is published on GitHub Releases. The existing
releases (`ci-report`, `content-report`, `base-v1.0.0`, `restore-v1.0.0`,
`framework-patch-v1`) do not contain the ROM zip. The Downloads section of
`README.md` gives no link yet and points to the publication work. This bench
downloads nothing.
