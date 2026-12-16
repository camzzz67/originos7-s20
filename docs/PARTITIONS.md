# Partition sizes of `x1s`

This page separates device measurements, public sources, and unknown values. The values are stored in [`hw/partitions/device-layout.tsv`](../hw/partitions/device-layout.tsv).

Device: SM-G981B, `x1s`, bootloader `G981BXXSNHYB1` (Android 13), CSC `BOG`, `RP SWREV: B:23 K:23 S:23`.

## 1. Measured on the device

| Partition | Bytes | MiB | Method |
|---|---:|---:|---|
| `boot` | 61 865 984 | 59 | `blockdev --getsize64 /dev/block/by-name/boot` |
| `super` | 9 437 184 000 | 9 000 | `blockdev --getsize64 /dev/block/by-name/super` |

The `boot` value is confirmed by the flash failure: `dd` of a 67 108 864-byte image stops at `59+0 records out` with `No space left on device`. 59 MiB equals 61 865 984 bytes.

## 2. What comes from a source

| Value | Source |
|---|---|
| `boot` = 61 865 984 | LineageOS, `android_device_samsung_universal9830-common`, `BOARD_BOOTIMAGE_PARTITION_SIZE` |
| `recovery` = 69 009 408 | same file, `BOARD_RECOVERYIMAGE_PARTITION_SIZE` |
| `dtbo` = 8 388 608 | same file, `BOARD_DTBOIMG_PARTITION_SIZE` |
| `super` = 9 437 184 000 | same file, `BOARD_SUPER_PARTITION_SIZE` |
| logical-group maximum = 9 432 989 696 | same file, `BOARD_SAMSUNG_DYNAMIC_PARTITIONS_SIZE` |
| `super` = 9 437 184 000, group = 9 432 989 696 | ExtremeROM, `target/x1s/config.sh` (Android 13): `TARGET_SUPER_PARTITION_SIZE`, `TARGET_SUPER_GROUP_SIZE` |
| liblp metadata: 4 KiB reserved, 2 geometries of 4 KiB, 2 slots of 65 536 bytes, backup copy of each metadata | AOSP, `system/core/fs_mgr/liblp/metadata_format.h` and `builder.cpp` |

Links:

- <https://raw.githubusercontent.com/LineageOS/android_device_samsung_universal9830-common/refs/heads/lineage-24.0/BoardConfigCommon.mk>
- <https://raw.githubusercontent.com/ExtremeXT/ExtremeROM/2056320784b7d1d88f9e7025f86f7bbd39945d6b/target/x1s/config.sh>
- <https://android.googlesource.com/platform/system/core/+/refs/heads/main/fs_mgr/liblp/include/liblp/metadata_format.h>

Neither project publishes a raw PIT dump for the SM-G981B. Both give the sizes as coming from the factory PIT and the block devices of the phone.

## 3. CSC and SW revision

**The sizes change with neither the CSC nor the SW revision.**

- One PIT covers the European SM-G981B (`SM-G981B PICASSO3_EUR_OPEN.pit`); no per-CSC PIT (BOG, EUX, BTU, DBT, AUT) is published for this model.
- The same two values serve an Android 13 `AUT` firmware (ExtremeROM) and devices on `G98xBXXSNHYB1`, revision 22.
- On this device, CSC `BOG`, revision 23, measured `boot` = 61 865 984, the same value as the LineageOS constant.

What is not proven: no byte-by-byte comparison of two PITs (BOG against EUX, or revision 22 against 23) exists here. The absence of a difference rests on three matching facts, not on a PIT diff.

Consequence: the recipe had to change, not the firmware. The ArtisanROM pack carried a 67 108 864-byte (64 MiB) `boot.img`, which cannot be written to a 61 865 984-byte partition. The build now ships its own kernel: `kernel/boot-pinned.txt` pins 44 994 560 bytes, SHA256 `3521f615624f182a12c5104c6711f33352ea6ee9857286aca359e75dd9013652`, 16 871 424 bytes under the partition. `kernel/build-kernel.sh` and `ci/build12.sh` refuse anything larger than the partition.

## 4. The 4 MiB of `super`

    super      9 437 184 000 bytes   (9 000 MiB)   the partition
    group      9 432 989 696 bytes   (8 996 MiB)   the maximum of the logical group
    gap            4 194 304 bytes   (4 MiB)

`lpmake --device super:` requires the partition size. The repository long passed 9 432 989 696 there: that value is the maximum of the logical group (`group_basic`), not the partition. With that value, the liblp geometry declares an 8 996 MiB device; the phone has 9 000 MiB, and the liblp `Block device super size mismatch` check fails.

Where the 4 MiB go:

| Item | Bytes |
|---|---:|
| metadata area, from the start to the first extent (measured in `super.img`: the first extent starts at 1 048 576) | 1 048 576 |
| rest of the 4 MiB, unused | 3 145 728 |
| total | 4 194 304 |

The area written by liblp in the first MiB is smaller: 4 096 bytes reserved + 2 geometries of 4 096 + 2 slots of 65 536 with their copy = 274 432 bytes. The first extent is aligned to 1 MiB, so 1 MiB is used. The remaining 3 MiB are a Samsung margin, not metadata.

Table of the shipped image (release `rom-v1`, read from the liblp metadata; see [IMAGES.md](IMAGES.md) §8):

| Logical partition | Bytes |
|---|---:|
| `system` | 7 258 865 664 |
| `system_ext` | 357 175 296 |
| `product` | 391 098 368 |
| `vendor` | 1 072 431 104 |
| `odm` | 540 672 |
| sum | 9 080 111 104 |

The older `rom-v1` image was 9 382 658 048 bytes: partition 9 437 184 000 minus the 52 MiB margin the old build kept. The last extent ended at 9 082 257 408; after it, 300 400 640 bytes of the image were empty.

The current rebase table (`docs/REBASE-BUILD.md` §4) ships `super.img` at the full **9 437 184 000 bytes**, written by `lpmake --device super:9437184000`: five capacities sum to 9 367 994 368 B, the `group_basic` maximum is 9 432 989 696 B (group margin 64 995 328 B), the last extent ends at 9 370 075 136 B and **67 108 864 B (64 MiB)** of zero tail remain before the super end. The metadata still declare 9 437 184 000.

Measured rule of `lpmake` (android-15.0.0_r25): a partition size must be **4 KiB aligned** (the logical block size), not 1 MiB aligned. A request of 10 MiB + 16 KiB (10 502 144 B) was stored unchanged; requests between 4 KiB blocks were rounded up to 4 KiB. The current `vendor` capacity 1 235 238 912 B (10 MiB + 16 KiB modulo 1 MiB) is therefore valid. Extent starts stay 1 MiB aligned (lpmake default), and a group maximum need not be 1 MiB aligned.

## 5. What stays unknown

- No raw PIT dump for the SM-G981B: the sizes come from the device and two public projects, not from the factory table.
- No public `lpdump` of an `x1s`: the factory metadata is not checked; the table above belongs to the shipped ROM (`rom-v1`).
- No PIT diff between CSC values or between revision 22 and 23.
- The sizes of `metadata`, `userdata` and `persist` are not measured here.
