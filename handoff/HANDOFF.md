# Handoff for the PC agent: OriginOS 7 for the Galaxy S20 (x1s)

Updated 2026-12-17 on top of `main` `5a77fd59146fc0b9cf8583c85e74b70c374f1f35`. Start here, then read the full operational handoff: [docs/HANDOFF.md](../docs/HANDOFF.md). No boot on a phone is proven by the repository.

## Current state

- **Full ROM v10:** `OriginOS7-S20.zip`, 5,815,333,069 bytes, SHA-256 `5c5a87a3ca8431f9f1435e6a07fc7cafe361c4a3be690dd72a78047fa712825a`, GoFile <https://gofile.io/d/HnabzqPZ>, release/tag `v10`. `FLASH-INFO.txt` has `VERSION=v10`. Sources: [docs/DOWNLOAD.md](../docs/DOWNLOAD.md) §0b, [docs/ZIP.txt](../docs/ZIP.txt).
- **Boot-only fix v11:** `OriginOS7-boot-fix-v11.zip` (20,607,113 bytes, SHA-256 `1922d68d3d794f06f74f067b0faaf61b47da757cc5cfb7905e7c2f70f5fdc68e`), GoFile <https://gofile.io/d/xgtdXPhq>, release/tag `boot-fix-v11`. It applies over v10 in TWRP and writes `boot` only. Its `boot.img` is 44,883,968 bytes, SHA-256 `8174b3d539e877defeb94b1dca3b8ca67012abe938bd8f05ac7df3d02647a591` (GoFile <https://gofile.io/d/LVHHd241>). Source: [docs/DOWNLOAD.md](../docs/DOWNLOAD.md) §0b-bis, [reports/BOOT-REVIEW-v11.md](../reports/BOOT-REVIEW-v11.md) §2.
- **No full v11 zip exists yet.** v10 is the ROM; v11 is boot-only.

## Why v9 failed and what v11 fixes

- v9 panicked at the first-stage root switch: `SwitchRoot` `MS_MOVE` of `/dev` failed (`ENOENT`) because the v9 EROFS root was packed from the inner tree and lacked `/dev` and the other mount targets. v10 replaces `bl SwitchRoot` with a NOP so the first stage stays on the ramdisk root and runs `/system/bin/init selinux_setup`; it does not change `super.img` (same bytes as v9). The v10 boot still lacked four root directories.
- v11 adds `/apex`, `/bootstrap-apex`, `/linkerconfig` and `/tmp` to the v10 ramdisk (AOSP 17 `MountExtraFilesystems()` and early-init `init.rc` need them). All 17 v10 cpio entries, the kernel and the DTB are unchanged; only `ramdisk_size` and the header `id` change. Source: [docs/FLASH-PLAN.md](../docs/FLASH-PLAN.md) §7, [reports/BOOT-REVIEW-v11.md](../reports/BOOT-REVIEW-v11.md) §1–4.
- **Full-boot probability: 10–20 %** (static estimate). No deterministic static stop is proven on the documented `Format Data` path, but no runtime step is observed. Source: [reports/BOOT-REVIEW-v11.md](../reports/BOOT-REVIEW-v11.md) §10.

## Still unproven and conditional

- Bootloader acceptance of the recomputed v11 header `id`; device `secilc` compile and policy load; `/data` FBE/keymaster/keystore2; `health` HIDL jar/service (else `system_server` loops); HAL/VINTF/VNDK and framework compatibility.
- v10 never neutralised the 22 vivo services in `hw/vivo/targets/services-off.tsv`; they stay active in `/system/etc/init`, including ungated `vspflinger` (display risk), `vspr` and `dcdiming`. The health fix and the 22-service cut are prepared in `hw/health/` and `hw/vivo/`, but are **not** in v10 or the boot-only v11 zip.
- `docs/VBMETA-CHECK.md` does not exist in `main` at `5a77fd5`; vbmeta/AVB facts are in [reports/BOOT-REVIEW-v11.md](../reports/BOOT-REVIEW-v11.md) §7.5 and [docs/BOOT-DIAG.md](../docs/BOOT-DIAG.md) §5.

## What remains for Matt's PC

1. Read [docs/HANDOFF.md](../docs/HANDOFF.md) §5 and [docs/STATE.md](../docs/STATE.md) §3.1. Check disk (~12 GiB free required), the v10 build tree `<tree>` (not shipped in the repo) and the v10 images + `work/art/dtbo.img`.
2. Get `out/boot-v11.img` (GoFile <https://gofile.io/d/LVHHd241> or rebuild with `hw/boot/lib/ramdisk_root_dirs.py` from v10 boot) and verify SHA-256 `8174b3d5...`.
3. Apply the fixes: `bash hw/vivo/neutralize-boot-services.sh --tree <tree> --check` then `--apply`; `python3 hw/health/health_fix.py --tree <tree> --check` then `--apply --health-jar <path>/android.hardware.health-V2.0-java.jar`. The jar source is not measured; if `services.jar` does not name `HealthServiceWrapperHidl`, the jar is not enough (AIDL alternative in `docs/BOOT-DIAG.md` §17.4).
4. Repack `system.img` and `vendor.img` with EROFS 1.8.1 and `-E legacy-compress` (layout 1, `feature_incompat 0`), rebuild `super.img` with `bash ci/make-super.sh`, pack with `ROM_VERSION=v11 KERNEL_BOOT=out/boot-v11.img bash ci/build12.sh`, check with `bash ci/images-fit.sh`.
5. Run the audits: `bash tools/audit/audit-zip.sh out/OriginOS7-S20.zip --deep`, `sh tools/docs/check-sizes.sh out/OriginOS7-S20.zip`, `bash tools/preflight/preflight.sh out/OriginOS7-S20.zip --tree <tree>`, then upload to GoFile and run `bash tools/release/verify-zip.sh --streaming <GoFile link>` (expect `VERDICT: PARTIAL`, exit code `3`).
6. Write `reports/VERIFY-v11.md`, update `docs/ZIP.txt`, `docs/DOWNLOAD.md`, `releases/RELEASE_NOTES.md` (and state/flash/readme/changelog), publish GoFile link + release/tag `v11`. Keep v10 and `boot-fix-v11` unchanged.

## Phone (owner report, 2026-12-17; not in repository files)

- Phone is in TWRP; `boot` restored to stock; `super` contains v10; `/data` formatted 2026-12-16. **Do not flash anything without Matt's agreement.**
- Immediate test path if approved: verify zip; `Format Data` (erases `/sdcard`; keep zip/backups on PC or microSD); install `OriginOS7-boot-fix-v11.zip` in TWRP (backs up current `boot` to `/sdcard/OriginOS7-backup/boot-before-bootfix.img`, writes `boot`, reads back); Reboot > System; wait 15 minutes.
- On failure: collect pstore, `last_kmsg`, dmesg, logcat and recovery logs ([TESTING.md](../TESTING.md) §4, [docs/BOOT-DIAG.md](../docs/BOOT-DIAG.md), [docs/BOOT-LOG-KIT.md](../docs/BOOT-LOG-KIT.md)); check `secilc`, `/data` + keymaster/keystore2, `IHealth`/health jar, `surfaceflinger`/`zygote`/`system_server`/`boot_completed`. Rollback: restore the boot backup in TWRP; if TWRP is unusable, Odin with exact SM-G981B firmware ([docs/FLASH-PLAN.md](../docs/FLASH-PLAN.md) §5). Full details in [docs/HANDOFF.md](../docs/HANDOFF.md) §6.

## Rules

- Never say it boots or that a function works without phone evidence; record results only after seeing them.
- Every fix must end in a ROM zip. Docs in English. No secret or key in the repository. Do not flash without Matt's approval.

Note: `handoff/OriginOS7-S20-handoff.zip` is an older 2026-12-12 snapshot; the GitHub Actions workflow **Build handoff pack** regenerates it from `main` and copies `handoff/GET-THE-ROM.txt` to its root.
