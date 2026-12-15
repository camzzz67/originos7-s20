# Preflight: the single list before a flash

One tool, `tools/preflight/preflight.sh`, answers one question: **does that zip
have a chance to boot on the S20?** It reads the zip, the `super` image, the
liblp table, the `vendor` and the `system` of the image, and an extracted tree
when it is given one. Each check shows `PASS`, `FAIL` or `WARN`, a one-sentence
reason, and the exact fix. The last line is the only one that counts:

```
NE PAS FLASHER - 1 contrôle(s) bloquant(s) : C13
```

or

```
PRÊT À FLASHER - les 25 contrôles sont verts
```

Exit code: `0` ready to flash, `1` at least one `FAIL`, `2` bad usage. A `FAIL`
on a blocking check stops the flash. Nothing is written on a phone, and the zip
is never modified.

This document does not replace the others: each requirement comes from a file of
the repository, cited in the table of §3. The preflight checks that those files
were applied; it does not repeat why.

---

## 1. Running it

```sh
# 1. a local zip
bash tools/preflight/preflight.sh OriginOS7-S20.zip

# 2. the published zip, in four parts, without downloading it (HTTP range reads)
bash tools/preflight/preflight.sh \
  --part https://…/OriginOS7-S20.zip.part00 \
  --part https://…/OriginOS7-S20.zip.part01 \
  --part https://…/OriginOS7-S20.zip.part02 \
  --part https://…/OriginOS7-S20.zip.part03

# 3. an extracted tree, for the checks that read files
bash tools/preflight/preflight.sh OriginOS7-S20.zip --tree out
```

Options:

| Option | Effect |
|---|---|
| `--tree DIR` | reads `DIR/system`, `DIR/vendor`, `DIR/product`: vendor level, boot trio, vivo services, patched jars, feature files |
| `--part URL` | one part of the published zip; repeat the option in order. The bytes are read by HTTP ranges, nothing is written to disk |
| `--device NAME` | one line of `tools/audit/devices.conf` (default: `S20`) |
| `--conf FILE` | another partition size file (`tools/preflight/selftest-devices.conf` for the tests) |
| `--min-vendor-sdk N` | minimum SDK of the `vendor` (default: `33`, `docs/VENDOR-LEVEL.md` §4) |
| `--min-fcm N` | no effect: no check reads the `target-level` any more |
| `--no-scan` | no read of the content of `super.img`: the content checks turn to `WARN` |
| `--list` | shows the table of checks with its source, without reading a zip |

It needs `bash`, `python3` (3.8 or more) and network access only in `--part`
mode. No other tool is required. `readelf` (package `binutils`) serves the
`C05` check only; without it that check turns to `WARN`.

The repository ships the scripts without the executable bit: call them with
`bash`.

---

## 2. Reading the output

| Mark | Meaning | Blocks the flash |
|---|---|---|
| `PASS` | the check was made, the condition is true | no |
| `FAIL` | the condition is false, **or** it could not be proven on a blocking requirement | yes, exit code 1 |
| `WARN` | the condition is false but the feature does not stop the boot, **or** the check could not be made with the data given | no |

A `WARN` is not a proof. The last line lists the identifiers concerned, for
example:

```
PRÊT À FLASHER - 3 contenu(s) non prouvé(s) : C04, C07, C08
```

Three readings of that case: the image has the right `vendor` level, the table
is good, but the preflight could not open the jars or compare the trio. To close
those three lines, run it again with `--tree out`.

---

## 3. The table of checks

The source of each requirement is in the last column. The same table is in
`tools/preflight/checks.tsv`, and `--list` shows it: the code refuses to run a
check that is not in it.

### 3.1 The zip and the image (checks `Z`)

| ID | Blocks | What is decided | Source of the requirement |
|---|---|---|---|
| Z01 | yes | the zip opens, each entry appears once only | `tools/audit/README.md`, `docs/AUDIT.md` §1 |
| Z02 | yes | the five partition images, `boot.img`, `dtbo.img`, the installer the script names, `images.sha256` and `FLASH-INFO.txt` are present and not empty (or `super.img` and `check-super.sh` for the old installer) | `tools/release/verify-zip.sh`, `assets/updater-script` |
| Z03 | yes | `super.img` fits in the `super` partition (9 437 184 000 bytes) with the build margin (52 MiB) | `docs/AUDIT.md` §1, `ci/build12.sh` (`BUDGET`), `tools/audit/devices.conf` |
| Z04 | yes | `super.img` is a raw image, not a sparse image | `tools/audit/audit-zip.sh` §3 |
| Z05 | yes | the liblp geometry at offset 4096 is valid: magic, size, checksum | `docs/BOOT-PATCHES.md` §4.1, `docs/AUDIT.md` §2 |
| Z06 | yes | the liblp metadata header and the table checksum are valid | `docs/AUDIT.md` §2, AOSP liblp format |
| Z07 | yes | the table declares `system`, `system_ext`, `product`, `vendor` and `odm`, and each partition fits in the image | `docs/VENDOR-LEVEL.md` §0 |
| Z08 | yes | the bytes of the partitions give the SHA-256 written in `images.sha256` | `docs/BOOT-PATCHES.md` §4.1, `tools/release/verify-zip.sh` |
| Z09 | yes | `boot.img` has the Android magic, and fits in the `boot` partition (61 865 984 bytes) | `docs/AUDIT.md` §2, `tools/audit/devices.conf` |
| Z10 | yes | `dtbo.img` has the DTBO magic, and fits in the `dtbo` partition (8 MiB) | `docs/AUDIT.md` §2, `docs/BOOT-DIAG.md` |
| Z11 | yes | the installer writes `super`, `boot`, `dtbo` only, checks each write, checks the model and the size before the first write | `docs/AUDIT.md` §2, `assets/updater-script` |
| Z12 | yes | `FLASH-INFO.txt` and `images.sha256` give the same size as the files of the zip | `tools/release/verify-zip.sh` |

### 3.2 The content that decides the boot (checks `C`)

| ID | Blocks | What is decided | Source of the requirement |
|---|---|---|---|
| C04 | yes | `init`, `libfs_mgr.so`, `libfs_mgr_binder.so` are in the `system` | `docs/BOOT-PATCHES.md` §3 |
| C05 | no | the trio holds together: 64-bit ELF, `SONAME`, libraries required, symbols that `init` asks of `libfs_mgr` | `docs/BOOT-PATCHES.md` §4.3 |
| C06 | yes | `Vivo3rdAlgoService` is no longer in the image | `docs/BOOT-PATCHES.md` §1 patch 4, `hw/boot/targets/vivo-services.tsv` |
| C07 | yes | `services.jar` has `LogicalDisplayMapper.updateLogicalDisplaysLocked()V` patched | `docs/BOOT-PATCHES.md` §1 patch 5 and §4.5 |
| C08 | no | `framework.jar` has `PrebakedSegment.getEffectId()I` patched | `docs/BOOT-PATCHES.md` §1 patch 6 and §4.5 |
| C09 | no | the fingerprint files are in `product` | `hw/fingerprint/coloros-fod/install-product.sh` |
| C10 | no | the display service files are in `product` | `hw/display/force/install.sh` |
| C11 | no | the camera files are in `product` | `hw/camera/gcam/gcam.conf`, `hw/camera/gcam/install.sh` |
| C12 | no | the APNs are in `product` | `hw/network/README.md` |
| C13 | yes | the `vendor` and the `odm` of the zip are the factory images of the `x1s`, sha256 for sha256 | `tools/preflight/stock-images.conf`, `docs/STOCK-VENDOR-X1S.md` §2 |
| C14 | yes | `system/etc/selinux/mapping/30.0.cil` and `30.0.compat.cil` are in the packed `system` image, sha256 for sha256 | `hw/sepolicy/mapping/README.md` |
| C15 | yes | `system/apex/com.android.vndk.v30.apex` is in the packed `system` image, sha256 for sha256 | `docs/VNDK-APEX.md`, `hw/vndk/fetch.sh` |

Why those marks:

- `C07` blocks: without that patch, `system_server` restarts after the boot
  animation (`docs/BOOT-PATCHES.md` §1). It is a loop, not a defect.
- `C08` does not block: without that patch the vibration lasts too long or does
  not stop; the phone boots.
- `C09` to `C12` do not block: the feature is absent, the rest boots.
- `C05` does not block: an incoherent trio shows at `C04` or at boot; `C05`
  says *why* only.

---

## 4. What each check reads exactly

**The zip.** The sizes and the names come from the central directory of the zip.
Nothing is extracted to disk.

**`super.img`.** The preflight reads the 4 KiB of the geometry, then the first
metadata area (two slots of 64 KiB). It takes from it the size and the offset of
each partition, on the 512-byte sector. Checks `Z05` to `Z07` apply to those
bytes.

**The content of the partitions.** One pass on `super.img`, streamed, without a
copy: it computes the SHA-256 of each partition written in `images.sha256`, and
looks for strings in the area of each partition — `Vivo3rdAlgoService`,
`libfs_mgr_binder.so`, the names of the feature files, the APNs. That is what
lets `C06` and `C09` to `C12` answer without an extracted tree. The pass stops
at the end of the last partition: 8.46 GiB for the published zip, about 30 s
measured on the test machine.

**The tree (`--tree`).** `C04` and `C05` read the three files of the trio
(`readelf` for the symbols). `C06` looks at the two paths of `Vivo3rdAlgoService`.
`C07` and `C08` go through the tool of the repository:
`hw/boot/verify-boot-kit.sh --tree DIR`, which reads `.boot-kit/applied.tsv` and
the DEX again. `C09` to `C12` check the presence of the installed files.

**What the text scan cannot do.** Some `build.prop` of a Samsung image are not
readable as continuous text: part of the lines is in an area that the scan does
not recognise. The preflight then says `WARN`, never `PASS`.

**Three checks removed.** `C01`, `C02` and `C03` asked for a `vendor` of level 7
at least. They are no longer in `checks.tsv`. The VINTF level is not a boot
check: the `y2s` reference boots with a level 4 `vendor` and a system without a
level 4 matrix (`docs/STOCK-VENDOR-X1S.md` §5). The refusal of `checkvintf` came
from a level 4 matrix without a `level` attribute; it is treated at the source,
in `hw/vintf/compatibility_matrix.4.xml`, and `ci/portprops.sh` now refuses a
file without `level="4"`.

---

## 5. The real tests

### 5.1 The published zip, `v0.1.0-pre` (code of 12 December 2026)

**The published zip was no longer downloadable at the time of the test.** On
2026-12-12 at 23:18, the `v0.1.0-pre` release existed: four parts,
7 607 841 539 bytes in total. At 23:25, an automatic rebuild (`Build Origin OS 7
for S20`) removed it; at 23:50 it was still not published again and the gofile
copy refuses the API without a premium account. The published bytes therefore
could not be read again.

Replacement test, with the published bytes that are still available
(`base-v1.0.0`). A ROM zip was rebuilt to be identical to the one of the
release on everything that decides the boot:

| Part | Origin |
|---|---|
| `vendor.img`, `odm.img` | published bytes of `OriginOS7-base-x1s.zip` (`vendor` sha256 `1c08aef3…`) |
| `boot.img`, `dtbo.img` | published bytes of the same package |
| liblp table of `super.img` | offsets and sizes measured in `docs/VENDOR-LEVEL.md` §0 |
| `check-super.sh`, `updater-script` | repository files (`assets/`) |
| `system`, `system_ext`, `product` | filled with zeros, plus the names of the feature files, so that `C04` and `C09` to `C12` can answer |

```sh
bash tools/preflight/preflight.sh /tmp/ROM-S20-vendor-reel.zip
```

Real result:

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

That output is the one of the code of 12 December: `C01` to `C03` still existed.
Since then, the three checks are removed and the level 4 matrix is shipped with
`level="4"`. The same zip therefore produces no `C02` line any more; the content
`WARN` stay, and `--tree` closes them.

The refusal had one precise cause: `hw/vintf/compatibility_matrix.4.xml` had no
`level` attribute. `checkDeprecation()` keeps only the matrices whose level is
equal to the one of the `vendor` (`system/libvintf/VintfObject.cpp:1009-1016`);
filling a matrix without a level happens later, in `combine()`
(`CompatibilityMatrix.cpp:348-352`). The attribute is now present, and
`ci/portprops.sh` refuses a file that loses it.

That test found two defects in the code, fixed since: the checksum of the
partitions counted 4 KiB twice, and the DTBO magic was read in the wrong byte
order. A made-up test zip would have shown neither.

### 5.1b The `--part` mode (published zip in four parts)

The same zip was cut in four parts, served by a local server that answers
`Range` requests, then read by URL:

```sh
bash tools/preflight/preflight.sh --part http://127.0.0.1:8765/p00 \
  --part http://127.0.0.1:8765/p01 --part http://127.0.0.1:8765/p02 \
  --part http://127.0.0.1:8765/p03
# source: 4 part(s) read by HTTP ranges, 937.7 Mio; nothing is written to disk
# 17 PASS, 1 FAIL, 5 WARN — NE PAS FLASHER - C02, identique au fichier local
# (même code du 12 décembre ; C02 n'existe plus)
```

30 seconds, no byte written to disk.

### 5.2 A zip without `vendor`

Made with `tools/preflight/make-fixtures.py`, without the `vendor` partition,
judged with the real sizes of the S20 (`--device S20`):

```
16 PASS, 1 FAIL, 6 WARN
NE PAS FLASHER - 1 contrôle(s) bloquant(s) : Z07
```

The line that refuses:

```
FAIL  Z07  the super table has no vendor partition
            -> the port needs system, system_ext, product, vendor and odm;
               a zip without vendor cannot boot
```

### 5.3 The fixtures of the automatic test

```sh
bash tools/preflight/selftest.sh
# each line says ok or FAIL, the last one counts them
```

Eleven made-up zips, all judged with `--device TEST`: good, without `vendor`,
`vendor` from another source, vivo service still present, `super` too big,
`boot` missing, `dtbo` without magic, broken liblp geometry, sparse `super`,
installer that writes on `modem`, truncated zip. The "good" zip and the tree
carry a `vendor` that declares `target-level="4"`, the factory level of the
`x1s`: they must pass, and that is the non-regression test of the VINTF level. Then a
`vendor` whose hash is not the one of the factory images (`C13` fails) and a
corrupted mapping file (`C14` fails).

---

## 6. What the green light does not prove

1. **The preflight reads bytes.** It does not show that a kernel takes over on
   the phone.
2. **A `WARN` is not proven.** The identifiers are listed at the end of the
   output.
3. **The content is read by patterns, not by file system.** A readable value is
   a proof; an absent value can only mean that the scan cannot read the file.
   The check says so.
4. **SELinux is not checked**: an extracted tree loses the extended attributes.
   See `docs/BOOT-PATCHES.md` §8.
5. **The preflight does not replace `tools/audit/audit-zip.sh`**: that one
   judges the installer line by line and simulates the writes. The preflight
   judges the content of the image. The two are complementary, and the preflight
   takes the installer checks that decide the boot.

---

## 7. Files

| File | Role |
|---|---|
| `preflight.sh` | entry point, checks `python3`, runs the engine |
| `preflight.py` | the checks: zip, liblp, scan, tree, report |
| `checks.tsv` | the table of checks and the source of each requirement |
| `make-fixtures.py` | makes the test zips, with a real liblp table |
| `selftest.sh` | plays the eleven zips and the two trees, checks codes and patterns |
| `selftest-devices.conf` | the partition sizes of the small `TEST` device |
