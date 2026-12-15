# The v4 installer defect and its fix

Release v4 is published and stays in place: it is not replaced and not
deleted. Its zip cannot install. The fix ships in v5.

## 1. What the log shows

In the `recovery.log` of the phone, TWRP prints:

```text
Extracting files
unzip: failed to extract super.img: I/O error
Could not mount /mnt/system! Aborting
Updater process ended with ERROR: 1
```

Nothing was written to the phone.

## 2. Why it fails

The zip carried the ArtisanROM `update-binary` (9 140 bytes, an edify
installer of the GApps type) instead of our installer. That installer
decompresses the whole zip into `/tmp`, which is a RAM area of about 5.3 GiB.
`super.img` is 9 382 658 048 bytes, so the extraction stops with an I/O
error.

Our own installer is `assets/update-binary`: a shell script of 6 134 bytes.
It calls `install-logical.sh`, which writes `super.img` to the super
partition in one pass, read straight from the zip.

## 3. The faulty line

`ci/build12.sh` line 201 read the installer from the ArtisanROM zip:

```sh
unzip -p "$AZ" META-INF/com/google/android/update-binary > "$P/META-INF/com/google/android/update-binary"
```

`assets/update-binary` was never copied into the zip.

## 4. The fix

- `ci/build12.sh` copies `assets/update-binary` into the zip,
  `chmod 0755`, and checks it with `sh -n`. The ArtisanROM zip is no longer
  used for this file.
- `ci/build12.sh`, before the zip is written, and
  `tools/verify/check-zip.sh` (section 8, exit code 10) refuse an installer
  that is not ours:
  - the `update-binary` must start with `#!/sbin/sh`;
  - it must contain `install-logical.sh`;
  - it must be under 10 000 bytes;
  - `updater-script` must have no `package_extract_file` call for
    `super.img`.
- `tools/release/verify-zip.sh` applies the same check before a publication.
- A zip that fails these checks is not written and not published.

The checks are covered by `tools/verify/cases/tools_verify_check-zip.sh`:
two fake zips, one with a foreign `update-binary`, one with a
`package_extract_file("super.img", …)` line, are both refused with code 10.

The v4 record is in [RELEASE-V4.md](RELEASE-V4.md). The v5 release record is
in [RELEASE-V5.md](RELEASE-V5.md).
