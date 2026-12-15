# Magisk root on OriginOS 7 (S20): the instructions

This document says what to flash, in which order, and how to come back without a
computer. It goes with `hw/magisk/magisk-image.sh` (the tool that makes the rooted
image) and `hw/magisk/kernelsu-image.sh` (the tool that says whether KernelSU is
possible).

The Magisk patch ran on the **real** `boot.img` of the S20, extracted from the
`OriginOS7-base-x1s.zip` zip of release `base-v1.0.0`: full round trip `--check`,
`--apply`, `--revert` without an error. The measurements are in section 6.

---

## 1. The decision, on one page

| Question | Answer | Why |
|---|---|---|
| Magisk? | yes, on the `boot.img` of this ROM | it is the same patch the Magisk app makes on the phone |
| KernelSU? | no | 4.19 kernel, not GKI; the KernelSU driver must be compiled into the kernel; Knox blocks the kernel module |
| Both? | never | two roots fight over SELinux and the modules; the phone does not boot |
| When to root? | after the first successful boot | one unknown at a time: if it loops after the root, the root is the cause |
| Which file to flash? | the `boot-magisk-v31.1.img` image | it holds Magisk already; no Magisk zip is needed |
| The Magisk APK? | it installs like an application | it is not a file to flash in TWRP |

Root does not survive a flash of the ROM: the ROM zip rewrites `boot`. The rooted
image must be flashed again after each new build, and the image must be made again
when `boot.img` changed (the tool refuses a `boot.img` whose hash differs).

---

## 2. The files to keep on the microSD card

Make a folder on the card, not in the internal storage: `Format Data` erases the
internal storage, never the card.

```
/external_sd/OriginOS7-root/
    boot-stock.img                  <- THE rollback file (mandatory)
    boot-stock.img.sha256
    boot-magisk-v31.1.img           <- the rooted image
    boot-magisk-v31.1.img.sha256
    boot-magisk-v31.1.img.manifest  <- says which boot.img this image comes from
    Magisk-v31.1.apk                <- the application, to install after the root
```

`boot-stock.img` is an exact copy of the `boot.img` of the ROM, without root. It
is the file that repairs a boot loop. Without it, you can still take the
`boot.img` inside the ROM zip, but you lose time at the worst moment.

The `.sha256` serve to check the files from TWRP:

```
Advanced > Terminal
sha256sum /external_sd/OriginOS7-root/boot-stock.img
cat /external_sd/OriginOS7-root/boot-stock.img.sha256
```

The two lines must be identical. If they differ, the file is damaged: do not
flash it.

---

## 3. The exact order in TWRP

### Step 0 — the ROM boots once, without root

Flash the ROM, reboot, and **wait for the home screen**. Until you saw the home
screen, do not touch the root. That is the reference point: if the phone does not
boot now, the problem is the ROM, not Magisk.

### Step 1 — enter TWRP

Power the phone off. Hold `Volume Up` + `Power` until the TWRP screen.

**You must see**: the TWRP menu (`Install`, `Wipe`, `Backup`, `Restore`, `Mount`,
`Advanced`, `Reboot`).

### Step 2 — flash the rooted image

1. `Install`
2. at the bottom, tap `Install Image` (the button that switches from zip to image)
3. choose `boot-magisk-v31.1.img` on the microSD card
4. TWRP asks for the target: choose **`Boot`**
5. swipe to confirm

**Do not choose `Recovery`.** A boot image written on Recovery destroys TWRP, and
there is no screen left to repair without a computer. Do not choose `Dtbo`
either.

**You must see**: a progress bar, then `done`, then the return to the TWRP menu.
No other file is written.

### Step 3 — reboot

`Reboot` > `System`.

**You must see**: the vivo logo, then the home screen. The first boot with root
can take 1 to 5 minutes. A single automatic reboot is possible.

### Step 4 — install the Magisk application

The root is active without the application, but nothing can manage it without
it. Install `Magisk-v31.1.apk` from the card (open it with the file manager).

**You must see** in Magisk: `Magisk` installed, version `31.1`. If the
application offers "install" a second time, do not do it: the boot is patched
already.

### Step 5 — check

In TWRP > `Advanced` > `Terminal`, you can already see:

```
magisk -v
```

On the system, after the installation of the application:

```
adb shell su -c id
```

**You must see** `uid=0(root)`. An authorisation request shows in the Magisk
application at the first `su`.

---

## 4. When to do nothing

- **Before the first successful boot of the ROM.** The ROM alone first.
- **When the root works already.** Do not flash the image a second time "to be
  sure". Nothing to gain, one more risk.
- **When you do not know which file is which.** The name `boot-stock.img` is the
  rollback, `boot-magisk-v31.1.img` is the root. In doubt, flash nothing.
- **Never flash both images in the same TWRP session.** One image per boot, then
  `Reboot`.
- **Do not flash a Magisk zip on top of the image.** The image is patched and
  checked already. Two patches on the same boot serve nothing.
- **Do not install KernelSU.** See section 8.

---

## 5. Boot loop after the root: come back without a computer

It is the case that scares. It repairs in three minutes, without a PC, and
**without formatting the data**. Root touches the `boot` partition only; the
system and your files are intact.

### 5.1 Power the phone off

Hold `Volume Down` + `Power` for 7 seconds, until the black screen.

### 5.2 Enter TWRP

Hold `Volume Up` + `Power` until the TWRP menu.

**If you see the blue Odin screen** (`Downloading…`): `Volume Down` + `Power`
7 seconds, then straight away `Volume Up` + `Power`.

### 5.3 Put the original boot back

1. `Install` > `Install Image`
2. choose `boot-stock.img` on the microSD card
3. target **`Boot`**
4. swipe to confirm
5. `Reboot` > `System`

**You must see**: the phone reboots normally, without root. Your data is there.
The root goes back later, when you want.

### 5.4 If TWRP does not see the file

- `Mount` > tick `Micro SD card`, then start again.
- Check that the folder is on the card, not in the internal storage.
- If TWRP does not start at all: it is the only case that needs a PC. Stock
  firmware `SM-G980F` (or `SM-G981B`) with Odin, or flashing the ROM zip again —
  the latter formats `/data`, so as a last resort.

### 5.5 What you must not do

- Do not format `/data` for a root problem.
- Do not flash the ROM again for a root problem.
- Do not flash `dtbo`, `vbmeta` or a boot from another build: that turns a benign
  loop into a phone that no longer boots.
- Do not lock the bootloader.

---

## 6. How the rooted image is made

On the build machine, after `ci/build16.sh` (which puts `boot.img` in `work/art/`):

```sh
# 1. check: header, input hash, official Magisk APK
bash hw/magisk/magisk-image.sh --check --boot work/art/boot.img

# 2. patch: writes the rooted image, its hash, its manifest and the stock copy
bash hw/magisk/magisk-image.sh --apply --boot work/art/boot.img --out out

# 3. check the produced image
bash hw/magisk/magisk-image.sh --check --image out/boot-magisk-v31.1.img
```

`--apply` produces exactly what the Magisk application produces with `Install` >
`Select and Patch a File`: it takes `boot_patch.sh`, `util_functions.sh` and the
binaries from the official APK, and it patches the image. It is not a zip, and
there is no "magic": it is the script of Magisk, with `magiskboot`, on the image
of the build.

### What the tool refuses, and why

| Check | Refused when |
|---|---|
| magic | the first 8 bytes are not `ANDROID!` |
| header version | not a `boot` image v0, v1 or v2 (the GKI v3/v4 images are not this phone) |
| page size | neither 2048 nor 4096 |
| kernel | zero size, or a readable version different from 4.19 |
| ramdisk | zero size: Magisk has nothing to patch |
| truncation | the header announces more bytes than the file holds |
| input hash | the SHA256 is not the one of `hw/magisk/boot.sha256` |
| output hash | the rewritten image does not have the computed SHA256 |
| final ramdisk | `init` is not `magiskinit`, or `overlay.d/sbin/magisk.xz`, `init-ld.xz`, `.backup/.magisk` are missing |
| final kernel | the kernel size changed |
| partition | the image passes 67 108 864 bytes (the size of `boot`) |

The `.manifest` file notes the input hash, the output hash, the kernel version,
the header version and the stock file associated. It is what lets `--revert`
refuse a pair of images that do not go together.

### Measured on the real image of the S20

The input image is no longer fake. `boot.img` was extracted from the
`OriginOS7-base-x1s.zip` zip of release `base-v1.0.0` (938 658 370 bytes, SHA256
`6e8dd54c…305b249f22`) by HTTP range requests: the `boot.img` entry only was read and
written. Its hash is
`df86ef85803f3baabf005d69143351b1aa046e8086b79748a0165b06f7f7f243`, identical to
the one of `hw/base/base-images.sha256`. All the figures below come from that
image.

| Feature | Measured value |
|---|---|
| File size | 67 108 864 bytes (the whole `boot` partition) |
| Header | boot v2, page 2048 |
| Kernel | 43 888 656 bytes, ARM64 `Image` uncompressed (`ARMd`), 4.19.325-cip119-st3-ArtisanKRNL-v4.0.1 |
| Ramdisk | 693 377 bytes, gzip |
| DTB | 340 940 bytes |
| `second`, `recovery_dtbo` | 0 byte, 0 byte |
| Name | `SRPSI19A018KU` |
| Cmdline | `androidboot.hardware=exynos990 loop.max_part=7` |
| OS version | 16.0.0, patch 2026-05 |
| Markers seen by magiskboot | `SAMSUNG_SEANDROID`, `VBMETA` |

`magisk-image.sh --check --boot boot.img` answers `OK: this image can be patched.
Nothing was written.`: header accepted, page 2048 accepted, kernel 4.19.325 read
in the binary, input hash equal to `boot.sha256`, Magisk APK v31.1 compliant.

Result of `--apply` on a copy:

| Point | Before | After |
|---|---|---|
| File size | 44 994 560 | 44 994 560 (0 byte more) |
| Ramdisk (gzip) | 693 377 | 749 387 (+56 010) |
| Kernel | 43 888 656 | 43 888 656, identical byte for byte |
| DTB | 340 940 | 340 940, identical byte for byte |
| `init` | 1 502 320 bytes | `magiskinit`, 184 376 bytes |
| SHA1 of the header | `685d67fd…` | `1600967639…` (computed again) |
| SHA256 of the file | `df86ef85…` | `2d15fffe…` |

The patched ramdisk holds `init` (magiskinit), `overlay.d/sbin/magisk.xz`
(146 424 bytes), `overlay.d/sbin/init-ld.xz` (1 536 bytes), `.backup/.magisk`,
`.backup/.rmlist` and `.backup/init.xz` (495 060 bytes: the old `init`
compressed). Content of `.backup/.magisk`:

```
KEEPVERITY=false
KEEPFORCEENCRYPT=false
RECOVERYMODE=false
VENDORBOOT=false
SHA1=66b4d839667e053abf218ef57295bb09dad3f626
```

The `fstab.exynos990` of the ramdisk is unchanged: the two versions, extracted
from the two ramdisks, are identical.

`--revert` on that image writes a `boot-stock.img` of SHA256 `df86ef85…`, and
`cmp` says it identical byte for byte to the original image.

### What the patch did not touch (Samsung kernel)

- **RKP, defex and PROCA: no byte changed.** `boot_patch.sh` tries three binary
  changes in the kernel. `magiskboot hexpatch` answers `Failed to patch` on the
  three patterns: they are not in that kernel. The kernel therefore comes out
  identical, and the tool shows `kernel : unchanged`.
- **DTB: no byte changed.** `magiskboot dtb dtb patch` shows `Failed to patch`
  (three times): that DTB has no fstab entry to fix. The repack succeeds anyway,
  and the tool does not refuse.
- **`skip_initramfs`: absent.** The string is neither in the kernel nor in the
  cmdline. The kernel therefore always reads the ramdisk, which `magiskinit`
  needs.
- **`bootconfig`: absent.** A v2 image has no bootconfig section, and the kernel
  holds no string of it. The `bootconfig` path of Magisk does not apply here.
- **Consequence to remember.** Root holds through the ramdisk only: nothing in
  the kernel is modified, so nothing in the kernel can explain a boot failure. In
  exchange, RKP and defex stay active. Nobody has seen Magisk boot on that phone
  with those protections in place yet: it is the main unknown, and only an S20
  can settle it.

### Rollback on the build side

```sh
bash hw/magisk/magisk-image.sh --revert --image out/boot-magisk-v31.1.img --out out
```

The tool checks that the rooted image and the stock copy come from each other,
then writes `boot-stock.img`. The file is identical byte for byte to the input:
`cmp` proves it.

---

## 7. KernelSU: no, and here is why

`bash hw/magisk/kernelsu-image.sh --check --boot work/art/boot.img` answers
`NOT-POSSIBLE` on this ROM:

- the kernel is **4.19**, not GKI. The LKM mode of KernelSU asks for a GKI kernel
  **5.10 or more**;
- on a non GKI kernel, the KernelSU driver must be **compiled into the kernel**,
  with the sources and the Samsung toolchain. Patching a finished boot image
  cannot add that driver;
- Knox and RKP block the load of an unsigned kernel module on that phone, which is
  exactly the principle of the LKM mode.

Consequence: Magisk is the only possible root here. If KernelSU is mandatory, the
old system (Evolution X) must be kept. Never flash both.

The KernelSU APK stays useful to read the state of the kernel. It does not give
root on that kernel.

---

## 8. What stays impossible to prove without a phone

1. **The boot itself**, with or without root.
2. **That the rooted image boots.** The patch was checked on the real `boot.img`
   of the S20: real header, kernel, ramdisk and DTB, `--check`, `--apply` and
   `--revert` without an error. That proves the container and the patch, not the
   boot.
3. **That `su` gives root on this vivo system.** The Magisk daemon runs from the
   ramdisk; the vivo layer was never tested with it.
4. **The behaviour of Magisk with RKP and defex active.** It is measured: the
   three binary changes of the kernel do not apply on that kernel, which stays
   identical byte for byte. Remains to see whether `magiskinit` takes over on
   that phone with those protections in place.
5. **The behaviour of TWRP** on a 64 MiB file on the card, and the exact name of
   the menus of that TWRP version.
6. **The first boot after root**: duration, automatic reboot, possible message of
   the Magisk application.
7. **The Magisk modules and Zygisk**: nothing depends on them, and nothing is
   needed for the root.

As long as the image is not flashed on the phone, consider the root "prepared",
not "working".
