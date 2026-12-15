# Root: four methods, one at a time

The ROM zip does not contain root. Root is a separate file flashed after the ROM.
Two roots on the same `boot` image compete for the SELinux policy and the
modules. The phone then loses root or fails to boot.

| Method | Where root lives | File to flash | Produced by |
|---|---|---|---|
| Magisk 31.1 | patched `boot` image | `boot-magisk-v31.1.img` | every build |
| APatch (KernelPatch 0.14.0) | patched `boot` image | `boot-apatch.img` | the build when `APATCH_SUPERKEY` is set |
| KernelSU-Next 3.4.2 | in the kernel | `boot.img` built with `ROOT_DRIVER=ksunext` | `kernel/build-kernel.sh` |
| ReSukiSU 4.2.0-rc3 | in the kernel | `boot.img` built with `ROOT_DRIVER=resukisu` | `kernel/build-kernel.sh`, after the manual hooks |

Each manager app is downloaded and checked by
[`hw/root/managers.sh`](../hw/root/managers.sh). The image needs its app, and the
app needs its image.

## 1. Magisk

```sh
bash hw/root/root-image.sh --root magisk --boot work/art/boot.img --out out
```

The script calls [`hw/magisk/magisk-image.sh`](../hw/magisk/magisk-image.sh),
which uses `boot_patch.sh` from the official 31.1 APK with a pinned hash. It
refuses an image whose header, page size, kernel or ramdisk does not match. It
writes the original copy as `out/boot-stock.img`.

On the phone: TWRP > `Install` > `Install Image` > `boot-magisk-v31.1.img` >
target `Boot`, then install `Magisk-v31.1.apk`. Keep `boot-stock.img` as the
rollback.

The Magisk app can also patch the ROM `boot.img` directly: extract `boot.img`
from `OriginOS7-S20.zip`, select it in Magisk under `Install` > `Select and
Patch a File`, copy `magisk_patched-*.img` back, and flash it to `Boot` in TWRP
or in the `AP` slot of Odin. The ROM zip rewrites `boot`, so root is lost after
each ROM update and the patch must be made again. The full procedure is in
[`ROOT-MAGISK.md`](ROOT-MAGISK.md).

## 2. APatch

```sh
APATCH_SUPERKEY=TaCle123 bash hw/root/root-image.sh --root apatch \
    --boot work/art/boot.img --out out/root --download
```

APatch does not modify the source kernel. `kptools` unpacks the `boot` image,
injects KernelPatch into the kernel, and repacks the image. The script checks
the size, the `ANDROID!` magic, and that the kernel changed. The key (`--skey`)
contains 8 to 63 letters or digits. The owner passes it in `APATCH_SUPERKEY`;
the key is not written into the repository.

On the phone: flash `boot-apatch.img` on `Boot`, then install `APatch_*.apk` and
enter the same key.

## 3. KernelSU-Next

The driver lives in the kernel. The build compiles it:

```sh
ROOT_DRIVER=ksunext bash kernel/build-kernel.sh
```

The kernel is 4.19 and not GKI. KernelSU-Next supports it through
`CONFIG_KSU_SYSCALL_TABLE_HOOK`, which writes `sys_call_table` itself and needs
no source change. [`kernel/config/ksu.config`](../kernel/config/ksu.config) sets
that option. After `olddefconfig`,
[`hw/root/ksu-check.sh`](../hw/root/ksu-check.sh) reads `out/.config` again. If
the symbol is missing, the build stops.

On the phone: flash the `boot.img` of that build, then install
`KernelSU_Next_v3.4.2_33355-release.apk`.

## 4. ReSukiSU

ReSukiSU (repository `Baka-SU/BakaSU`, which still uses that name in its files)
uses the same driver format without the syscall table mode. It needs five manual
hook points.

```sh
ROOT_DRIVER=resukisu bash kernel/build-kernel.sh
```

The build replaces `drivers/kernelsu` with the ReSukiSU driver tree and enables
[`kernel/config/resukisu.config`](../kernel/config/resukisu.config).
`hw/root/ksu-check.sh` refuses a kernel where one of the five files (`fs/exec.c`,
`fs/open.c`, `fs/read_write.c`, `fs/stat.c`, `kernel/reboot.c`) does not call the
driver. The driver Kbuild repeats the check and stops the compilation.

On the phone: flash that `boot.img`, then install
`ReSukiSU_v4.2.0-rc3_35171-arm64-v8a-release.apk`.

## 5. What is checked, and what is not

Checked without a phone:

- the hash and signature of the four APKs and the two KernelPatch tools
  (`hw/root/root.conf`, read by `hw/root/root-image.sh --check` and
  `hw/root/managers.sh`);
- the Magisk image production, through `hw/magisk/selftest.sh`;
- refusal of a `boot` image whose header, size or kernel does not fit;
- the presence of `CONFIG_KSU` in the resolved `.config`, and of the five hook
  points for ReSukiSU.

Not checked here: that a root takes control of this phone. That depends on the
compiled kernel, Knox and RKP, and is read in the log after the flash. Rollback
does not depend on those tools: the zip installer backs up the original `boot`
into `/sdcard/OriginOS7-backup/`, and `out/boot-stock.img` is the build copy.

## 6. Choose

| Need | Method |
|---|---|
| Magisk modules, Zygisk, the most documented path | Magisk |
| no kernel rebuild | APatch |
| root in the kernel, without modules | KernelSU-Next |
| root in the kernel, with the ReSukiSU fixes | ReSukiSU |

Each method uses its own app. Install one method only.

## 7. Play Integrity

| Level | Expected state |
|---|---|
| `BASIC` | At best. Depends on the build and on the fingerprint. |
| `DEVICE` | No. Requires a certified build and verified boot. |
| `STRONG` | No. Requires a locked bootloader and a complete chain of trust. |

The port has an unlocked bootloader, a patched `vbmeta` and a vivo
`fingerprint`. Properties cannot reach `DEVICE` or `STRONG`. Bypass modules are
not a solution because they break when Google changes its checks.

Banking apps and some Google apps can refuse to start. This is a limit of the
port, not a setting to fix. Root does not hide the state of the phone.
