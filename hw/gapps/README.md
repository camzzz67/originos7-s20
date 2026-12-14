# hw/gapps - Google apps in the image, before the first boot

Tooling to put the MindTheGapps (or NikGapps) payload into the extracted
`product` tree, with a size check, a hash check and a conflict check.

Read [docs/GAPPS-MAGISK.md](../../docs/GAPPS-MAGISK.md) first. It has the
measured sizes, the package list, the conflicts, the precautions and the
shopping list for the build chat.

`gapps-inject.sh` only writes into an extracted tree. Before it writes, it
checks the archive hash, the free space in `product` and the package
conflicts, and it stops when one check fails.

| Path | What it is |
|---|---|
| `gapps-inject.sh` | the injector. Dry run by default. `--apply` writes. |
| `packages.tsv` | every Google module, its package, its class and its measured size |
| `known-sha256.txt` | zip hashes already checked (MindTheGapps 17.0.0 arm64) |

## Quick use

```sh
bash hw/gapps/gapps-inject.sh \
  --zip /tmp/MindTheGapps-17.0.0-arm64-20261127_104311.zip \
  --sha256 3e4cbb79d9b5caf74ebbbfaacf2097a59c48ad9432eaeff4c879842fda3bbd75 \
  --tree work/vivo/root/product --profile playstore
```

That is a dry run. It prints the files, the size budget and the conflicts.
Add `--apply` to write.

## What the script refuses

- a zip whose SHA256 is missing or different;
- a GApps SDK that does not match `ro.build.version.sdk` of the tree;
- a payload that does not fit in `--free-mib` (default 336 MiB, measured) after
  `--reserve-mib` (default 48 MiB);
- a second copy of a package already in the tree, unless the old copy is the
  same APK or `--on-conflict replace` is given;
- an exclude of GMS, Play Store or GSF, the three packages a working Play Store
  needs.

## What it does not do

- It does not build `product.img` and does not touch `ci/`. The build chat calls
  it from `ci/build7.sh`, before `mkfs.erofs`.
- It does not sign anything. Google APKs are copied byte for byte.
- It does not run on the phone.
