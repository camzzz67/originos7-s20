# Preflight before a flash

`tools/preflight/preflight.sh` checks whether a zip can boot on the S20. It reads
the zip, `super` image, liblp table, `vendor` and `system` content, and an
extracted tree when provided. Each check prints `PASS`, `FAIL` or `WARN` with a
one-sentence reason and the fix. The final line is the verdict:

```
NE PAS FLASHER - 1 contrôle(s) bloquant(s) : C13
```

or:

```
PRÊT À FLASHER - les 25 contrôles sont verts
```

Exit code: `0` ready to flash, `1` at least one `FAIL`, `2` bad usage. A `FAIL`
on a blocking check stops the flash. The tool writes nothing to a phone and does
not modify the zip.

## 1. Running it

```sh
# local zip
bash tools/preflight/preflight.sh OriginOS7-S20.zip

# published zip in four parts, without downloading it (HTTP range reads)
bash tools/preflight/preflight.sh \
  --part https://…/OriginOS7-S20.zip.part00 \
  --part https://…/OriginOS7-S20.zip.part01 \
  --part https://…/OriginOS7-S20.zip.part02 \
  --part https://…/OriginOS7-S20.zip.part03

# extracted tree for checks that read files
bash tools/preflight/preflight.sh OriginOS7-S20.zip --tree out
```

Options:

| Option | Effect |
|---|---|
| `--tree DIR` | read `DIR/system`, `DIR/vendor`, `DIR/product`: vendor level, boot trio, vivo services, patched jars, feature files |
| `--part URL` | one part of the published zip; repeat in order; bytes are read by HTTP ranges, nothing written to disk |
| `--device NAME` | one line of `tools/audit/devices.conf` (default `S20`) |
| `--conf FILE` | another partition size file (`tools/preflight/selftest-devices.conf` for tests) |
| `--min-vendor-sdk N` | minimum vendor SDK (default `33`, `docs/VENDOR-LEVEL.md` §4) |
| `--min-fcm N` | no effect; no check reads `target-level` now |
| `--no-scan` | do not read `super.img` content; content checks become `WARN` |
| `--list` | show checks and sources without reading a zip |

Requirements: `bash`, `python3` 3.8 or later, and network access only in `--part`
mode. `readelf` (package `binutils`) serves `C05` only; without it, `C05` becomes
`WARN`. The repository does not set the executable bit; call with `bash`.

## 2. Reading the output

| Mark | Meaning | Blocks flash |
|---|---|---|
| `PASS` | check ran and passed | no |
| `FAIL` | condition false, or a blocking requirement could not be proven | yes, exit code 1 |
| `WARN` | condition false for a non-blocking feature, or check could not run with the given data | no |

A `WARN` is not proof. The final line lists the identifiers, for example:

```
PRÊT À FLASHER - 3 contenu(s) non prouvé(s) : C04, C07, C08
```

In that case the vendor level and table are valid, but preflight could not open
the jars or compare the trio. Rerun with `--tree out` to resolve those lines.

## 3. Checks

The same table is in `tools/preflight/checks.tsv` and shown by `--list`. The
script refuses a check absent from that file.

### 3.1 Zip and image (`Z` checks)

| ID | Blocks | What it decides | Source |
|---|---|---|---|
| Z01 | yes | zip opens; each entry appears once | `tools/audit/README.md`, `docs/AUDIT.md` §1 |
| Z02 | yes | five partition images, `boot.img`, `dtbo.img`, named installer, `images.sha256`, `FLASH-INFO.txt` present and non-empty (or `super.img` and `check-super.sh` for the old installer) | `tools/release/verify-zip.sh`, `assets/updater-script` |
| Z03 | yes | `super.img` fits in `super` (9 437 184 000 bytes) with the 52 MiB build margin | `docs/AUDIT.md` §1, `ci/build12.sh` (`BUDGET`), `tools/audit/devices.conf` |
| Z04 | yes | `super.img` is raw, not sparse | `tools/audit/audit-zip.sh` §3 |
| Z05 | yes | liblp geometry at offset 4096 is valid: magic, size, checksum | `docs/BOOT-PATCHES.md` §4.1, `docs/AUDIT.md` §2 |
| Z06 | yes | liblp metadata header and table checksum are valid | `docs/AUDIT.md` §2, AOSP liblp |
| Z07 | yes | table declares `system`, `system_ext`, `product`, `vendor`, `odm`, and each fits in the image | `docs/VENDOR-LEVEL.md` §0 |
| Z08 | yes | partition bytes match SHA-256 in `images.sha256` | `docs/BOOT-PATCHES.md` §4.1, `tools/release/verify-zip.sh` |
| Z09 | yes | `boot.img` has Android magic and fits `boot` (61 865 984 bytes) | `docs/AUDIT.md` §2, `tools/audit/devices.conf` |
| Z10 | yes | `dtbo.img` has DTBO magic and fits `dtbo` (8 MiB) | `docs/AUDIT.md` §2, `docs/BOOT-DIAG.md` |
| Z11 | yes | installer writes only `super`, `boot`, `dtbo`; checks each write, model and size before first write | `docs/AUDIT.md` §2, `assets/updater-script` |
| Z12 | yes | `FLASH-INFO.txt` and `images.sha256` give the same sizes as zip files | `tools/release/verify-zip.sh` |

### 3.2 Boot content (`C` checks)

| ID | Blocks | What it decides | Source |
|---|---|---|---|
| C04 | yes | `init`, `libfs_mgr.so`, `libfs_mgr_binder.so` are in `system` | `docs/BOOT-PATCHES.md` §3 |
| C05 | no | trio is coherent: 64-bit ELF, `SONAME`, required libraries, symbols `init` requests from `libfs_mgr` | `docs/BOOT-PATCHES.md` §4.3 |
| C06 | yes | `Vivo3rdAlgoService` is absent | `docs/BOOT-PATCHES.md` §1 patch 4, `hw/boot/targets/vivo-services.tsv` |
| C07 | yes | `services.jar` has `LogicalDisplayMapper.updateLogicalDisplaysLocked()V` patched | `docs/BOOT-PATCHES.md` §1 patch 5 and §4.5 |
| C08 | no | `framework.jar` has `PrebakedSegment.getEffectId()I` patched | `docs/BOOT-PATCHES.md` §1 patch 6 and §4.5 |
| C09 | no | fingerprint files are in `product` | `hw/fingerprint/coloros-fod/install-product.sh` |
| C10 | no | display service files are in `product` | `hw/display/force/install.sh` |
| C11 | no | camera files are in `product` | `hw/camera/gcam/gcam.conf`, `hw/camera/gcam/install.sh` |
| C12 | no | APNs are in `product` | `hw/network/README.md` |
| C13 | yes | `vendor` and `odm` are factory `x1s` images, SHA256 for SHA256 | `tools/preflight/stock-images.conf`, `docs/STOCK-VENDOR-X1S.md` §2 |
| C14 | yes | `system/etc/selinux/mapping/30.0.cil` and `30.0.compat.cil` are in packed `system`, SHA256 for SHA256 | `hw/sepolicy/mapping/README.md` |
| C15 | yes | `system/apex/com.android.vndk.v30.apex` is in packed `system`, SHA256 for SHA256 | `docs/VNDK-APEX.md`, `hw/vndk/fetch.sh` |

Why checks block or warn:

- `C07` blocks: without the patch, `system_server` restarts after boot animation
  (`docs/BOOT-PATCHES.md` §1).
- `C08` does not block: without it, vibration lasts too long or does not stop; the
  phone boots.
- `C09` to `C12` do not block: the feature is absent, the rest boots.
- `C05` does not block: an incoherent trio shows at `C04` or boot; `C05` explains
  why.

## 4. What each check reads

The zip: sizes and names come from the central directory. Nothing is extracted to
disk.

`super.img`: preflight reads 4 KiB of geometry, then the first metadata area (two
slots of 64 KiB). It reads each partition size and offset in 512-byte sectors.
`Z05` to `Z07` apply to those bytes.

Partition content: one streamed pass over `super.img` without copying. It
computes each partition SHA-256 for `images.sha256` and scans each partition for
`Vivo3rdAlgoService`, `libfs_mgr_binder.so`, feature file names and APNs. This lets
`C06` and `C09` to `C12` answer without a tree. The pass stops at the end of the
last partition: 8.46 GiB for the published zip, about 30 s measured on the test
machine.

The tree (`--tree`): `C04` and `C05` read the three trio files (`readelf` for
symbols). `C06` checks the two `Vivo3rdAlgoService` paths. `C07` and `C08` call
`hw/boot/verify-boot-kit.sh --tree DIR`, which reads `.boot-kit/applied.tsv` and
the DEX again. `C09` to `C12` check installed files.

Text scan limit: some Samsung `build.prop` files are not continuous text because
part of the lines lies outside the scanned area. Preflight then reports `WARN`,
never `PASS`.

Three checks removed: `C01`, `C02` and `C03` required a vendor of level 7 or
more. They are no longer in `checks.tsv`. The VINTF level is not a boot check:
the `y2s` reference boots with a level 4 vendor and a system without a level 4
matrix (`docs/STOCK-VENDOR-X1S.md` §5). The `checkvintf` refusal came from a
level 4 matrix without a `level` attribute. It is fixed in
`hw/vintf/compatibility_matrix.4.xml`, and `ci/portprops.sh` refuses a file
without `level="4"`.

## 5. Recorded tests

### 5.1 Published zip `v0.1.0-pre` (code of 12 December 2026)

The published zip was no longer downloadable when tested. On 2026-12-12 at 23:18,
release `v0.1.0-pre` existed in four parts totaling 7 607 841 539 bytes. At 23:25,
an automatic rebuild (`Build Origin OS 7 for S20`) removed it. At 23:50 it was
still unpublished, and the gofile copy refused the API without a premium account.

A replacement zip was rebuilt with the published bytes still available
(`base-v1.0.0`) and identical values for everything deciding boot:

| Part | Origin |
|---|---|
| `vendor.img`, `odm.img` | published bytes of `OriginOS7-base-x1s.zip` (`vendor` SHA256 `1c08aef3…`) |
| `boot.img`, `dtbo.img` | published bytes of the same package |
| liblp table of `super.img` | offsets and sizes measured in `docs/VENDOR-LEVEL.md` §0 |
| `check-super.sh`, `updater-script` | repository files (`assets/`) |
| `system`, `system_ext`, `product` | zeros plus the names of feature files, so `C04` and `C09` to `C12` answer |

```sh
bash tools/preflight/preflight.sh /tmp/ROM-S20-vendor-reel.zip
```

Recorded output:

```
PASS  Z03  super.img is 8.74 Gio, 48.0 Mio free in the super partition
PASS  Z06  liblp metadata valid at offset 12288 (version 10.0), table checksum matches
PASS  Z07  5 partitions: system 6.76 Gio, system_ext 340.6 Mio, product 373.0 Mio, vendor 1022.8 Mio, odm 540672 octets
PASS  Z08  4 hash(es) match images.sha256
WARN  C01  no ro.vendor.build.version.sdk in the vendor bytes
FAIL  C02  the VINTF manifest declares target-level 4, the system keeps no matrix below 7
WARN  C03  non prouvé: no ro.vendor.api_level in the vendor bytes

17 PASS, 1 FAIL, 5 WARN
NE PAS FLASHER - 1 contrôle(s) bloquant(s) : C02
```

That output came from the 12 December code, which still had `C01` to `C03`. The
three checks are removed and the level 4 matrix ships with `level="4"`. The same
zip therefore produces no `C02`; content `WARN` lines remain and `--tree` closes
them.

The refusal had one cause: `hw/vintf/compatibility_matrix.4.xml` had no `level`
attribute. `checkDeprecation()` keeps only matrices whose level equals the vendor
level (`system/libvintf/VintfObject.cpp:1009-1016`); filling a matrix without a
level happens later in `combine()`
(`CompatibilityMatrix.cpp:348-352`). The attribute is present now, and
`ci/portprops.sh` refuses a file that loses it.

The test found two code defects, fixed since: partition checksums counted 4 KiB
twice, and DTBO magic was read in the wrong byte order.

### 5.2 `--part` mode

The same zip was cut into four parts, served by a local server answering `Range`
requests, and read by URL:

```sh
bash tools/preflight/preflight.sh --part http://127.0.0.1:8765/p00 \
  --part http://127.0.0.1:8765/p01 --part http://127.0.0.1:8765/p02 \
  --part http://127.0.0.1:8765/p03
# source: 4 part(s) read by HTTP ranges, 937.7 Mio; nothing is written to disk
# 17 PASS, 1 FAIL, 5 WARN — NE PAS FLASHER - C02, identique au fichier local
# (même code du 12 décembre ; C02 n'existe plus)
```

Time: 30 seconds; no byte written to disk.

### 5.3 Zip without `vendor`

Made with `tools/preflight/make-fixtures.py` and judged with S20 sizes
(`--device S20`):

```
16 PASS, 1 FAIL, 6 WARN
NE PAS FLASHER - 1 contrôle(s) bloquant(s) : Z07
```

Refusal line:

```
FAIL  Z07  the super table has no vendor partition
            -> the port needs system, system_ext, product, vendor and odm;
               a zip without vendor cannot boot
```

### 5.4 Automatic fixtures

```sh
bash tools/preflight/selftest.sh
# each line says ok or FAIL, the last one counts them
```

Eleven made-up zips, all judged with `--device TEST`: good; missing `vendor`;
`vendor` from another source; vivo service present; `super` too large; missing
`boot`; `dtbo` without magic; broken liblp geometry; sparse `super`; installer
writing `modem`; truncated zip. The good zip and tree carry a `vendor` declaring
`target-level="4"`, the factory `x1s` level, as a non-regression test. Then a
vendor with a non-factory hash (`C13` fails) and a corrupted mapping file (`C14`
fails).

## 6. Limits

1. Preflight reads bytes. It does not prove that a kernel takes over on the
   phone.
2. A `WARN` is not proven; the identifiers are listed at the end.
3. Content is read by patterns, not through a file system. A readable value is
   proof; an absent value can mean the scan cannot read the file.
4. SELinux labels are not checked: an extracted tree loses extended attributes.
   See `docs/BOOT-PATCHES.md` §8.
5. Preflight does not replace `tools/audit/audit-zip.sh`, which checks the
   installer line by line and simulates writes. Preflight checks image content and
   the installer checks that decide boot.

## 7. Files

| File | Role |
|---|---|
| `preflight.sh` | entry point, checks `python3`, runs the engine |
| `preflight.py` | checks: zip, liblp, scan, tree, report |
| `checks.tsv` | check table and source of each requirement |
| `make-fixtures.py` | builds test zips with a real liblp table |
| `selftest.sh` | runs eleven zips and two trees, checks codes and patterns |
| `selftest-devices.conf` | partition sizes of the small `TEST` device |
