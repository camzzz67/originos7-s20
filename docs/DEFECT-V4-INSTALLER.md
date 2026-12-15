# The v4 installer defect and its fix

Release v4 remains published and is neither replaced nor deleted. Its zip cannot
install. The fix ships in v5.

## 1. Observed log

TWRP prints the following in the phone's `recovery.log`:

```text
Extracting files
unzip: failed to extract super.img: I/O error
Could not mount /mnt/system! Aborting
Updater process ended with ERROR: 1
```

Nothing was written to the phone.

## 2. Cause

The zip carried the ArtisanROM `update-binary` (9 140 bytes, an edify installer
of the GApps type) instead of the project installer. That installer decompresses
the whole zip into `/tmp`, a RAM area of about 5.3 GiB. `super.img` is
9 382 658 048 bytes, so extraction stops with an I/O error.

The project installer is `assets/update-binary`: a shell script of 6 134 bytes.
It calls `install-logical.sh`, which writes `super.img` to the super partition in
one pass, read directly from the zip.

## 3. Faulty line

`ci/build12.sh` line 201 read the installer from the ArtisanROM zip:

```sh
unzip -p "$AZ" META-INF/com/google/android/update-binary > "$P/META-INF/com/google/android/update-binary"
```

`assets/update-binary` was never copied into the zip.

## 4. Fix

- `ci/build12.sh` copies `assets/update-binary` into the zip, runs
  `chmod 0755`, and checks it with `sh -n`. It no longer reads that file from
  the ArtisanROM zip.
- Before writing the zip, `ci/build12.sh` and `tools/verify/check-zip.sh`
  (section 8, exit code 10) refuse an installer that is not the project
  installer:
  - `update-binary` must start with `#!/sbin/sh`;
  - it must contain `install-logical.sh`;
  - it must be under 10 000 bytes;
  - `updater-script` must not call `package_extract_file` for `super.img`.
- `tools/release/verify-zip.sh` applies the same check before publication.
- A zip that fails these checks is neither written nor published.

`tools/verify/cases/tools_verify_check-zip.sh` covers these checks with two fake
zips: one with a foreign `update-binary`, one with a
`package_extract_file("super.img", …)` line. Both are refused with code 10.

The v4 record is in [RELEASE-V4.md](RELEASE-V4.md). The v5 record is in
[RELEASE-V5.md](RELEASE-V5.md).
