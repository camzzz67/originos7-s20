# Restore the original `super` table

This page describes `OriginOS7-restore-super-x1s.zip`: what it writes, what it
does not repair, and how to build and check it.

## Background

The old ROM zip used `dynamic_partitions_op_list` and `map_partition()` to write
each partition. `ci/build12.sh` removed that route because a failure midway left
the table half written and the phone in a loop. The current ROM zip writes
`super.img` in one pass, metadata included.

The restore zip follows the same rule: one write, one partition, and an image
with a valid table.

## What the zip writes

| Partition | Content |
|---|---|
| `super` | the device table: five partitions at stock sizes, no data |

| Partition in the table | Bytes |
|---|---|
| `system` | 7 258 865 664 |
| `system_ext` | 357 175 296 |
| `product` | 391 098 368 |
| `vendor` | 1 072 431 104 |
| `odm` | 540 672 |
| total | 9 080 111 104 (device: 9 437 184 000) |

Each partition is one `zero` extent. It reads as zeros; no byte of the previous
ROM is readable through the table. The partitions are unwritable, so an installer
that writes each image into its partition can use the table afterwards.

These five sizes are the `rom-v1` table in
`hw/partitions/device-layout.tsv`. They are not a proven factory table: no
factory image is in this repository. The only certain table is the one read on
the phone with `lpdump --slot 0 /dev/block/by-name/super` before the flash.

The zip writes nothing else. It contains no `boot`, `dtbo`, `vbmeta` or
`recovery`.

`boot` and `dtbo` are absent because the table holds no file and the phone cannot
boot Android from this zip even with a good `boot`. The ROM zip writes `super`,
then `boot`, then `dtbo`. The ArtisanROM images are not in this repository;
[CREDITS.md](../CREDITS.md) states they are not redistributed here, so the zip
does not embed them.

## What it does not repair

- The GPT table. If `boot`, `dtbo`, `vbmeta` or `super` is missing, use Odin and
  stock firmware for the SM-G980F.
- Bootloader, modem, EFS or recovery. The zip does not write them.
- The system. The table holds no data; a ROM must be flashed.
- An overwritten `boot`, `dtbo` or `vendor`. The bytes past the first 64 MiB of
  `super` remain, but the table points to none of them.

## Published zip

| Item | Value |
|---|---|
| Link | https://gofile.io/d/kGb6kGYi |
| Size | 69 622 bytes |
| SHA256 | `7ea78178791d2817442d6e79d2ec9746275451086cb420b4e860a12f1ea4d03d` |
| MD5 returned by GoFile | `96c15872f24461fba496eb9ef6a4b465` |

## Build

```sh
bash tools/restore/build-restore-zip.sh
```

The zip is written to `out/OriginOS7-restore-super-x1s.zip`. File timestamps are
set before `zip -X -9`, so two builds from the same files produce identical
files.

`tools/restore/make-stock-super.py` writes the `super` image field by field from
liblp `metadata_format.h`: geometry, two slots, groups `default` and `main`,
block device `super`, five partitions and one `zero` extent each. The build reads
the image back with `tools/super/lp-read.py` and compares the five sizes; it
stops on a difference.

## Check

```sh
bash tools/audit/audit-zip.sh --deep out/OriginOS7-restore-super-x1s.zip
bash tools/preflight/preflight.py out/OriginOS7-restore-super-x1s.zip
bash tools/release/verify-zip.sh out/OriginOS7-restore-super-x1s.zip \
  --announced-size 69622 --announced-sha256 7ea78178…
sh tools/restore/selftest.sh
```

`audit-zip.sh` handles edify zips (the ROM zip) and shell zips (`update-binary`
in `/sbin/sh`, as in `hw/magisk/zip`). The rules are the same: only `super`,
`boot` and `dtbo` may be written; every write checks its result; size and model
are checked before the first write; and a read-back follows the write.

`preflight.py` accepts `zero` extents (`Z06`), does not compare the end of such a
partition with the image size (`Z07`), and requires `boot.img` and `dtbo.img`
only when the installer writes them (`Z02`, `Z11`).

`selftest.sh` builds the zip and runs its installer on a fake `/dev/block`:
wrong model, missing `super.img`, damaged `super.img`, then a successful
installation with `boot` and `dtbo` intact.

## Install

In TWRP: `Install`, choose the zip, swipe to confirm. The installer:

1. checks model (`SM-G980F` / `SM-G981B`, device `x1s`);
2. checks that `super.img` exists and has the announced SHA256;
3. reads the real size of `super` and stops if it is too small;
4. backs up `boot` and `dtbo` into `/sdcard/OriginOS7-backup/`;
5. writes `super.img` to `/dev/block/by-name/super`;
6. reads the partition back and compares the SHA256.

A failure at any step stops; later steps do not run.

From a PC with `recover-pc`:

```sh
cd tools/pc-test
sh recover-pc.sh --restore-zip ~/OriginOS7-restore-super-x1s.zip --sha256 <hex>
```

Then flash the ROM zip.

## After

The table is valid and empty. The phone stays in TWRP. Flash
`OriginOS7-S20.zip`, then choose `Reboot` > `System`.
