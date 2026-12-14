# Reading the ROM images on your PC

This page describes `tools/device/read-images.sh`. It answers, from the files
and without a phone:

1. Are the five HIDL libraries inside `/system/lib64` and `/system_ext/lib64`?
   They are `libhidlbase.so`, `libhwbinder.so`, `libbase.so`, `libcutils.so`
   and `libutils.so`.
2. What is inside `/system_ext/etc/selinux/mapping/`?
3. Does the system carry the HIDL health client
   (`/system/framework/*health*.jar`), and does the vendor carry the health
   service, its `.rc`, `rild` and `libsec-ril.so`?

You do not have to know what EROFS or liblp mean to use it. It reads, it prints
tables, it prints a verdict.

## What you need

A Linux PC, or a Mac with the tools below. Install them once:

```sh
sudo apt install python3 coreutils erofs-utils unzip
```

| Tool | Package | If it is missing |
|---|---|---|
| `python3` | `python3` | the script stops and names it |
| `sha256sum` | `coreutils` | the script stops and names it |
| `fsck.erofs` | `erofs-utils` | the script says so and tries a loop mount |
| `unzip` | `unzip` | python3 reads the zip instead |

`erofs-utils` is the only one that is not on a normal desktop. Install it.

Free disk: about 9 GB. The script copies `system` (7.26 GB), then `vendor`
(1.07 GB), one at a time, and deletes each copy. When the input is a zip, it
keeps `super.img` (9.38 GB) and any `vendor.img` in the work directory.

## What you type

```sh
cd originos7-s20
sh tools/device/read-images.sh /path/to/OriginOS7-S20.zip
```

or, if you already have one image:

```sh
sh tools/device/read-images.sh /path/to/super.img
```

| Option | Effect |
|---|---|
| `--work DIR` | puts the temporary files in `DIR` |
| `--keep` | keeps the copied partition images |
| `--no-vendor` | skips the vendor, so the health and radio rows read `UNKNOWN` |

## What it does, in order

1. Checks the tools and names the package to install for each missing one. It
   stops only when `python3` or `sha256sum` is missing.
2. Takes `super.img` out of the zip. Takes `vendor.img` and `odm.img` too when
   the zip holds them.
3. Reads the partition table at byte 4096, and prints where `system`,
   `system_ext` and `vendor` begin and how big they are.
4. Copies each range it needs, checks that the copy is a sound EROFS image, and
   extracts its tree. Without `erofs-utils`, it tries a read-only loop mount.
   The vendor comes from the `super` table, or from a standalone `vendor.img`.
5. Prints one table per group: path, size in bytes, sha256, or `ABSENT`.
6. Prints one verdict line per question.

## How to read the output

```
  /system/lib64/libhidlbase.so      4304152  8a3f…<64 hex>
  /vendor/bin/hw/rild               1234567  9d81…<64 hex>
  /vendor/lib64/libsec-ril.so             -  ABSENT
```

- a size and a sha256 mean the file is in that image, with that content. The
  hash is a fact about this image only;
- `ABSENT` means the file is not at that path in that image. It is not a guess;
- `UNKNOWN (vendor not read)` means the vendor was not read, because it is
  absent from the input or because `--no-vendor` was given.

### The system and system_ext verdicts

| Line | Meaning |
|---|---|
| `the 5 HIDL libraries are all in /system/lib64.` | the runtime of the 49 HIDL HALs is complete |
| `N of 5 present, M absent: …` | those HALs cannot link: `CANNOT LINK EXECUTABLE`, black screen |
| `… mapping/30.0.cil is present: nothing to add.` | section 13.4 of `docs/BOOT-DIAG.md` is closed |
| `… mapping/30.0.cil is ABSENT (see docs/BOOT-DIAG.md 13.4).` | the mapping must be installed |

### The health verdicts

| Line | Meaning |
|---|---|
| `health, system side: the HIDL client is there, so the 17.3 fallback exists.` | the framework can use the vendor HIDL 2.1 service |
| `health, system side: no *health*.jar, so only an AIDL IHealth would be found.` | only an AIDL service would be seen |
| `health, vendor side: service and .rc are there. …` | the vendor side is complete |
| `health, vendor side: PARTIAL. …` | one half is missing: the row above says which |
| `health, vendor side: no 2.1 service and no .rc. system_server dies at BatteryService unless an AIDL IHealth answers (docs/BOOT-DIAG.md 17.4).` | fatal case: no health at all |

### The radio verdicts

| Line | Meaning |
|---|---|
| `radio: rild and libsec-ril.so are there. Calls and data can start.` | the radio can work |
| `radio: rild is there but libsec-ril.so is ABSENT. …` | `rild` fails at load: no call, no data |
| `radio: no rild. … no call, no data, boot not affected (docs/BOOT-DIAG.md 17.5).` | the vendor declares the HAL and serves nothing |

## What to do with the verdict

| Verdict | Action |
|---|---|
| five libraries present | nothing; a black screen has another cause |
| a library absent | add it to the build, then rebuild `system` |
| `30.0.cil` absent | run `hw/sepolicy/install-mapping.sh` |
| health complete on both sides | battery works after the flash; check `docs/FIRST-BOOT-CHECK.md` |
| health system side missing | the framework needs the AIDL service of `docs/BOOT-DIAG.md` 17.4 |
| health vendor side missing | fix the vendor unit, not the framework (17.4) |
| radio without `rild` | use a vendor that runs `rild` with `libsec-ril.so` (17.5) |

## If it stops

| Message | Cause | Fix |
|---|---|---|
| `STOP: … MISSING` | a required tool is absent | install the package the line names |
| `not a liblp image` | the file is not a super image | use the ROM zip, or the real `super.img` |
| `this file holds no super.img, vendor.img or odm.img` | the input holds no image | this zip cannot answer the question |
| `not enough free space to copy it` | less than the copy needs | free disk space, then run again |
| `not a sound EROFS image` | the offset or the image is wrong | keep the line and report it |

Exit codes: 0 the questions were answered, 1 the input could not be read, 2 a
required tool is missing.

## What the selftest covers, and what it does not

`tools/device/selftest-read-images.sh` builds its own ROMs, with real EROFS
images made by `mkfs.erofs` inside a real liblp `super.img` inside a real zip,
and runs the reader on them. **30 checks, all pass**, over five cases:

| Case | What it holds | Result |
|---|---|---|
| full | zip with a `super` of three partitions: the libraries, the health jar, the vendor service, its `.rc`, `rild`, `libsec-ril.so`, `30.0.cil` | every row and every positive verdict |
| empty | `super.img` with no file | five `ABSENT`, three fatal or negative verdicts |
| mixed | zip with `super.img` and a standalone `vendor.img` | the vendor is read from the zip |
| junk | a text file | exit 1, `not a liblp image` |
| no tools | the full zip, no `PATH` | exit 2, the tool is named |

The selftest does not cover: a real vivo or Samsung `super.img` (the fixture
table is synthetic), the copies on a normal disk, the loop-mount path (it needs
`erofs-utils` absent and root present), and a `system_ext` with no mapping
directory at all. The first real run on the release `v3` zip is the test.

## After the flash

`docs/FIRST-BOOT-CHECK.md` takes over: twelve commands, in order, with what
each result means.
