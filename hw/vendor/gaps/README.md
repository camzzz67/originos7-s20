# `hw/vendor/gaps/`: compare VINTF and fix blocking entries

Tools in this folder, no dependencies: Python 3.8 only. None calls `readelf`, `objdump` or `zipalign`: ELF analysis is done in Python.

Measured results, tables and limits are in [docs/VENDOR-GAPS.md](../../../docs/VENDOR-GAPS.md). Nothing here has been flashed.

## `vintf_matrix.py`: comparison in four directions

```sh
python3 hw/vendor/gaps/vintf_matrix.py \
    --device-matrix      vendor/etc/vintf/compatibility_matrix.xml \
    --device-manifest    vendor/etc/vintf/manifest.xml \
    --framework-manifest system/etc/vintf/manifest.xml \
    --framework-matrix   system/etc/vintf/compatibility_matrix.7.xml \
    --vendor-root        vendor/ --device-level 7 \
    --json report.json --check
```

A manifest path also loads `<folder>/manifest/*.xml`, so fragments are included without an extra option.

| Direction | Reading | Weight |
|---|---|---|
| 1 | device matrix requires; system manifest must serve | blocking when checked |
| 2 | framework matrix requires; `vendor` manifest must declare | blocking when checked |
| 3 | system serves; `vendor` does not request | warning |
| 4 | `vendor` declares; no file serves the HAL | warning |

`--check` exits 1 as soon as an entry in direction 1 or 2 is missing.

The level filter follows `VintfObject::filterHalsByDeviceManifestLevel`: a manifest entry whose `max-level` is below the device level, or whose `min-level` is above it, is not served to this device. Without this, `android.hidl.memory` or `android.system.wifi.keystore` would be counted as missing by mistake.

Matching rules (AOSP, `match-rules`): same name, same major version, minor version greater or equal, same interface, same instance. `<regex-instance>` and version ranges (`1.0-2`, `3.0,4.0`) are handled. For AIDL, `<version>` carries the version and an `fqname` without a version counts as 1.

## `fix-vendor-matrix.py`: the fix

```sh
# 1. read, write nothing. Exits 3 if a blocking entry remains.
python3 hw/vendor/gaps/fix-vendor-matrix.py \
    --matrix vendor/etc/vintf/compatibility_matrix.xml \
    --framework-manifest system/etc/vintf/manifest.xml \
    --device-manifest vendor/etc/vintf/manifest.xml --check

# 2. apply: optional="true" on each blocking entry
python3 hw/vendor/gaps/fix-vendor-matrix.py ... --apply --mode optional

# 3. remove blocks instead of making them optional
python3 hw/vendor/gaps/fix-vendor-matrix.py ... --apply --mode remove

# 4. revert
python3 hw/vendor/gaps/fix-vendor-matrix.py --matrix vendor/etc/vintf/compatibility_matrix.xml --revert
```

- `--check` is the default and never modifies the file.
- `--apply` writes `<file>.orig` and `<file>.gapfix.json` (hashes before and after, mode, exact list of changed entries).
- Read-back after writing: valid XML, expected entry count, changed set equal to the planned set, no other entry touched.
- `--expect "a, b, c"` refuses to write if the changed list is not exactly that list.
- `--revert` restores the original and checks its sha256.
- `--manifest` accepts only `--mode remove`: a manifest entry cannot be `optional`.

Exit codes: 0 nothing to do or done; 1 usage or file error; 2 verification failed; 3 blocking entries remain (`--check`).

## `serve-required.py`: serve first, remove after

```sh
ARGS="--matrix vendor/etc/vintf/compatibility_matrix.xml \
      --device-manifest  vendor/etc/vintf/manifest.xml \
      --framework-manifest system/etc/vintf/manifest.xml \
      --framework-root   <extracted system> \
      --vendor-root      <extracted vendor>"

python3 hw/vendor/gaps/serve-required.py $ARGS --list     # decisions + proof
python3 hw/vendor/gaps/serve-required.py $ARGS --check    # default, exits 3 if change needed
python3 hw/vendor/gaps/serve-required.py $ARGS --apply
python3 hw/vendor/gaps/serve-required.py --matrix … --revert
```

For each `required` entry in the matrix, in order: **serve** (the system offers it), **replace** (same name, interface and instance at another version: `<version>` is rewritten to the offered one), **remove** (explicit refusal in a binary, instance absent from every manifest, or no implementation).

The risk of each removal comes from the real `DT_NEEDED` entries of the `vendor` tree. The tool names the files that link the interface and writes either "retiree, sans consequence pour X" or "retiree, casse probablement X (fichiers)".

Guards: `--apply` requires `--framework-root` (or `--system-img`). Before writing, it reads the result back (XML, entry count, replaced version really offered, no other entry touched, no entry still required without a service). It keeps `<file>.orig` and writes `<file>.serve-required.json`. `--revert` checks the sha256.

### Read images without extracting 8 GB

`--system-img` and `--vendor-img` accept EROFS images directly. The tool writes only the small VINTF XML files into a temporary folder; binaries and libraries are read in place, never copied.

```sh
# the three phone images, without extracting anything
python3 hw/vendor/gaps/serve-required.py \
    --system-img work/system.img --system-img work/system_ext.img \
    --vendor-img work/vendor/vendor.img --check

# --matrix, --device-manifest and --framework-manifest become unnecessary:
# they are read from the images. If given, they still take precedence.
```

| Option | Meaning |
|---|---|
| `--system-img IMG` | system image; repeatable (`system.img`, `system_ext.img`) |
| `--vendor-img IMG` | `vendor` image, which also provides the device matrix and manifest |

The reader is pure Python. zstd blocks need the `zstd` command; LZ4 blocks need nothing. ext4 is not read, and the tool reports it. Measured on 2026-12-13: 51 s on 9.8 GB + 0.36 GB + 0.25 GB of images, same verdict as on extracted trees.

## `boot-services.tsv` and `apply-gaps.sh`: boot configuration

The list, then the script that writes it. The list applies nothing; the script decides nothing. Each row has `serve`, `replace` or `remove`, the entry, the version and the reason with its source file.

```sh
bash hw/vendor/gaps/apply-gaps.sh --check  --tree <extracted vendor>   # exits 3 if a change is needed
bash hw/vendor/gaps/apply-gaps.sh --apply  --tree <extracted vendor>   # keeps <matrix>.orig, writes JSON state
bash hw/vendor/gaps/apply-gaps.sh --revert --tree <extracted vendor>   # restores original, checks sha256

# the image cannot be changed in place: --check reads inside it, --apply writes elsewhere
bash hw/vendor/gaps/apply-gaps.sh --check --vendor-img vendor.img \
    --system-img system.img --system-img system_ext.img
bash hw/vendor/gaps/apply-gaps.sh --apply --vendor-img vendor.img --out out/vendor
```

Idempotent: a second `--apply` writes `RIEN A CHANGER`. A `remove` row whose entry already disappeared is normal; a `serve` or `replace` row that cannot find its entry stops everything without writing. Details are in [docs/VENDOR-BOOT-SERVICES.md](../../../docs/VENDOR-BOOT-SERVICES.md).

## Tests

```sh
python3 hw/vendor/gaps/test-serve-required.py      # 9 tests, no file required
```

They cover the two false positives fixed on 2026-12-13: a binary that names a package is not a server (`aee_aed`, `surfaceflinger`), and a binary refusal takes precedence over the manifest offer (`hidl.token`).

## Limits

The fix creates no HAL, does not change `target-level`, and touches neither versions, interfaces nor comments. It also does not replace the SELinux policy or the `super` table.
