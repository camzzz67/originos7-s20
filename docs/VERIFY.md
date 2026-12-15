# Verify: one command runs the repository self-tests

`tools/verify/all.sh` runs every repository self-test without a phone or
network. It discovers the tests itself; no maintained list exists.

One summary counts at the end, as the script writes it:

```
essais    : 38
OK        : 28
échecs    : 0
non-exéc. : 10
```

Exit codes: `0` the run completed (read the summary), `1` in `--strict` mode at
least one check failed, `2` wrong call, `3` no check found.

## 1. Run

```sh
sh tools/verify/all.sh                  # run everything, code 0 even on failure
sh tools/verify/all.sh --strict         # code 1 as soon as a check fails: this is what CI runs
sh tools/verify/all.sh --list           # show what would run, run nothing
sh tools/verify/all.sh --timeout 300    # 300 s per check (default 180; VERIFY_TIMEOUT does the same)
```

It needs `sh`, `bash`, `git`, and the tools used by repository checks (`unzip`,
`zip`, `python3`, `sha256sum`). It installs and downloads nothing. `--list` runs
no check. The script runs in `/bin/sh`; `sh tools/verify/all.sh` and
`bash tools/verify/all.sh` give the same result.

## 2. Discovery

| Rule | Example |
|---|---|
| any file named `selftest.sh`, run without argument | `tools/audit/selftest.sh` |
| any other `*.sh` whose name contains `test`, run without argument | `tools/pc-test/test-boot.sh` |
| any `*.sh` that parses `--dry-run`, run with `--dry-run` | `tools/diag/diag.sh` |
| any `*.sh` that parses `--check` and not `--dry-run`, run with `--check` | `hw/sepolicy/02-vendor-permissive.sh` |

A test that needs an input has a case in `tools/verify/cases/`. The case name is
the test path with `/` replaced by `_`. The case builds a fake input in the
temporary folder, runs the real test with the right arguments, and checks its
output. `--list` marks these tests `+faux`. Cases and fake inputs live in
`tools/verify/`, which is never discovered as a test.

Only files tracked by git are considered (`git ls-files`). A copy in `out/` or
`work/` is not a test. A new test must be tracked in the repository.

The option is recognised on the parse line (`--check)` in a `case`), not in a
comment. `kernel/build-kernel.sh`, which only names `git apply --check`, is not
treated as a self-test.

The interpreter follows the first line of the file: `bash` when it contains
`bash`, otherwise `sh`. Scripts are stored without the execute bit.

## 3. Reading the output

One line per test, then the summary.

| Mark | Meaning | Counts as |
|---|---|---|
| `OK` | exit code 0 | passed |
| `ÉCHEC` | non-zero code, timeout, or files left in the tree | failure |
| `NON-EX` | test needs an input or a tool this machine lacks | not runnable, never a failure |

An `ÉCHEC` shows the last fault line of the log (`FAIL`, `ECHEC`, `error`, or
otherwise the last line written). The full log stays in the temporary folder,
which is deleted on exit.

`NON-EX` cases:

- **Missing tool**: output says `adb not found`, `java not found` or
  `… introuvable`. Tests that use the phone cannot run on a machine without
  `adb`; this is not a code fault.
- **Missing input**: the test asks for a built zip, a mounted tree or the source
  cache (`usage:`, `--tree is required`, `no zip`, `MISSING …`). The clone has
  none of these files; they are built (`ci/build12.sh`) and not versioned. Cases
  in `tools/verify/cases/` supply fake inputs for the 13 tests of §6.3. The ten
  tests of §6.4 still lack a case.
- **Argument expected**: the test exits with code 2 without running.

`--check` and `--dry-run` are check modes. When they request an argument, the
`FAIL` word they print does not make the case a failure.

## 4. Guards

**Writes stay inside the temporary folder.** Every test uses a fresh `TMPDIR`
and `HOME` under `$(mktemp -d)`, removed on exit (`trap 0 1 2 15`, including
errors).

**A test must leave no trace in the tree.** The script records
`git status --porcelain` before the first test and after each test. A change
makes the test `ÉCHEC` and prints the first three changed lines:

```
ÉCHEC  hw/b/write-test.sh   0s  le test a laissé des fichiers modifiés dans l'arbre :  M hw/a/selftest.sh
```

The reference is retaken after the failure. If the tree is already modified at
the start, the script reports this at the top and measures each test against
that state.

**Every test has a maximum time.** `timeout` is used when available; otherwise
the script runs its own guard. An overrun is an `ÉCHEC`
(`délai de 180s dépassé`).

## 5. GitHub Actions job

`.github/workflows/verify.yml` is separate from `build.yml`, which it does not
modify. It builds and publishes nothing.

- Triggers: every push to `main` and every merge request.
- Command: `bash tools/verify/all.sh --strict`.
- `pipefail` is on; the script exit code is the job exit code.
- Output is kept in the `verify-run` artefact for 7 days.
- `concurrency` cancels a previous run on the same reference.

`ubuntu-latest` provides `bash`, `git`, `python3`, `unzip`, `zip` and
`sha256sum`. It has no `adb`, `java` or `smali`; tests that need them run on fake
inputs under `tools/verify/fixtures/`, never on a phone.

## 6. Measured run on `main` (2026-12-13)

Command: `bash tools/verify/all.sh --strict`, on a clone of `main`, without
`adb`, `java` or network. Duration: about 2 minutes, including 53 s for
`hw/look/selftest.sh`, 50 s for `hw/display/verify/selftest.sh` and 8 s for
`hw/framework-patch/selftest.sh`.

```
essais    : 38
OK        : 28
échecs    : 0
non-exéc. : 10
```

Tests added later (`hw/flash/`, `hw/magisk/`,
`hw/sepolicy/install-mapping.sh`, `hw/sepolicy/precompiled.sh`,
`hw/look/apply-look.sh`) bring the total to 38. Ten still need an input; see
§6.4.

### 6.1 Tests that run on the repository as it is

| Test | What it verifies |
|---|---|
| `tools/audit/selftest.sh` | the zip analyser accepts a safe zip and refuses a dangerous one |
| `tools/diag/selftest.sh` | 7 fake phones, masking, conclusion, absence of writes |
| `tools/pc-test/selftest.sh` | 74 checks of the PC tools on a fake `adb` |
| `tools/preflight/selftest.sh` | 11 built zips; each check fires when required |
| `tools/restore/selftest.sh` | the restore installer on a fake `/dev/block` |
| `tools/diag/diag.sh --dry-run` | draft mode calls no `adb` and writes nothing |
| `hw/look/selftest.sh` | `bash -n`/`dash -n`, WAV, reproducible zip, apply and rollback on a fake device |
| `hw/network/selftest.sh` | six verdicts of `check-data.sh` and APN merge |
| `hw/display/verify/selftest.sh` | read of 120 Hz, verdict, rollback |
| `hw/sepolicy/selftest.sh` | 48 checks on SELinux trees from `fixtures/` |

Four more self-tests also pass: `hw/flash/selftest.sh`,
`hw/framework-patch/selftest.sh`, `hw/look/selftest-apply-look.sh` and
`hw/magisk/selftest.sh`.

### 6.2 `build-apns-conf.sh`: fixed defect

The old defect: `build-apns-conf.sh --check` without a file exited with code 1
and empty output. Causes: `shift 2` on a single argument made `bash` exit with 1
before any message, and an empty `BASE` reached `python3`.

The script now prints:

```
erreur: --check demande le fichier apns-conf.xml a examiner
usage: hw/network/apns/build-apns-conf.sh --check <apns-conf.xml>
```

and exits with code 2 (call error). `--base` without a file, `--standalone`
without an output and `--out` without a path report the same way. `--apply` is
unchanged: same merge and write.

Case `tools/verify/cases/hw_network_apns_build-apns-conf.sh` checks three points:
clear message without an argument (code 2), missing APNs list on a file without
FR entries (code 1, `manquants:`), and that `--base` without `--apply` writes
nothing (file SHA256 unchanged).

### 6.3 The 13 tests with a fake input

Cases in `tools/verify/cases/` supply a fake input from
`tools/verify/fixtures/`. The check supplies the input; the script is not
weakened.

| Test | Fake input | What the case checks |
|---|---|---|
| `hw/base/selftest.sh` | `make-base-zip.sh`: 2.1 MiB zip, same members and manifests as the real one, images filled with one byte | four refusals, correct installation on a fake `/dev/block`, zip audit; then refusal without `FIXTURE_OK=1` |
| `hw/vendor/selftest.sh` | `make-vendor-zip.sh`: 1 MiB `vendor.img`, no `odm.img` | refusals, correct installation, `odm` left alone, audit; then refusal without `FIXTURE_OK=1` |
| `hw/camera/gcam/install.sh --dry-run` | `make-trees.sh gcam-product` | full plan, "nothing written", refusal of the same tree by a real run |
| `hw/gapps/gapps-inject.sh --dry-run` | `make-gapps-zip.sh` + `make-trees.sh gapps-product` | zip hash, Phonesky and GmsCore plan, allowlist, "nothing was written", wrong SHA256 refused (code 3), tree marked refused |
| `hw/magisk/magisk-boot.sh --dry-run` | 1 MiB image and its sha256 | "expected : match", "nothing written", wrong hash refused (code 3, "Wrong kernel = no boot") |
| `hw/polish/02-vibration.sh --check` | `make-trees.sh polish-rom` | check hands over to `verify-boot-kit.sh`, which refuses a tree without `.boot-kit/applied.tsv` (code 1); nothing written; marked tree refused |
| `hw/sepolicy/02-vendor-permissive.sh --check` | `make-trees.sh sepolicy-vendor` | CIL domain found, `(typepermissive …)` announced, nothing written; undeclared domain refused (code 3); marked tree refused |
| `hw/vivo/neutralize-boot-services.sh --check` | `make-trees.sh vivo-system` | vivo `build.prop` recognised, active and already neutralised service counted, nothing written; non-vivo tree refused (code 3) |
| `hw/look/fetch-sources.sh --check` | empty cache, then cache with wrong sizes | `--list` reads two pinned lines; `--check` refuses `MISSING lawnchair`, `MISSING inter`, then wrong sizes (`SIZE`, `RESULT: REFUS`) |
| `tools/release/publish-release.sh --dry-run` | `make-rom-zip.sh`: dummy `super/boot/dtbo.img`, announced size as argument | `verify-zip.sh` passes, zip stays one file, `sha256.txt` holds the real hash, no draft created; marked zip refused outside dry run |
| `hw/look/profile/look-profile.sh --check` | `fixtures/bin/adb` | device, API, launcher, density and settings read; mode reports no write and sends no `settings put` |
| `hw/ui/firstboot.sh --dry-run` | `fixtures/bin/adb` | device read, three `would run` printed, fake `adb` receives no `settings put` |
| `tools/pc-test/test-boot.sh` | `fixtures/bin/adb` | mode `systeme`, file collection, `meta.txt` with `sys.boot_completed: 1`, verdict `DEMARRE CORRECTEMENT` from `analyze.sh` |

These cases do not prove a real boot, a real firmware image, the Magisk patch,
source downloads for the look pack, or the green path of
`02-vibration.sh --check` (needs `baksmali`/`java` and a patched
`services.jar`). The case checks the refusal, not the patch.

### 6.4 The 10 tests without a case

These tests need an input or argument the clone lacks. Several cannot be
modified here.

| Test | Reason |
|---|---|
| `hw/flash/restore.sh --check` | `--root … test only: prefix in front of /dev/block` |
| `hw/flash/write-partitions.sh --check` | mandatory `--root` option |
| `hw/framework-patch/01-extract-jars.sh --check` | `ERREUR: --tree ou --image est obligatoire` |
| `hw/framework-patch/02-patch-services.sh --check` | `ERREUR: --tree ou --jar est obligatoire` |
| `hw/framework-patch/03-patch-framework.sh --check` | `ERREUR: --tree ou --jar est obligatoire` |
| `hw/look/apply-look.sh --check` | `error: --tree DIR is required` |
| `hw/magisk/kernelsu-image.sh --check` | argument expected, nothing run (code 2) |
| `hw/magisk/magisk-image.sh --check` | argument expected, nothing run (code 2) |
| `hw/sepolicy/install-mapping.sh --check` | argument expected, nothing run (code 2) |
| `hw/sepolicy/precompiled.sh --check` | argument expected, nothing run (code 2) |

A case needs a fake `/dev/block`, test `services.jar` and `framework.jar`, or a
look tree. Without `java`/`baksmali`, the DEX check stays `UNKNOWN`; nothing is
simulated here.

## 7. Limits

1. **No test runs on a phone.** Checks use fake `adb`, fake `/dev/block` and
   built trees. A `PASS` verifies the logic, not that the S20 boots.
2. **The published zip is not judged.** Zip tests need a locally built zip;
   `tools/preflight/selftest.sh` and `tools/audit/selftest.sh` judge zips built
   for the test.
3. **Fake inputs are not the real product.** A tree marked `FIXTURE-MARKER` has
   no firmware, ROM or phone. Real scripts refuse it outside verification, and
   an `--apply` on a marked tree is always refused. See
   `tools/verify/fixtures/README.md`.
4. **A test that does nothing passes.** A script that exits 0 without checking
   anything counts as `OK`. Sections §6.1 and §6.3 state what each test checks.
5. **`--check` discovery covers scripts that declare it.** A check script named
   `check-*.sh` without a `--check` option is not discovered
   (`hw/network/check-data.sh`, for example: it reads a phone).
6. **A case can be wrong.** A case tests the test by checking output, not device
   truth. A false green case is possible; §6.3 states what each case checks.

## 8. Files

| File | Role |
|---|---|
| `tools/verify/all.sh` | discovery, run, timeout, `git status` check, summary |
| `tools/verify/cases/` | one case per test that needs an input |
| `tools/verify/fixtures/` | fake inputs: trees, zips, boot image, fake `adb`, `FIXTURE-MARKER` marker |
| `.github/workflows/verify.yml` | `verify` job, separate from the build |
| `docs/VERIFY.md` | this document |
