# Verify a release archive

`tools/audit/verify-release.sh` verifies one real deliverable: a release link,
a GoFile link, or a local zip, tar or raw `super.img`. It reads `super.img` as
a stream, never writes the whole archive, and always removes its temporary
directory, on PASS and on FAIL.

## Usage

```sh
sh tools/audit/verify-release.sh SOURCE \
  --size 9382658048 \
  --sha256 35b917fd634f1eedb69766c5ead3dd5d16519d3a8fe2dc007e86251620275339
```

- `SOURCE` is a local file, an `https://` link to a zip/tar/raw image, or a
  GoFile link (`https://gofile.io/d/ID`). Remote zip reading uses HTTP Range
  requests; it needs a server that supports them. GoFile is resolved through
  the GoFile API; when the API is unreachable or refuses the request, the
  script automatically falls back to the CDN URL built from the local publish
  descriptor (`work/out/publish/gofile-*.json`, `releases/gofile*.json`, or
  `GOFILE_METADATA`), using `GOFILE_CDN_BASE` when set. No manual relay is
  needed. `GOFILE_API_BASE` and `GOFILE_API_TIMEOUT` exist for the bench.
- `--size` and `--sha256` are the expected size and SHA-256 of `super.img`
  inside the source, not of the archive.
- `--manifest FILE` changes the library manifest (default:
  `assets/hidl-libs.manifest.tsv`). Use it only for the synthetic bench.
- `--min-free BYTES` is the free space kept on the work filesystem (default:
  12 GiB). The check is conservative: it requires the system and vendor
  partition sizes plus `--min-free` to fit before carving. Use `0` only on the
  synthetic bench.
- `FSCK_EROFS` selects the `fsck.erofs` binary (default: `fsck.erofs` in
  `PATH`). The script probes `--path` on the carved vendor image. When
  `--path` is unavailable or fails (erofs-utils before 1.9.4, or a build that
  rejects legacy-compress images), it extracts each image once in full into
  a temporary directory after checking free space (twice the carved image
  size plus 64 MiB, keeping `--min-free`), copies the needed files from that
  tree, and removes the tree on every exit path. The version and extraction
  mode are printed in the output. Use erofs-utils 1.8.1 for these
  legacy-compress images.

Exit codes: `0` PASS, `1` FAIL, `2` bad usage, missing tool or unreadable
input.

## What is checked

1. **Stream and identity.** `super.img` is decompressed from the archive in
   memory and hashed. Its exact size and SHA-256 must match. The liblp
   geometry, header checksums, tables checksum and partition extents are
   verified before carving.
2. **Carving.** Only the `system` and `vendor` partition bytes are written,
   as sparse files, from the liblp linear extents. The archive and the full
   `super.img` are never written to disk.
3. **Extraction with `fsck.erofs`.** Only the required files are extracted:
   - the 48 HIDL/AIDL libraries from `/system/lib64` and `/system/lib`, with
     a fallback to `/vendor/lib64` and `/vendor/lib` when a release places
     them there; size and SHA-256 are compared with the manifest;
   - `vendor/bin`, `vendor/lib64` and `vendor/lib` (including subdirectories
     such as `vendor/lib64/vndk`), and the wifi supplicant service rc;
   - `vendor/etc/selinux/vendor_sepolicy.cil`;
   - all XML under `vendor/etc/vintf`;
   - `libc.so`, `libdl.so`, `libm.so` for arm64 and arm from `system`
     (falling back to `/lib{64}/bootstrap/` if the top-level file is a
     symlink), plus the system leaf libraries needed to resolve the
     `DT_NEEDED` names of the extracted vendor files. Leaves are searched in
     every real system library root (including `vndk*` subdirectories and,
     in full-image mode, the whole extracted tree). Optional legacy leaves
     absent from the system image are reported as an info line; the HIDL
     closure and `wpa_supplicant` checks still fail on any unresolved name.
4. **HIDL closure.** `tools/audit/hidl-closure.sh` runs on the real extracted
   files. The verifier requires 48/48 manifest rows, 24/24 vendor executables
   with every `NEEDED` resolved, ABI/SONAME 48/48, interface versions and
   interface symbols. NEEDED names are searched in every real library root
   (`vendor/lib64/**`, `vendor/lib/**`, `system/lib64/**`, `system/lib/**`).
   It also checks `wpa_supplicant` direct NEEDED resolution and reports
   `sk_dup`: the requesting binary, the expected provider names, and whether
   any library in its DT_NEEDED closure exports `sk_dup`. A required `sk_dup`
   that no library in the closure exports fails the check.
5. **Wifi supplicant service.** `vendor/etc/init/android.hardware.wifi.supplicant-service.rc`
   must define `service wpa_supplicant` pointing to an executable in the
   vendor tree, and every direct NEEDED of `wpa_supplicant` must resolve in
   `vendor/lib64`, `system/lib64` or the runtime bootstrap directory.
6. **SELinux policy.** `vendor/etc/selinux/vendor_sepolicy.cil` must contain
   exactly 60 `(typepermissive ...)` statements, all 60 expected vendor
   domains, no other domain, and each domain must be declared with
   `(type NAME)` in the same CIL.
7. **VINTF.** `vendor/etc/vintf/manifest.xml`,
   `vendor/etc/vintf/compatibility_matrix.xml` and
   `vendor/etc/vintf/manifest/deviceManifest.xml` must exist, parse as XML,
   have the expected root element and `type="device"`. Every other XML file
   extracted under `vendor/etc/vintf` is parsed too.

The output ends with one verdict line: `VERDICT: PASS` or `VERDICT: FAIL`.

## Synthetic bench

`tools/audit/selftest-verify-release.sh` builds two tiny fake archives with the
test doubles in `ci/rehearse/bin` and `ci/rehearse/lp-write.py`:

- good: 48 fake libraries, 24 fake vendor executables, 6 runtime libraries,
  60 permissive domains, 3 VINTF manifests, the wifi service rc and a
  `vendor/lib64/vndk` library; expected PASS with cleanup, with both a
  `--path` capable fsck double and a 1.8.1 no-`--path` full-extraction double;
- bad: one manifest library missing and another one corrupted (size and
  SHA-256 differ from the manifest); expected FAIL with cleanup;
- GoFile: a local API/CDN double proves both API resolution and automatic
  CDN fallback when the API is unreachable.

```sh
sh tools/audit/selftest-verify-release.sh
```

The bench and its manifest live only in a temporary directory and are removed
at exit. No phone is used and nothing is flashed.
