# `sk_dup` compatibility shim for `wpa_supplicant`

## Why

The ColorOS 16.0.5 vendor image (`vendor.img` SHA-256
`8a9d390bc4550cab45fafe32d6710c6eca81240683da4a9394c59f2e5c5d7849`) has **no**
`libcrypto.so` or `libssl.so` under `vendor/lib64` or `vendor/lib`, nor any
file with those names. Its `/vendor/bin/hw/wpa_supplicant` (original SHA-256
`d6cb6c9d2e070fabc1801dd94d7876e7b2271e5c2a00db8700650223156b26ab`) has an
undefined `sk_dup` symbol and direct `DT_NEEDED libcrypto.so`, `libssl.so` and
`libucsengine.so`.

The system OpenSSL 3 libraries (`system/lib64/libcrypto.so`, 64-bit,
SHA-256 `d4a999d164a57c1ca48db4dc81775488367aaea44398fc056530829cef165f62`)
export only `OPENSSL_sk_dup`; `libssl.so` only imports it. So the original
vendor libraries are absent and cannot be restored, and the system provider
has the wrong symbol name.

## What is added

- `libsk_dup_compat.so` (AArch64 ELF shared object, 3512 bytes, SONAME
  `libsk_dup_compat.so`, SHA-256
  `53fa8ff33ff6546879be0b02ce51a966b8561234f46b66e133b42ea46b9283e2`):
  exports `sk_dup`, imports `OPENSSL_sk_dup` from `libcrypto.so` and tail-calls
  it. Source: `sk_dup_compat.c`.
- The shim is placed at `vendor/lib64/libsk_dup_compat.so` (mode 0644,
  `vendor_file` context by the same generic rule as the other vendor libs).
- `libsk_dup_compat.so` is added as a **direct** `DT_NEEDED` of
  `vendor/bin/hw/wpa_supplicant` with `patchelf --add-needed`. The resolution
  path of the executable's own undefined `sk_dup` is then:
  `wpa_supplicant -> libsk_dup_compat.so -> libcrypto.so`. No transitive
  library takes part, so the result does not depend on global or local symbol
  scope. `vendor/lib64/libucsengine.so` and every other vendor library stay
  byte-for-byte original (`libucsengine.so` SHA-256
  `b9cc1c308003621520cd085057ecb8fd54cdc91601c0f2217fd2b7649de93dc5`).
  Patched `wpa_supplicant` SHA-256:
  `6678615802bea91b4baaf5a183df0fa0916d0de326c1cc42f072709f92020d39`
  (2,976,200 -> 3,073,673 bytes). All 866 non-local dynamic symbols keep the
  same name, type, binding, visibility and size; `sk_dup` is still
  `UND FUNC GLOBAL DEFAULT`, and direct `DT_NEEDED` count goes from 23 to 24.

The binary is built from the C source with Zig targeting
`aarch64-linux-gnu`, `-O2 -shared -fPIC -nostdlib`, linked with the system
`libcrypto.so` as the soname dependency; the committed binary is pinned in the
helper script.

## Apply and verify

Run on a vendor tree extracted from the ColorOS vendor image (after the SELinux
policy edit of `docs/REBASE-BUILD.md`):

```sh
PATCHELF=/path/to/patchelf sh hw/vendor/sk-dup-shim/apply-sk-dup-shim.sh \
  --tree work/rebuild/vendor
sh hw/vendor/sk-dup-shim/apply-sk-dup-shim.sh --tree work/rebuild/vendor --check
```

Rebuild the image with the documented legacy EROFS command:

```sh
mkfs.erofs -zlz4hc,12 -E legacy-compress -T 0 --all-root \
  --mount-point=/vendor --file-contexts=WORK/rebuild/vendor/etc/selinux/vendor_file_contexts \
  WORK/out/vendor.img WORK/rebuild/vendor
```

The vendor image hash and size are recorded in `docs/ZIP.txt` and
`releases/RELEASE_NOTES.md` for the matching release.
