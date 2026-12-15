# hw/gapps: Google apps in the image before first boot

Tools that put the MindTheGapps (or NikGapps) payload into the extracted `product` tree, with a size check, a hash check and a conflict check.

Read [docs/GAPPS-MAGISK.md](../../docs/GAPPS-MAGISK.md) first. It contains the measured sizes, package list, conflicts, precautions and build list.

`gapps-inject.sh` writes only into an extracted tree. Before writing, it checks the archive hash, free space in `product` and package conflicts. It stops when a check fails.

| Path | Purpose |
|---|---|
| `gapps-inject.sh` | injector; dry run by default, `--apply` writes |
| `packages.tsv` | every Google module, its package, class and measured size |
| `known-sha256.txt` | zip hashes already checked (MindTheGapps 17.0.0 arm64) |

## Quick use

```sh
bash hw/gapps/gapps-inject.sh \
  --zip /tmp/MindTheGapps-17.0.0-arm64-20261127_104311.zip \
  --sha256 3e4cbb79d9b5caf74ebbbfaacf2097a59c48ad9432eaeff4c879842fda3bbd75 \
  --tree work/vivo/root/product --profile playstore
```

That is a dry run. It prints the files, the size budget and the conflicts. Add `--apply` to write.

## Refusals

- A zip whose SHA256 is missing or different.
- A GApps SDK that does not match `ro.build.version.sdk` of the tree.
- A payload that does not fit in `--free-mib` (default 336 MiB, measured) after `--reserve-mib` (default 48 MiB).
- A second copy of a package already in the tree, unless the old copy is the same APK or `--on-conflict replace` is given.
- An exclude of GMS, Play Store or GSF, the three packages a working Play Store needs.

## Limits

- It does not build `product.img` and does not touch `ci/`. The build calls it from `ci/build7.sh`, before `mkfs.erofs`.
- It does not sign anything. Google APKs are copied byte for byte.
- It does not run on the phone.
