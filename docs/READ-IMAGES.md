# Reading ROM images on a PC

`tools/device/read-images.sh` answers three questions from image files without a phone:

1. Are the five HIDL libraries in `/system/lib64` and `/system_ext/lib64`? They are `libhidlbase.so`, `libhwbinder.so`, `libbase.so`, `libcutils.so` and `libutils.so`.
2. What is inside `/system_ext/etc/selinux/mapping/`?
3. Does the system contain the HIDL health client (`/system/framework/*health*.jar`), and does the vendor contain the health service, its `.rc`, `rild` and `libsec-ril.so`?

The script reads the files, prints tables and prints a verdict. EROFS and liblp knowledge is not required.

## Requirements

Use a Linux PC or a Mac with the tools below. Install them once:

```sh
sudo apt install python3 coreutils erofs-utils unzip
```

| Tool | Package | If missing |
|---|---|---|
| `python3` | `python3` | The script stops and names it |
| `sha256sum` | `coreutils` | The script stops and names it |
| `fsck.erofs` | `erofs-utils` | The script reports it and tries a loop mount |
| `unzip` | `unzip` | Python reads the zip instead |

`erofs-utils` is the only tool not present on a standard desktop. Install it.

Free disk: about 9 GB. The script copies `system` (7.26 GB), then `vendor` (1.07 GB), one at a time, and deletes each copy. For a zip input, it keeps `super.img` (9.38 GB) and any `vendor.img` in the work directory.

## Usage

```sh
cd originos7-s20
sh tools/device/read-images.sh /path/to/OriginOS7-S20.zip
```

For an image already extracted:

```sh
sh tools/device/read-images.sh /path/to/super.img
```

| Option | Effect |
|---|---|
| `--work DIR` | Places temporary files in `DIR` |
| `--keep` | Keeps the copied partition images |
| `--no-vendor` | Skips the vendor; health and radio rows read `UNKNOWN` |

## Steps

1. Checks the tools and names the package to install for each missing tool. It stops only when `python3` or `sha256sum` is missing.
2. Extracts `super.img` from the zip. It also extracts `vendor.img` and `odm.img` when the zip contains them.
3. Reads the partition table at byte 4096 and prints the start and size of `system`, `system_ext` and `vendor`.
4. Copies each required range, checks that the copy is a sound EROFS image, and extracts its tree. Without `erofs-utils`, it tries a read-only loop mount. The vendor comes from the `super` table or from a standalone `vendor.img`.
5. Prints one table per group: path, size in bytes, SHA256, or `ABSENT`.
6. Prints one verdict line per question.

## Output

```
  /system/lib64/libhidlbase.so      4304152  8a3f…<64 hex>
  /vendor/bin/hw/rild               1234567  9d81…<64 hex>
  /vendor/lib64/libsec-ril.so             -  ABSENT
```

- A size and SHA256 mean the file is in that image with that content. The hash describes this image only.
- `ABSENT` means the file is not at that path in that image.
- `UNKNOWN (vendor not read)` means the vendor was not read because it is absent from the input or `--no-vendor` was given.

### System and system_ext verdicts

| Line | Meaning |
|---|---|
| `the 5 HIDL libraries are all in /system/lib64.` | The runtime of the 49 HIDL HALs is complete |
| `N of 5 present, M absent: …` | Those HALs cannot link: `CANNOT LINK EXECUTABLE`, black screen |
| `… mapping/30.0.cil is present: nothing to add.` | Section 13.4 of `docs/BOOT-DIAG.md` is closed |
| `… mapping/30.0.cil is ABSENT (see docs/BOOT-DIAG.md 13.4).` | The mapping must be installed |

### Health verdicts

| Line | Meaning |
|---|---|
| `health, system side: the HIDL client is there, so the 17.3 fallback exists.` | The framework can use the vendor HIDL 2.1 service |
| `health, system side: no *health*.jar, so only an AIDL IHealth would be found.` | Only an AIDL service would be seen |
| `health, vendor side: service and .rc are there. …` | The vendor side is complete |
| `health, vendor side: PARTIAL. …` | One half is missing; the row above names it |
| `health, vendor side: no 2.1 service and no .rc. system_server dies at BatteryService unless an AIDL IHealth answers (docs/BOOT-DIAG.md 17.4).` | Fatal case: no health service |

### Radio verdicts

| Line | Meaning |
|---|---|
| `radio: rild and libsec-ril.so are there. Calls and data can start.` | The radio can work |
| `radio: rild is there but libsec-ril.so is ABSENT. …` | `rild` fails at load: no call, no data |
| `radio: no rild. … no call, no data, boot not affected (docs/BOOT-DIAG.md 17.5).` | The vendor declares the HAL and serves nothing |

## Verdict actions

| Verdict | Action |
|---|---|
| Five libraries present | No action; a black screen has another cause |
| A library absent | Add it to the build, then rebuild `system` |
| `30.0.cil` absent | Run `hw/sepolicy/install-mapping.sh` |
| Health complete on both sides | Battery works after the flash; check `docs/FIRST-BOOT-CHECK.md` |
| Health system side missing | The framework needs the AIDL service of `docs/BOOT-DIAG.md` 17.4 |
| Health vendor side missing | Fix the vendor unit, not the framework (17.4) |
| Radio without `rild` | Use a vendor that runs `rild` with `libsec-ril.so` (17.5) |

## Stops

| Message | Cause | Fix |
|---|---|---|
| `STOP: … MISSING` | A required tool is absent | Install the package named in the line |
| `not a liblp image` | The file is not a super image | Use the ROM zip or the real `super.img` |
| `this file holds no super.img, vendor.img or odm.img` | The input holds no image | This zip cannot answer the question |
| `not enough free space to copy it` | Less space than the copy needs | Free disk space, then run again |
| `not a sound EROFS image` | Wrong offset or image | Keep the line and report it |

Exit codes: 0 questions answered, 1 input unreadable, 2 required tool missing.

## Selftest coverage and limits

`tools/device/selftest-read-images.sh` builds its own ROMs with real EROFS images made by `mkfs.erofs`, inside a real liblp `super.img`, inside a real zip. It runs the reader on them. **30 checks, all pass**, across five cases:

| Case | Contents | Result |
|---|---|---|
| full | Zip with a `super` of three partitions: the libraries, the health jar, the vendor service, its `.rc`, `rild`, `libsec-ril.so`, `30.0.cil` | Every row and positive verdict |
| empty | `super.img` with no file | Five `ABSENT`, three fatal or negative verdicts |
| mixed | Zip with `super.img` and a standalone `vendor.img` | Vendor read from the zip |
| junk | A text file | Exit 1, `not a liblp image` |
| no tools | Full zip, no `PATH` | Exit 2, tool named |

The selftest does not cover a real vivo or Samsung `super.img` (the fixture table is synthetic), copies on a normal disk, the loop-mount path (requires `erofs-utils` absent and root), or a `system_ext` with no mapping directory. The selftest uses synthetic images; no real release image has been measured by this test.

## After the flash

[`FIRST-BOOT-CHECK.md`](FIRST-BOOT-CHECK.md) continues with twelve commands in order and the meaning of each result.
