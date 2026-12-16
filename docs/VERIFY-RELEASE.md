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
  the GoFile API and can fail when the API requires a premium token.
- `--size` and `--sha256` are the expected size and SHA-256 of `super.img`
  inside the source, not of the archive.
- `--manifest FILE` changes the library manifest (default:
  `assets/hidl-libs.manifest.tsv`). Use it only for the synthetic bench.
- `--min-free BYTES` is the free space kept on the work filesystem (default:
  12 GiB). The check is conservative: it requires the system and vendor
  partition sizes plus `--min-free` to fit before carving. Use `0` only on the
  synthetic bench.
- `FSCK_EROFS` selects the `fsck.erofs` binary (default: `fsck.erofs` in
  `PATH`).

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
   - `vendor/bin`, `vendor/lib64` and `vendor/lib`;
   - `vendor/etc/selinux/vendor_sepolicy.cil`;
   - all XML under `vendor/etc/vintf`;
   - `libc.so`, `libdl.so`, `libm.so` for arm64 and arm from `system`
     (falling back to `/lib{64}/bootstrap/` if the top-level file is a
     symlink), plus only the system leaf libraries needed to resolve the
     `DT_NEEDED` names of the extracted vendor files.
4. **HIDL closure.** `tools/audit/hidl-closure.sh` runs on the real extracted
   files. The verifier requires 48/48 manifest rows, 24/24 vendor executables
   with every `NEEDED` resolved, ABI/SONAME 48/48, interface versions and
   interface symbols. It also reports `sk_dup`: the requesting binary, the
   provider named by its `DT_NEEDED` (`libcrypto.so` on the current vendor),
   whether that provider is extracted, and whether it exports `sk_dup`. A
   required `sk_dup` that no verified provider exports fails the check.
5. **SELinux policy.** `vendor/etc/selinux/vendor_sepolicy.cil` must contain
   exactly 60 `(typepermissive ...)` statements, all 60 expected vendor
   domains, no other domain, and each domain must be declared with
   `(type NAME)` in the same CIL.
6. **VINTF.** `vendor/etc/vintf/manifest.xml`,
   `vendor/etc/vintf/compatibility_matrix.xml` and
   `vendor/etc/vintf/manifest/deviceManifest.xml` must exist, parse as XML,
   have the expected root element and `type="device"`. Every other XML file
   extracted under `vendor/etc/vintf` is parsed too.

The output ends with one verdict line: `VERDICT: PASS` or `VERDICT: FAIL`.

## Synthetic bench

`tools/audit/selftest-verify-release.sh` builds two tiny fake archives with the
test doubles in `ci/rehearse/bin` and `ci/rehearse/lp-write.py`:

- good: 48 fake libraries, 24 fake vendor executables, 6 runtime libraries,
  60 permissive domains and 3 VINTF manifests; expected PASS with cleanup;
- bad: one manifest library missing and another one corrupted (size and
  SHA-256 differ from the manifest); expected FAIL with cleanup.

```sh
sh tools/audit/selftest-verify-release.sh
```

The bench and its manifest live only in a temporary directory and are removed
at exit. No phone is used and nothing is flashed.
