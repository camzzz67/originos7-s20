# `mapping/30.0.cil`: the two mapping files for version 30.0

Android 17 `init` builds this path before calling `secilc` (`system/core/init/selinux.cpp:279`):

```
/system/etc/selinux/mapping/<vers>.cil
```

`<vers>` is the version declared by `vendor`: `30.0` for an Android 11 `vendor` (`vendor/etc/selinux/plat_sepolicy_vers.txt`). The vivo `PD2609` system does not have this file; its oldest mapping is `31.0`. `init` does not open `secilc` and stops on `Unable to open SELinux policy` (`:424`).

These two files are the real 30.0 mapping, read from the `system.img` of the `y2s` reference, not copied from another mapping.

## Versioned bytes

`30.0.cil` is 123 876 bytes, too long to copy without error. It is stored compressed:

| File | Bytes | Nature | SHA256 |
|---|---|---|---|
| `30.0.cil.b64` | 15 736 | gzip, first two bytes `1f 8b` | `2d0bf60494151ae3dda5ada76d9577c9d70a7c43e34df6355f0e21e2b874fe4d` |
| `30.0.cil` (rebuilt) | 123 876 | CIL text | `006abf977df336c7f53cce48d1a9fa076f8b73bb2e29334828132cc7732b58fd` |
| `30.0.compat.cil` | 2 759 | CIL text | `b4801a3a99cfa52c22f557eb4ee5814d49eb1a1e0a568933ca9e6910f0960b77` |

The `.b64` suffix **does not describe the content**: it is binary gzip, not base64. `unpack.sh` reads the first two bytes and does not trust the file name: `1f8b` uses `gzip -dc`; anything else uses `base64 -d` then `gzip -dc`. It then refuses a result whose sha256 is not `006abf97…`.

## Exact command

```
sh hw/sepolicy/mapping/unpack.sh
ok: hw/sepolicy/mapping/30.0.cil 123876 bytes, sha256 006abf977df336c7f53cce48d1a9fa076f8b73bb2e29334828132cc7732b58fd
```

Installation calls it when `30.0.cil` is absent:

```
sh hw/sepolicy/install-mapping.sh --check  --tree work/vivo/root
sh hw/sepolicy/install-mapping.sh --apply  --tree work/vivo/root
sh hw/sepolicy/install-mapping.sh --revert --tree work/vivo/root
```

`install-mapping.sh` decompresses into a temporary folder, checks the sha256, and only then writes the target. `--check` does not touch the target; `--apply` is idempotent; `--revert` removes only a file identical to ours; a different `30.0.cil` already in place is refused (`exit=2`) with nothing written.

## Exact origin

| Item | Value |
|---|---|
| Package | `y2s` reference file, served by pixeldrain (`/api/file/Ue82KWZf`) |
| Zip entry | `images/system.img.gz`, stored method, `csize` 4 486 410 610 bytes, data at offset 971 401 169 |
| Image | `system.img`, ext4, 7 585 669 120 bytes, 4096-byte blocks |
| Path in image | `/system/etc/selinux/mapping/30.0.cil` and `30.0.compat.cil` |

Extracted with `debugfs` (e2fsprogs), read-only. The `30.0.cil` extraction was compared with `cmp` against the file `unpack.sh` rebuilds from `30.0.cil.b64`: identical, 123 876 bytes.

The mapping from the nearby reference, `29.0.cil`, is not included: it does not compile against the vivo platform (`expandtypeattribute … 29.0.cil:94`), and no vendor requires it.

## Origin licence

These files are produced by AOSP `system/sepolicy` and distributed under **Apache License 2.0**. They carry no licence header: the mapping generator writes CIL without a leading comment. `30.0.compat.cil` keeps its own:

```
;; complement CIL file for compatibility between ToT policy and 30.0 vendors.
;; will be compiled along with other normal policy files, on 30.0 vendors.
```

They are reproduced unmodified, with their hashes, so provenance remains verifiable.

## Why they are in this repository

- The vivo system does not have them, and `init` stops without them.
- They weigh 126 635 bytes in total and 18 495 bytes compressed. Keeping them avoids downloading the reference package (4.4 GB compressed) for two text files.
- They compile against the **vivo** policy: `secilc` produces a 1 534 334-byte policy (1 553 746 bytes with `.compat`), against 1 430 971 bytes for the renamed copy of `202604.cil`. The real mapping is better than the workaround it replaces.

## Do not modify

Both files must keep their sha256. One changed byte means the mapping no longer describes the policy it was generated for. If a newer 30.0 mapping appears from another platform build, measure it and replace the bytes and hashes together; do not edit these files.

Measured on `unpack.sh`: an empty file and a file with one byte changed in the stream are refused (`exit=2`), and a truncation that loses data is also refused. A one-byte truncation passes, because the 123 876 bytes were already emitted by `gzip` and the resulting sha256 is correct; the missing byte belonged only to the end of the stream, not to the content.
