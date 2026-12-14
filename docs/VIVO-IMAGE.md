# The vivo image: download, then rebuild one partition

State on 2026-12-13. Everything comes from the **OriginOS 7 OTA of 2026-09-19**
(`PD2609`, Android 17). The payload is not in the repository: it is 12.1 GiB. The
build downloads it with these two tools.

## 1. What was measured

| Object | Value | Source |
|---|---|---|
| OTA | 13 180 678 179 bytes, zip | SOURCES.md |
| `payload.bin` entry | 12 971 539 606 bytes, stored without compression, data at offset 61 | SEPOLICY-PROBE.md |
| sha256 of `payload.bin` | `f45eab6e4d5cde6cc899faa0f1febcc0b3d7e06c1296d0c36cdd8dc87c223ca1` | SEPOLICY-PROBE.md |
| payload header | magic `CrAU`, version 2, manifest 36 153 B, signature 267 B, data at +36 444 | VIVO-SERVICES.md |
| partitions | `system` 9 803 005 952 B (293 operations), `system_ext` 357 175 296 B (11), `product` 398 643 200 B (12), `odm` 47 099 904 B (2) | VIVO-SERVICES.md |
| type of the operations | `REPLACE_ZSTD`, blocks of 32 MiB | VIVO-SERVICES.md |
| reference tool | `payload-dumper-go` | tools/README.md |

The check that counts: the SHA-256 of **each** operation is compared with the
`data_sha256_hash` of the manifest. It is the only proof that the bytes are the
ones of vivo; the OTA is served by a temporary link.

## 2. `fetch-vivo.sh`: the payload by HTTP ranges

```sh
# the payload alone
bash hw/vivo/fetch-vivo.sh --ota-url '<OTA link>' --out work/ota

# the payload, then the system image
bash hw/vivo/fetch-vivo.sh --ota-url '<OTA link>' --out work/ota --part system

# resume an interrupted download
bash hw/vivo/fetch-vivo.sh --ota-url '<OTA link>' --out work/ota --continue
```

The zip is never downloaded whole. The script:

1. reads `Content-Length` (`HEAD`);
2. reads the last 128 KiB and finds the EOCD record there, or the zip64 locator
   when the zip passes 4 GiB;
3. reads the central directory and looks for the entry (`payload.bin` by
   default);
4. reads its local header, so the exact offset of the data;
5. downloads exactly those bytes, in ranges of 64 MiB, appending to
   `payload.bin.part`;
6. checks the `CrAU` header, the size, then the SHA-256;
7. renames to `payload.bin` only when everything is right.

A **compressed** entry is refused: a range does not fall on a deflate block.
`payload.bin` is stored in the vivo OTA, so the case does not arise.

A server that ignores `Range` is refused too: the answer makes the whole file,
not the requested range, and the script says so.

## 3. `extract-ota.py`: one partition, in Python 3 alone

```sh
python3 hw/vivo/extract-ota.py --payload work/ota/payload.bin --list
python3 hw/vivo/extract-ota.py --payload work/ota/payload.bin \
        --partition system --out work/x/system.img
python3 hw/vivo/extract-ota.py --payload work/ota/payload.bin \
        --partition product --out work/x/product.img --keep-ops
```

It reads the header, decodes the protobuf manifest with a decoder written here
(varint, 64 bits, length, 32 bits), then replays the operations:

| Type | Name | Processing |
|---|---|---|
| 0 | `REPLACE` | bytes as they are |
| 1 | `REPLACE_BZ` | `bz2` of the standard library |
| 6 | `ZERO` | zeros on the extents |
| 8 | `REPLACE_ZSTD` | command `zstd -d -c` |

Any other type stops with its number: `MOVE`, `BSDIFF`, `SOURCE_COPY` and
`SOURCE_BSDIFF` need data that a complete payload does not carry.

The image is created at the declared size (`new_partition_info.size`), so the
offsets are exact and the holes stay at zero.

The field numbers come from `system/update_engine/update_metadata.proto` (AOSP):
`partitions` = 13, `new_partition_info` = 7 (and not 10, which is
`hash_tree_data_extent`), `operations` = 8, `data_sha256_hash` = 8 (and not 4,
which is `src_extents`), `block_size` = 3. A wrong number gives no error: it
reads an extent in place of a hash, or a block count in place of a size. The test
script builds its payload with those numbers, not with the ones of the script,
otherwise the test would confirm itself.

Proven on a test payload of 12 KiB: `REPLACE`, `ZERO`, `REPLACE_ZSTD`, image
identical to the original (`cmp`), exit 1 on a wrong hash and on the `BSDIFF`
operation (type 3), with the number of the faulty operation.

## 4. What each check proves

| Check | Proves | Does not prove |
|---|---|---|
| `Content-Length` and exact ranges | the server answers by ranges | that the file is complete |
| SHA-256 of the `payload.bin` | the bytes are the ones of the measured OTA | that the OTA comes from vivo: the hash comes from the same download |
| `data_sha256_hash` per operation | each block is intact | that the manifest is authentic: the signature of the metadata is **not** checked |
| size of the image | the extents cover the partition | that the image is a valid system |
| `--expect-sha256` | the image is the expected one | the same thing, without that option |

The hash check per operation covers the blob **as it is stored** in the payload
(compressed for `REPLACE_ZSTD`). That is what `update_engine` signs and what
`payload-dumper-go` checks. If the hash does not match the stored blob, the
script tries the decompressed content and writes which of the two held: it never
says "checked" without having done it.

## 5. Exit codes

| Tool | Code | Meaning |
|---|---|---|
| `fetch-vivo.sh` | 0 | payload written, hash checked |
| | 1 | a check failed (hash, size, header); the `.part` is kept |
| | 2 | wrong use, or the server does not answer to ranges |
| | 3 | a tool is missing (`curl`, `python3`, `sha256sum`, `stat`) |
| `extract-ota.py` | 0 | image written, hashes checked |
| | 1 | failed check (hash of an operation, size, unhandled type) |
| | 2 | wrong use, or unreadable payload |

## 6. Tools

| Tool | Package | For |
|---|---|---|
| `curl` | curl | HTTP ranges |
| `python3` | python3 | both scripts |
| `zstd` | zstd | `REPLACE_ZSTD` |
| `sha256sum`, `stat` | coreutils | hashes and sizes |

`payload-dumper-go` stays the reference tool of the build; `extract-ota.py` does
not replace it. It serves when one partition alone is wanted, without Go, and it
gives the detail operation by operation.

## 7. What stays uncertain

| Point | Why | How to settle it |
|---|---|---|
| zip64 | the OTA is 13 GB, so zip64; the zip64 path is written but was proven only on a zip of a few KiB, without zip64 | run the real download and read the `central directory` line |
| signature of the metadata | the script does not check the `CrAU` signature; it does not know the vivo key | out of scope here: the hash per operation and the sha256 of the payload are enough to detect a truncation |
| other operation type | an update OTA (delta) would use `BSDIFF` or `SOURCE_COPY` | the script stops with the number of the type; it does not guess |
| `system` of 9.8 GB | the disk and the RAM of the runner | extract one partition at a time; `--keep-ops` doubles the room, do not keep it |
| vivo link | it is temporary | update it in `docs/DOWNLOAD.md` and the workflow, never in a file |
| the real payload | 12.1 GiB, more than the room of the writing machine | run `fetch-vivo.sh --part system` once, and read the `sha256` line |
| `dump.erofs` on `system.img` | `erofs-utils` missing from the writing machine | `bash hw/framework-patch/01-extract-jars.sh --image system.img` on the runner |

The images rebuilt by these tools have no record on a phone.
