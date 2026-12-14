# Verify: one command proves the repository still works

`tools/verify/all.sh` runs every self-test of the repository, one by one, without
a phone and without a network. It finds the tests itself: there is no list to
keep up to date, so a merge cannot break the list.

One summary counts at the end, as the script writes it:

```
essais    : 38
OK        : 28
échecs    : 0
non-exéc. : 10
```

Exit codes: `0` the run happened (read the summary), `1` in `--strict` mode with
at least one check failing, `2` wrong call, `3` no check found.

---

## 1. Run it

```sh
sh tools/verify/all.sh                  # run everything, code 0 even on failure
sh tools/verify/all.sh --strict         # code 1 as soon as a check fails: this is what CI runs
sh tools/verify/all.sh --list           # show what would run, run nothing
sh tools/verify/all.sh --timeout 300    # 300 s per check (default 180; VERIFY_TIMEOUT does the same)
```

It needs `sh`, `bash`, `git`, and the tools the repository checks use (`unzip`,
`zip`, `python3`, `sha256sum`). Nothing is installed, nothing is downloaded.
`--list` runs no check.

The script is in `/bin/sh`: `sh tools/verify/all.sh` and
`bash tools/verify/all.sh` give the same result.

---

## 2. What it finds

| Rule | Example |
|---|---|
| any file named `selftest.sh`, run without argument | `tools/audit/selftest.sh` |
| any other `*.sh` whose name holds `test`, run without argument | `tools/pc-test/test-boot.sh` |
| any `*.sh` that parses the `--dry-run` option, run with `--dry-run` | `tools/diag/diag.sh` |
| any `*.sh` that parses the `--check` option and not `--dry-run`, run with `--check` | `hw/sepolicy/02-vendor-permissive.sh` |

A test that needs an input has a **case** in `tools/verify/cases/`: the file
name is the path of the test with `/` written `_`. The case builds a fake input
in the temporary folder, runs the real test with the right arguments, and
checks what the test answered. `--list` marks those tests `+faux`. The cases and
the fake inputs are in `tools/verify/`, which is never found as a test.

Only files **tracked by git** are seen (`git ls-files`): a copy lying around in
`out/` or `work/` is not a test. A new test must therefore be added to the
repository to be run.

The option is recognised on its parse line (`--check)` in a `case`), not in a
comment: `kernel/build-kernel.sh`, which only names `git apply --check`, is not
taken for a self-test.

The interpreter follows the first line of the file: `bash` when it holds `bash`,
`sh` otherwise. The repository ships the scripts without the execute bit, so
that is not a problem.

---

## 3. Read the output

One line per test, then the summary.

| Mark | Meaning | Counts as |
|---|---|---|
| `OK` | exit code 0 | passed |
| `ÉCHEC` | non-zero code, timeout, or files left in the tree | failure |
| `NON-EX` | the test needs an input or a tool this machine does not have | not runnable, never a failure |

An `ÉCHEC` shows the last fault line of the log (`FAIL`, `ECHEC`, `error`,
otherwise the last line written). The full detail stays in the temporary folder,
deleted on exit, so the line shown is what to read.

The `NON-EX` cases:

- **missing tool**: the output says `adb not found`, `java not found`,
  `… introuvable` for a tool the repository uses. On a machine without `adb`,
  the tests that talk to the phone cannot run; that is not a proof that the
  code is wrong;
- **missing input**: the test wants a built zip, a mounted tree, or the source
  cache, and it says so (`usage:`, `--tree is required`, `no zip`,
  `MISSING …`). The clone has no such files: they are built (`ci/build12.sh`)
  and not versioned. The tests of the list of §6.3 are no longer in that case:
  `tools/verify/cases/` gives them a fake input. The ten tests of §6.4 are still
  there, and their case remains to be written;
- **argument expected**: the test exits with code 2 without running anything.

`--check` and `--dry-run` are check modes: when they ask for an argument, the
`FAIL` word they print does not turn the case into a failure.

---

## 4. The guards

**Nothing is written outside the temporary folder.** Every test runs with a
fresh `TMPDIR` and `HOME`, in `$(mktemp -d)`, erased on exit (even on error,
`trap 0 1 2 15`).

**A test must leave no trace in the tree.** The script takes
`git status --porcelain` before the first test, then after each test. If the
list changes, the test is `ÉCHEC` and the first three faulty lines are shown:

```
ÉCHEC  hw/b/write-test.sh   0s  le test a laissé des fichiers modifiés dans l'arbre :  M hw/a/selftest.sh
```

The reference is taken again after the failure, so the next test is not blamed
in turn. If the tree was already modified at the start, the script says so at
the top and still measures each test against that state.

**Every test has a maximum time.** `timeout` is used when present, otherwise
the script installs its own guard. An overrun is an `ÉCHEC`
(`délai de 180s dépassé`).

---

## 5. The GitHub Actions job

`.github/workflows/verify.yml` is separate from `build.yml`, which is not
modified. It builds nothing and publishes nothing.

- triggers: every push to `main`, every merge request;
- command: `bash tools/verify/all.sh --strict`;
- `pipefail` is on: the exit code of the script is the one of the job;
- the output is kept in the `verify-run` artefact (7 days);
- `concurrency` cancels a previous run on the same reference.

`ubuntu-latest` has `bash`, `git`, `python3`, `unzip`, `zip`, `sha256sum`. It has
no `adb`, no `java`, no `smali`: the tests that need them run on the fake inputs
of `tools/verify/fixtures/`, never on a phone.

---

## 6. Real result of the run on `main` (2026-12-13)

Command: `bash tools/verify/all.sh --strict`, on a clone of `main`, without
`adb`, without `java`, without a network. Duration: about 2 minutes, of which
53 s for `hw/look/selftest.sh`, 50 s for `hw/display/verify/selftest.sh` and
8 s for `hw/framework-patch/selftest.sh`.

```
essais    : 38
OK        : 28
échecs    : 0
non-exéc. : 10
```

More tests arrived on `main` since that count (`hw/flash/`, `hw/magisk/`,
`hw/sepolicy/install-mapping.sh`, `hw/sepolicy/precompiled.sh`,
`hw/look/apply-look.sh`): the total is 38. Ten still ask for an input, see §6.4.

### 6.1 The tests that run on the repository as it is

| Test | What it proves |
|---|---|
| `tools/audit/selftest.sh` | the zip analyser accepts a safe zip and refuses a dangerous one |
| `tools/diag/selftest.sh` | the 7 fake phones, the masking, the conclusion, the absence of writes |
| `tools/pc-test/selftest.sh` | 74 checks of the PC tools on a fake `adb` |
| `tools/preflight/selftest.sh` | 11 built zips, each check fires when it must |
| `tools/restore/selftest.sh` | the restore installer on a fake `/dev/block` |
| `tools/diag/diag.sh --dry-run` | the draft mode does not call `adb` and writes nothing |
| `hw/look/selftest.sh` | `bash -n`/`dash -n`, WAV, reproducible zip, apply and rollback on a fake device |
| `hw/network/selftest.sh` | the six verdicts of `check-data.sh` and the APN merge |
| `hw/display/verify/selftest.sh` | the read of the 120 Hz, the verdict, the rollback |
| `hw/sepolicy/selftest.sh` | 48 checks on the SELinux trees of `fixtures/` |

Four self-tests arrived since and pass too: `hw/flash/selftest.sh`,
`hw/framework-patch/selftest.sh`, `hw/look/selftest-apply-look.sh` and
`hw/magisk/selftest.sh`. They are not described in this table.

### 6.2 The `build-apns-conf.sh` test: fixed

The old defect: `build-apns-conf.sh --check` without a file exited with code 1
and an empty output. Two causes: `shift 2` on a single argument made `bash` exit
with 1 before any message, and an empty `BASE` went into `python3`.

The script now names what is missing:

```
erreur: --check demande le fichier apns-conf.xml a examiner
usage: hw/network/apns/build-apns-conf.sh --check <apns-conf.xml>
```

and exits with code 2 (call error). `--base` without a file, `--standalone`
without an output and `--out` without a path say the same thing. The behaviour
of `--apply` does not change: the merge and the write are the same.

The case `tools/verify/cases/hw_network_apns_build-apns-conf.sh` checks three
things: the clear message without argument (code 2), the list of missing APNs on
a file without a `FR-` block (code 1, `manquants:`), and the fact that `--base`
without `--apply` writes nothing (the sha256 of the file does not change).

### 6.3 The 13 tests that were not runnable

Those thirteen tests now run on a fake input of `tools/verify/fixtures/`, by a
case of `tools/verify/cases/`: it is the check that provides the input, not the
script that loosens up. Ten other tests still ask for an input: see §6.4.

| Test | Fake input | What the case checks |
|---|---|---|
| `hw/base/selftest.sh` | `make-base-zip.sh`: 2.1 MiB zip, same members and manifests as the real one, images filled with one byte | the four refusals, the correct installation on a fake `/dev/block`, the audit of the zip; then that the installer refuses the same zip without `FIXTURE_OK=1` |
| `hw/vendor/selftest.sh` | `make-vendor-zip.sh`: `vendor.img` of 1 MiB, no `odm.img` | the refusals, the correct installation, `odm` left alone, the audit; then the refusal without `FIXTURE_OK=1` |
| `hw/camera/gcam/install.sh --dry-run` | `make-trees.sh gcam-product` | the full plan, "nothing written", and the refusal of the same tree by a real run |
| `hw/gapps/gapps-inject.sh --dry-run` | `make-gapps-zip.sh` + `make-trees.sh gapps-product` | the hash of the zip, the Phonesky and GmsCore plan, the allowlist found, "nothing was written", a wrong SHA256 refused (code 3), the tree marked refused |
| `hw/magisk/magisk-boot.sh --dry-run` | a 1 MiB image and its sha256 | "expected : match", "nothing written", a wrong hash refused (code 3, "Wrong kernel = no boot") |
| `hw/polish/02-vibration.sh --check` | `make-trees.sh polish-rom` | the check hands over to `verify-boot-kit.sh`, which refuses a tree without `.boot-kit/applied.tsv` (code 1); nothing is written; the marked tree is refused |
| `hw/sepolicy/02-vendor-permissive.sh --check` | `make-trees.sh sepolicy-vendor` | the domain of the CIL found, `(typepermissive …)` announced, nothing written; an undeclared domain is refused (code 3); the marked tree is refused |
| `hw/vivo/neutralize-boot-services.sh --check` | `make-trees.sh vivo-system` | vivo `build.prop` recognised, active service and already neutralised file counted, nothing written; a non-vivo tree is refused (code 3) |
| `hw/look/fetch-sources.sh --check` | an empty cache, then a cache with wrong sizes | `--list` reads the two pinned lines; `--check` refuses `MISSING lawnchair`, `MISSING inter`, then the wrong sizes (`SIZE`, `RESULT: REFUS`) |
| `tools/release/publish-release.sh --dry-run` | `make-rom-zip.sh`: dummy `super/boot/dtbo.img`, announced size passed as an argument | `verify-zip.sh` passes, the zip stays a single file, `sha256.txt` holds the real hash, the draft is not created; the marked zip is refused outside the dry run |
| `hw/look/profile/look-profile.sh --check` | `fixtures/bin/adb` | the device, the API, the launcher, the density and the settings are read; the mode says it writes nothing and sent no `settings put` |
| `hw/ui/firstboot.sh --dry-run` | `fixtures/bin/adb` | the device is read, the three `would run` are printed, and the fake `adb` received no `settings put` |
| `tools/pc-test/test-boot.sh` | `fixtures/bin/adb` | mode `systeme`, collection of the files, `meta.txt` with `sys.boot_completed: 1`, verdict `DEMARRE CORRECTEMENT` written by `analyze.sh` |

What those cases do not prove, and that stays out of reach of a clone: a real
boot, a real firmware image, the Magisk patch itself, the download of the
sources of the look pack, and the green path of `02-vibration.sh --check` (it
needs `baksmali`/`java` and an already patched `services.jar`). The case checks
the refusal, not the patch.

### 6.4 The 10 tests still not runnable

Those tests are not in the thirteen of §6.3: they need an input or an argument
this clone does not have, and several must not be modified here.

| Test | Reason |
|---|---|
| `hw/flash/restore.sh --check` | `--root … test only: prefix in front of /dev/block` |
| `hw/flash/write-partitions.sh --check` | same mandatory `--root` option |
| `hw/framework-patch/01-extract-jars.sh --check` | `ERREUR: --tree ou --image est obligatoire` |
| `hw/framework-patch/02-patch-services.sh --check` | `ERREUR: --tree ou --jar est obligatoire` |
| `hw/framework-patch/03-patch-framework.sh --check` | `ERREUR: --tree ou --jar est obligatoire` |
| `hw/look/apply-look.sh --check` | `error: --tree DIR is required` |
| `hw/magisk/kernelsu-image.sh --check` | argument expected, nothing was run (code 2) |
| `hw/magisk/magisk-image.sh --check` | argument expected, nothing was run (code 2) |
| `hw/sepolicy/install-mapping.sh --check` | argument expected, nothing was run (code 2) |
| `hw/sepolicy/precompiled.sh --check` | argument expected, nothing was run (code 2) |

To make them runnable, a case must build the input, like the ones of §6.3: a
fake `/dev/block`, a test `services.jar` and `framework.jar`, a look tree.
Without `java`/`baksmali`, the DEX check would stay `UNKNOWN`: a false green
would be worse than that `NON-EX`, so nothing is simulated here.

---

## 7. What that command does not prove

1. **Nothing here runs on a phone.** Every check runs on fake `adb`, fake
   `/dev/block` and built trees. A `PASS` says the logic is the one written, not
   that the S20 boots.
2. **The published zip is not judged.** The tests that read a zip want a zip
   built locally; `tools/preflight/selftest.sh` and `tools/audit/selftest.sh`
   judge zips built on purpose.
3. **The fake inputs are not the real product.** A tree marked
   `FIXTURE-MARKER` has no firmware, no ROM, no phone. The real scripts refuse it
   outside the verification, and an `--apply` on a marked tree is always
   refused. See `tools/verify/fixtures/README.md`.
4. **A test that does nothing passes.** A script that exits 0 without checking
   anything counts as `OK`. The list of §6.1 and the table of §6.3 name what
   each one really checks.
5. **The `--check` mode counts for the scripts that declare it only.** A check
   script named `check-*.sh` without a `--check` option is not found
   (`hw/network/check-data.sh`, for example: it reads a phone).
6. **A case can be wrong.** The case is a test of the test: it checks the
   output, not the truth of the result on a device. A false green case is
   possible; §6.3 says what each case checks so that it can be read.

---

## 8. Files

| File | Role |
|---|---|
| `tools/verify/all.sh` | discovery, run, timeout, `git status` check, summary |
| `tools/verify/cases/` | one case per test that needs an input: builds the input, runs the real test, checks its output |
| `tools/verify/fixtures/` | fake inputs: trees, zips, boot image, fake `adb`, `FIXTURE-MARKER` marker |
| `.github/workflows/verify.yml` | the `verify` job, separate from the build |
| `docs/VERIFY.md` | this document |
