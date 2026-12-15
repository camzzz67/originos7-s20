# `hw/polish/`: four defects fixed before first boot

This folder covers the four known small defects of the OriginOS 7 port on the Galaxy S20 (`x1s`, SM-G980F / SM-G981B, Exynos 990). It does not replace `hw/boot/`, `hw/display/` or `hw/ui/`. It completes what is missing there and reuses what is already proven.

The analysis, decision and limits are in [docs/POLISH.md](../../docs/POLISH.md). Read it before the scripts.

**Nothing here has been tested on a phone.** Nothing here is applied by the current build: the owner of `ci/` rebuilds the image.

| # | Defect | Script | Change | Undo |
|---|---|---|---|---|
| 1 | gallery freezes | `01-gallery-algo.sh` | removes `Vivo3rdAlgoService` from the image | `--revert` |
| 2 | vibration does not stop | `02-vibration.sh` | `getEffectId` returns `0` in `services.jar` | `--revert` |
| 3 | clock sits under the punch hole | `03-cutout.sh` | RRO on `android`: S20 cutout | `--revert` |
| 4 | generic auto-brightness | `04-brightness.sh` | lux -> nits curve in `/vendor/etc/displays/` | `--revert` |

In row 2, `02` does not patch the DEX itself; it drives `hw/boot/03-framework-smali.sh`. Two writers for `services.jar` stop the port from booting.

## Rules

- Dry run by default. `--apply` writes. `--revert` restores the previous state.
- Every write is recorded with its SHA-256 in `<tree>/.polish/`.
- No invented property. A key that nothing reads is a dead line.
- `.polish/` is working state; it does not go into the image.
- Scripts are committed with mode 644. Run them with `bash <script>`, not `./`.

## Recommended order

One defect, one build, one boot, one `check-device.sh`, then the next. With two defects in one build, the cause of a failure is unclear.

```sh
bash hw/polish/01-gallery-algo.sh --tree out            # view
bash hw/polish/01-gallery-algo.sh --tree out --apply    # write
bash hw/polish/check/check-device.sh gallery            # after flash
```

## Contents

| Path | Purpose |
|---|---|
| `lib/polish-kit.sh` | shared state, hashes and helpers (sourced, not executed) |
| `01-gallery-algo.sh` | removal of the vivo algorithm service |
| `02-vibration.sh` | driver for the vibration patch, with check and revert |
| `03-cutout.sh` | builds and installs the cutout overlay |
| `04-brightness.sh` | installs the auto-brightness curve |
| `overlay/cutout/` | overlay manifest and resources (S20 values) |
| `brightness/` | display configuration file and curve table |
| `check/check-device.sh` | read-only adb checks, one by default |
| `verify-polish.sh` | file hashes and tree state |
| `SHA256SUMS` | hashes of published files |

## What continuous integration proves

`.github/workflows/polish-build.yml` builds two things and fails if either fails.

**Cutout overlay.** The job installs JDK 17, Android SDK 34 and build-tools 34.0.0, then runs the delivered script:

```sh
bash hw/polish/03-cutout.sh --build-only --out out/polish --sdk "$ANDROID_SDK_ROOT"
```

`OriginOS7CutoutOverlay.apk` is compiled, signed and passed to `hw/fingerprint/verify/check-overlay.sh --apk … --package org.originos7.cutout.overlay --resource string/config_mainBuiltInDisplayCutout --expect "M 0,0 H -12 V 35 H 12 V 0 H 0 Z @dp"`. Checks that must pass: signature, no permission, `targetPackage=android`, `isStatic`, resource present with the same value. A single `CHECK FAIL` line stops the run.

**Vibration patch chain.** The job builds a test `services.jar` (`VibratorController.getEffectId()` returns 42, with `javac` then `d8`), downloads baksmali and smali 3.0.10, checks a decompile -> recompile round trip, then:

- `02-vibration.sh --apply`: `PATCHED getEffectId()I`;
- `02-vibration.sh --check`: `PASS    vibration: getEffectId patched`, and `PASS    system/framework/services.jar matches its recorded hash`;
- the method is read again in the DEX of the rebuilt jar: `const/16 v0, 0x0` then `return v0`;
- a jar **without** the method stops the chain with a clear message; it does not guess.

Both artifacts are attached to the run. Their SHA-256 is in the summary and in an `Artifact sha256` annotation readable without a token.

First green run: `#6`, commit `deae2b4`, run 49035741614, on the previous repository (removed).

Two defects found by this workflow:

1. The baksmali/smali 2.x jars are no longer published; the chain uses 3.0.10 (`*-fat.jar`). The syntax `d --use-locals` and `a` is unchanged.
2. `hw/boot/03-framework-smali.sh` fails with a relative tree: it writes `( cd "$WORK" && zip -q -X "$WORK/new.jar" … )`, so after the `cd` the path no longer resolves and `zip` reports `Could not create output file`. `02-vibration.sh` resolves `--tree` and `--jar` before the call. The one-line fix belongs to `hw/boot/`.

What CI does not prove: the APK is not placed in any image and is not flashed; the patched jar is a test jar, not vivo's; `not overlayable`, the vivo bar reading the cutout, and effect `0` on the Samsung HAL require the phone.

## Verify published files

```sh
cd hw/polish && bash verify-polish.sh
bash verify-polish.sh --tree out      # state written in an extracted tree
```
