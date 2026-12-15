# The vivo image: download, then rebuild one partition

State on 2026-12-13. All values come from the **OriginOS 7 OTA of 2026-09-19** (`PD2609`, Android 17). The payload is not in the repository: it is 12.1 GiB. The build downloads it with the two tools below.

## 1. What was measured

| Object | Value | Source |
|---|---|---|
| OTA | 13 180 678 179 bytes, zip | SOURCES.md |
| `payload.bin` entry | 12 971 539 606 bytes, stored uncompressed, data at offset 61 | SEPOLICY-PROBE.md |
| SHA256 of `payload.bin` | `f45eab6e4d5cde6cc899faa0f1febcc0b3d7e06c1296d0c36cdd8dc87c223ca1` | SEPOLICY-PROBE.md |
| payload header | magic `CrAU`, version 2, manifest 36 153 B, signature 267 B, data at +36 444 | VIVO-SERVICES.md |
| partitions | `system` 9 803 005 952 B (293 operations), `system_ext` 357 175 296 B (11), `product` 398 643 200 B (12), `odm` 47 099 904 B (2) | VIVO-SERVICES.md |
| operation type | `REPLACE_ZSTD`, blocks of 32 MiB | VIVO-SERVICES.md |
| reference tool | `payload-dumper-go` | tools/README.md |

The SHA-256 of **each** operation is compared with the `data_sha256_hash` in the manifest. This is the only proof that the bytes match vivo's payload; the OTA is served by a temporary link.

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
2. reads the last 128 KiB and finds the EOCD record or the zip64 locator when the zip exceeds 4 GiB;
3. reads the central directory and finds the entry (`payload.bin` by default);
4. reads the entry's local header for the exact data offset;
5. downloads those bytes in 64 MiB ranges, appending to `payload.bin.part`;
6. checks the `CrAU` header, the size, then the SHA-256;
7. renames to `payload.bin` only after all checks pass.

A **compressed** entry is refused because a range does not start at a deflate block. `payload.bin` is stored uncompressed in the vivo OTA. A server that ignores `Range` is also refused because its answer returns the whole file, not the requested range.

## 3. `extract-ota.py`: one partition, in Python 3 alone

```sh
python3 hw/vivo/extract-ota.py --payload work/ota/payload.bin --list
python3 hw/vivo/extract-ota.py --payload work/ota/payload.bin \
        --partition system --out work/x/system.img
python3 hw/vivo/extract-ota.py --payload work/ota/payload.bin \
        --partition product --out work/x/product.img --keep-ops
```

The script reads the header, decodes the protobuf manifest with its own decoder (varint, 64-bit, length, 32-bit), then replays the operations:

| Type | Name | Processing |
|---|---|---|
| 0 | `REPLACE` | bytes as they are |
| 1 | `REPLACE_BZ` | standard-library `bz2` |
| 6 | `ZERO` | zeros on the extents |
| 8 | `REPLACE_ZSTD` | command `zstd -d -c` |

Any other type stops with its number: `MOVE`, `BSDIFF`, `SOURCE_COPY` and `SOURCE_BSDIFF` need data that a complete payload does not carry.

The image is created at the declared size (`new_partition_info.size`), so offsets are exact and holes stay zero.

Field numbers come from AOSP `system/update_engine/update_metadata.proto`: `partitions` = 13, `new_partition_info` = 7 (not 10, which is `hash_tree_data_extent`), `operations` = 8, `data_sha256_hash` = 8 (not 4, which is `src_extents`), `block_size` = 3. A wrong number gives no error: it reads an extent instead of a hash, or a block count instead of a size. The test script builds its payload with these numbers, not with the script's own copy, so the test does not confirm itself.

Test payload of 12 KiB: `REPLACE`, `ZERO` and `REPLACE_ZSTD` reproduce the original image (`cmp`); a wrong hash or a `BSDIFF` operation (type 3) exits 1 with the number of the faulty operation.

## 4. What each check proves

| Check | Proves | Does not prove |
|---|---|---|
| `Content-Length` and exact ranges | the server answers by ranges | that the file is complete |
| SHA-256 of `payload.bin` | the bytes match the measured OTA | that the OTA comes from vivo: the hash comes from the same download |
| `data_sha256_hash` per operation | each block is intact | that the manifest is authentic: the metadata signature is **not** checked |
| image size | extents cover the partition | that the image is a valid system |
| `--expect-sha256` | the image is the expected one | the same thing without that option |

The per-operation hash covers the blob **as stored** in the payload (compressed for `REPLACE_ZSTD`). That is what `update_engine` signs and `payload-dumper-go` checks. If the stored blob does not match, the script tries the decompressed content and records which value matched.

## 5. Exit codes

| Tool | Code | Meaning |
|---|---|---|
| `fetch-vivo.sh` | 0 | payload written, hash checked |
| | 1 | a check failed (hash, size, header); the `.part` is kept |
| | 2 | wrong usage, or the server ignores ranges |
| | 3 | a missing tool (`curl`, `python3`, `sha256sum`, `stat`) |
| `extract-ota.py` | 0 | image written, hashes checked |
| | 1 | failed check (operation hash, size, unhandled type) |
| | 2 | wrong usage, or unreadable payload |

## 6. Tools

| Tool | Package | Use |
|---|---|---|
| `curl` | curl | HTTP ranges |
| `python3` | python3 | both scripts |
| `zstd` | zstd | `REPLACE_ZSTD` |
| `sha256sum`, `stat` | coreutils | hashes and sizes |

`payload-dumper-go` remains the build's reference tool; `extract-ota.py` does not replace it. It serves when one partition is needed without Go, and it reports details per operation.

## 7. What stays uncertain

| Point | Reason | How to settle it |
|---|---|---|
| zip64 | the OTA is 13 GB, so zip64; the zip64 path was proven only on a few-KiB non-zip64 zip | run the real download and read the `central directory` line |
| metadata signature | the script does not check the `CrAU` signature and has no vivo key | out of scope: per-operation hashes and the payload SHA256 detect truncation |
| other operation type | a delta OTA would use `BSDIFF` or `SOURCE_COPY` | the script stops with the type number; it does not guess |
| `system` of 9.8 GB | disk and RAM of the runner | extract one partition at a time; `--keep-ops` doubles disk use |
| vivo link | temporary | update it in `docs/DOWNLOAD.md` and the workflow, not in another file |
| the real payload | 12.1 GiB, larger than the writing machine's free space | run `fetch-vivo.sh --part system` once and read the `sha256` line |
| `dump.erofs` on `system.img` | `erofs-utils` absent from the writing machine | run `bash hw/framework-patch/01-extract-jars.sh --image system.img` on the runner |

The images rebuilt by these tools have no record on a phone.
