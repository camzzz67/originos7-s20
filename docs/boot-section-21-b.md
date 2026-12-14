
### 21.2 What it refuses

| Situation | Exit | What happens |
|---|---:|---|
| base sha256 or size does not match the manifest | 10 | nothing is extracted, both values are printed |
| image is neither ext4 nor EROFS | 11 | nothing is written |
| the image carries no `vendor_sepolicy.cil` or no `vendor_file_contexts` | 12 | nothing is written |
| the fragment is empty or a line is not `(allow ...)` / `;` | 13 | nothing is appended |
| `secilc` missing, or no platform CIL found | 20 | the original CIL is put back |
| `secilc` refuses the policy | 21 | the original CIL is put back, first errors printed |
| `mkfs.erofs` fails | 22 | no zip |
| new image bigger than the partition or than the base image | 30 | no zip |
| `OriginOS7-vendor-x1s.zip` already exists | 40 | no zip, `--force` needed |
| the image inside the zip is not the one just built | 41 | the zip stays, the message says so |

The zip itself keeps the two protections it had: `check-vendor.sh` compares the
image sha256 with `images.sha256` before the first write, and `update-binary`
reads the partition back after the `dd` and compares the sha256 again. The
installer writes `/dev/block/mapper/vendor` (or `by-name/vendor`), or nothing.

### 21.3 The selftest, without a phone

`sh hw/vendor/selftest-rebuild.sh` builds two small base images (one ext4 with
`mke2fs -d`, one EROFS with `mkfs.erofs`), a manifest, a fragment and a fake
`secilc`, then runs the real script nine times. **36 checks, 0 failure, run
here.** What it covers:

| Case | What it proves |
|---|---|
| nominal, ext4 base | exit 0, EROFS image rebuilt, zip with 6 files, `images.sha256` and `EXPECTED_VENDOR` match the new image, `secilc` called once |
| nominal, EROFS base | the magic-byte branch works too |
| installeur, lu dans le zip | 4 `dd` lines, all on `vendor` or `odm`, none on `super`/`boot`/`system`; read-back present; sha256 checked before the write; `sh -n` on both scripts |
| wrong sha256 in the manifest | exit 10, no zip, the reason printed |
| `secilc` refuses | exit 21, no zip, the original CIL back, first error printed |
| no `secilc` at all | exit 20, no zip |
| `--no-compile-check` | exit 0 without `secilc`, and the warning is printed |
| zip already present | exit 40 without `--force` |
| fragment that is not CIL | exit 13, no zip |
| second run with `--force` | one fragment block only, never two |

It needs `mke2fs`, `mkfs.erofs`, `fsck.erofs`, `zip` and `unzip`, and stops
with a clear line when one is missing. The write path of the installer is not
run: it needs a real partition. Its shell code is read and syntax-checked.
