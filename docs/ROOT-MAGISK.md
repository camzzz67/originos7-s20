# Magisk root on OriginOS 7 (S20)

This page gives the Magisk procedure, the rollback, and the measurements made on
the real `boot.img`. The tools are `hw/magisk/magisk-image.sh` (image patch) and
`hw/magisk/kernelsu-image.sh` (KernelSU feasibility check).

The Magisk patch ran on the real `boot.img` extracted from
`OriginOS7-base-x1s.zip` of release `base-v1.0.0`: `--check`, `--apply` and
`--revert` completed without error. Measurements are in section 6.

## 1. Decisions

| Question | Answer | Reason |
|---|---|---|
| Magisk on the ROM `boot.img`? | Yes. | The patch is the same patch the Magisk app applies on the phone. |
| KernelSU through the Magisk patch or LKM mode? | No. | The kernel is 4.19, not GKI. KernelSU needs a GKI 5.10+ kernel for LKM mode, and Knox blocks the kernel module. KernelSU-Next and ReSukiSU are supported as built-in kernel drivers instead (see [ROOT.md](ROOT.md)). |
| Magisk and another root together? | Never. | Two roots compete for SELinux and the modules; the phone does not boot. |
| When to root? | After the first successful boot. | One unknown at a time. If the phone loops after root, root is the cause. |
| Which file to flash? | `boot-magisk-v31.1.img`. | It already contains Magisk; no Magisk zip is needed. |
| How to install the Magisk APK? | As an application. | It is not a file to flash in TWRP. |

Root does not survive a ROM flash because the ROM zip rewrites `boot`. Flash the
rooted image again after each new build. Make a new rooted image when `boot.img`
changes; the tool refuses a `boot.img` with a different hash.

## 2. Files on the microSD card

Use a folder on the card, not in internal storage: `Format Data` erases internal
storage, not the card.

```
/external_sd/OriginOS7-root/
    boot-stock.img                  <- rollback file (mandatory)
    boot-stock.img.sha256
    boot-magisk-v31.1.img           <- rooted image
    boot-magisk-v31.1.img.sha256
    boot-magisk-v31.1.img.manifest  <- source boot.img of this image
    Magisk-v31.1.apk                <- application, installed after root
```

`boot-stock.img` is an exact copy of the ROM `boot.img` without root. It repairs
a boot loop. Without it, the `boot.img` inside the ROM zip is the fallback.

Check both files in TWRP > `Advanced` > `Terminal`:

```
sha256sum /external_sd/OriginOS7-root/boot-stock.img
cat /external_sd/OriginOS7-root/boot-stock.img.sha256
```

The values must match. A different value means a damaged file: do not flash it.

## 3. TWRP procedure

### Step 0 — the ROM boots once without root

Flash the ROM, reboot, and wait for the home screen. This is the reference
point: if the phone does not boot now, the problem is the ROM, not Magisk.

### Step 1 — enter TWRP

Power off. Hold `Volume Up` + `Power` until the TWRP menu appears (`Install`,
`Wipe`, `Backup`, `Restore`, `Mount`, `Advanced`, `Reboot`).

### Step 2 — flash the rooted image

1. `Install`.
2. Tap `Install Image` at the bottom.
3. Choose `boot-magisk-v31.1.img` on the microSD card.
4. Choose target `Boot`.
5. Swipe to confirm.

Do not choose `Recovery`: a boot image written on Recovery destroys TWRP. Do not
choose `Dtbo`. The screen shows a progress bar, then `done`, then the TWRP menu.
No other file is written.

### Step 3 — reboot

Choose `Reboot` > `System`. The phone shows the vivo logo, then the home screen.
The first boot with root can take 1 to 5 minutes. One automatic reboot is
possible.

### Step 4 — install the Magisk application

Root is active without the app, but no app manages it. Install
`Magisk-v31.1.apk` from the card. Magisk shows `Magisk` version `31.1`. If the
app offers to install again, do not do it: the boot is already patched.

### Step 5 — check

In TWRP > `Advanced` > `Terminal`, run:

```
magisk -v
```

On the system, after installing the app:

```
adb shell su -c id
```

The result must contain `uid=0(root)`. The Magisk app shows an authorisation
request at the first `su`.

## 4. When to do nothing

- Before the first successful boot of the ROM.
- When root already works. Do not flash the image again.
- When the file name is unclear. `boot-stock.img` is the rollback;
  `boot-magisk-v31.1.img` is root. In doubt, flash nothing.
- Never flash both images in one TWRP session. One image per boot, then reboot.
- Do not flash a Magisk zip on top of the image. The image is already patched.
- Do not install another root with Magisk. See [ROOT.md](ROOT.md).

## 5. Boot loop after root: recover without a computer

Root changes only the `boot` partition. The system and the data stay intact.
Recovery needs no PC and no data format.

### 5.1 Power off

Hold `Volume Down` + `Power` for 7 seconds until the screen turns black.

### 5.2 Enter TWRP

Hold `Volume Up` + `Power` until the TWRP menu appears. If the blue Odin screen
appears (`Downloading…`), hold `Volume Down` + `Power` for 7 seconds, then
immediately hold `Volume Up` + `Power`.

### 5.3 Put the original boot back

1. `Install` > `Install Image`.
2. Choose `boot-stock.img` on the microSD card.
3. Choose target `Boot`.
4. Swipe to confirm.
5. `Reboot` > `System`.

The phone reboots without root and the data is still present.

### 5.4 If TWRP does not see the file

- `Mount` > tick `Micro SD card`, then try again.
- Check that the folder is on the card, not in internal storage.
- If TWRP does not start, use stock firmware `SM-G980F` or `SM-G981B` with Odin.
  Flashing the ROM zip again is the last resort because it formats `/data`.

### 5.5 What not to do

- Do not format `/data` for a root problem.
- Do not flash the ROM again for a root problem.
- Do not flash `dtbo`, `vbmeta` or a boot image from another build.
- Do not lock the bootloader.

## 6. How the rooted image is made

On the build machine, after `ci/build16.sh` puts `boot.img` in `work/art/`:

```sh
# 1. check: header, input hash, official Magisk APK
bash hw/magisk/magisk-image.sh --check --boot work/art/boot.img

# 2. patch: writes the rooted image, its hash, its manifest and the stock copy
bash hw/magisk/magisk-image.sh --apply --boot work/art/boot.img --out out

# 3. check the produced image
bash hw/magisk/magisk-image.sh --check --image out/boot-magisk-v31.1.img
```

`--apply` uses `boot_patch.sh`, `util_functions.sh` and the binaries from the
official APK, like the Magisk app option `Install` > `Select and Patch a File`.
It produces an image, not a zip.

### Refusals

| Check | Refused when |
|---|---|
| magic | the first 8 bytes are not `ANDROID!` |
| header version | not a boot image v0, v1 or v2 (GKI v3/v4 images are not this phone) |
| page size | neither 2048 nor 4096 |
| kernel | zero size, or a readable version other than 4.19 |
| ramdisk | zero size: nothing for Magisk to patch |
| truncation | the header announces more bytes than the file holds |
| input hash | the SHA256 differs from `hw/magisk/boot.sha256` |
| output hash | the rewritten image does not have the computed SHA256 |
| final ramdisk | `init` is not `magiskinit`, or `overlay.d/sbin/magisk.xz`, `init-ld.xz`, `.backup/.magisk` are missing |
| final kernel | the kernel size changed |
| partition | the image exceeds 67 108 864 bytes (the `boot` partition size) |

The `.manifest` records the input hash, output hash, kernel version, header
version and stock file. `--revert` uses it to refuse unrelated images.

### Measurement on the real S20 image

The input was extracted from `OriginOS7-base-x1s.zip` of release `base-v1.0.0`
(938 658 370 bytes, SHA256 `6e8dd54c…305b249f22`) through HTTP range requests.
Only the `boot.img` entry was read and written. Its hash is
`df86ef85803f3baabf005d69143351b1aa046e8086b79748a0165b06f7f7f243`, identical
to the value in `hw/base/base-images.sha256`.

| Feature | Value |
|---|---|
| File size | 67 108 864 bytes (the whole `boot` partition) |
| Header | boot v2, page 2048 |
| Kernel | 43 888 656 bytes, uncompressed ARM64 `Image` (`ARMd`), 4.19.325-cip119-st3-ArtisanKRNL-v4.0.1 |
| Ramdisk | 693 377 bytes, gzip |
| DTB | 340 940 bytes |
| `second`, `recovery_dtbo` | 0 byte, 0 byte |
| Name | `SRPSI19A018KU` |
| Cmdline | `androidboot.hardware=exynos990 loop.max_part=7` |
| OS version | 16.0.0, patch 2026-05 |
| Markers seen by magiskboot | `SAMSUNG_SEANDROID`, `VBMETA` |

`magisk-image.sh --check --boot boot.img` reports `OK: this image can be
patched. Nothing was written.` The header, page size 2048, kernel 4.19.325,
input hash and Magisk APK v31.1 all pass.

Result of `--apply` on a copy:

| Point | Before | After |
|---|---|---|
| File size | 44 994 560 | 44 994 560 (0 byte more) |
| Ramdisk (gzip) | 693 377 | 749 387 (+56 010) |
| Kernel | 43 888 656 | 43 888 656, byte for byte identical |
| DTB | 340 940 | 340 940, byte for byte identical |
| `init` | 1 502 320 bytes | `magiskinit`, 184 376 bytes |
| SHA1 of the header | `685d67fd…` | `1600967639…` (recomputed) |
| SHA256 of the file | `df86ef85…` | `2d15fffe…` |

The patched ramdisk holds `init` (magiskinit), `overlay.d/sbin/magisk.xz`
(146 424 bytes), `overlay.d/sbin/init-ld.xz` (1 536 bytes), `.backup/.magisk`,
`.backup/.rmlist` and `.backup/init.xz` (495 060 bytes, the old compressed
`init`). Content of `.backup/.magisk`:

```
KEEPVERITY=false
KEEPFORCEENCRYPT=false
RECOVERYMODE=false
VENDORBOOT=false
SHA1=66b4d839667e053abf218ef57295bb09dad3f626
```

The `fstab.exynos990` in the ramdisk is unchanged: the two extracted versions are
identical.

`--revert` on that image writes a `boot-stock.img` with SHA256 `df86ef85…`.
`cmp` confirms it is byte for byte identical to the original image.

### What the patch did not touch (Samsung kernel)

- RKP, defex and PROCA: no byte changed. `boot_patch.sh` tries three binary
  changes in the kernel. `magiskboot hexpatch` reports `Failed to patch` on all
  three patterns; the kernel is identical and the tool shows
  `kernel : unchanged`.
- DTB: no byte changed. `magiskboot dtb dtb patch` reports `Failed to patch`
  three times because that DTB has no fstab entry to fix. The repack succeeds
  and the tool accepts it.
- `skip_initramfs`: absent from the kernel and the cmdline. The kernel always
  reads the ramdisk that `magiskinit` needs.
- `bootconfig`: absent. A v2 image has no bootconfig section, and the kernel
  contains no such string. The Magisk `bootconfig` path does not apply.
- Consequence: root comes from the ramdisk only. No kernel byte changes, so the
  kernel cannot explain a boot failure. RKP and defex stay active. Magisk has not
  yet booted on this phone with those protections in place; only an S20 can
  settle that point.

### Rollback on the build side

```sh
bash hw/magisk/magisk-image.sh --revert --image out/boot-magisk-v31.1.img --out out
```

The tool checks that the rooted image and the stock copy belong together, then
writes `boot-stock.img`. The result is byte for byte identical to the input;
`cmp` confirms it.

## 7. KernelSU through the finished boot image

`bash hw/magisk/kernelsu-image.sh --check --boot work/art/boot.img` reports
`NOT-POSSIBLE` on this ROM:

- the kernel is 4.19, not GKI; KernelSU LKM mode requires GKI 5.10 or later;
- on a non-GKI kernel, the KernelSU driver must be compiled into the kernel with
  its sources and the Samsung toolchain; patching a finished boot image cannot
  add it;
- Knox and RKP block an unsigned kernel module on this phone.

KernelSU-Next and ReSukiSU are available as built-in drivers built by
`kernel/build-kernel.sh`; see [ROOT.md](ROOT.md). The KernelSU APK remains useful
to read kernel state, but it does not give root on the stock kernel.

## 8. What cannot be proven without a phone

1. The boot itself, with or without root.
2. That the rooted image boots. The patch was checked on the real `boot.img`;
   this proves the container and the patch, not the boot.
3. That `su` gives root on this vivo system. The Magisk daemon runs from the
   ramdisk; the vivo layer has not been tested with it.
4. How Magisk behaves with RKP and defex active. The three kernel patches do not
   apply and the kernel stays identical. Whether `magiskinit` takes over on this
   phone remains to be seen.
5. TWRP behaviour with a 64 MiB file on the card, and the exact menu names of
   that TWRP version.
6. The first boot after root: duration, automatic reboot, possible Magisk app
   message.
7. Magisk modules and Zygisk. Nothing depends on them, and root does not need
   them.

Until the image is flashed on the phone, the root is prepared, not working.
