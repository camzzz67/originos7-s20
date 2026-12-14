# Release v2: the zip with the corrected installer

This page records one file: the zip built on 2026-12-14, its numbers, what was
checked, and what was not. It carries no promise about a phone.

## 1. The file

| | |
|---|---|
| Name | `OriginOS7-S20.zip` |
| Size | 9 458 174 874 bytes (8.81 GiB) |
| SHA256 | `4ad34409d057b3f302016be686719fcf51c91b9416fa305423f515409fadf654` |
| MD5 | `692ac682183fc07011a2a5076f9c86e6` |
| Link | <https://gofile.io/d/J36CGU9v> |

The file is over 2 GiB, so it is not a GitHub release asset. The release page
carries these numbers and the link. `tools/release/publish-release.sh` never
cuts a zip into parts.

## 2. What is inside

| Entry | Bytes | SHA256 |
|---|---|---|
| `super.img` | 9 382 658 048 | `35b917fd634f1eedb69766c5ead3dd5d16519d3a8fe2dc007e86251620275339` |
| `boot.img` | 67 108 864 | `df86ef85803f3baabf005d69143351b1aa046e8086b79748a0165b06f7f7f243` |
| `dtbo.img` | 8 388 608 | `fe86294dc505eacafa5d5a8d372f7c68853c965ab91a48896e7da2b4f3ac4699` |
| `install-logical.sh` | 8 460 | `cae635aa1c7348e224fabe57e6f6a8f704b5d30b1d87b2585da96e452fdc4a5e` |
| `check-super.sh` | 1 356 | `66631d7ac4904ab555232ba7f047dfcd8cb8a6548572b627f84b63cf3b0fc1b5` |
| `images.sha256` | 257 | `740e835d3065f5cc9dc305f2075923d181290915a965f839ca73966dcd51b31b` |
| `FLASH-INFO.txt` | 1 485 | `e6e802555d18746ccc8565372dcda63d5077e443d1d8bcc25664894ee6ac8900` |
| `META-INF/com/google/android/update-binary` | 6 134 | `c5d21e025f58a715dd2ca24768bdd6d1af75c7c56997a226ebcd827243469bf9` |
| `META-INF/com/google/android/updater-script` | 482 | `a913aebdb888d9a6ec4a8da9d950a945548c3b5be55bfdebeb69a04ceef5988a` |

## 3. What changed since the first zip

- `install-logical.sh`: 8 291 bytes became 8 460, and the SHA256 went from
  `88d85769...` to `cae635aa...`. The file in the zip is byte-identical to
  `assets/install-logical.sh` on `main`, which carries the fix of the read-back
  check.
- `FLASH-INFO.txt`: 964 bytes became 1 485. It now gives the size of the
  partition `super` (9 437 184 000 bytes), the size of the image `super.img`
  (9 382 658 048 bytes) and the 52 MiB that stay free.
- `check-super.sh`: unchanged, `66631d7a...`. It already expected the image
  size, 9 382 658 048 bytes.
- `super.img`, `boot.img`, `dtbo.img`, `images.sha256` and `META-INF`: the same
  bytes as the first zip.
- The documents: the two sizes are named in `docs/IMAGES.md`, `TESTING.md` and
  `RELEASE.md`, and `tools/docs/check-sizes.sh` checks them on every run.

## 4. What was checked

- `sh tools/docs/check-sizes.sh OriginOS7-S20.zip`: 41 checks, 0 failed. The
  zip part reads `FLASH-INFO.txt` and `check-super.sh` from the zip: the
  partition size, the image size, no old value, and `EXPECTED=9382658048`.
- `bash tools/audit/audit-zip.sh --deep OriginOS7-S20.zip`: `VERDICT: PASS`,
  27 checks, 1 warning: `check-super.sh` checks `super` only, `boot` and `dtbo`
  have no size check.
- `bash tools/release/verify-zip.sh OriginOS7-S20.zip`: `VERIFY: PASS`, the
  size and the SHA256 match `docs/ZIP.txt`.
- Every entry was read back from the zip and hashed: the three images match
  `images.sha256`.
- `install-logical.sh` in the zip has the same SHA256 as the file on `main`.
- The uploaded file: the host reports MD5 `692ac682...`, the same value as the
  local file.

## 5. What was not checked

- No phone was used. Nothing on this page says that the ROM boots, that a flash
  succeeds, or that a partition was written.
- `boot.img` is 67 108 864 bytes and the `boot` partition of the phone holds
  61 865 984 bytes. `assets/install-logical.sh` compares the image with the
  real partition and stops with code 35 before it writes `boot`. A smaller
  `boot.img` is being built in another line of work; this release does not
  carry it.
- `super.img` was not rebuilt. It is the image of the first build: 9 382 658 048
  bytes, SHA256 `35b917fd...`.
- The CI rebuild of `main` (run 49381186919, started 2026-12-14 20:08 UTC) is a
  separate job. Its zip is not this file.

## 6. How this zip was made

The three images came from `out/`, unchanged. The scripts came from `main`.
`FLASH-INFO.txt` was written with the numbers of the build. The archive was
written with `zip -0`, so no image is compressed a second time:

```sh
zip -0 -X ../v2.zip FLASH-INFO.txt check-super.sh images.sha256 \
  install-logical.sh META-INF/com/google/android/update-binary \
  META-INF/com/google/android/updater-script super.img boot.img dtbo.img
```

## 7. How to check it yourself

```sh
sha256sum OriginOS7-S20.zip          # 4ad34409...
unzip -l OriginOS7-S20.zip           # 9 entries, super.img first
unzip -p OriginOS7-S20.zip super.img | sha256sum   # 35b917fd...
sh tools/docs/check-sizes.sh OriginOS7-S20.zip     # 41 checks, 0 failed
```
