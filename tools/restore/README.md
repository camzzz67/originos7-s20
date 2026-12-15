# tools/restore

Builds the restore zip for the Galaxy S20 (x1s): one partition, `super`, with
the phone's table restored — five partitions at their stock sizes with no data
in them. A ROM zip can install again afterward.

Guide: [docs/RESTORE-PARTITIONS.md](../../docs/RESTORE-PARTITIONS.md).

| File | Role |
|---|---|
| `make-stock-super.py` | write the liblp `super` image: five partitions at stock sizes, one `zero` extent each |
| `make-empty-super.py` | write a liblp table with no partitions; the zip no longer uses it |
| `build-restore-zip.sh` | build the zip, read the table back with `tools/super/lp-read.py`, then write `check-super.sh`, `images.sha256` and `FLASH-INFO.txt` |
| `update-binary` | shell installer: model, digest, size, backup, write, read-back |
| `updater-script` | placeholder file, not executed (like `hw/magisk/zip`) |
| `selftest.sh` | phone-free test: refusals and successful install |
| `RELEASE` | tag published by `.github/workflows/restore-zip.yml` |

The five table sizes (`system` 7 258 865 664, `system_ext` 357 175 296,
`product` 391 098 368, `vendor` 1 072 431 104, `odm` 540 672) are those of
`rom-v1`, in `hw/partitions/device-layout.tsv`. This is not a proven factory
table: the only certain table is the phone's, read with
`lpdump --slot 0 /dev/block/by-name/super`.

## Build

```sh
bash tools/restore/build-restore-zip.sh
```

The zip goes to `out/OriginOS7-restore-super-x1s.zip`. Timestamps are fixed
before `zip -X -9`, so two builds from the same files produce the same file.

## Verify

```sh
bash tools/audit/audit-zip.sh --deep out/OriginOS7-restore-super-x1s.zip
bash tools/preflight/preflight.py out/OriginOS7-restore-super-x1s.zip
sh tools/restore/selftest.sh
```

The audit also reads zips with a shell `update-binary`, such as this one, under
the same rules as an edify zip: allowed targets, result checks, size check
before writing, model check, and read-back after writing.
