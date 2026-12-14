# Root: four methods, one at a time

The ROM zip holds **no root**. Root is a choice, made after the flash, with a
separate file. Installing two on the same `boot` image does not give twice the
rights: both fight over the SELinux policy and the modules, and the phone loses
root or no longer reboots.

| Method | Where root lives | File to flash | What the build produces |
|---|---|---|---|
| Magisk 31.1 | patched `boot` image | `boot-magisk-v31.1.img` | yes, at each build |
| APatch (KernelPatch 0.14.0) | patched `boot` image | `boot-apatch.img` | yes, when `APATCH_SUPERKEY` is set |
| KernelSU-Next 3.4.2 | in the kernel | `boot.img` of the kernel build with `ROOT_DRIVER=ksunext` | with `kernel/build-kernel.sh` |
| ReSukiSU 4.2.0-rc3 | in the kernel | `boot.img` of the kernel build with `ROOT_DRIVER=resukisu` | with `kernel/build-kernel.sh`, after the manual hooks |

The four manager apps are downloaded and checked by
[`hw/root/managers.sh`](../hw/root/managers.sh): Magisk, KernelSU-Next, ReSukiSU
and APatch. A `boot` image without its app is useless; the app without its image
too.

## 1. Magisk

```sh
bash hw/root/root-image.sh --root magisk --boot work/art/boot.img --out out/root
```

The script calls [`hw/magisk/magisk-image.sh`](../hw/magisk/magisk-image.sh),
which uses `boot_patch.sh` of the official APK (31.1, pinned hash). It refuses an
image whose header, page, kernel or ramdisk are not the expected ones, and it
writes the original copy next to it (`out/boot-stock.img`).

On the phone: TWRP > `Install` > `Install Image` > `boot-magisk-v31.1.img` >
target `Boot`, then install `Magisk-v31.1.apk`. Keep `boot-stock.img`: it is the
rollback.

## 2. APatch

```sh
APATCH_SUPERKEY=TaCle123 bash hw/root/root-image.sh --root apatch \
    --boot work/art/boot.img --out out/root --download
```

APatch does not touch the source kernel: `kptools` unpacks the `boot` image,
injects KernelPatch into the kernel, and packs the image again. The script checks
the size, the `ANDROID!` magic, and that the kernel changed. The key (`--skey`)
is 8 to 63 letters or digits; the owner chooses it, passes it through
`APATCH_SUPERKEY`, and it is never written into the repository.

On the phone: flash `boot-apatch.img` on `Boot`, then install `APatch_*.apk` and
enter the same key.

## 3. KernelSU-Next

The driver lives in the kernel. The build compiles it:

```sh
ROOT_DRIVER=ksunext bash kernel/build-kernel.sh
```

The kernel is 4.19, not GKI. KernelSU-Next supports it through its
`CONFIG_KSU_SYSCALL_TABLE_HOOK` mode, which writes `sys_call_table` itself and
needs no change to the sources; that is what
[`kernel/config/ksu.config`](../kernel/config/ksu.config) sets. After
`olddefconfig`, [`hw/root/ksu-check.sh`](../hw/root/ksu-check.sh) reads
`out/.config` again: if the symbol is gone, the build stops instead of shipping
a kernel without the driver.

On the phone: flash the `boot.img` of that build, then install
`KernelSU_Next_v3.4.2_33355-release.apk`.

## 4. ReSukiSU

ReSukiSU (repository `Baka-SU/BakaSU`, which still carries that name in its
files) uses the same driver format, but without the "syscall table" mode: it
needs the five manual hook points.

```sh
ROOT_DRIVER=resukisu bash kernel/build-kernel.sh
```

The build replaces `drivers/kernelsu` with the ReSukiSU driver tree, enables
[`kernel/config/resukisu.config`](../kernel/config/resukisu.config), and
`hw/root/ksu-check.sh` refuses a kernel where one of the five files (`fs/exec.c`,
`fs/open.c`, `fs/read_write.c`, `fs/stat.c`, `kernel/reboot.c`) does not call the
driver. The Kbuild of the driver does the same check and stops the compilation:
the build cannot produce a kernel that claims to have root without having it.

On the phone: flash that `boot.img`, then install
`ReSukiSU_v4.2.0-rc3_35171-arm64-v8a-release.apk`.

## 5. What is checked, and what is not

Checked without a phone:

- the hash and the signature of the four APK and of the two KernelPatch tools
  (`hw/root/root.conf`, read by `hw/root/root-image.sh --check` and
  `hw/root/managers.sh`);
- the production of the Magisk image, by the tool that has its own self-test
  (`hw/magisk/selftest.sh`);
- the refusal of a `boot` image whose header, size or kernel do not fit;
- the presence of `CONFIG_KSU` in the resolved `.config` of the kernel, and, for
  ReSukiSU, of the five hook points.

Not checked here: that a given root takes control of this phone. That depends on
the compiled kernel, on Knox and on RKP, and is read in the log after the flash.
The rollback depends on none of those tools: the original `boot` image is backed
up by the zip installer into `/sdcard/OriginOS7-backup/`, and `out/boot-stock.img`
is the copy of the entry.

## 6. Choose

| Need | Method |
|---|---|
| Magisk modules, Zygisk, the most documented | Magisk |
| no kernel rebuild, APatch | APatch |
| root in the kernel, without module | KernelSU-Next |
| root in the kernel, with the ReSukiSU fixes | ReSukiSU |

The four are driven by their own app. None installs at the same time as another.
