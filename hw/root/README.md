# hw/root: four roots, one at a time

The ROM zip carries no root. This folder produces the file to flash for each method and verifies the manager app.

| File | Purpose |
|---|---|
| `root.conf` | pinned hashes: four APKs, `kptools-linux`, `kpimg-android` |
| `root-image.sh` | `--root magisk` or `--root apatch`: a rooted `boot` image plus the original copy |
| `managers.sh` | checks or downloads the four manager apps |
| `ksu-check.sh` | reads the kernel `.config` back: is the requested driver really enabled? |

Called by:

- `ci/root.sh` (build step 21): builds the images and checks the apps;
- `kernel/build-kernel.sh` (`ROOT_DRIVER=ksunext|resukisu`): enables the driver, then calls `ksu-check.sh` on the resolved `.config`.

The owner-facing guide is `docs/ROOT.md`: which file to flash, in which order, and how to roll back.

## Refusals

- A `boot` image whose `ANDROID!` header, page size, kernel or ramdisk differs from the tree (`hw/magisk` performs this check).
- An image whose SHA256 is not the ROM boot hash in `kernel/boot-pinned.txt` (or `hw/magisk/boot.sha256` outside the repository).
- `--root kernelsu` or `--root resukisu`: these two roots live in the kernel, not in the `boot` image. The script reports this and points to `kernel/build-kernel.sh` (exit 3).
- A missing APatch key, a key that is too short, or a key with a character outside `[A-Za-z0-9]`.
- A `.config` without `CONFIG_KSU=y`, or whose mode does not match the requested driver (`SYSCALL_TABLE_HOOK` for KernelSU-Next; `MANUAL_HOOK` and the five `ksu_handle_` for ReSukiSU).

## Try without a phone

```sh
bash hw/root/root-image.sh --check          # the four hashes and the tools
bash hw/root/managers.sh                    # APKs already present in out/root
bash hw/root/ksu-check.sh --flavor ksunext --config path/to/.config
```

`--check` downloads nothing: it reads `root.conf` and verifies that the named files exist and match their hashes.

## Not proven here

That a given root takes control of a Galaxy S20. It depends on the compiled kernel, Knox and RKP. This folder proves bytes, hashes and the presence of the driver in the configuration. It does not prove execution on the device, and no document in this repository claims that.
