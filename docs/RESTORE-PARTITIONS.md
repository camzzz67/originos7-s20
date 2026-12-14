# Put the original `super` table back

This document describes the restore zip `OriginOS7-restore-super-x1s.zip`: what
it writes, what it does not repair, and how to build and check it.

## What existed before

The partition table machinery of the old ROM zip was a list of operations
(`dynamic_partitions_op_list`) then `map_partition()` to write each partition.
`ci/build12.sh` removed it: a failure in the middle left the table half written
and the phone in a loop. The ROM zip writes `super.img` in one go now, metadata
included.

The zip described here keeps that lesson: one write only, on one partition only,
with an image whose table is valid.

## What the zip writes

| Partition | Content |
|---|---|
| `super` | the table of the device: five partitions at their stock sizes, no data |

| Partition of the table | Bytes |
|---|---|
| `system` | 7 258 865 664 |
| `system_ext` | 357 175 296 |
| `product` | 391 098 368 |
| `vendor` | 1 072 431 104 |
| `odm` | 540 672 |
| total | 9 080 111 104 (device: 9 437 184 000) |

Each partition is a single `zero` extent: it reads zeros, and no byte of the
previous ROM is readable through that table. The partitions are unwritable, so an
installer that writes each image into its partition can use it afterwards.

Those five sizes are the ones of the `rom-v1` table, written in
`hw/partitions/device-layout.tsv`. **It is not the proven factory table**: no
factory image is in this repository. The only certain table is the one of the
phone, read by `lpdump --slot 0 /dev/block/by-name/super` before the flash.

Nothing else is written. The zip holds no `boot`, no `dtbo`, no `vbmeta`, no
`recovery`.

Why not `boot` and `dtbo`: the table holds no file, so the phone cannot boot
Android with this zip, even with a good `boot`. The ROM zip is the one that
writes `super`, then `boot`, then `dtbo`. The ArtisanROM images are not in this
repository, and [CREDITS.md](../CREDITS.md) says they are not redistributed here:
the zip does not embed them.

## What it does not repair

- The GPT table of the phone. If `boot`, `dtbo`, `vbmeta` or `super` is missing,
  Odin and the stock firmware of the SM-G980F are needed.
- The bootloader, the modem, EFS, the recovery: they are never touched.
- The system: the table holds no data. A ROM must be flashed.
- A `boot`, a `dtbo` or a `vendor` already overwritten: this zip does not put it
  back in its original state. The bytes past the first 64 MiB of `super` stay
  where they are; the table points at none of them.

## The published zip

| | |
|---|---|
| Link | https://gofile.io/d/kGb6kGYi |
| Size | 69 622 bytes |
| sha256 | `7ea78178791d2817442d6e79d2ec9746275451086cb420b4e860a12f1ea4d03d` |
| md5 returned by GoFile | `96c15872f24461fba496eb9ef6a4b465` |

## Build

```
bash tools/restore/build-restore-zip.sh
```

The zip goes to `out/OriginOS7-restore-super-x1s.zip`. The file timestamps are
set before `zip -X -9`, so two builds of the same files give the same file.

The `super` image is written by `tools/restore/make-stock-super.py`, field by
field, from `metadata_format.h` of liblp: geometry, two slots, groups `default`
and `main`, block device `super`, five partitions, one `zero` extent each. The
build script then reads the image back with `tools/super/lp-read.py` and compares
the five sizes; it stops if one size differs.

## Check

```
bash tools/audit/audit-zip.sh --deep out/OriginOS7-restore-super-x1s.zip
bash tools/preflight/preflight.py out/OriginOS7-restore-super-x1s.zip
bash tools/release/verify-zip.sh out/OriginOS7-restore-super-x1s.zip \
  --announced-size 69622 --announced-sha256 7ea78178…
sh tools/restore/selftest.sh
```

`audit-zip.sh` knows two kinds of zip: edify (the ROM zip) and shell
(`update-binary` in `/sbin/sh`, like `hw/magisk/zip`). The rules are the same:
`super`, `boot` and `dtbo` can be written only, every write must check its
result, the size check runs before the first write, the model is checked, and a
read-back follows the write.

`preflight.py` reads the table: it accepts `zero` extents (`Z06`), does not
compare the end of such a partition with the size of the image (`Z07`), and asks
for `boot.img` and `dtbo.img` only when the installer writes them (`Z02`, `Z11`).

`selftest.sh` builds the zip, then runs its installer on a fake `/dev/block`:
wrong model, missing `super.img`, damaged `super.img`, then a successful
installation with `boot` and `dtbo` intact.

## Install

In TWRP: `Install`, choose the zip, swipe to confirm. The installer:

1. checks the model (`SM-G980F` / `SM-G981B`, device `x1s`);
2. checks that `super.img` is present and that its SHA256 is the announced one;
3. reads the real size of `super` and stops when it is too small;
4. backs up `boot` and `dtbo` into `/sdcard/OriginOS7-backup/`;
5. writes `super.img` to `/dev/block/by-name/super`;
6. reads the partition back and compares the SHA256.

A failure at one step stops everything: nothing after it is written.

From the computer, with `recover-pc`:

```
cd tools/pc-test
sh recover-pc.sh --restore-zip ~/OriginOS7-restore-super-x1s.zip --sha256 <hex>
```

Then flash the ROM zip.

## After

The table is the one of the device again, without a system: the phone stays in
TWRP. Flash `OriginOS7-S20.zip`, then `Reboot > System`.
