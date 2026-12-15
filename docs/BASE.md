# Put the ArtisanROM base back, from TWRP

This document says what really exists for the ArtisanROM base of the S20, what is
missing, and in which order to put things back when a flash went wrong. The zip
concerned is `OriginOS7-base-x1s.zip`, built by
[`hw/base/`](../hw/base/README.md).

The four images are checked by hash. The deep audit refuses the zip on one
entry only, `boot.img`, whose padded 67 108 864 bytes do not fit the 61 865 984
byte `boot` partition (section 2). This document describes the state of the
ArtisanROM base, not a phone.

## 1. Finding: what is available

Everything below was measured, not supposed. The ROM zip of release `v0.1.0-pre`
was read by HTTP range (4 parts, 7 607 841 539 bytes); each image was extracted
and its SHA256 compared with the `images.sha256` of the zip itself.

### In the repository

No binary. `.gitignore` refuses `*.img`, `*.zip` and `*.tar`. There is no
`boot.img`, no `dtbo.img`, no `vendor.img`, no `odm.img`.

### In the GitHub releases

| Release | File | Size | Role |
|---|---|---|---|
| `base-v1.0.0` | `OriginOS7-base-x1s.zip` | 938 658 370 bytes | the base zip: `boot`, `dtbo`, `vendor`, `odm` (section 2) |
| `restore-v1.0.0` | `OriginOS7-restore-super-x1s.zip` | 69 622 bytes | the empty `super` table |

### In the ROM zip (release `v0.1.0-pre`)

| File | Size | SHA256 | State |
|---|---|---|---|
| `boot.img` | 67 108 864 | `df86ef85803f3baabf005d69143351b1aa046e8086b79748a0165b06f7f7f243` | file of the zip, extracted and checked |
| `dtbo.img` | 8 388 608 | `fe86294dc505eacafa5d5a8d372f7c68853c965ab91a48896e7da2b4f3ac4699` | file of the zip, extracted and checked |
| `vendor.img` | 1 072 431 104 | `1c08aef3b437d3b0356b958285d6960f85aa331015ad7a425d754dea48c321a2` | **not a file**: logical partition in `super.img` |
| `odm.img` | 540 672 | `3036ebe2d5265e24296e4b05bdcd043ae3372d85490efe3be1755d3263c8fdad` | **not a file**: logical partition in `super.img` |

`super.img` (9 382 658 048 bytes) holds five liblp partitions. The table was read
in its metadata. **It is the table of release `rom-v1`**, not the one the build
writes: `ci/make-super.sh` writes its own table, with sizes taken on the images
and rounded to 1 MiB, and the installer replaces `super` in one pass. The sizes
below stay the reference of the original table, and `ci/images-fit.sh` shows them
for information. See [IMAGES.md](IMAGES.md) §8 and
`hw/partitions/device-layout.tsv`:

| Partition | Size | Linear extent (start byte) |
|---|---|---|
| `system` | 7 258 865 664 | 1 048 576 |
| `system_ext` | 357 175 296 | 7 260 340 224 |
| `product` | 391 098 368 | 7 617 904 640 |
| `vendor` | 1 072 431 104 | 8 009 023 488 |
| `odm` | 540 672 | 9 081 716 736 |

`extract-base.py` reads those extents and writes `vendor.img` and `odm.img`
without storing `super.img` (9.4 GB) on the disk. The two hashes obtained are
identical to the ones the ROM zip announces in `images.sha256`: the copy is the
right one.

### In the archives not downloaded here

| File | Size | SHA256 | Where |
|---|---|---|---|
| `ArtisanROM_OFFICIAL_4.0.2_20261017_x1s-sign.zip` | 6 686 271 094 | `2acf62dcc3fcc32dc01186d455015b24c3af9ffb4a085696abbd841447e1d0c4` | pixeldrain `rdFK8ZWq`, source of the images |
| `ArtisanROM_SM-G980F_SM-G981B_20260202.tar` | 69 021 696 | `654cfcb2e6ef72cfe2a1f0af6f9728711ccc61a4ec4a630173588a5f5741794d` | pixeldrain `J9kMZ5zY`, Odin pack |

The ArtisanROM zip is the source of the four images: `hw/base/from-artisan.sh`
rebuilds them from it and checks them against `hw/base/base-images.sha256`. The
Odin pack holds `recovery.img` and `vbmeta.img` only.

### What is missing

- The images are not files of the repository. The base zip of the `base-v1.0.0`
  release carries them as files, and they also sit in the ROM zip (`boot`,
  `dtbo`) and in its `super.img` (`vendor`, `odm`).
- Nothing is missing for `boot`, `dtbo`, `vendor` and `odm`: the four are
  obtained and checked.
- `vbmeta` and the recovery are not in the base. They come from the Odin pack,
  which needs a PC. A broken recovery therefore cannot be repaired from TWRP.
- The GPT table is not repaired here. If a partition is missing from the table,
  Odin and the stock firmware of the exact model are needed.

## 2. The base zip

| Item | Value |
|---|---|
| File | `OriginOS7-base-x1s.zip` |
| Size | 938 658 370 bytes |
| SHA256 | `6e8dd54c7eb9ad2e8906f0b5829e42f892f9a88b6303f0485e917f305b249f22` |
| Writes | `boot`, `dtbo`, `vendor`, `odm` |
| Never writes | `super`, GPT table, bootloader, recovery, `vbmeta`, modem, EFS |
| Audit | `VERDICT: REFUS`, 1 blocking problem: `boot.img` (67 108 864 B) is larger than the `boot` partition (61 865 984 B); 38 checks passed |

The asset of the `base-v1.0.0` release was published again on 2026-12-14. It is
rebuilt by `hw/base/build-base-zip.sh` from the ArtisanROM Aether 4.0.2 zip
(`docs/SOURCES.md` section 4): the four images are byte for byte the ones of
`hw/base/base-images.sha256`. The first zip of that release (938 658 219 bytes,
SHA256 `64328c19…0383f4`) is not reachable anywhere (the former repository
answers 404); the container of the new one is 151 bytes larger, so its SHA256
differs, but the images are identical. The `boot.img` of the zip is the image
padded to 67 108 864 bytes of the ArtisanROM pack: the size check
`check-base.sh` stops it before the first write (code 10) and the deep audit
refuses it. The `boot` image that fits the partition is the 44 994 560-byte
file of the `kernel-boot` release.

Checks before the first write: model (`SM-G980F` / `SM-G981B`, device `x1s`),
presence of the four images, SHA256 and size of each image, presence and size of
each target partition, backup of `boot` and `dtbo` into
`/sdcard/OriginOS7-backup/`. After each write, the partition is read back and
compared with its SHA256. A failure stops everything before the next step.

`vendor` and `odm` are dynamic: they live in `super`. The zip writes to
`/dev/block/mapper/vendor` and `/dev/block/mapper/odm` when the table is mounted,
otherwise to `/dev/block/by-name/vendor` and `/dev/block/by-name/odm`. With no
table at all, it stops with `E1002` and writes nothing.

## 3. The order, when a flash went wrong

Three steps, in this order. Each one is a separate zip, flashed in TWRP.

| Order | Zip | What it puts back | Where to get it |
|---|---|---|---|
| 1 | `OriginOS7-base-x1s.zip` | `boot`, `dtbo`, `vendor`, `odm` | release `base-v1.0.0` |
| 2 | `OriginOS7-restore-super-x1s.zip` | the `super` table: valid and empty | release `restore-v1.0.0` |
| 3 | `OriginOS7-S20.zip` | `super` (the table and the five partitions), `boot`, `dtbo` | release `v0.1.0-pre` |

### Why this order

1. **The base first.** `boot` and `dtbo` are physical partitions: the zip writes
   them directly. It is the only moment when `vendor` and `odm` can be written
   separately, and only when the `super` table is still valid. When it is not,
   the zip stops without writing anything wrong.
2. **The table then.** The restore zip replaces the `super` table with a valid
   and empty table. It writes the `super` partition only. After it, there is no
   system left: `vendor` and `odm` are no longer mounted, and that is normal.
3. **The ROM last.** The ROM zip writes `super` in one pass: a complete table,
   with `system`, `system_ext`, `product`, `vendor` and `odm`. It therefore puts
   `vendor` and `odm` back a second time, with the same values, then `boot` and
   `dtbo`.

The consequence to remember: after step 2, a base zip can no longer write
`vendor` and `odm` (no table). If the phone has a damaged `boot` or `dtbo` only,
step 1 is enough and steps 2 and 3 are not needed.

### When to skip a step

| Symptom | Steps |
|---|---|
| Loop after the logo, TWRP works, the `super` table still lists the partitions | 1, then 3 |
| Damaged `super` table, dynamic partitions absent, TWRP works | 2, then 3 |
| Black screen, no partition listed by TWRP | Odin and the stock firmware: the GPT table is hit |
| Living system, `boot` alone to put back (Magisk, wrong kernel) | 1 |

## 4. The commands

### Check the downloaded file

```sh
sha256sum OriginOS7-base-x1s.zip
```

The value must be
`6e8dd54c7eb9ad2e8906f0b5829e42f892f9a88b6303f0485e917f305b249f22`.

### Install in TWRP

1. Copy `OriginOS7-base-x1s.zip` to the microSD card or the USB key.
2. TWRP > `Install` > choose the zip > swipe to confirm.
3. Read the screen: `done: boot, dtbo, vendor and odm are the ArtisanROM 4.0.2 files.`
4. Go on with step 2 or 3 when needed. Do not reboot on the system after step 1
   alone: the system is not put back by that zip.

### From a PC, with `adb` and TWRP

```sh
adb push OriginOS7-base-x1s.zip /sdcard/
adb shell twrp install /sdcard/OriginOS7-base-x1s.zip
```

### Rebuild and check the zip

```sh
bash hw/base/build-base-zip.sh
bash tools/audit/audit-zip.sh --deep out/OriginOS7-base-x1s.zip
sh hw/base/selftest.sh out/OriginOS7-base-x1s.zip
```

`build-base-zip.sh` reads the images in `work/base/`; when they are missing, it
extracts them from the ROM zip of release `v0.1.0-pre` with `extract-base.py`.
The deep audit must pass on `dtbo.img`, `vendor.img` and `odm.img`; it refuses
`boot.img` on its size only (section 2). The selftest replays the installer on a
fake `/dev/block`: wrong model, missing image, damaged image, missing partition,
then a complete installation.

## 5. What this setup does not do

- It does not repair the GPT table, and it does not replace Odin when a physical
  partition is gone from the table.
- It never writes the bootloader, the modem, EFS or `vbmeta`. A phone that no
  longer passes download mode is not repaired here.
- It does not put the recovery back: the Odin pack holds it, and it needs a PC.
- It says nothing of what the phone will do after a flash.
