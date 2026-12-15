# Documentation index

The pages of `docs/` are grouped by theme, `INDEX.md` included. No page has been
removed: outdated pages and duplicates stay in place, marked in the "Note"
column. A broken link would be an index defect, not a reason to drop a page.

Notes:

- **reference**: up to date, and authoritative on its subject.
- **duplicate**: covers another page. The page named there stays the reference.
- **outdated**: contradicts a file of the repository. Read it for history.
- **English**: text in English.
- **French**: text still in French (section 7).
- **release**: numbers and links managed by the release work.

## 1. Installation, flash and rollback

| Page | Subject | Note |
|---|---|---|
| [`INSTALL.md`](INSTALL.md) | flash method, rollback, partitions written | **English**, **reference**. Numbers of the zip in `DOWNLOAD.md` §0b, partition sizes in `FLASH-INFO.txt` inside the zip. Real order: `super` whole, then `boot`, then `dtbo`. |
| [`INSTALL-FR.md`](INSTALL-FR.md) | guide for the phone alone, without a PC | **French**, **reference**. Its chapter 0 dates from 13 December 2026. |
| [`INSTALL-ES.md`](INSTALL-ES.md) | the same guide in Spanish | **Spanish**. Same steps, same file names. |
| [`QUE-FAIRE-SI-CA-NE-DEMARRE-PAS.md`](QUE-FAIRE-SI-CA-NE-DEMARRE-PAS.md) | what to do when the phone does not boot, TWRP, Odin | **English**, **reference**. Chapter 11 gives the error codes of the installer and its internal codes. |
| [`RESTORE-PARTITIONS.md`](RESTORE-PARTITIONS.md) | restore zip for the original `super` table | **English**, **reference**. Its zip is 69 622 bytes, sha256 `7ea78178…`. |
| [`PARTITIONS.md`](PARTITIONS.md) | sizes of `boot` and `super` on the `x1s`, sources, CSC, revision, the 4 MiB gap | **English**, **reference**. Partition 61 865 984 bytes; build ships a `boot` of 44 994 560 bytes (`kernel/boot-pinned.txt`). |
| [`BASE.md`](BASE.md) | put the ArtisanROM base back from TWRP | **English**, **reference**. Three-step order and when to skip a step. |
| [`FLASH-MODE.md`](FLASH-MODE.md) | write each partition to its device, without rewriting `super` | **English**, **reference**. Codes `E1000` to `E1020`, `restore.sh` codes 20 to 29. |
| [`FLASH-MODE-PROCEDURE.md`](FLASH-MODE-PROCEDURE.md) | TWRP procedure, rollback and limits of `hw/flash/` | **English**, **partial duplicate** of `FLASH-MODE.md`. |
| [`PREFLIGHT.md`](PREFLIGHT.md) | list of checks before a flash | **English**, **reference**. Verdict lines stay in French, as the script prints them. |
| [`DOWNLOAD.md`](DOWNLOAD.md) | links, sizes and hashes of the release | **release**: rewritten by `tools/release/update-docs.sh`. Do not edit by hand. |
| [`PC-TEST.md`](PC-TEST.md) | test and flash from a PC over USB | **English**, **reference**. Tool outputs stay in French, as the scripts print them. |
| [`AUDIT.md`](AUDIT.md) | installer audit: what the zip writes | **English**, **reference**. Verdict PASS on the script, REFUS on the published zip: risks R1 and R2 open. |

## 2. Diagnosis

| Page | Subject | Note |
|---|---|---|
| [`BOOT-DIAG.md`](BOOT-DIAG.md) | collect the evidence of a failed boot, verdict | **English**, **reference**. §19 to §21 hold the camera measurement. |
| [`DIAG.md`](DIAG.md) | diagnosis from a PC with `adb`, one file | **English**, **reference**. The report keeps the French labels the script prints. |
| [`DIAGNOSTIC-PREMIER-BOOT.md`](DIAGNOSTIC-PREMIER-BOOT.md) | diagnosis of the first boot on the `PD2609` base | **English**, **duplicate** of `BOOT-DIAG.md` and `DIAG.md`; the scripts live in `tools/boot-diag/`. |
| [`DIAGNOSTIC-PREMIER-BOOT-KERNEL.md`](DIAGNOSTIC-PREMIER-BOOT-KERNEL.md) | appendix: kernel, EROFS LZ4, pstore, limits, scripts by hash | **English**, appendix of the page above. |
| [`TESTING.md`](TESTING.md) | test the first boot, logs, rollback | **English**, **reference**. Menu names stay in French. |
| [`SEPOLICY-PROBE.md`](SEPOLICY-PROBE.md) | SELinux measurement at first boot | **English**, **reference**. |
| [`VERIFY.md`](VERIFY.md) | one command that proves the repository still works | **English**, **reference**. Summary block stays in French. |

## 3. Features and port state

| Page | Subject | Note |
|---|---|---|
| [`ETAT-DES-FONCTIONS.md`](ETAT-DES-FONCTIONS.md) | state of each feature, with the evidence | **English**, **reference**. |
| [`STATUS.md`](STATUS.md) | short state table and partition budget | **English**, **partial duplicate** of `ETAT-DES-FONCTIONS.md`. |
| [`FEATURES.md`](FEATURES.md) | the same table, feature by feature | **English**. Older list; `ETAT-DES-FONCTIONS.md` stays the reference. |
| [`FEASIBILITY.md`](FEASIBILITY.md) | feasibility, realistic / hard / unrealistic | **English**, **outdated**: forecasts of 12 December. |
| [`CAMERA.md`](CAMERA.md) | camera: what the vendor serves, what the system asks, GCam | **English**, **reference**. HIDL provider 2.6, no AIDL provider; section 6 gives the way forward and the ten libraries it needs. |
| [`FINGERPRINT.md`](FINGERPRINT.md) | fingerprint: Samsung HAL, vivo framework, plans A/B/C | **English**, **reference**. |
| [`FINGERPRINT-FEASIBILITY.md`](FINGERPRINT-FEASIBILITY.md) | fingerprint: measured inventory of both images, the one missing library, the verdict | **English**, **reference**: what the images really contain, read on 14 December. |
| [`TELEPHONIE.md`](TELEPHONIE.md) | telephony: HIDL or AIDL under Android 17 | **English**, **reference**. Corrects `HAL-HIDL-ET-AIDL.md` sections 5 and 7. |
| [`AFFICHAGE-HIDL.md`](AFFICHAGE-HIDL.md) | HIDL 2.3 composer accepted by Android 17 | **English**, **reference**. |
| [`DISPLAY.md`](DISPLAY.md) | 120 Hz, brightness, colours, AOD | **English**, **reference**. |
| [`UI.md`](UI.md) | interface: "About", blur, animations | **English**, **reference**. |
| [`CORE.md`](CORE.md) | sound, sensors, torch, vibration, USB | **English**, **reference**. |
| [`NETWORK.md`](NETWORK.md) | network, mobile data, French APNs | **English**, **reference**. |
| [`LOOK.md`](LOOK.md) | plan B: the OriginOS look on an AOSP base | **English**, **reference**. |
| [`POLISH.md`](POLISH.md) | four defects fixed before the first boot | **English**, **reference**. The brightness curve stays provisional. |
| [`GAPPS-MAGISK.md`](GAPPS-MAGISK.md) | Play Store before the first boot, Magisk after | **English**, **reference**. |
| [`ROOT-GMS.md`](ROOT-GMS.md) | root and GApps decision | **English**, **partial duplicate** of `GAPPS-MAGISK.md`. |
| [`ROOT-MAGISK.md`](ROOT-MAGISK.md) | Magisk guide for the owner | **English**, **reference**. The patch was measured on the real `boot.img`. |

## 4. Technical

| Page | Subject | Note |
|---|---|---|
| [`VNDK-APEX.md`](VNDK-APEX.md) | the `com.android.vndk.v30` apex | **English**, **reference**. |
| [`VENDOR.md`](VENDOR.md) | the vendor: what blocks, the sources, the choice | **English**, **reference**. |
| [`VENDOR-LEVEL.md`](VENDOR-LEVEL.md) | raw vendor values, line by line | **English**, **reference**, complement of `VENDOR.md`. |
| [`VENDOR-INIT.md`](VENDOR-INIT.md) | `init` 17 with Android 11 vendor scripts | **English**, **reference**. |
| [`VENDOR-BOOT-SERVICES.md`](VENDOR-BOOT-SERVICES.md) | services of the first boot | **English**, **reference**. |
| [`VENDOR-GAPS.md`](VENDOR-GAPS.md) | gaps between the vendor of the build and Android 17 | **English**, **reference**. Verdicts (`retirer`, `servir`, `remplacer`) stay in French. |
| [`REFERENCE-VENDOR-VINTF.md`](REFERENCE-VENDOR-VINTF.md) | VINTF and SELinux of the `y2s` reference vendor | **English**, **reference**. |
| [`STOCK-VENDOR-X1S.md`](STOCK-VENDOR-X1S.md) | factory vendor recipe for `x1s` + vivo system | **English**, **reference**. |
| [`SEPOLICY.md`](SEPOLICY.md) | SELinux policy, permissive first boot, collection | **English**, **reference**. |
| [`SEPOLICY-VENDOR.md`](SEPOLICY-VENDOR.md) | hash of the precompiled vendor policy | **English**, **partial duplicate** of `SEPOLICY.md`. |
| [`HAL-HIDL-ET-AIDL.md`](HAL-HIDL-ET-AIDL.md) | the other vendor HALs against Android 17 | **English**. **Outdated** for `IRadio`: `TELEPHONIE.md` §6 corrects it. |
| [`SYSTEM-EXT.md`](SYSTEM-EXT.md) | can `system_ext` be dropped to fit in `super`? | **English**, **reference**. |
| [`PRODUCT.md`](PRODUCT.md) | can `product` be dropped into `system`? | **English**, **reference**. |
| [`DEBLOAT.md`](DEBLOAT.md) | bloat removal rules | **English**, **reference**. |
| [`FRAMEWORK-PATCH.md`](FRAMEWORK-PATCH.md) | the two jar patches, line by line | **English**, **reference**. |
| [`BOOT-PATCHES.md`](BOOT-PATCHES.md) | boot patches, exact list | **English**, **reference**. Verdicts (`DOUTEUX`) stay in French. |
| [`ROOT.md`](ROOT.md) | the four root methods: Magisk, APatch, KernelSU-Next, ReSukiSU | **English**, **reference**. |
| [`VIVO-IMAGE.md`](VIVO-IMAGE.md) | download the vivo image and rebuild a partition | **English**, **reference**. |
| [`VIVO-BOOT-MIN.md`](VIVO-BOOT-MIN.md) | the vital minimum of the first boot | **English**, **reference**. |
| [`VIVO-SERVICES.md`](VIVO-SERVICES.md) | the 22 vivo services that cannot start on the S20 | **English**, **reference**. |
| [`REFERENCE-IMAGE.md`](REFERENCE-IMAGE.md) | what the `y2s` system image holds, measured | **English**, **reference**. |
| [`SOURCES.md`](SOURCES.md) | vivo firmware, TWRP, prerequisites, tools, budget | **English**, **reference**. The build ships a `boot` of 44 994 560 bytes. |
| [`BUILD.md`](BUILD.md) | build and CI | **English**, **reference**. |
| [`KERNEL.md`](KERNEL.md) | ArtisanKRNL kernel: build, overclock, rollback | **English**, **reference**. |
| [`REFERENCE-PORT-S20PLUS.md`](REFERENCE-PORT-S20PLUS.md) | the `y2s` port by redminote11tech, measured | **English**, **reference**. |
| [`BRANDING.md`](BRANDING.md) | branding properties that can be changed | **English**, **reference**. |

## 5. History

| Page | Subject | Note |
|---|---|---|
| [`HANDOFF.md`](HANDOFF.md) | taking the project over, state and commands | **English**, **reference** to resume the work. |
| [`PROMPTS.md`](PROMPTS.md) | log of the requests | **English**, historical **reference**. |
| [`BRANCHES.md`](BRANCHES.md) | branches: what they brought, what is merged | **English**, historical **reference**. The live list comes from `git ls-remote --heads origin`. |
| [`BUILD-LOG.md`](BUILD-LOG.md) | build log | **English**, historical **reference**. |

## 6. Outside this index

The files of `tools/`, `hw/` and `ci/` are not public documentation: their user
guide is in the pages above, and in the README of each `hw/` tool. One
exception: [`../tools/install-test/README.md`](../tools/install-test/README.md)
describes the test bench of the logical installer, its 49 checks and what it
does not prove.

At the root:

| Page | Subject | Note |
|---|---|---|
| [`../THIRD-PARTY.md`](../THIRD-PARTY.md) | third-party components: version, licence, provenance, hash | **English**, checked by `tools/docs/check-third-party.sh` |
| [`../RECOVERY.md`](../RECOVERY.md) | restore the phone without a PC, TWRP commands, error codes | **English** and **Spanish**. |
| [`../RELEASE.md`](../RELEASE.md) | the published zip: links, sizes, hashes, provenance, checks | **English**, **reference** for the release |

## 7. Pages still in French

**The queue is empty.** Lot 16 translated nine pages; lot 17 translated
`DIAGNOSTIC-PREMIER-BOOT.md` with its appendix `DIAGNOSTIC-PREMIER-BOOT-KERNEL.md`.

Outside the queue, these pages keep their language on purpose:

- `KERNEL.md` and `BOOT-DIAG.md` used to stay in French; both are now in English.
- `INSTALL-FR.md` and `INSTALL-ES.md`: the French and Spanish install guides.
- `DOWNLOAD.md`: rewritten at each release by `tools/release/update-docs.sh`.

What stays in French inside the English pages is what must: the labels and the
outputs of the tools, quoted as the scripts print them.

## 8. Documentation state

Truth pass of **2026-12-15**, on a fresh clone of `main`. Every page of `docs/`
and the root pages `README.md`, `TESTING.md`, `RECOVERY.md`, `RELEASE.md`,
`THIRD-PARTY.md` were read, and their verifiable claims checked against the
tree: paths and script names against `git ls-files`, sizes and sha256 against
the files and `reports/last-run.md`, codes against the scripts that print them,
versions against the configuration files of `hw/`.

Reference for the boot image: `kernel/boot-pinned.txt`, 44 994 560 bytes, sha256
`3521f615…3652`, 16 871 424 bytes under the 61 865 984-byte partition. The
67 108 864-byte image is the ArtisanROM pack image, kept as an archive piece.

Corrected: `INSTALL.md`, `TESTING.md`, `ROOT-GMS.md`, `ROOT-MAGISK.md`, `GAPPS-MAGISK.md`, `STATE.md`, `SOURCES.md`, `PARTITIONS.md`, `AUDIT.md`, `README.md`, `RELEASE.md`, `BRANCHES.md`, `HANDOFF.md` (dead commits, four-part zip wording), `BUILD.md` (ci list).

Second lot, checked against the tree on 2026-12-15: `FEASIBILITY.md`, `BASE.md`,
`PC-TEST.md`, `PREFLIGHT.md`, `QUE-FAIRE-SI-CA-NE-DEMARRE-PAS.md`, `RECOVERY.md`,
`REFERENCE-IMAGE.md`, `DIAGNOSTIC-PREMIER-BOOT.md`. Corrected there: the
"demonstration that boots" sentence (`FEASIBILITY.md`), the restore zip size
(`BASE.md`), the default SHA256 and the sample block (`PC-TEST.md`), the check
count, table `C15` and the `C02` reference (`PREFLIGHT.md`), the
`updater-script` and internal code lists
(`QUE-FAIRE-SI-CA-NE-DEMARRE-PAS.md`), the cross-reference to
`QUE-FAIRE-SI-CA-NE-DEMARRE-PAS.md` (`RECOVERY.md`), the `CAMERA.md` section
number (`REFERENCE-IMAGE.md`), the appendix section numbers
(`DIAGNOSTIC-PREMIER-BOOT.md`).

Contradiction reported, left in place: `REFERENCE-IMAGE.md` §3 measures that the
`y2s` system has no `/system/app/AlphaCamera`, while `CAMERA.md` §0.4 says the
folder may still exist in a vivo system; `CAMERA.md` belongs to another task.

Still to check against the tree: nothing on the pages of this index. Claims that
need a phone or an external archive stay as written, with their measurement
date.

The corrections above were applied through a temporary `docs-apply` workflow
reading recorded patch files; it was removed on 2026-12-15 once every record had
been applied (`5c9e10d`). The pages themselves are now the only source.

The dated 404 statements about the old account in `STATE.md` and `SOURCES.md`
are true and stay.

The camera measurements of `BOOT-DIAG.md` §19 to §21 are summarised and extended
in `CAMERA.md`, which stays the reference for that subject.

Not verifiable from the repository, left as written with their measurement
date: sizes and hashes of files absent from the tree (vivo OTA, `payload.bin`,
the `y2s` archive, the two jar files, the SELinux mappings), the GoFile uploads
and their md5, and every claim that needs a phone.
