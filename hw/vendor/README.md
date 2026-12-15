# `hw/vendor/`: replace `vendor` with an Android 17 image

This folder builds `OriginOS7-vendor-x1s.zip`. The zip writes the `vendor` partition, and `odm` when given a verified `odm` image, to replace the port's Android 11 hardware layer with an Android 17 layer.

Why it is needed, with raw values: [docs/VENDOR.md](../../docs/VENDOR.md).

The image is measured and verified: size, hash, VINTF manifest and precompiled SELinux policy are read from the file.

## Zip contents

| File | Partition written | Size | Source |
|---|---|---|---|
| `vendor.img` | `/dev/block/mapper/vendor` (otherwise `by-name/vendor`) | 253 452 288 | LineageOS 24.0 `x1s`, build 20261211 |
| `odm.img` | `/dev/block/mapper/odm` (otherwise `by-name/odm`) | optional | no verified Android 17 source |

`vendor` image values: `ro.vendor.build.version.sdk=37`, `ro.vendor.build.id=CP2A.260605.016`, VINTF manifest `version="9.0" target-level="7"`, no VNDK.

`odm` is not replaced by default. The LineageOS `vendor` does not use an `odm` partition (its content is a 28 KB `vendor/odm` directory), and the current `odm` carries only an Android 11 SELinux policy. See [docs/VENDOR.md section 5](../../docs/VENDOR.md).

## Checks before the first write

1. Model `SM-G980F` / `SM-G981B` and device `x1s`, otherwise `E3004`.
2. `vendor.img` present with SHA256 and size matching `images.sha256`, otherwise `E1000`.
3. `images.sha256` matching `vendor-images.sha256`, otherwise `E1000`.
4. Target partition exists and is at least as large as the image, otherwise `E1002` (`check-vendor.sh`).
5. Current `vendor` backed up in `/sdcard/OriginOS7-backup/` when space allows.

After writing, the partition is read back and compared with its SHA256. `odm` is then written the same way if present.

## Build

```sh
bash hw/vendor/fetch-vendor.sh          # ~1.2 GB, checks the zip and vendor.img
bash hw/vendor/build-vendor-zip.sh      # reads work/vendor/, writes out/
```

`fetch-vendor.sh` downloads the official LineageOS 24.0 `x1s` zip of 2026-12-11, checks its SHA256, extracts `vendor.new.dat.br`, decompresses it (brotli), expands it with `sdat2img`, then checks the SHA256 of `vendor.img`.

`build-vendor-zip.sh` refuses an image that does not match `vendor-images.sha256`, and refuses an `odm.img` with no line in that manifest. Two builds of the same images produce the same SHA256.

## Verify

```sh
bash tools/audit/audit-zip.sh --deep out/OriginOS7-vendor-x1s.zip
sh hw/vendor/selftest.sh out/OriginOS7-vendor-x1s.zip
```

The selftest replays the installer on a fake `/dev/block`: wrong model, missing image, damaged image, partition too small, then a complete install with backup of the current `vendor`.

The audit reads this zip as a **vendor package**: it requires `vendor.img`, `check-vendor.sh`, `images.sha256`, `FLASH-INFO.txt` and both `META-INF` files; it refuses `boot.img`, `dtbo.img`, `super.img`, `check-base.sh` and `check-super.sh`; only writes to `vendor` and `odm` are allowed, with result checking, size checking before the first write, and read-back.

## Install and roll back

TWRP > `Install` > the zip. The phone must already have the ROM's `super` table (otherwise `E1002`, nothing written).

Rollback: flash `OriginOS7-base-x1s.zip` from release `base-v1.0.0`, which restores the ArtisanROM `vendor` and `odm`.

## Limits

- The zip does not repair the `super` table or the GPT table.
- It does not replace the kernel (`boot`), `dtbo` or `vbmeta`.
- It does not replace the system SELinux policy; that is a separate subject.
- Nothing is proven until an S20 boots with this image.
