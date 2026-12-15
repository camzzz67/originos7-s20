# Root and GApps

## Root: Magisk only

The chosen path is **Magisk**, patched onto the `boot.img` the zip carries. That
image is built from `kernel/` by `ci/kernel-boot.sh`, which takes the artifact of
the last successful kernel run and refuses any size or sha256 that does not
match `kernel/boot-pinned.txt`; the ArtisanROM pack is only the fallback when no
kernel artifact is found.

1. Extract `boot.img` from `OriginOS7-S20.zip` (the image the zip carries).
2. Copy `boot.img` to the phone.
3. In Magisk: `Install` > `Select and Patch a File`, pick `boot.img`.
4. Get `magisk_patched-*.img` back.
5. Flash the image to the `boot` partition: TWRP > `Install` > `Install Image`,
   or Odin with a tar in **AP**.

Keep a copy of the original `boot.img`. Flashing the ROM zip overwrites `boot`:
the patch must be made again after each ROM update.

### KernelSU-Next and ReSukiSU: in the kernel, built here

The 4.19 kernel is not GKI, so the LKM mode of KernelSU is out. The driver is
built in the tree instead:

```sh
ROOT_DRIVER=ksunext  bash kernel/build-kernel.sh   # CONFIG_KSU_SYSCALL_TABLE_HOOK
ROOT_DRIVER=resukisu bash kernel/build-kernel.sh   # + the five manual hooks
```

`hw/root/ksu-check.sh` reads the resolved `.config` back and refuses a kernel
where the driver is not really enabled. Details, the apps to install and the
rollback: [ROOT.md](ROOT.md).

### APatch: `boot` image, owner key

`hw/root/root-image.sh --root apatch` produces `boot-apatch.img` with the pinned
KernelPatch tools, provided `APATCH_SUPERKEY` is set: the key belongs to the
owner and is never written into the repository. See [ROOT.md](ROOT.md).

### One root at a time

- **Do not install two roots.** They fight over the SELinux policy and the
  modules. The result is a phone that does not start, or that loses root after a
  reboot.
- Each method has its backup: `out/boot-stock.img`, and the one the installer
  writes into `/sdcard/OriginOS7-backup/`.

Magisk does not hide the state of the phone: the bootloader stays unlocked and
`vbmeta` patched. That has an effect on Play Integrity (see below).

## GApps

GApps must be **injected before the first boot**, into `product` or
`system_ext`. Not after, not by an installer app.

Reason: `system_server` reads the privileged permissions at boot. A Google app
installed afterwards does not get those permissions. On this port, the vivo OTA
contains no GApps, so the build has to add them.

### What the image needs

| Item | Where | Note |
|---|---|---|
| `GmsCore` (`com.google.android.gms`) | `product/priv-app` or `system_ext/priv-app` | signed by Google, do not re-sign |
| `Google Services Framework` (`com.google.android.gsf`) | same | same |
| `Play Store` (`com.android.vending`) | same | same |
| `privapp-permissions-*.xml` | `product/etc/permissions/` or `system_ext/etc/permissions/` | one entry per privileged permission |
| native libraries | `lib64` of the chosen partition | `arm64` architecture |

### Rules

- One host partition only: `product` or `system_ext`. Do not split them.
- The package names and the XML paths must match exactly. A missing permission
  blocks the start of the app, not the one of the system.
- Never re-sign a Google APK: the signature breaks the updates and Play
  Integrity.
- Measure the free room in `super` before you add anything: `ci/build12.sh`
  refuses a zip whose five images do not fit in the partition with its margin.
- Test in this order: boot without GApps, then GApps, then Play Store. One
  problem per step.

## Play Integrity

| Level | Expected state |
|---|---|
| `BASIC` | At best. Depends on the build and on the `fingerprint` |
| `DEVICE` | No. Needs a certified build and a verified boot |
| `STRONG` | No. Needs a locked bootloader and a complete chain of trust |

The port has an unlocked bootloader, a patched `vbmeta` and a vivo
`fingerprint`. `DEVICE` and `STRONG` are not reachable through properties.
Bypass modules are not a solution: they break at the first change on Google's
side.

Practical consequence: banking apps and some Google apps may refuse to start.
That is a limit of the port, not a setting to fix.
