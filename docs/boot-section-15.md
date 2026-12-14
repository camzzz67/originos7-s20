## 15. Reading the images from here: what blocked it, and the exact method

Status: 14 December 2026. English section. No phone was flashed, `boot.img` and
the zip were not touched, and nothing was downloaded in full.

The question of section 14 stays open: are `libhidlbase.so` and `libhwbinder.so`
in `/system/lib64` of the vivo system, and is any `.cil` under
`/system_ext/etc/selinux/mapping/`? This section records four ways to answer it
and why each one stopped on this machine.

### 15.1 What I tried

| Source | What it holds | Why it cannot answer |
|---|---|---|
| `y2s` reference zip (5 920 663 078 bytes) | `boot`, `vendor`, `system` only | no `system_ext` image at all, 98 entries read |
| vivo OTA `20260919214152e4ba49adf9db36886a6d44311a581940.zip` | 42 partitions | **incremental** payload: the data are diffs, not blocks |
| release `v3` zip (9 436 060 681 bytes, on gofile) | `super.img` with the five partitions | 9.4 GB against 9.2 GB of free disk, and gofile gives no stable range API |
| CI artefacts of run 49381186919 | `reports/` and `verify-run`, 41 751 bytes | the build failed before packing; no image is kept |

### 15.2 The vivo OTA, read by ranges, and why it stopped

Header read at offset 61 of the zip (`payload.bin` is stored, 12 971 539 606
bytes). update\_engine header, big-endian: `CrAU`, version 2, manifest
36 153 bytes, signature 267 bytes. The manifest starts at 85 and the data blob
at 36 238. It names 42 partitions, among them:

| Partition | Size (bytes) | Operations |
|---|---:|---:|
| `system` | 9 803 005 952 | 293 |
| `system_ext` | 357 175 296 | 11 |
| `product` | 398 643 200 | 12 |

Then the operation types settle it: `system` has **289 operations of type 14
(`BROTLI_BSDIFF`) and 4 of type 0 (`REPLACE`)**, `system_ext` has **11 of type
14**, `product` **12 of type 14**. Type 14 is a binary diff against the
previous build of the same partition. Without that previous build, the bytes of
`system_ext` and of `system` cannot be produced from this file, at any offset.

That is the trap: `system_ext` is 357 MB and looks downloadable, and it is not
reconstructible.

### 15.3 The method that does work, on a machine that has the images

Either file is enough: `super.img` (9 382 658 048 bytes) or the five images.

From `super.img`, the liblp table is at offset 4096, and the dynamic partitions
follow at their own offsets. The simplest tool is `lpunpack`:

```sh
unzip -p OriginOS7-S20.zip super.img > super.img      # 9.38 GB free disk
lpunpack --partition=system super.img out/            # writes out/system.img
lpunpack --partition=system_ext super.img out/

# 1. prove the read: EROFS magic 0xE0F5E1E2 at offset 1024
python3 -c "import sys;d=open('out/system.img','rb').read(4096);print(d[1024:1028].hex())"

e2fsck -n out/system.img 2>/dev/null || true
fsck.erofs -s out/system.img          # exit 0 and a summary means the tree is sound

# 2. the five libraries of /system/lib64
fsck.erofs --extract=l64 out/system.img --path=/system/lib64
ls -l l64/libhidlbase.so l64/libhwbinder.so l64/libbase.so l64/libcutils.so l64/libutils.so
sha256sum l64/libhidlbase.so l64/libhwbinder.so l64/libbase.so l64/libcutils.so l64/libutils.so

# 3. the system_ext mapping directory
fsck.erofs --extract=se out/system_ext.img --path=/etc/selinux/mapping
ls -l se/etc/selinux/mapping
```

Three controls, in this order, so that a wrong image cannot pass for an answer:

1. `fsck.erofs -s` returns 0: the image is a whole EROFS, not a truncated range.
2. The sha256 of each extracted file is then a fact about *this* image, and
   nothing else.
3. For the system image, the size must be 7 258 865 664 bytes if it comes from
the `super` table, or 7 313 661 952 if it is the file the build wrote. A
different number means the wrong partition or a wrong offset.

On a machine that holds `system.img` alone, without `lpunpack`:

```sh
fsck.erofs --extract=l64 system.img --path=/system/lib64
```

is enough, because that path is inside the image.

### 15.4 What stays open, and what would close it

- `libhidlbase.so`, `libhwbinder.so`, `libbase.so`, `libcutils.so` and
  `libutils.so`: **not measured**. The three commands of 15.3 give size and
  sha256 for each.
- `system_ext/etc/selinux/mapping/*.cil`: **not measured**. The listing of that
  directory is one command, and it answers section 13.4 with yes or no.
- A partial answer exists for one file of the set: `plat_sepolicy.cil` was read
  in that system image, 3 306 141 bytes, sha256 `6192f5c5…`, so the payload of
  the earlier method did carry real system bytes. Nothing about `lib64` follows
  from that.

### 15.5 What not to conclude

- Absence of a measurement is not absence of a file. Nothing here says the two
  libraries are missing; nothing says they are present.
- The `system_ext` mapping gap of section 13.4 is still a gap, not a defect
  proven: the directory has never been listed.

