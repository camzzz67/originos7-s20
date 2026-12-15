# tools/release

Three scripts keep one download link alive.

| Script | Function | Runs on |
|---|---|---|
| `publish-release.sh` | verify the zip, split it, write hashes, create a draft, upload, check the server copy, publish, then check every public link | the machine holding the zip (the Actions runner or the owner's PC) |
| `check-release.sh` | check every file behind the one link given to the owner without downloading 7.6 GB | any machine |
| `guard-no-delete.sh` | fail when a workflow or script deletes a published release | any machine |

`verify-zip.sh` and `update-docs.sh` are older tools; `publish-release.sh`
calls both.

## Rule

A published release is a link people already have. It is never deleted and
never replaced. A new build publishes a new tag (`rom-v2`, `rom-v3`…). The old
page keeps working, so the old link stays valid.

On 2026-12-12 the Publish step of `Build Origin OS 7 for S20` ran
`gh release delete v0.1.0-pre --yes || true` before `gh release create`. The
create failed and the release was gone. `guard-no-delete.sh` refuses that
command now, and `publish-release.sh` runs the guard first.

## Publish

```sh
bash tools/release/publish-release.sh out/OriginOS7-S20.zip --tag rom-v1
```

- It stops at the first problem. Nothing is published or deleted.
- It refuses a tag that already has a release. Give a new tag.
- It creates the release as a **draft**, so a half upload is not a public link.
- After upload, it compares the size and server digest of every file. Only then
  does it publish the draft.
- Then it checks every public link: status, exact size, first and last MiB.
- Last, it writes the link, size and SHA256 into `docs/INSTALL.md`,
  `docs/TESTING.md` and `docs/DOWNLOAD.md`.
- `--dry-run` stops before the draft and prints the parts and hashes.

## Check

```sh
bash tools/release/check-release.sh --link <the link given to the owner>
```

It uses `HEAD` and ranged reads only, about 2 MiB per file. `--deep` reads
everything and hashes it. Exit code `0` good, `1` dead or damaged, `2` bad
usage.

## Limits that decide the design

- GitHub stops at **2 GiB per release asset**. 7.6 GB needs 4 parts.
- A release can hold up to 1000 assets, with no limit on total size or
  bandwidth.
- `releases/latest` belongs to the newest non-prerelease release. Other
  releases of this repository (`content-report`, `restore-v1.0.0`) take it, so
  `latest/download/...` is not a safe link. A fixed tag page is safe.

## Wiring into CI

`.github/workflows/publish.yml` still uploads one asset under 2 GiB and stops
on a larger zip. To publish the full ROM from a run, call:

```sh
bash tools/release/publish-release.sh out/OriginOS7-S20.zip --tag "rom-$(date +%Y%m%d-%H%M)" \
  --announced-size "$SIZE" --announced-sha256 "$SHA256"
```

The workflow file is outside this directory. Change it deliberately and keep
the rule above.

Also set, once, in the repository: **Settings > Releases > Enable release
immutability**. It blocks edits and deletions of published releases, even from
a workflow.
