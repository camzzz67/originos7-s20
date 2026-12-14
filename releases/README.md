# Releases

| Version | Date | State | Notes |
|---|---|---|---|
| v0.1.0-pre | 2026-12-12 | pre-release, experimental | [RELEASE_NOTES.md](RELEASE_NOTES.md) |

## Downloads

| File | Size | Link |
|---|---|---|
| ROM, one zip | see `sha256.txt` of the release | the direct link in the release page |
| `sha256.txt`, `sizes.txt` | the hash and the size of every file | the release |
| Look module `OriginOS7-look-<version>.zip` | see `sha256.txt` | the release |
| Root packs: `boot-magisk-*.img`, `boot-apatch.img`, the four manager APKs | see `sha256.txt` | the release |
| ArtisanROM Odin pack | see the release page | [pixeldrain](https://pixeldrain.com/u/J9kMZ5zY) |

The SHA256 of every file is in the `sha256.txt` that `publish-release.sh`
writes in the release, and in `docs/ZIP.txt` for the build that made the
zip. This table carries no number: it went stale on the next build.

GitHub limits one release asset to 2 GiB. **Nothing is split.** A zip under
2 GiB is a release asset; a bigger one is served by the direct link
`--mirror` gives, and `publish-release.sh` stops when it has neither. The
release page carries that one link, its size and its hash.

Root methods and their files: [docs/ROOT.md](../docs/ROOT.md).

The build workflow replaces the `v0.1.0-pre` release at each run that produces
a new zip, and updates `reports/download.txt`.

## Files

| File | Content |
|---|---|
| [RELEASE_NOTES.md](RELEASE_NOTES.md) | notes published with v0.1.0-pre |
| [CHANGELOG.md](CHANGELOG.md) | history of the project |

The build job reads `releases/RELEASE_NOTES.md` when it publishes the release.
Keep the path.

Source inputs and sizes: [docs/SOURCES.md](../docs/SOURCES.md).
Install steps: [docs/INSTALL.md](../docs/INSTALL.md).
