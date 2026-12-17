# Documentation index

Start with [STATE.md](STATE.md) for measured state and limits. The installation guides are available in English, French and Spanish.

## 1. Installation, flash and rollback

| Page | Subject |
|---|---|
| [INSTALL.md](INSTALL.md) | Installation in English: flash route, rollback, written partitions |
| [INSTALL-FR.md](INSTALL-FR.md) | Installation guide in French, phone only |
| [INSTALL-ES.md](INSTALL-ES.md) | Installation guide in Spanish |
| [QUE-FAIRE-SI-CA-NE-DEMARRE-PAS.md](QUE-FAIRE-SI-CA-NE-DEMARRE-PAS.md) | Recovery when the phone does not boot; TWRP and Odin; installer error codes |
| [RESTORE-PARTITIONS.md](RESTORE-PARTITIONS.md) | Restore zip for the original `super` table |
| [PARTITIONS.md](PARTITIONS.md) | Sizes of `boot` and `super` on `x1s`, sources, CSC, revision, 4 MiB gap |
| [BASE.md](BASE.md) | Restore the ArtisanROM base from TWRP |
| [FLASH-MODE.md](FLASH-MODE.md) | Write partitions one by one without rewriting `super`; procedure, rollback, refusals and limits |
| [PREFLIGHT.md](PREFLIGHT.md) | Checks before a flash |
| [DOWNLOAD.md](DOWNLOAD.md) | Release links, sizes and hashes; rewritten by `tools/release/update-docs.sh` |
| [PC-TEST.md](PC-TEST.md) | Test and flash from a PC over USB |
| [AUDIT.md](AUDIT.md) | Installer audit: what the zip writes and does not write |
| [DEFECT-V4-INSTALLER.md](DEFECT-V4-INSTALLER.md) | The v4 installer defect and its fix |

## 2. Diagnosis and testing

| Page | Subject |
|---|---|
| [TESTING.md](TESTING.md) | First-boot checks and result table; links to the runbook |
| [FIRST-BOOT-RUNBOOK.md](FIRST-BOOT-RUNBOOK.md) | Step-by-step first-boot procedure and collection |
| [FIRST-BOOT-CHECK.md](FIRST-BOOT-CHECK.md) | First-boot check list |
| [BOOT-DIAG.md](BOOT-DIAG.md) | Collect evidence of a failed boot and obtain a verdict |
| [DIAG.md](DIAG.md) | Diagnosis from a PC with `adb` |
| [DIAGNOSTIC-PREMIER-BOOT.md](DIAGNOSTIC-PREMIER-BOOT.md) | First-boot diagnosis on the `PD2609` base; kernel, EROFS and script appendix |
| [BOOT-CERTAINTY.md](BOOT-CERTAINTY.md) | Measured boot requirements and remaining gates |
| [BOOT-LOG-KIT.md](BOOT-LOG-KIT.md) | Boot-log kit for the S20 in TWRP |
| [SEPOLICY-PROBE.md](SEPOLICY-PROBE.md) | SELinux measurement at first boot |
| [VERIFY.md](VERIFY.md) | Repository verification command and its guards |

## 3. Features and port state

| Page | Subject |
|---|---|
| [STATE.md](STATE.md) | Measured state, fixed sizes, controls, missing inputs, unknowns |
| [ETAT-DES-FONCTIONS.md](ETAT-DES-FONCTIONS.md) | Build content, missing parts, installer behaviour, size budget and build checks |
| [FEASIBILITY.md](FEASIBILITY.md) | Feasibility assessment of 2026-12-12 and its sources |
| [CAMERA.md](CAMERA.md) | Camera: vivo and Samsung providers, ten required libraries, GCam |
| [FINGERPRINT.md](FINGERPRINT.md) | Fingerprint: Samsung HAL, vivo framework, options |
| [FINGERPRINT-FEASIBILITY.md](FINGERPRINT-FEASIBILITY.md) | Fingerprint inventory of both images and measured verdict |
| [TELEPHONIE.md](TELEPHONIE.md) | Telephony: HIDL or AIDL under Android 17 |
| [AFFICHAGE-HIDL.md](AFFICHAGE-HIDL.md) | HIDL 2.3 composer accepted by Android 17 |
| [DISPLAY.md](DISPLAY.md) | 120 Hz, brightness, colours, Always On Display and wake |
| [UI.md](UI.md) | Interface: About screen, blur, animations |
| [CORE.md](CORE.md) | Sound, sensors, torch, vibration, USB |
| [NETWORK.md](NETWORK.md) | Network, mobile data, French APNs |
| [LOOK.md](LOOK.md) | OriginOS look on an AOSP base |
| [POLISH.md](POLISH.md) | Four defects fixed before the first boot |
| [GAPPS-MAGISK.md](GAPPS-MAGISK.md) | Play Store injection and Magisk procedure |
| [ROOT.md](ROOT.md) | Four root methods: Magisk, APatch, KernelSU-Next, ReSukiSU |
| [ROOT-MAGISK.md](ROOT-MAGISK.md) | Magisk root instructions |

## 4. Technical reference

| Page | Subject |
|---|---|
| [VNDK-APEX.md](VNDK-APEX.md) | `com.android.vndk.v30` apex |
| [VENDOR.md](VENDOR.md) | Vendor blockers, sources and choice |
| [VENDOR-LEVEL.md](VENDOR-LEVEL.md) | Raw vendor values |
| [VENDOR-INIT.md](VENDOR-INIT.md) | `init` 17 with Android 11 vendor scripts |
| [VENDOR-BOOT-SERVICES.md](VENDOR-BOOT-SERVICES.md) | First-boot services |
| [VENDOR-GAPS.md](VENDOR-GAPS.md) | Gaps between the vendor and Android 17 |
| [REFERENCE-VENDOR-VINTF.md](REFERENCE-VENDOR-VINTF.md) | VINTF and SELinux of the `y2s` reference vendor |
| [STOCK-VENDOR-X1S.md](STOCK-VENDOR-X1S.md) | Factory vendor recipe for `x1s` with a vivo system |
| [SEPOLICY.md](SEPOLICY.md) | SELinux policy, permissive first boot, collection |
| [SEPOLICY-VENDOR.md](SEPOLICY-VENDOR.md) | Precompiled vendor policy hash and source |
| [HAL-HIDL-ET-AIDL.md](HAL-HIDL-ET-AIDL.md) | Other vendor HALs against Android 17; see `TELEPHONIE.md` for `IRadio` |
| [SYSTEM-EXT.md](SYSTEM-EXT.md) | Whether `system_ext` can be removed to fit `super` |
| [PRODUCT.md](PRODUCT.md) | Whether `product` can be merged into `system` |
| [DEBLOAT.md](DEBLOAT.md) | Bloat removal rules |
| [FRAMEWORK-PATCH.md](FRAMEWORK-PATCH.md) | Two jar patches, line by line |
| [BOOT-PATCHES.md](BOOT-PATCHES.md) | Boot patches, exact list |
| [VIVO-IMAGE.md](VIVO-IMAGE.md) | Download the vivo image and rebuild a partition |
| [VIVO-BOOT-MIN.md](VIVO-BOOT-MIN.md) | Minimum requirements for the first boot |
| [VIVO-SERVICES.md](VIVO-SERVICES.md) | The 22 vivo services that cannot start on the S20 |
| [REFERENCE-IMAGE.md](REFERENCE-IMAGE.md) | Measured content of the `y2s` system image |
| [SOURCES.md](SOURCES.md) | vivo firmware, TWRP, prerequisites, tools, budget |
| [IMAGES.md](IMAGES.md) | Origin, size, SHA256 and markers of every image; partition table |
| [READ-IMAGES.md](READ-IMAGES.md) | Read the ROM images on a PC |
| [BUILD.md](BUILD.md) | Local build and CI |
| [BUILD-REPRODUCIBILITY.md](BUILD-REPRODUCIBILITY.md) | Build reproducibility |
| [KERNEL.md](KERNEL.md) | Kernel build, overclock and rollback |
| [REFERENCE-PORT-S20PLUS.md](REFERENCE-PORT-S20PLUS.md) | The `y2s` reference port by redminote11tech |
| [BRANDING.md](BRANDING.md) | Branding properties |
| [REBASE-AUDIT.md](REBASE-AUDIT.md) | Rebase audit: ColorOS 16.0.5 base and vivo OriginOS 7 payload |
| [REBASE-BUILD.md](REBASE-BUILD.md) | Rebase build: OriginOS 7 on the ColorOS 16.0.5 `x1s` base, inputs, images, zip and audit |
| [REBASE-COLOROS.md](REBASE-COLOROS.md) | Rebuild on the ColorOS 16.0.5 base |

## 5. History and handoff

| Page | Subject |
|---|---|
| [HANDOFF.md](HANDOFF.md) | PC handoff: published v10/v11 state, v9/v11 boot fixes, open risks, full v11 rebuild plan, TWRP and rescue procedure |
| [BRANCHES.md](BRANCHES.md) | Branch inventory, merges and conflicts |
| [BUILD-LOG.md](BUILD-LOG.md) | Dated build findings and fixes |
| [RELEASE-V2.md](RELEASE-V2.md) | Release v2: corrected installer |
| [RELEASE-V3.md](RELEASE-V3.md) | Release v3: kernel that fits |
| [RELEASE-V4.md](RELEASE-V4.md) | Release v4: zip published from the green run |
| [RELEASE-V5.md](RELEASE-V5.md) | Release v5: zip with the repository installer |

## 6. Root pages and other trees

| Page | Subject |
|---|---|
| [README.md](../README.md) | Project entry point; [FR](../README.fr.md) and [ZH-CN](../README.zh-CN.md) summaries |
| [CHANGELOG.md](../CHANGELOG.md) | Project changelog |
| [CONTRIBUTING.md](../CONTRIBUTING.md) | Contribution and reporting rules |
| [CREDITS.md](../CREDITS.md) | Credits and provenance |
| [DISCLAIMER.md](../DISCLAIMER.md) | Disclaimer |
| [LICENSE](../LICENSE) | GPL-3.0 or later for project scripts and documentation |
| [RECOVERY.md](../RECOVERY.md) | Phone-only recovery guide in English and Spanish |
| [RELEASE.md](../RELEASE.md) | Published zip: links, sizes, hashes, provenance, checks |
| [releases/README.md](../releases/README.md) | Release index |
| [releases/RELEASE_NOTES.md](../releases/RELEASE_NOTES.md) | Current release notes |
| [TESTING.md](../TESTING.md) | Test on a real phone |
| [THIRD-PARTY.md](../THIRD-PARTY.md) | Third-party components: version, licence, provenance, hash |
| [reports/last-run.md](../reports/last-run.md) | Latest build report |
| [tools/README.md](../tools/README.md) | Tool inventory; per-tool README files in `tools/` and `hw/` describe their scripts |
