# The branches: what they brought, what is merged

State on 2026-12-13, repository <https://github.com/camzzz67/originos7-s20>.
Each figure comes from `git rev-list --left-right --count origin/main...<branch>`
and from `git diff --stat`, run again on a fresh clone at that date.

## 1. Inventory before the merge

The remote branches are those `git ls-remote --heads origin` prints today; `main` is the one this page describes. "already in `main`" means that the branch
is an ancestor of `main`: all its commits are there.

| Branch | Commits outside `main` | Files added | What it brings | Already in `main` |
|---|---|---|---|---|
| `main` | — | — | reference | — |
| `content-report` | 0 | 0 | content report pushed on its own branch | yes, ancestor |
| `run-report` | 1 | 2 | build report of 2026-12-13 00:05: newer `reports/download.txt`, `reports/upload.txt` | no |
| `hw/vivo-services` | 4 | 5 | the 22 vivo services that do not start on the S20, the script that cuts them, the two target lists | no |
| `freebuff/647a59ce87f79e346475010c` | 9 | 13 | SELinux: state read, reversible permissive patch, collection of the refusals, rule generator, selftest of 48 checks | no |
| `freebuff/f5bd60ec07ca7146960fccf7` | 4 | 11 | GApps and Magisk: tree injector, package table, boot packager, procedure | yes, except the doc (see §3) |
| `freebuff/19bd5e39b81623ea8e03dfbe` | 0 | 0 | one audit line in the README table | yes, ancestor |
| `freebuff/6691f7f8bb8fe4191958cd19` | 0 | 0 | the single build line of the screen, the destinations | yes, ancestor |
| `freebuff/6aa9cb698ff862278516354e` | 0 | 0 | `CORE.md` in the README table | yes, ancestor |
| `freebuff/d2ffbfba9b6a198e8b880a5a` | 0 | 0 | `NETWORK.md` in the README table | yes, ancestor |
| `freebuff/dc5ec473a4bc44220d2cb8a1` | 0 | 0 | the SELinux domain `originos_fod` of the fingerprint | yes, ancestor |

Six of those branches added nothing: their tip is already an ancestor of `main`.
Their work was published straight on `main` at the time.

## 2. What was merged

Merges made in this order, one branch at a time. After each merge: the expected
files are present, `bash -n` passes on the 113 `.sh` scripts, `dash -n` passes on
the 34 scripts in `#!/bin/sh`, and the selftests pass.

| Order | Branch | Merge | Conflict |
|---|---|---|---|
| 1 | `hw/vivo-services` | `8b8e76c` | none |
| 2 | `freebuff/647a59ce87f79e346475010c` | `ffde19c` | none |
| 3 | `freebuff/f5bd60ec07ca7146960fccf7` | `06df85c` | yes, see §3 |
| 4 | `run-report` | `31d46a4` | none |

What enters `main`:

- `hw/vivo-services`: `docs/VIVO-SERVICES.md` and `hw/vivo/` (4 files);
- `freebuff/647a…`: `docs/SEPOLICY.md` and `hw/sepolicy/` (12 files, of which
  `selftest.sh` with its 48 checks);
- `freebuff/f5bd…`: the 4 GApps/Magisk commits, of which
  `hw/gapps/gapps-inject.sh` and `hw/magisk/magisk-boot.sh`;
- `run-report`: `reports/download.txt` (build of 2026-12-13 00:05) and
  `reports/upload.txt`. The copy of `main` was from 2026-12-12 20:38: the newer
  version is kept, the old one stays in the history.

## 3. The conflict, and how it was solved

One real collision: `docs/GAPPS-MAGISK.md`, added on both sides (add/add).
`git merge` refuses to choose.

- `main`: 723 lines, with the section "Décision de place" (budget, `playstore`
  profile, removal of the four AI folders, `JoviIme` keyboard, GCam).
- branch: 610 lines, without that section.

The version of `main` therefore holds everything the branch one says, plus that
section. Resolution: **keep the version of `main`**. So that the merge stays
possible without a conflict, the file was removed from the branch first (commit
`96374a8`, message "drop the older GApps doc"). The merge then keeps the file of
`main`, and the text of the branch stays in its commit `c2dfb7e`.

The ten other files of the branch are identical byte for byte to `main` (same Git
object): the branch brought no other work.

No branch overwrote newer work: the older branch was set aside, and only for one
file of which `main` was a superset.

## 4. What was deleted

After the merge, the ten branches below are deleted. `main` is left alone.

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

Nothing is lost: after the merge, each branch has its tip in the history of
`main`, and its content is in the files of `main`.

## 5. What stays apart on purpose

Nothing, at this date. One reservation only: `run-report` is not a work branch
but a **CI output**. `.github/workflows/build.yml` rewrites it at each build with
`git push --force origin HEAD:run-report`. A next build will therefore create
that branch again, and that is normal: it carries no work to merge, only the
report of the last run.

The reports stay on `run-report` **and** in the files of `main`
(`reports/download.txt`, `reports/last-run.md`). The copy of `main` is a snapshot;
the one of `run-report` follows the last build.

## 6. Inconsistencies fixed in the same pass

| Problem | Fix |
|---|---|
| `docs/VENDOR.md` said "`docs/VENDOR-LEVEL.md` does not exist in this repository", while the file is there and `docs/PREFLIGHT.md` and `tools/preflight/preflight.py` point to it (sections 2, 4 and 5) | the sentence is replaced by a link to `VENDOR-LEVEL.md`, with the roles written: `VENDOR-LEVEL.md` = raw measurements, `VENDOR.md` = comparison and choice. The measurement values stay in place, none is lost |
| `hw/ims/carrierconfig/README.md` and `hw/vendor/gaps/README.md` pointed to `../../docs/…` from a folder two levels down: dead link | `../../../docs/…` |
| `docs/HANDOFF.md` listed `ci/build3a.sh` and `ci/build3b.sh`, absent from the repository, and left out `ci/build14.sh`, `ci/brand.sh`, `ci/vendorprops.sh`, called by the workflow | list put back on the real files, and call order of the workflow fixed |
| `README.md` listed neither `VENDOR.md`, nor `VIVO-SERVICES.md`, nor `SEPOLICY.md`, nor this document | four lines added to the "Documentation" table |

## 7. Checks after the last merge

| Check | Result |
|---|---|
| `bash -n` on the `.sh` scripts | 173 files, 0 error |
| `dash -n` on the scripts whose first line is `#!/bin/sh` | 40 files, 0 error |
| `python3 -m py_compile` on the `.py` scripts | 0 error |
| relative links of the `.md` and `.txt` | 0 dead link |
| `tools/audit/selftest.sh` | PASS |
| `tools/preflight/selftest.sh` | 16 ok, 0 failed |
| `tools/restore/selftest.sh` | 14 passed, 0 failed |
| `tools/pc-test/selftest.sh` | 74 passed, 0 failed |
| `hw/look/selftest.sh` | PASS, 55 checks |
| `hw/network/selftest.sh` | 14 ok, 0 failed |
| `hw/display/verify/selftest.sh` | 16 passed, 0 failed |
| `hw/sepolicy/selftest.sh` | PASS, 48 checks |
| `hw/base/selftest.sh` and `hw/vendor/selftest.sh` | not run: they need a built zip (`out/…zip`) absent from this clone, and exit 2 with `usage` |

The `bash` scripts that use arrays, `[[ ]]` or `<(…)` do not pass `dash -n`:
that is expected, they declare `#!/usr/bin/env bash`. The `dash -n` check
therefore covers the scripts that declare `#!/bin/sh`.

## 8. Two more merges, on 2026-12-13 (evening)

`main` received `release-presentation`, then `test/install-logical`, in that
order, without conflict.

| Order | Branch | Merge | Conflict |
|---|---|---|---|
| 5 | `release-presentation` (`e93fc75`) | `315ff21` (merge of request #5) | none |
| 6 | `test/install-logical` (`ad6e3aa`) | `ecc2e39` (merge of request #6) | none |

- `release-presentation`: public `README.md` in French, `CHANGELOG.md`,
  `CREDITS.md`, `LICENSE`, `DISCLAIMER.md`, `docs/INDEX.md`;
- `test/install-logical`: `tools/install-test/`, the test bench of the logical
  installer, its 49 checks and its README.

`README.md` had no conflict: `git merge` took the version of
`release-presentation` without asking anything. `assets/install-logical.sh` stays
the one of `0e313f2` as `test/install-logical` had already brought it.

Sections 1 to 4 describe the state of the morning. Since then, the remote
repository also carries `release-presentation`, `test/install-logical`,
`run-report`, `wip/fingerprint`, `wip/look-autoboot`, `wip/look-module` and a
`freebuff/…` branch. The last two merges are in the history of `main`.
