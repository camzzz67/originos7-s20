# Restore the ArtisanROM base from TWRP

This page describes the available ArtisanROM base files for the S20 and the order
to restore them when a flash fails. The base zip is `OriginOS7-base-x1s.zip`,
built by [`hw/base/`](../hw/base/README.md).

All four images are checked by hash. The deep audit refuses the zip for one
entry: `boot.img`, padded to 67 108 864 bytes, exceeds the 61 865 984-byte `boot`
partition. This page describes the ArtisanROM base, not phone behaviour.

## 1. Available files

The ROM zip of release `v0.1.0-pre` was read by HTTP range requests in four parts
(7 607 841 539 bytes). Each extracted image was compared with the
`images.sha256` inside the zip.

The repository contains no binary. `.gitignore` refuses `*.img`, `*.zip` and
`*.tar`: there is no `boot.img`, `dtbo.img`, `vendor.img` or `odm.img`.

GitHub releases:

| Release | File | Size | Role |
|---|---|---|---|
| `base-v1.0.0` | `OriginOS7-base-x1s.zip` | 938 658 370 bytes | base zip with `boot`, `dtbo`, `vendor`, `odm` |
| `restore-v1.0.0` | `OriginOS7-restore-super-x1s.zip` | 69 622 bytes | empty `super` table |

Images in the `v0.1.0-pre` ROM zip:

| File | Size | SHA256 | State |
|---|---|---|---|
| `boot.img` | 67 108 864 | `df86ef85803f3baabf005d69143351b1aa046e8086b79748a0165b06f7f7f243` | file in the zip, extracted and checked |
| `dtbo.img` | 8 388 608 | `fe86294dc505eacafa5d5a8d372f7c68853c965ab91a48896e7da2b4f3ac4699` | file in the zip, extracted and checked |
| `vendor.img` | 1 072 431 104 | `1c08aef3b437d3b0356b958285d6960f85aa331015ad7a425d754dea48c321a2` | not a file: logical partition in `super.img` |
| `odm.img` | 540 672 | `3036ebe2d5265e24296e4b05bdcd043ae3372d85490efe3be1755d3263c8fdad` | not a file: logical partition in `super.img` |

`super.img` (9 382 658 048 bytes) holds five liblp partitions. Its metadata table
is the table of release `rom-v1`, not the table built now: `ci/make-super.sh`
computes sizes from the images, rounds to 1 MiB, and the installer replaces
`super` in one pass. The sizes below remain the reference of the original table;
`ci/images-fit.sh` shows them for information. See [IMAGES.md](IMAGES.md) §8 and
`hw/partitions/device-layout.tsv`.

| Partition | Size | Linear extent start (bytes) |
|---|---|---|
| `system` | 7 258 865 664 | 1 048 576 |
| `system_ext` | 357 175 296 | 7 260 340 224 |
| `product` | 391 098 368 | 7 617 904 640 |
| `vendor` | 1 072 431 104 | 8 009 023 488 |
| `odm` | 540 672 | 9 081 716 736 |

`extract-base.py` reads those extents and writes `vendor.img` and `odm.img`
without storing the 9.4 GB `super.img` on disk. Both hashes match `images.sha256`
in the ROM zip.

Source archives not stored here:

| File | Size | SHA256 | Where |
|---|---|---|---|
| `ArtisanROM_OFFICIAL_4.0.2_20261017_x1s-sign.zip` | 6 686 271 094 | `2acf62dcc3fcc32dc01186d455015b24c3af9ffb4a085696abbd841447e1d0c4` | pixeldrain `rdFK8ZWq`, source of the images |
| `ArtisanROM_SM-G980F_SM-G981B_20260202.tar` | 69 021 696 | `654cfcb2e6ef72cfe2a1f0af6f9728711ccc61a4ec4a630173588a5f5741794d` | pixeldrain `J9kMZ5zY`, Odin pack |

`hw/base/from-artisan.sh` rebuilds the four images from the ArtisanROM zip and
checks them against `hw/base/base-images.sha256`. The Odin pack holds only
`recovery.img` and `vbmeta.img`.

Missing pieces:

- The images are not repository files. They are in the `base-v1.0.0` base zip,
  and in the ROM zip as `boot`, `dtbo` and `super.img` extents (`vendor`, `odm`).
- All four images (`boot`, `dtbo`, `vendor`, `odm`) are available and checked.
- `vbmeta` and recovery are not in the base. They come from the Odin pack, which
  needs a PC. A broken recovery cannot be repaired from TWRP.
- The GPT table is not repaired here. A missing partition needs Odin and stock
  firmware of the exact model.

## 2. The base zip

| Item | Value |
|---|---|
| File | `OriginOS7-base-x1s.zip` |
| Size | 938 658 370 bytes |
| SHA256 | `6e8dd54c7eb9ad2e8906f0b5829e42f892f9a88b6303f0485e917f305b249f22` |
| Writes | `boot`, `dtbo`, `vendor`, `odm` |
| Protected | `super`, GPT table, bootloader, recovery, `vbmeta`, modem, EFS |
| Audit | `VERDICT: REFUS`, 1 blocking problem: `boot.img` (67 108 864 B) exceeds the `boot` partition (61 865 984 B); 38 checks passed |

The `base-v1.0.0` asset was republished on 2026-12-14. It is rebuilt by
`hw/base/build-base-zip.sh` from ArtisanROM Aether 4.0.2 (`docs/SOURCES.md` §4).
The four images are byte for byte the files in `hw/base/base-images.sha256`. The
first zip of that release (938 658 219 bytes, SHA256 `64328c19…0383f4`) is
unreachable because the former repository returns 404. The new container is 151
bytes larger, so its SHA256 differs, but the images are identical. Its `boot.img`
is the ArtisanROM image padded to 67 108 864 bytes: `check-base.sh` stops with
code 10 before writing, and the deep audit refuses it. The image that fits is the
44 994 560-byte `boot.img` of the `kernel-boot` release.

Checks before the first write: model (`SM-G980F` / `SM-G981B`, device `x1s`),
presence of all four images, size and SHA256 of each image, presence and size of
each target partition, and backup of `boot` and `dtbo` into
`/sdcard/OriginOS7-backup/`. After each write, the partition is read back and
compared with its SHA256. A failure stops before the next step.

`vendor` and `odm` are dynamic and live in `super`. The zip writes to
`/dev/block/mapper/vendor` and `/dev/block/mapper/odm` when the table is mounted,
otherwise to `/dev/block/by-name/vendor` and `/dev/block/by-name/odm`. With no
table, it stops with `E1002` and writes nothing.

## 3. Restore order after a failed flash

Flash three zips separately in TWRP, in this order:

| Order | Zip | Restores | Source |
|---|---|---|---|
| 1 | `OriginOS7-base-x1s.zip` | `boot`, `dtbo`, `vendor`, `odm` | release `base-v1.0.0` |
| 2 | `OriginOS7-restore-super-x1s.zip` | valid, empty `super` table | release `restore-v1.0.0` |
| 3 | `OriginOS7-S20.zip` | `super` (table and five partitions), `boot`, `dtbo` | release `v0.1.0-pre` |

Why this order:

1. The base first. `boot` and `dtbo` are physical partitions and the zip writes
   them directly. Writing `vendor` and `odm` separately is possible only when the
   `super` table is valid. Otherwise the zip stops before writing.
2. The table next. The restore zip replaces the `super` table with a valid empty
   table and writes only `super`. No system remains: `vendor` and `odm` are no
   longer mounted, which is expected.
3. The ROM last. The ROM zip writes `super` in one pass with a complete table
   (`system`, `system_ext`, `product`, `vendor`, `odm`), then writes `boot` and
   `dtbo`. It writes `vendor` and `odm` again with the same values.

After step 2, the base zip can no longer write `vendor` and `odm` because the
table is empty. If only `boot` or `dtbo` is damaged, step 1 is enough.

When to skip a step:

| Symptom | Steps |
|---|---|
| Loop after the logo, TWRP works, the `super` table lists partitions | 1, then 3 |
| Damaged `super` table, dynamic partitions absent, TWRP works | 2, then 3 |
| Black screen, TWRP lists no partition | Odin and stock firmware: the GPT table is damaged |
| Living system, only `boot` to restore (Magisk, wrong kernel) | 1 |

## 4. Commands

Check the download:

```sh
sha256sum OriginOS7-base-x1s.zip
```

Expected value:
`6e8dd54c7eb9ad2e8906f0b5829e42f892f9a88b6303f0485e917f305b249f22`.

Install in TWRP:

1. Copy `OriginOS7-base-x1s.zip` to the microSD card or USB key.
2. `Install` > select the zip > swipe to confirm.
3. Read the screen:
   `done: boot, dtbo, vendor and odm are the ArtisanROM 4.0.2 files.`
4. Continue with step 2 or 3 when needed. Do not boot the system after step 1
   alone: this zip does not restore the system.

From a PC with `adb` and TWRP:

```sh
adb push OriginOS7-base-x1s.zip /sdcard/
adb shell twrp install /sdcard/OriginOS7-base-x1s.zip
```

Rebuild and check:

```sh
bash hw/base/build-base-zip.sh
bash tools/audit/audit-zip.sh --deep out/OriginOS7-base-x1s.zip
sh hw/base/selftest.sh out/OriginOS7-base-x1s.zip
```

`build-base-zip.sh` reads images in `work/base/`. If they are missing, it extracts
them from the `v0.1.0-pre` ROM zip with `extract-base.py`. The deep audit must
pass on `dtbo.img`, `vendor.img` and `odm.img`; it refuses `boot.img` by size
only. The self-test replays the installer on a fake `/dev/block`: wrong model,
missing image, damaged image, missing partition, then a complete installation.

## 5. Limits

- This setup does not repair the GPT table or replace Odin when a physical
  partition is missing.
- It does not write the bootloader, modem, EFS or `vbmeta`. A phone that cannot
  enter download mode is not repaired here.
- It does not restore recovery. The Odin pack holds recovery and needs a PC.
- It does not predict what the phone does after a flash.
