# Fake inputs for verification

These files give the self-tests inputs that a clone does not contain: a system
tree, an archive, a boot image and a fake `adb`. They never replace a real
phone or a real zip. They prove the scripts' logic, not that the S20 boots.

## Marker

Every fake tree and fake archive carries a `FIXTURE-MARKER` file (or
`META-INF/FIXTURE-MARKER.txt` in a zip). A real script that receives this marker
refuses to work, except in the intended case:

- `tools/verify/all.sh` exports `ORIGINOS_FIXTURE=1`, and only for read-only
  modes (`--check`, `--dry-run`, `--list`);
- an `--apply` on a marked tree is always refused;
- the `hw/base` and `hw/vendor` installers also require `FIXTURE_OK=1`, which
  only `hw/*/selftest.sh` exports, because that test writes to a fake
  `/dev/block` in its own temporary folder.

The fake `adb` refuses to answer without `ORIGINOS_FIXTURE=1`.

## Contents

| File | Role |
|---|---|
| `lib.sh` | shared case functions (`fx_ok`, `fx_has`, `fx_rc`, `fx_end`) |
| `bin/adb` | fake `adb`: one connected S20 with `sys.boot_completed=1` |
| `make-base-zip.sh` | test zip for `hw/base/selftest.sh`: four images of a few KiB |
| `make-vendor-zip.sh` | test zip for `hw/vendor/selftest.sh`: `vendor.img` only |
| `make-gapps-zip.sh` | test GApps zip (Phonesky, GmsCore, allowlist) |
| `make-rom-zip.sh` | test ROM zip for `tools/release/publish-release.sh --dry-run` |
| `make-trees.sh` | test trees: product (GCam, GApps), vivo system, vendor SELinux, polish, look |

Cases that use these inputs are in `tools/verify/cases/`. A case is a script
that builds the input in `$VERIFY_TMP`, runs the real test with the right
arguments, and checks its result. `tools/verify/all.sh` runs the case instead of
the bare call, with the same time limit and the same `git status` check.
