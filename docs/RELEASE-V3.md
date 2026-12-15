# Release v3: the zip with the kernel that fits

This page records the 2026-12-14 zip carrying the pinned `boot.img` and the Odin AP tar built from that image. It makes no claim about a phone.

## 1. The file

| | |
|---|---|
| Name | `OriginOS7-S20.zip` |
| Size | 9 436 060 681 bytes (8.79 GiB) |
| SHA256 | `1778061b7f8ded2ebbaeda6d3d620be10498fe3136f4697e882e53af500b5a08` |
| MD5 | `8a3e0c9866874d7b3f4e888520f96525` |
| Link | <https://gofile.io/d/A5zCkmDy> |

The file exceeds 2 GiB and is not a GitHub release asset. The release page carries these numbers and the link.

## 2. What is inside

| Entry | Bytes | SHA256 |
|---|---:|---|
| `super.img` | 9 382 658 048 | `35b917fd634f1eedb69766c5ead3dd5d16519d3a8fe2dc007e86251620275339` |
| `boot.img` | 44 994 560 | `3521f615624f182a12c5104c6711f33352ea6ee9857286aca359e75dd9013652` |
| `dtbo.img` | 8 388 608 | `fe86294dc505eacafa5d5a8d372f7c68853c965ab91a48896e7da2b4f3ac4699` |
| `install-logical.sh` | 8 460 | `cae635aa1c7348e224fabe57e6f6a8f704b5d30b1d87b2585da96e452fdc4a5e` |
| `check-super.sh` | 1 356 | `66631d7ac4904ab555232ba7f047dfcd8cb8a6548572b627f84b63cf3b0fc1b5` |
| `images.sha256` | 257 | `31da7c699dda2c43d80e3eafdb5912bb981b29b9a142e2b1b1e8f0cd279cc56c` |
| `FLASH-INFO.txt` | 1 596 | `ddf2e6a9cb28bb2c7988607b8dca96ac221059d22c5bf3f570c4c822babc643b` |
| `META-INF/com/google/android/update-binary` | 6 134 | `c5d21e025f58a715dd2ca24768bdd6d1af75c7c56997a226ebcd827243469bf9` |
| `META-INF/com/google/android/updater-script` | 482 | `a913aebdb888d9a6ec4a8da9d950a945548c3b5be55bfdebeb69a04ceef5988a` |

## 3. What changed since v2

- `boot.img`: 67 108 864 bytes became 44 994 560 bytes; SHA256 changed from `df86ef85...` to `3521f615...`. This is the image in `kernel/boot-pinned.txt`, built by run 49376770166. It was taken from that run's artifact and checked against the pin, size and SHA256 before packing.
- `images.sha256`: the `boot.img` line now gives 44 994 560 bytes and `3521f615...`.
- `FLASH-INFO.txt`: the `boot` line gives 44 994 560 bytes, and one sentence gives the margin: the `boot` partition holds 61 865 984 bytes, leaving 16 871 424 bytes (16 MiB) free.
- `super.img`, `dtbo.img`, `install-logical.sh`, `check-super.sh` and `META-INF`: identical to v2.
- The zip is 22 114 193 bytes smaller than v2.

## 4. What was checked

- The pin on the downloaded file: 44 994 560 bytes, SHA256 `3521f615...`.
- The `ci/build12.sh` guard, run on both files: 44 994 560 bytes accepted (exit 0); 67 108 864 bytes refused with `ERROR: boot.img is 67108864 bytes, the boot partition holds 61865984: zip not written` (exit 1).
- `bash tools/audit/audit-zip.sh --deep`: `VERDICT: PASS`, 29 checks, 1 warning (`check-super.sh` checks `super` only).
- `sh tools/docs/check-sizes.sh OriginOS7-S20.zip`: 51 checks, 0 failed.
- `bash tools/release/verify-zip.sh`: `VERIFY: PASS` against `docs/ZIP.txt`.
- Every entry was read back from the zip and hashed; the three images match `images.sha256`.
- No zip entry carries the old `boot.img` SHA256 `df86ef85`.
- The host reports MD5 `8a3e0c98...`, matching the local file.
- The repository bench `tools/audit/simulate-write.py`, with the phone sizes (`super` 9 437 184 000, `boot` 61 865 984, `dtbo` 8 388 608) and this zip's sizes: `VERDICT: PASS`, 9 scenarios. The three writes stay inside their partitions, the canaries behind each partition are intact, and the order is `super`, `boot`, `dtbo`. Refusal cases are in section 6.

## 5. What was not checked

- No phone was used. The bench simulates writes on sparse files; it does not flash, and nothing on this page states that the ROM boots.
- The installer `META-INF/com/google/android/update-binary` writes `boot.img` with one `dd` and compares the read-back SHA256 with `images.sha256` (code 37). It has no size check against the `boot` partition: oversized images are refused at build time by `ci/build12.sh`, `ci/kernel-boot.sh` and `hw/root/root-image.sh`. In this zip the image is 16 871 424 bytes smaller than the partition.
- `super.img` was not rebuilt. It is the first build's image, SHA256 `35b917fd...`.

## 6. The refusal cases of the bench

The same bench, sizes and one fault per case. Every case is refused, the canary behind each partition stays intact, and no write crosses a partition end:

| Case | What the bench does | Result |
|---|---|---|
| `overflow-super` | `super.img` 1 MiB larger than the partition | refused, 1 write past the end blocked |
| `overflow-boot` | `boot.img` 1 MiB larger than the partition | refused |
| `overflow-dtbo` | `dtbo.img` 1 MiB larger than the partition | refused |
| `mid-super` | write stops after 4 691 329 024 of 9 382 658 048 bytes | refused |
| `mid-boot` | write stops after 22 497 280 of 44 994 560 bytes | refused |
| `mid-dtbo` | write stops after 4 194 304 of 8 388 608 bytes | refused |
| `old-bug` | write mapped 128 MiB before the end of `super`, 512 MiB long | refused |
| `exact-fit` | `super.img` as large as the partition | accepted, 0 bytes free |

The bench writes nothing outside `super`, `boot` and `dtbo`; the canary file behind each partition is compared before and after every case.

## 7. The Odin AP tar

`kernel/odin-tar.sh` packs one member, `boot.img`, for Odin's AP slot. It refuses an image larger than the `boot` partition and checks the Android boot header before writing the tar.

| | |
|---|---|
| Name | `boot-x1s-fit.tar` |
| Size | 45 004 800 bytes |
| SHA256 | `36cc44c7cec0e161738eb99d241e151848e6b31e24b4b07b0b47fc281c87a191` |
| Member | `boot.img`, 44 994 560 bytes, `3521f615...` |
| Header | 43 954 192-byte kernel, 693 594-byte ramdisk, page 2048, header v2 |

The full pack `out/odin-pack.tar` (three images in one tar) was not rebuilt here: it needs 9 436 041 216 bytes and 3 520 360 448 bytes were free, short by 5 915 680 768 bytes. It is a plain tar of `super.img`, `boot.img` and `dtbo.img`; all three files are in the zip above.

## 8. How this zip was made

This is v2 with three entries replaced: `boot.img`, `images.sha256` and `FLASH-INFO.txt`. The archive was written with `zip -0`:

```sh
zip -0 -X ../v3.zip FLASH-INFO.txt check-super.sh images.sha256 \
  install-logical.sh META-INF/com/google/android/update-binary \
  META-INF/com/google/android/updater-script super.img boot.img dtbo.img
```

## 9. How to check it yourself

```sh
sha256sum OriginOS7-S20.zip          # 1778061b...
unzip -l OriginOS7-S20.zip           # 9 entries, boot.img 44 994 560 bytes
unzip -p OriginOS7-S20.zip boot.img | sha256sum   # 3521f615...
sh tools/docs/check-sizes.sh OriginOS7-S20.zip    # 51 checks, 0 failed
python3 tools/audit/simulate-write.py \
  --super-device 9437184000 --boot-device 61865984 --dtbo-device 8388608 \
  --super-image 9382658048 --boot-image 44994560 --dtbo-image 8388608 \
  --order super,boot,dtbo                         # VERDICT: PASS, 9 scenarios
```
