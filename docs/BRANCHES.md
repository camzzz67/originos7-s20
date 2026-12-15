# Branches: content and merges

State on 2026-12-13 for repository <https://github.com/camzzz67/originos7-s20>. Counts come from `git rev-list --left-right --count origin/main...<branch>` and `git diff --stat`, run on a fresh clone at that date.

## 1. Inventory before the merge

Remote branches are those printed by `git ls-remote --heads origin`; `main` is the reference. "Already in `main`" means the branch is an ancestor of `main`: all its commits are present.

| Branch | Commits outside `main` | Files added | Content | Already in `main` |
|---|---|---|---|---|
| `main` | — | — | Reference | — |
| `content-report` | 0 | 0 | Content report pushed on its own branch | Yes, ancestor |
| `run-report` | 1 | 2 | Build report of 2026-12-13 00:05: newer `reports/download.txt`, `reports/upload.txt` | No |
| `hw/vivo-services` | 4 | 5 | The 22 vivo services that do not start on the S20, the script that cuts them, the two target lists | No |
| `freebuff/647a59ce87f79e346475010c` | 9 | 13 | SELinux: state read, reversible permissive patch, refusal collection, rule generator, 48-check selftest | No |
| `freebuff/f5bd60ec07ca7146960fccf7` | 4 | 11 | GApps and Magisk: tree injector, package table, boot packager, procedure | Yes, except the document (§3) |
| `freebuff/19bd5e39b81623ea8e03dfbe` | 0 | 0 | One audit line in the README table | Yes, ancestor |
| `freebuff/6691f7f8bb8fe4191958cd19` | 0 | 0 | The single build line of the screen, the destinations | Yes, ancestor |
| `freebuff/6aa9cb698ff862278516354e` | 0 | 0 | `CORE.md` in the README table | Yes, ancestor |
| `freebuff/d2ffbfba9b6a198e8b880a5a` | 0 | 0 | `NETWORK.md` in the README table | Yes, ancestor |
| `freebuff/dc5ec473a4bc44220d2cb8a1` | 0 | 0 | SELinux domain `originos_fod` for fingerprint | Yes, ancestor |

Six branches added nothing: their tips are ancestors of `main`. Their work was published directly on `main` at the time.

## 2. Merges

Merges ran in this order, one branch at a time. After each merge: expected files present, `bash -n` on the 113 `.sh` scripts, `dash -n` on the 34 scripts declaring `#!/bin/sh`, and selftests passed.

| Order | Branch | Merge commit | Conflict |
|---|---|---|---|
| 1 | `hw/vivo-services` | `8b8e76c` | None |
| 2 | `freebuff/647a59ce87f79e346475010c` | `ffde19c` | None |
| 3 | `freebuff/f5bd60ec07ca7146960fccf7` | `06df85c` | Yes, §3 |
| 4 | `run-report` | `31d46a4` | None |

What entered `main`:

- `hw/vivo-services`: `docs/VIVO-SERVICES.md` and `hw/vivo/` (4 files).
- `freebuff/647a…`: `docs/SEPOLICY.md` and `hw/sepolicy/` (12 files, including `selftest.sh` with 48 checks).
- `freebuff/f5bd…`: the 4 GApps/Magisk commits, including `hw/gapps/gapps-inject.sh` and `hw/magisk/magisk-boot.sh`.
- `run-report`: `reports/download.txt` (build of 2026-12-13 00:05) and `reports/upload.txt`. The `main` copy dated 2026-12-12 20:38 was older; the newer version was kept and the old one remains in history.

## 3. Conflict resolution

`docs/GAPPS-MAGISK.md` was added on both sides (add/add); `git merge` refused to choose.

- `main`: 723 lines, including section "Décision de place" (budget, `playstore` profile, removal of the four AI folders, `JoviIme` keyboard, GCam).
- Branch: 610 lines, without that section.

The `main` version includes all content of the branch version plus that section. Resolution: **keep the `main` version**. To merge without conflict, the file was first removed from the branch (commit `96374a8`, message "drop the older GApps doc"). The branch text remains in commit `c2dfb7e`.

The ten other files of the branch are identical byte for byte to `main` (same Git object).

## 4. Deleted branches

After the merge, these ten branches were deleted. `main` was unchanged.

```
content-report
run-report
hw/vivo-services
freebuff/19bd5e39b81623ea8e03dfbe
freebuff/647a59ce87f79e346475010c
freebuff/6691f7f8bb8fe4191958cd19
freebuff/6aa9cb698ff862278516354e
freebuff/d2ffbfba9b6a198e8b880a5a
freebuff/dc5ec473a4bc44220d2cb8a1
freebuff/f5bd60ec07ca7146960fccf7
```

After the merge, each branch tip is in the history of `main` and its content is in `main` files.

## 5. CI branch

`run-report` is CI output, not a work branch. `.github/workflows/build.yml` recreates it at each build with `git push --force origin HEAD:run-report`. The reports stay on `run-report` and in `main` files (`reports/download.txt`, `reports/last-run.md`). The `main` copy is a snapshot; the `run-report` copy follows the last build.

## 6. Inconsistencies fixed in the same pass

| Problem | Fix |
|---|---|
| `docs/VENDOR.md` said `docs/VENDOR-LEVEL.md` did not exist, while the file exists and `docs/PREFLIGHT.md` and `tools/preflight/preflight.py` link to it (sections 2, 4, 5) | Replaced with a link to `VENDOR-LEVEL.md` and the roles: `VENDOR-LEVEL.md` for raw measurements, `VENDOR.md` for comparison and choice. No measurement value lost |
| `hw/ims/carrierconfig/README.md` and `hw/vendor/gaps/README.md` linked to `../../docs/…` from two levels down: dead link | Changed to `../../../docs/…` |
| `docs/HANDOFF.md` listed absent `ci/build3a.sh` and `ci/build3b.sh`, and omitted `ci/build14.sh`, `ci/brand.sh`, `ci/vendorprops.sh` called by the workflow | List corrected to real files; workflow call order fixed |
| `README.md` omitted `VENDOR.md`, `VIVO-SERVICES.md`, `SEPOLICY.md` and this document | Four lines added to the Documentation table |

## 7. Checks after the last merge

| Check | Result |
|---|---|
| `bash -n` on `.sh` scripts | 173 files, 0 errors |
| `dash -n` on scripts whose first line is `#!/bin/sh` | 40 files, 0 errors |
| `python3 -m py_compile` on `.py` scripts | 0 errors |
| Relative links of `.md` and `.txt` | 0 dead links |
| `tools/audit/selftest.sh` | PASS |
| `tools/preflight/selftest.sh` | 16 ok, 0 failed |
| `tools/restore/selftest.sh` | 14 passed, 0 failed |
| `tools/pc-test/selftest.sh` | 74 passed, 0 failed |
| `hw/look/selftest.sh` | PASS, 55 checks |
| `hw/network/selftest.sh` | 14 ok, 0 failed |
| `hw/display/verify/selftest.sh` | 16 passed, 0 failed |
| `hw/sepolicy/selftest.sh` | PASS, 48 checks |
| `hw/base/selftest.sh` and `hw/vendor/selftest.sh` | Not run: need a built zip (`out/…zip`) absent from this clone; exit 2 with `usage` |

Scripts declaring `#!/usr/bin/env bash` use arrays, `[[ ]]` or `<(…)` and do not pass `dash -n`; the `dash -n` check covers scripts declaring `#!/bin/sh`.

## 8. Later merges, 2026-12-13 evening

`main` received `release-presentation`, then `test/install-logical`, without conflict.

| Order | Branch | Merge commit | Conflict |
|---|---|---|---|
| 5 | `release-presentation` (`e93fc75`) | `315ff21` (merge of request #5) | None |
| 6 | `test/install-logical` (`ad6e3aa`) | `ecc2e39` (merge of request #6) | None |

- `release-presentation`: public French `README.md`, `CHANGELOG.md`, `CREDITS.md`, `LICENSE`, `DISCLAIMER.md`, `docs/INDEX.md`.
- `test/install-logical`: `tools/install-test/`, test bench of the logical installer, 49 checks and its README.

`README.md` had no conflict: `git merge` took the `release-presentation` version. `assets/install-logical.sh` stays the `0e313f2` version, already brought by `test/install-logical`.

Sections 1 to 4 describe the morning state. The remote repository also carries `release-presentation`, `test/install-logical`, `run-report`, `wip/fingerprint`, `wip/look-autoboot`, `wip/look-module` and a `freebuff/…` branch. The last two merges are in the history of `main`.
