# `hw/look/`: the OriginOS look on an AOSP base (plan B)

This folder is the port's plan B. **An AOSP base that already boots** (LineageOS 24.0, Evolution X) receives a zip that installs a free launcher, wallpapers, a font, project-owned sounds and a settings profile. No vivo file is copied; no base file is replaced.

The target system is **vivo OriginOS 7**, so the folder also contains `apply-look.sh`. It works on an **extracted vivo tree** and writes only settings keys whose name *and* reader are proven: blur, animation scales, rate bounds. The Magisk zip remains the AOSP plan B; the tool is the vivo path. The key table and proof for each key are in [docs/LOOK.md](../../docs/LOOK.md) section 4.

The analysis, licences and limits are in [docs/LOOK.md](../../docs/LOOK.md). Read the document before the files: it separates what can be recovered legally, what can be recovered technically, and what will remain different.

**Nothing here has been flashed on an S20.** What is proven is proven by `selftest.sh`, on a fake phone.

## The zip in one sentence

`out/OriginOS7-look-<version>.zip` is a **Magisk module**. It contains no `system/` tree. On the next boot it installs Lawnchair, sets it as home, copies files to the SD card and applies three animation settings after backing up what it replaces. Removing it in the Magisk app restores everything.

A Magisk package is flashed in the Magisk app, not in TWRP. This avoids system file writes, so no SELinux label is lost and boot does not depend on this zip.

## Contents

| Path | Purpose | Ready |
|---|---|---|
| `sources.tsv` | each third-party file: fixed URL, SHA-256, size, licence, redistribution right | yes |
| `fetch-sources.sh` | downloads, checks SHA-256, size and content, refuses a licence that forbids redistribution | yes |
| `build-look-zip.sh` | builds the module and writes the zip; `--stub` for a network-free test | yes |
| `module/` | `module.prop`, `customize.sh`, `service.sh`, `uninstall.sh`, `lib/` | yes |
| `module/lib/settings.tsv` | settings profile written on the device (animations) | yes |
| `profile/look-profile.sh` | same over adb, without Magisk; density, rate, optional dark theme | yes, with a device |
| `sounds/gen-tones.py` | generates the four sounds (no third-party sample) | yes |
| `wallpapers/gen-wallpapers.py` | draws the two 1440x3200 wallpapers (gradient, halos, vignette), MIT | yes |
| `licenses/` | licences and sources of what ships in the zip | yes |
| `check/check-device.sh` | read-only report on the phone | yes, with a device |
| `apply-look.sh` | extracted vivo tree: `--check`, `--apply`, `--revert`; writes only the proven keys of section 4.0 of `docs/LOOK.md` | yes, without a phone |
| `selftest-apply-look.sh` | 59 checks on a test tree: refusal, apply, idempotence, revert with byte-for-byte `cmp` | yes |
| `selftest.sh` | 55 checks without a phone: syntax, images and sounds, reproducible build, apply and revert on a fake device, refusals | yes |
| `verify-look.sh` | rereads `SHA256SUMS` | yes |

## Three commands

```sh
bash hw/look/fetch-sources.sh      # Lawnchair + Inter, SHA-256 checked
bash hw/look/build-look-zip.sh     # out/OriginOS7-look-1.0.0.zip
bash hw/look/selftest.sh           # what can be proven without a phone

# extracted vivo tree (OriginOS 7), without a phone:
bash hw/look/apply-look.sh --check  --tree DIR
bash hw/look/apply-look.sh --apply  --tree DIR
bash hw/look/apply-look.sh --revert --tree DIR
bash hw/look/selftest-apply-look.sh
```

On the phone: Magisk app > Modules > Install from storage > `OriginOS7-look-1.0.0.zip` > reboot. To read the result:

```sh
bash hw/look/check/check-device.sh
```

Without Magisk, same payload over adb:

```sh
bash hw/look/profile/look-profile.sh --apply
bash hw/look/profile/look-profile.sh --revert
```

## Limits

- It does not touch `ci/`, `assets/`, `hw/boot/` or `hw/display/`. The real refresh rate remains the decision of `hw/display/`; here only the two settings bounds are read.
- It does not replace the system font. `fonts.xml` is the shortest path to a ROM that no longer boots.
- It does not force blur. `apply-look.sh` allows vivo blur (`disable_window_blurs=0`, a SurfaceFlinger property) and draws nothing. The vivo "高级材质" switch has no public key; change it by hand.
- It does not promise an identical look. Icons, `vivo Sans`, sounds and atomic components of OriginOS are proprietary; section 5 of `docs/LOOK.md` lists what remains different.

## Two pitfalls, recorded

1. `grep -q` in a pipeline breaks a script under `set -o pipefail`: `grep` closes the pipe after the first match, and the pipeline status becomes 141. `fetch-sources.sh` counts lines instead of stopping at the first match.
2. In `sh`, variables are global. `look_copy` used `src` and `dest`, overwriting the `src` parameter of `look_files_place`: after the first file, the loop searched in a file instead of a folder. Internal variables use the `_` prefix.
