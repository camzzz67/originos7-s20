# Reading the ROM images on your PC

This page answers two questions that the build still leaves open:

1. Are the five HIDL libraries inside `/system/lib64` and `/system_ext/lib64`?
   They are `libhidlbase.so`, `libhwbinder.so`, `libbase.so`, `libcutils.so`
   and `libutils.so`.
2. What is inside `/system_ext/etc/selinux/mapping/`?

One script does it: `tools/device/read-images.sh`. It reads, it prints a table,
it prints a verdict. You do not have to know what EROFS or liblp mean to use it.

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

Free disk: about 8 GB. The script copies `system` (7.26 GB) to read it, then
deletes the copy. Add `--keep` only if you want the copy.

## What you type

```sh
cd originos7-s20
sh tools/device/read-images.sh /path/to/OriginOS7-S20.zip
```

or, if you already have the file:

```sh
sh tools/device/read-images.sh /path/to/super.img
```

Add `--work DIR` to put the temporary files somewhere else.

## What it does, in order

1. Checks the tools and names the package to install for each one that is
   missing. It stops only when `python3` or `sha256sum` is missing.
2. If the input is a zip, takes `super.img` out of it. If the input is
   `super.img`, uses it as it is.
3. Reads the partition table that starts at byte 4096, and prints where
   `system` and `system_ext` begin and how big they are.
4. Copies each of those two ranges to a file, checks that the copy is a sound
   EROFS image, and extracts its tree. Without `erofs-utils`, it tries a
   read-only loop mount instead.
5. Prints one table: path, size in bytes, sha256, or `ABSENT`.
6. Prints the verdict: how many of the five libraries are present, and whether
   `30.0.cil` is in `system_ext`.

## How to read the output

```
  /system/lib64/libhidlbase.so     1234567  9f86d0818...
  /system/lib64/libhwbinder.so           -  ABSENT
```

- The first line means the file is in the image, with that size and that
  sha256. The hash is a fact about this image only.
- `ABSENT` means the file is not in that directory of that image. It is not a
  guess.

The verdict at the end repeats this in one sentence, and says what breaks when
a library is absent.

## What to do with the verdict

| Verdict | What it means | What to do |
|---|---|---|
| 5 of 5 present | the HIDL runtime is complete | nothing; the black screen has another cause |
| some absent | `hwservicemanager` and the vendor HALs cannot link | add the missing libraries to the build, or take them from the vendor image |
| `30.0.cil` present | the mapping is already in `system_ext` | nothing; close 13.4 of `docs/BOOT-DIAG.md` |
| `30.0.cil` absent | the mapping is missing | install it, see `hw/sepolicy/install-mapping.sh` |
| `UNKNOWN` | that partition was not read | read the reason above the verdict, then run again |

Send the table back. It is the answer to the two open questions, with real
numbers.

## If it stops

| Message | Cause | Fix |
|---|---|---|
| `STOP: ... MISSING` | a required tool is absent | install the package the line names |
| `not a liblp image` | the file is not a super image | use the ROM zip, or the real `super.img` |
| `this file holds no super.img` | the zip has no `super.img` entry | this zip cannot answer the question |
| `not enough free space to copy it` | less than 8 GB free | free disk space, then run it again |

## Tested, and not tested

Tested with `tools/device/selftest-read-images.sh`: a zip holding a synthetic
`super.img`, two real EROFS images made by `mkfs.erofs`, a full case and an
empty case, a file that is not a super image, and a run with no tools on
`PATH`. 17 checks, all pass.

Not tested: a real vivo or Samsung `super.img`, the 7.26 GB copy on a normal
disk, and the loop-mount path (it needs `erofs-utils` to be absent and root to
be present, so the selftest cannot reach it). The first real run is the test.
