# `hw/vivo/`: neutralize vivo services on the S20

This folder disables vivo services that cannot work on a Samsung `x1s` vendor. It does not touch `hw/vendor/`, `hw/boot/`, `hw/display/` or `ci/`.

The reasoning, measurements and numbers are in [docs/VIVO-SERVICES.md](../../docs/VIVO-SERVICES.md).

## Script

```sh
# read only, write nothing
bash hw/vivo/neutralize-boot-services.sh --tree /mnt/system --check

# apply: rename 22 .rc files to .rc.off
bash hw/vivo/neutralize-boot-services.sh --tree /mnt/system --apply

# also remove the 11 packages from targets/packages-off.tsv
bash hw/vivo/neutralize-boot-services.sh --tree /mnt/system --apply --with-packages

# restore everything
bash hw/vivo/neutralize-boot-services.sh --tree /mnt/system --revert
```

`--tree` is the root of the mounted image: `<tree>/system`, `<tree>/vendor`.

| Point | Behavior |
|---|---|
| Write | only with `--apply` or `--revert`; `--check` writes nothing |
| Idempotent | a second `--apply` reports `deja neutralise` and changes nothing |
| Guard | refuses (code 3) if `system/build.prop` lacks `ro.build.version.sdk=37` and `ro.system.build.fingerprint=vivo/`, or if `system/etc/init/hw/init.rc` or `system/etc/init/vdfs.rc` is missing |
| Missing target | error (code 2), unless the script already moved it: a wrong tree does not pass as "already done" |
| Backup | `../vivo-off-<tree>/` by default, never inside the tree; use `--backup` to choose |
| Packages | moved into the backup with their size; `--revert` restores them |

## Display-only cut (two services)

`display-services-off.sh` is the minimal cut for the display pair. It renames
`vspflinger.rc` and `vspr.rc` to `.rc.off`, tolerates an absent file and
refuses a non-vivo tree:

```sh
bash hw/vivo/display-services-off.sh --tree /mnt/system --check
bash hw/vivo/display-services-off.sh --tree /mnt/system --apply
bash hw/vivo/display-services-off.sh --tree /mnt/system --revert
```

The reasoning and the prepared state are in `reports/BOOT-REVIEW-v11.md` §12.2.

## The two lists

| File | Content |
|---|---|
| `targets/services-off.tsv` | 22 `.rc` files under `/system/etc/init`, with service name and reason |
| `targets/packages-off.tsv` | 11 packages, with path, reason and measured size |

A row enters these lists only if the file or package was read in the real vivo image. Adding a row "because it looks vivo" is forbidden; `docs/DEBLOAT.md` explains why.

## Limits

- It does not disable the 29 MediaTek `.rc` files in `system_ext/etc/init`: those are vivo platform services, not named vivo services. Disabling them requires a test and is outside the owner's request.
- It does not keep file sharing, the store, cloud, themes, music or `JoviIme`: it does not touch them at all.
- It does not rebuild the image. Run `ci/` afterwards and exclude the backup folder.
- It says nothing about image behavior on the phone: it compares files and `.rc` lines.
