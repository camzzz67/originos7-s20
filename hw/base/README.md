# `hw/base/` — ArtisanROM base, repairable from TWRP

This folder builds `OriginOS7-base-x1s.zip`. The zip restores the four files of
the ArtisanROM Aether 4.0.2 hardware layer from TWRP, without a PC or Odin:
`boot`, `dtbo`, `vendor` and `odm`.

The zip writes nothing else. It does not write `super`, the GPT table, the
bootloader, `recovery`, `vbmeta`, the modem or EFS. It does not erase or format
anything.

The complete order after a failed flash is in
[docs/BASE.md](../../docs/BASE.md).

The images come from the project release. `tools/audit/audit-zip.sh` reads
their hashes from the zip. The installer writes only the four partitions listed
below.

## Zip contents

| File | Partition written | Size | Source |
|---|---|---|---|
| `boot.img` | `/dev/block/by-name/boot` | 67 108 864 | file in the ROM zip |
| `dtbo.img` | `/dev/block/by-name/dtbo` | 8 388 608 | file in the ROM zip |
| `vendor.img` | `/dev/block/mapper/vendor`, fallback `by-name/vendor` | 1 072 431 104 | logical partition in `super.img` |
| `odm.img` | `/dev/block/mapper/odm`, fallback `by-name/odm` | 540 672 | logical partition in `super.img` |

`vendor` and `odm` are dynamic partitions on this phone and live inside
`super`. The zip writes to the `mapper` device when the `super` table is
mounted. Without a `super` table it stops before writing anything. In that
case, restore the two files with the ROM zip after writing the table.

## Checks before the first write

1. Model `SM-G980F` or `SM-G981B` and device `x1s`, otherwise `E3004`.
2. All four images are present, otherwise `E1000`.
3. Every image matches the SHA256 and size in `images.sha256`, otherwise `E1000`.
4. Every target partition exists and is at least as large as its image,
   otherwise `E1002` (`check-base.sh`).
5. `boot` and `dtbo` are backed up to `/sdcard/OriginOS7-backup/`.

After each write, the installer reads the partition back and compares its
SHA256. A failure stops the sequence before the next step.

## Build

```sh
bash hw/base/build-base-zip.sh
```

The script reads images from `work/base/`. If they are missing, it extracts
them from the ROM zip of release `v0.1.0-pre` with `extract-base.py`. `boot.img`
and `dtbo.img` are files in that zip. `vendor.img` and `odm.img` are the liblp
extents of the two logical partitions in `super.img`. The zip is read by HTTP
range: only the required bytes are downloaded, and only the four images are
stored.

With prepared images or a local ROM zip:

```sh
bash hw/base/build-base-zip.sh --images work/base
bash hw/base/build-base-zip.sh --zip ~/OriginOS7-S20.zip
```

The output is `out/OriginOS7-base-x1s.zip`. Two builds from the same images
produce the same SHA256.

## Verify

```sh
bash tools/audit/audit-zip.sh --deep out/OriginOS7-base-x1s.zip
sh hw/base/selftest.sh out/OriginOS7-base-x1s.zip
```

`audit-zip.sh` recognizes a base zip. It requires `boot.img`, `dtbo.img`,
`vendor.img`, `odm.img` and `check-base.sh`. It refuses any write outside
`boot`, `dtbo`, `vendor` and `odm` (`super` is never present here). It requires
the size check before the first write, the model check and a read-back after
each write.

`selftest.sh` replays the installer on a fake `/dev/block`: wrong model,
missing image, damaged image, absent partition, then a successful install.

## Install

TWRP > `Install` > select the zip > swipe to confirm. Then write the `super`
table and install the ROM. Steps and order: [docs/BASE.md](../../docs/BASE.md).

## Limits

- The zip does not repair the GPT. A missing partition requires Odin and the
  stock firmware of the exact model.
- The zip does not replace the ROM zip. Without a system image, the phone does
  not boot after it. It only restores the hardware layer.
- It does not touch the bootloader, modem or EFS. A problem in those areas
  cannot be repaired here.
- The images, 1.14 GB, are not in the repository. They come from the project
  release with the hashes in `base-images.sha256`.
