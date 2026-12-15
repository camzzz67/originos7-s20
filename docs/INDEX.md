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
| [`INSTALL.md`](INSTALL.md) | flash method, rollback, partitions written | **English**, **reference** for the English reader. It gives the real order: `super` whole, then `boot`, then `dtbo`. Its `Size` and `SHA256` lines are those of the last build, read by `tools/release/verify-zip.sh` before publishing. |
| [`FIRST-BOOT-RUNBOOK.md`](FIRST-BOOT-RUNBOOK.md) | the execution guide of the first flash, from a computer: prerequisites, the stop point, the three writes with the result of each, the decision tree | **English**, **reference** for the first flash. Every command exists in the repository or is an `adb`/TWRP command; each step gives its exit code. |
| [`INSTALL-FR.md`](INSTALL-FR.md) | guide for the phone alone, without a PC | **French**, **reference**. Its chapter 0 dates from 13 December 2026: check it again at publication time. |
| [`INSTALL-ES.md`](INSTALL-ES.md) | the same guide in Spanish | **Spanish**. Same steps, same file names. |
| [`QUE-FAIRE-SI-CA-NE-DEMARRE-PAS.md`](QUE-FAIRE-SI-CA-NE-DEMARRE-PAS.md) | what to do when the phone does not boot, TWRP, Odin | **English**, **reference**. Chapter 11 gives the `E3004`, `E5001`, `E5002`, `E1100`, `E1001` codes and the internal codes 30 to 41 (`E1030`–`E1041`). |
| [`RESTORE-PARTITIONS.md`](RESTORE-PARTITIONS.md) | restore zip for the original `super` table | **English**, **reference**. Its zip is 69 622 bytes, sha256 `7ea78178…`. |
| [`PARTITIONS.md`](PARTITIONS.md) | real sizes of `boot` and `super` on the `x1s`, sources, CSC, revision, the 4 MiB gap | **English**, **reference**. |
| [`BASE.md`](BASE.md) | put the ArtisanROM base back from TWRP | **English**, **reference**. It gives the three-step order and when to skip a step. |
| [`FLASH-MODE.md`](FLASH-MODE.md) | write each partition to its device, without rewriting `super` | **English**, **reference**. Its error codes `E1000` to `E1020` and the `restore.sh` codes 20 to 29 are the ones the tools print. |
| [`FLASH-MODE-PROCEDURE.md`](FLASH-MODE-PROCEDURE.md) | TWRP procedure, rollback and limits of `hw/flash/` | **English**, **partial duplicate** of `FLASH-MODE.md`: it is its user guide. |
| [`PREFLIGHT.md`](PREFLIGHT.md) | list of checks before a flash | **English**, **reference**. The verdict lines stay in French, as the script prints them. |
| [`DOWNLOAD.md`](DOWNLOAD.md) | links, sizes and hashes of the release | **release**: the numbers are rewritten by `tools/release/update-docs.sh`. Do not edit by hand, and do not translate it: the script writes it again. |
| [`PC-TEST.md`](PC-TEST.md) | test and flash from a PC over USB | **English**, **reference**. The tool outputs and verdict labels stay in French, as the scripts print them. |
| [`AUDIT.md`](AUDIT.md) | installer audit: what the zip writes | **English**, **reference**. Its verdict is PASS on the script and REFUS on the published zip: risks R1 and R2 are still open. |

## 2. Diagnosis

| Page | Subject | Note |
|---|---|---|
| [`BOOT-DIAG.md`](BOOT-DIAG.md) | collect the evidence of a failed boot, verdict | **French**, **reference**. Held by another task. It now carries section 12, the SELinux policy of the first boot. |
| [`DIAG.md`](DIAG.md) | diagnosis from a PC with `adb`, one file | **English**, **reference**. The report it shows keeps the French labels the script prints |
| [`DIAGNOSTIC-PREMIER-BOOT.md`](DIAGNOSTIC-PREMIER-BOOT.md) | diagnosis of the first boot on the `PD2609` base | **English**, **duplicate** of `BOOT-DIAG.md` and `DIAG.md`: the scripts it names now live in `tools/boot-diag/`. Kept for the measurement history. The kernel and EROFS measurements, the limits and the script hashes are in its appendix. |
| [`DIAGNOSTIC-PREMIER-BOOT-KERNEL.md`](DIAGNOSTIC-PREMIER-BOOT-KERNEL.md) | appendix: kernel, EROFS LZ4, pstore, what stays unchecked, scripts by hash | **English**, appendix of `DIAGNOSTIC-PREMIER-BOOT.md`. The three scripts themselves are in `tools/boot-diag/`, pinned by sha256. |
| [`TESTING.md`](TESTING.md) | the results of the first boot | **English**. It is now a pointer to `FIRST-BOOT-RUNBOOK.md`, and keeps the table of results to fill. |
| [`SEPOLICY-PROBE.md`](SEPOLICY-PROBE.md) | SELinux measurement at first boot | **English**, **reference**. |
| [`VERIFY.md`](VERIFY.md) | one command that proves the repository still works | **English**, **reference**. Its summary block stays in French, as `tools/verify/all.sh` prints it. |

## 3. Features and port state

| Page | Subject | Note |
|---|---|---|
| [`ETAT-DES-FONCTIONS.md`](ETAT-DES-FONCTIONS.md) | state of each feature, with the evidence | **English**, **reference**. |
| [`STATUS.md`](STATUS.md) | short state table and partition budget | **English**, **partial duplicate** of `ETAT-DES-FONCTIONS.md`. The CI measurements there are current. |
| [`FEATURES.md`](FEATURES.md) | the same table, feature by feature, with what is missing for each | **English**. Older list, kept: `ETAT-DES-FONCTIONS.md` stays the reference. |
| [`FEASIBILITY.md`](FEASIBILITY.md) | feasibility, realistic / hard / unrealistic | **English**, **outdated**: forecasts of 12 December, replaced by `ETAT-DES-FONCTIONS.md`. Read it for the history of the estimates. |
| [`CAMERA.md`](CAMERA.md) | camera: vivo path lost, AIDL provider of the vendor, GCam | **English**, **reference**. Its §92 is contradicted by `REFERENCE-IMAGE.md` §3: no camera app in the reference system. Sections 0.3, 2 and 4 follow the measurement of `BOOT-DIAG.md` §19.2: the vendor serves AIDL `ICameraProvider/internal/0` at version 1 and ships no HIDL camera provider. |
| [`FINGERPRINT.md`](FINGERPRINT.md) | fingerprint: Samsung HAL, vivo framework, plans A/B/C | **English**, **reference** on the subject. |
| [`TELEPHONIE.md`](TELEPHONIE.md) | telephony: HIDL or AIDL under Android 17 | **English**, **reference**. It corrects `HAL-HIDL-ET-AIDL.md` sections 5 and 7. |
| [`AFFICHAGE-HIDL.md`](AFFICHAGE-HIDL.md) | HIDL 2.3 composer accepted by Android 17 | **English**, **reference**. The HIDL path is in AOSP `main`, and the vivo system still carries the four composer clients. |
| [`DISPLAY.md`](DISPLAY.md) | 120 Hz, brightness, colours, AOD | **English**, **reference**. |
| [`UI.md`](UI.md) | interface: "About", blur, animations | **English**, **reference**. |
| [`CORE.md`](CORE.md) | sound, sensors, torch, vibration, USB | **English**, **reference**. |
| [`NETWORK.md`](NETWORK.md) | network, mobile data, French APNs | **English**, **reference**. |
| [`LOOK.md`](LOOK.md) | plan B: the OriginOS look on an AOSP base | **English**, **reference**. |
| [`POLISH.md`](POLISH.md) | four defects fixed before the first boot | **English**, **reference**. Certain, probable and to test are marked apart; the brightness curve stays provisional. |
| [`GAPPS-MAGISK.md`](GAPPS-MAGISK.md) | Play Store before the first boot, Magisk after | **English**, **reference**. |
| [`ROOT-GMS.md`](ROOT-GMS.md) | root and GApps decision | **English**, **partial duplicate** of `GAPPS-MAGISK.md`. It keeps the decision and the reasons. |
| [`ROOT-MAGISK.md`](ROOT-MAGISK.md) | Magisk guide for the owner | **English**, **reference**. The patch was measured on the real `boot.img`; the TWRP and phone steps are not proven. |

## 4. Technical

| Page | Subject | Note |
|---|---|---|
| [`VNDK-APEX.md`](VNDK-APEX.md) | the `com.android.vndk.v30` apex, its place, its link | **English**, **reference**. It gives the hash and the manifest of the APEX, the fetch at build time, and the honest limit. |
| [`VENDOR.md`](VENDOR.md) | the vendor: what blocks, the sources, the choice | **English**, **reference**. |
| [`VENDOR-LEVEL.md`](VENDOR-LEVEL.md) | raw vendor values, line by line | **English**, **reference**, complement of `VENDOR.md`. |
| [`VENDOR-INIT.md`](VENDOR-INIT.md) | what the Android 17 `init` does with Android 11 vendor scripts | **English**, **reference**. None of the 23 commands used is unknown to `init` 17, and a refused `setprop` does not fail. |
| [`VENDOR-BOOT-SERVICES.md`](VENDOR-BOOT-SERVICES.md) | services of the first boot | **English**, **reference**. It lists the nine entries and what stays unproven. |
| [`VENDOR-GAPS.md`](VENDOR-GAPS.md) | gaps between the LineageOS 24.0 vendor and Android 17 | **English**, **reference**. Measured on the real pair since 2026-12-13: LineageOS 24.0 `vendor` and vivo `PD2609` system. The tool verdicts (`retirer`, `servir`, `remplacer`) stay in French, as the script prints them. |
| [`REFERENCE-VENDOR-VINTF.md`](REFERENCE-VENDOR-VINTF.md) | VINTF and SELinux of the `y2s` reference vendor | **English**, **reference**. Its verdict: the `target-level` is a symptom, not the cause. |
| [`STOCK-VENDOR-X1S.md`](STOCK-VENDOR-X1S.md) | factory vendor recipe for `x1s` + vivo system | **English**, **reference**. It settles the SELinux mapping (`30.0.cil`) and what the recipe does not fix: the VNDK. |
| [`SEPOLICY.md`](SEPOLICY.md) | SELinux policy, permissive first boot, collection | **English**, **reference**. The boot is `enforcing`; the `vendor` precompiled policy is refused by hash and `init` compiles. |
| [`SEPOLICY-VENDOR.md`](SEPOLICY-VENDOR.md) | hash of the precompiled vendor policy | **English**, **partial duplicate** of `SEPOLICY.md`: same subject, finer measurements. |
| [`HAL-HIDL-ET-AIDL.md`](HAL-HIDL-ET-AIDL.md) | the other vendor HALs against Android 17 | **English**. **Outdated** for `IRadio`: `TELEPHONIE.md` §6 corrects its conclusion. The Wi-Fi, Bluetooth and matrix measurements stand. |
| [`SYSTEM-EXT.md`](SYSTEM-EXT.md) | can `system_ext` be dropped to fit in `super`? | **English**, **reference**. |
| [`PRODUCT.md`](PRODUCT.md) | can `product` be dropped and everything moved into `system`? | **English**, **reference**. |
| [`DEBLOAT.md`](DEBLOAT.md) | bloat removal rules | **English**, **reference**. |
| [`FRAMEWORK-PATCH.md`](FRAMEWORK-PATCH.md) | the two jar patches, line by line | **English**, **reference**. It gives the two methods and the false name `PreakedSegment`. |
| [`BOOT-PATCHES.md`](BOOT-PATCHES.md) | boot patches, exact list | **English**, **reference**. Measured on the real files of `v0.1.0-pre`; the tool verdicts (`DOUTEUX`) stay in French, as the script prints them. |
| [`ROOT.md`](ROOT.md) | the four root methods: Magisk, APatch, KernelSU-Next, ReSukiSU | **English**, **reference**. The app versions it names are the ones `hw/root/root.conf` checks. |
| [`VIVO-IMAGE.md`](VIVO-IMAGE.md) | download the vivo image and rebuild a partition | **English**, **reference**. It gives the exit codes of `fetch-vivo.sh` and `extract-ota.py`. |
| [`VIVO-BOOT-MIN.md`](VIVO-BOOT-MIN.md) | the vital minimum of the first boot | **English**, **reference**. Proven versus assumed, the three cut lists, and what stays undecidable without a phone. |
| [`VIVO-SERVICES.md`](VIVO-SERVICES.md) | the 22 vivo services that cannot start on the S20 | **English**, **reference**. Counters before and after, and what stays uncertain without a phone. |
| [`REFERENCE-IMAGE.md`](REFERENCE-IMAGE.md) | what the `y2s` system image really holds, measured | **English**, **reference**. It corrects the brief: one `system` image, and no camera app. |
| [`SOURCES.md`](SOURCES.md) | vivo firmware, required TWRP, prerequisites, tools and partition budget | **English**, **reference**. |
| [`BUILD.md`](BUILD.md) | build and CI | **English**, **reference**. |
| [`KERNEL.md`](KERNEL.md) | ArtisanKRNL kernel: build, overclock, rollback | **French**, **reference**. Held by another task. |
| [`REFERENCE-PORT-S20PLUS.md`](REFERENCE-PORT-S20PLUS.md) | the `y2s` port by redminote11tech, measured | **English**, **reference**. It contradicts the "`target-level` 4 = bootloop" diagnosis: the port vendor is Android 11 too. |
| [`BRANDING.md`](BRANDING.md) | branding properties that can be changed | **English**, **reference**. |

## 5. History

| Page | Subject | Note |
|---|---|---|
| [`HANDOFF.md`](HANDOFF.md) | taking the project over, state and commands | **English**, **reference** to resume the work. |
| [`PROMPTS.md`](PROMPTS.md) | log of the requests | **English**, historical **reference**. |
| [`BRANCHES.md`](BRANCHES.md) | branches: what they brought, what is merged | **English**, historical **reference**. Its merges and figures are those of 2026-12-13. |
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
| [`../THIRD-PARTY.md`](../THIRD-PARTY.md) | every third-party component: version, licence, provenance, hash | **English**, checked by `tools/docs/check-third-party.sh` |
| [`../RECOVERY.md`](../RECOVERY.md) | restore the phone without a PC, TWRP commands and error codes | **English** and **Spanish**. The French steps are in `QUE-FAIRE-SI-CA-NE-DEMARRE-PAS.md` |
| [`../RELEASE.md`](../RELEASE.md) | the published zip: links, sizes, hashes, provenance of each image, checks | **English**, **reference** for the release |

## 7. Pages still in French

**The queue is empty.** Lot 16 translated nine pages: `CAMERA.md`, `DISPLAY.md`,
`LOOK.md`, `UI.md`, `NETWORK.md`, `CORE.md`, `GAPPS-MAGISK.md`,
`REFERENCE-PORT-S20PLUS.md` and `VENDOR-GAPS.md`. Lot 17 translated
`DIAGNOSTIC-PREMIER-BOOT.md`, the last page of the queue, with its appendix
`DIAGNOSTIC-PREMIER-BOOT-KERNEL.md`.

No page of the documentation waits for a translation any more. Outside the
queue, these pages keep their language on purpose:

- `KERNEL.md` and `BOOT-DIAG.md`: **French**, held by another task.
- `INSTALL-FR.md` and `INSTALL-ES.md`: the French and Spanish install guides;
  `INSTALL.md` is the English reference.
- `DOWNLOAD.md`: rewritten at each release by `tools/release/update-docs.sh`;
  its text is not edited by hand.

What stays in French inside the English pages is what must: the labels and the
outputs of the tools, quoted as the scripts print them, and the comments of the
shell scripts listed in `tools/boot-diag/`.

The pages handled by another task (`IMAGES.md`, `KERNEL.md`, `STATE.md`,
`RELEASE-V2.md`, `RELEASE-V3.md`, `BOOT-DIAG.md`, `BOOT-CERTAINTY.md`,
`SOURCES.md`, `DOWNLOAD.md`, `READ-IMAGES.md`, `FIRST-BOOT-CHECK.md`) are left
untouched until that work lands.
