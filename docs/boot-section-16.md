## 16. One script that answers the two questions, on a PC that has the images

Section 15 showed that neither open question can be closed on a machine that
holds no image. This section adds the tool that closes them on a machine that
does: `tools/device/read-images.sh`. It is written for the owner of the phone,
not for a developer: one command, one table, one verdict.

### 16.1 What it does

```sh
sh tools/device/read-images.sh OriginOS7-S20.zip     # or a super.img
```

| Step | What happens |
|---|---|
| 1 | checks `python3`, `sha256sum`, `fsck.erofs`, `unzip`, and names the package of each missing one |
| 2 | takes `super.img` out of the zip, or uses the file given |
| 3 | reads the liblp geometry at byte 4096, then the metadata header, and prints the byte range of every partition |
| 4 | copies the `system` (7 258 865 664 bytes) and `system_ext` (357 175 296 bytes) ranges out of `super.img` |
| 5 | refuses the copy if `fsck.erofs` rejects it, so a wrong offset cannot pass |
| 6 | extracts each tree with `fsck.erofs --extract`, or mounts it read-only with `mount -o loop,ro,offset=` when `erofs-utils` is absent |
| 7 | prints path, size and sha256 for the five libraries in `/system/lib64` and the two in `/system_ext/lib64`, then every `.cil` of `/system_ext/etc/selinux/mapping/` |
| 8 | prints a verdict: how many of the five are present, and whether `30.0.cil` is there |

Exit codes: 0 answered, 1 the input could not be read, 2 a required tool is
missing. It never writes to a phone and never changes the input file.

Disk: about 8 GB free for the copy of `system`; the copy is deleted afterwards
unless `--keep` is given. When the input is a zip, `super.img` stays in the
work directory (9.38 GB), so a 20 GB machine is comfortable and a 12 GB one is
not.

### 16.2 The parsing it reuses

The liblp parser is the one of `tools/preflight/preflight.py`, validated
against the real image (Z05, Z06, Z07): geometry magic `gDla` at 4096, struct
size 52, sha256 over the struct with bytes 8..40 zeroed, then
`metadata_max_size`, `metadata_slot_count` and `logical_block_size`. The
metadata header `0PLA` is searched from 4100 upward, its header checksum and
its table checksum are verified, and each extent is read as
`u64 num_sectors, u32 target_type, u64 target_data, u32 target_source` — 24
bytes packed, `target_data` at 12, in 512-byte sectors. A partition start is
`target_data * 512`, the same rule that broke in preflight when the field was
read at the wrong offset.

### 16.3 The version trap, and a correction to 15.3

`erofs-utils` 1.7.1, the version in Ubuntu 24.04, has **no `-s` and no
`--path`** option: `fsck.erofs -s` answers `invalid option -- 's'`, and
`--path=/...` answers `unrecognized option`. It checks and extracts a whole
tree with `fsck.erofs IMAGE` and `fsck.erofs --extract=DIR IMAGE`.

The commands of 15.3 use both options, so they need `erofs-utils` 1.8 or
later (Debian trixie, or a build from source). On 1.7.1, use the script, or
replace them with a full extraction:

```sh
fsck.erofs out/system.img                     # soundness, exit 0 when sound
fsck.erofs --extract=tree out/system.img      # whole tree, then ls tree/system/lib64
```

The script uses neither option, so it runs on 1.7.1 and on 1.8.

### 16.4 What was tested, and how

`tools/device/selftest-read-images.sh` builds its own ROMs and runs the script
on them. Each fixture is a synthetic `super.img` (geometry, metadata header,
two partitions at 8 MiB and 16 MiB, correct checksums) holding two real EROFS
images made by `mkfs.erofs`, inside a real zip with the entry name `super.img`.

| Case | Input | Result |
|---|---|---|
| full | zip with the five libraries, the two system_ext ones and `30.0.cil` | 8 checks pass: exit 0, sha256 printed, both partitions read, mapping listed, verdict positive |
| empty | `super.img` with no library and no `.cil` | 4 checks pass: exit 0, five `ABSENT` rows, `0 of 5 present`, mapping absent |
| junk | a text file | exit 1, `not a liblp image` |
| no tools | the same zip, `PATH=/nonexistent` | exit 2, the missing tool is named |

**17 checks, all pass** on 14 December 2026, with `erofs-utils` 1.7.1 and
python 3.12.3.

Not tested, and this is the honest limit:

- a real vivo or Samsung `super.img`: the fixture table is synthetic, so a
  difference between it and a liblp written by `lpmake` 10.x would only show on
  the first real run;
- the 7.26 GB copy and the time it takes on a normal disk;
- the loop-mount path: it needs `erofs-utils` absent and root present, which
  the selftest cannot arrange;
- a `system_ext` with no `/etc/selinux/mapping` directory at all: the empty
  fixture keeps the directory and no file, and the script answers `30.0.cil is
  ABSENT`, which is the useful answer, but the other branch is untested.

The first real run on the release `v3` zip is therefore the real test. If the
table prints `no liblp geometry magic at offset 4096 (found …)`, the file is not
`super.img`; if it prints `the copy is not a sound EROFS image`, the offset is
wrong, and the geometry values are worth reporting.

### 16.5 What to do with each verdict

| Verdict line | Meaning | Action |
|---|---|---|
| `the 5 HIDL libraries are all in /system/lib64.` | runtime complete | the black screen has another cause; continue with 12 |
| `N of 5 present, M absent: …` | the vendored HALs cannot link | add the missing files to `system/lib64` in the build, then re-run `ci/build16.sh` |
| `30.0.cil is present: nothing to add.` | 13.4 is closed | correct 13.4 and the install list |
| `30.0.cil is ABSENT` | the mapping is missing | run `hw/sepolicy/install-mapping.sh`, and make it install into `system_ext` |
| `system was not read: … UNKNOWN` | a tool, the disk or the offset blocked the read | read the line above, fix it, run again |

### 16.6 Files

| Path | Role |
|---|---|
| `tools/device/read-images.sh` | the reader, POSIX `sh`, no dependency beyond python3 and sha256sum |
| `tools/device/selftest-read-images.sh` | builds the fixtures and runs the checks above |
| `docs/READ-IMAGES.md` | the short page for the person who runs it |

