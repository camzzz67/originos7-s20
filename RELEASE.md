# Release: Origin OS 7 for Samsung Galaxy S20 (x1s)

## 1. Downloads

| File | Link |
|---|---|
| `OriginOS7-S20.zip` (TWRP zip) | https://gofile.io/d/peMeclXz |
| `odin-pack.tar` (Odin pack) | https://gofile.io/d/pmuBYIHq |
| `odin-pack.tar.lz4` (compressed Odin pack) | https://gofile.io/d/Y4noJEtc |
| `OriginOS7-restore-super-x1s.zip` (rom-v1 table: five partitions at their stock sizes) | https://gofile.io/d/kGb6kGYi |

Pixeldrain: **refused**. The anonymous upload asks for an API key
(`{"success":false,"value":"authentication_required"}`), and there is no key
here. No pixeldrain link.

## 2. Sizes and hashes

| File | bytes | sha256 | md5 returned by GoFile |
|---|---|---|---|
| `OriginOS7-S20.zip` | 9 458 175 412 | `a524c4bec7e841b0784259f9a51b924a72b2c94db5af4294903e27e12f28350b` | `c52a60486b822ece9f7a70ca2ac8b86d` |
| `odin-pack.tar` | 9 458 165 760 | `834e3bd09cd2c11ef21104477355f86aa660c543f4b6cc4727c2d257bca66bae` | `8cbebf972829b0f599805d939ba751ae` |
| `odin-pack.tar.lz4` | 7 151 185 534 | `8d1d843f07f28acd4af64723e687a6eb42bb9c7fdd95e88a9225efed738f2385` | `ea833ca42caf5fae4a5b9c6962cd18c9` |
| `OriginOS7-restore-super-x1s.zip` | 69 622 | `7ea78178791d2817442d6e79d2ec9746275451086cb420b4e860a12f1ea4d03d` | `96c15872f24461fba496eb9ef6a4b465` |

GoFile returns, for each upload, the size received and its md5. The two md5
above are **identical** to the md5 of the local files, and the two sizes are
exact: the bytes received are the bytes sent. The sha256 is computed on the
local file. It could not be recomputed after a re-download: the GoFile API asks
for a premium account to list and then download an anonymous upload, and the
download page returns an HTML page, not the file.

## 3. The Odin pack

    tar -cf odin-pack.tar super.img boot.img dtbo.img

`tar -tf odin-pack.tar` lists the three files, in that order. The pack can
therefore be read back.

Compressed variant: `odin-pack.tar.lz4`. The `lz4` binary is not on the machine,
and `pip install --user lz4` is refused (PEP 668, environment managed by the
system). The module was therefore installed in a venv, without apt:

    python3 -m venv /tmp/lz4venv && /tmp/lz4venv/bin/pip install lz4

`work/lz4-pack.py` writes the LZ4 frame (linked blocks of 4 MiB, content
checksum) then reads it back at once: the 9 458 165 760 bytes of the tar read
back, and the sha256 is identical, `834e3bd0…`. `tar -tf` on the decompressed
stream lists `super.img`, `boot.img`, `dtbo.img`, code 0. The frame is the one
of the standard LZ4 format, not the "legacy" frame of the `lz4 -l` binary.

## 4. Origin of each image

| Image | bytes in the zip | sha256 | Where it comes from |
|---|---|---|---|
| `super.img` | 9 382 658 048 | `35b917fd634f1eedb69766c5ead3dd5d16519d3a8fe2dc007e86251620275339` | `ci/make-super.sh`, five partitions, 52 MiB free |
| `boot.img` | 67 108 864 | `df86ef85803f3baabf005d69143351b1aa046e8086b79748a0165b06f7f7f243` | home-made Odin pack (`pomf2.lain.la/f/dkj7slic.md5`) |
| `dtbo.img` | 8 388 608 | `fe86294dc505eacafa5d5a8d372f7c68853c965ab91a48896e7da2b4f3ac4699` | same pack, hash of `docs/IMAGES.md` section 6 |

In the table of `super.img`:

| Partition | bytes (image) | sha256 | Where it comes from |
|---|---|---|---|
| `system` | 5 524 684 800 | `210b71848deed4cf27600fa3ff32e8b14d3aacb4fd90d5241d3cdf70f10bf85a` | tree of the vivo OTA, cut by 5 857 681 343 bytes (`docs/DEBLOAT.md`), `mkfs.erofs -zlz4hc,12 -E legacy-compress` |
| `system_ext` | 350 973 952 | `042c6b9efdf589cd41985dcf408c6cd812722481391d6cb5990555612671aeb1` | rebuilt from its tree: the stock image is EROFS 5.4, which the 4.19 kernel does not mount |
| `product` | 391 634 944 | `8c12e29e90ce17f838d3d9f0f565edb2633350d402bdf0f1827c958bb26f015e` | tree of the vivo OTA, `mkfs.erofs -zlz4hc,12` |
| `vendor` | 1 072 431 104 | `1c08aef3b437d3b0356b958285d6960f85aa331015ad7a425d754dea48c321a2` | factory image, unchanged |
| `odm` | 540 672 | `3036ebe2d5265e24296e4b05bdcd043ae3372d85490efe3be1755d3263c8fdad` | factory image, unchanged |

The installer comes from the repository: `assets/update-binary` (`/sbin/sh`
script), `assets/install-logical.sh`, `assets/check-super.sh`. No ArtisanROM
file is needed.

## 5. Checks run on this exact zip

| Check | Verdict |
|---|---|
| `tools/audit/audit-zip.sh` | **PASS**, 27 checks, 1 warning |
| `tools/preflight/preflight.py` | **PASS**, 14 PASS, 0 FAIL, 9 WARN |
| `tools/release/verify-zip.sh --announced-size 9458175412 --announced-sha256 a524c4be…` | **PASS** |

The 9 WARN of the preflight say `not proven`: the files `originos-fod.rc`,
`originos-display.rc`, `GCam` and `apns-conf.xml` are not in `product`, and two
DEX files are not compared without an extracted tree. Those are missing files,
not disabled checks.

## 6. Real state

**Established**: a complete and consistent zip, at the right sizes, `super` table
read back, matching hashes, Odin pack read back.

**Not established**: the boot, the battery and the mobile data. None of those
three points was measured, and this document does not claim them.

To restore the phone without a PC, see `RECOVERY.md` (English, Spanish): it
gives the TWRP commands, the expected outputs and the installer error codes.

## 7. The `super` restore zip

`OriginOS7-restore-super-x1s.zip` writes one partition only: `super`, at
67 108 864 bytes. It puts in it the table of the phone, five partitions at their
stock sizes, each one a single `zero` extent: the partitions read zeros, and no
byte of the previous ROM is readable through this table.

| partition | bytes of the table |
|---|---|
| `system` | 7 258 865 664 |
| `system_ext` | 357 175 296 |
| `product` | 391 098 368 |
| `vendor` | 1 072 431 104 |
| `odm` | 540 672 |
| total | 9 080 111 104 (device: 9 437 184 000) |

Those five sizes are the ones of the rom-v1 table, written in
`hw/partitions/device-layout.tsv`, and read back in the built zip by
`tools/super/lp-read.py`: the output of the reader is reproduced above without
change. They are not proven to be the Samsung factory table: no factory image is
in this repository, and this document does not claim it.

What the zip does not do: it restores no file, it writes no `boot`, no `dtbo`,
no `vbmeta`, no `recovery`, no bootloader, no modem, no EFS, and it does not put
a phone in a guaranteed state if a partition was already overwritten: the bytes
past the first 64 MiB of `super` stay where they are, and a `boot`, a `dtbo` or
a `vendor` already written is not repaired. A phone with this table has no system
and does not boot Android before the ROM zip is installed.

Build: `bash tools/restore/build-restore-zip.sh` (Python 3 and `zip`, `lpmake`
not required), then the three checks:

| Check | Verdict |
|---|---|
| `tools/audit/audit-zip.sh` | **PASS**, 22 checks, 1 warning (`check-super.sh` checks `super` only) |
| `tools/preflight/preflight.py` | **PASS**, 10 PASS, 0 FAIL, 11 WARN |
| `tools/release/verify-zip.sh --announced-size 69622 --announced-sha256 7ea78178…` | **PASS** |

The 11 WARN of the preflight are `not proven` on content: this zip carries no
partition image to compare with the factory one (C13, C04, C06 to C12), and two
checks need an extracted tree (C14, C15). No check was disabled: `preflight` now
reads the `zero` extents and requires `boot.img` and `dtbo.img` only when the
installer writes them.

## 8. Update the zip without rebuilding it

An installer fix does not need `super.img` or the 9.4 GiB of the zip to be made
again. It replaces one entry of the archive; the rest of the zip does not change.

```sh
# 1. the state before: hash of the zip, target entry
sha256sum OriginOS7-S20.zip
unzip -l OriginOS7-S20.zip | grep -E 'install-logical|super.img'

# 2. replace the install-logical.sh entry, at the root of the zip
zip -j OriginOS7-S20.zip assets/install-logical.sh

# 3. the proofs
unzip -p OriginOS7-S20.zip install-logical.sh | sha256sum
sha256sum assets/install-logical.sh
unzip -l OriginOS7-S20.zip | tail -20
sha256sum OriginOS7-S20.zip
```

`zip -j` writes the file under its name alone, at the root: the entry stays
`install-logical.sh`, the one
`META-INF/com/google/android/update-binary` extracts from the zip. The two hashes
of step 3 must be equal: that is the proof that the entry read back is the file
of the repository. The archive rewrites its central directory and its CRC, so the
hash of the zip changes; the one of `super.img` does not, and `boot.img` is not
touched. `zip` writes a temporary file next to the archive: keep 10 GiB free for
a 9.4 GiB zip.

After the update, the three checks:

```sh
sh tools/release/verify-zip.sh OriginOS7-S20.zip
python3 tools/preflight/preflight.py OriginOS7-S20.zip
sh tools/docs/check-sizes.sh OriginOS7-S20.zip
```

The third reads `FLASH-INFO.txt` and `check-super.sh` back in the zip: it fails
when the two sizes are not these ones: 9 437 184 000 bytes for the `super`
partition, 9 382 658 048 bytes for the `super.img` image. `FLASH-INFO.txt` is
written by `ci/build12.sh`: if the partition figure changes, that entry must be
replaced too (`zip -j OriginOS7-S20.zip FLASH-INFO.txt`, with the build output),
otherwise rebuild the zip. An older zip keeps its entries and does not see the
fixes of the repository.
