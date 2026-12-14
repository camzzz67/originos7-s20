# `third_party/` - what is kept here, and what is not

This folder holds the third-party files this port needs that are small enough
to keep, and whose licence allows it to keep them. The full list, including the
components that are only pinned by a URL and a hash, is in
[`../THIRD-PARTY.md`](../THIRD-PARTY.md). The machine-readable copy is
[`sources.tsv`](sources.tsv).

## The two rules

1. A file goes here only when its licence allows redistribution. Each folder
   carries the licence text of its component.
2. A file that is not here must be named in `THIRD-PARTY.md` with its version,
   its provenance and its SHA256. A build reads a VM image or a firmware of
   several hundred megabytes; those stay outside, and the hash is what proves
   the file.

## What is here

| Path | Component | Licence | Why it is kept |
|---|---|---|---|
| `sdat2img/sdat2img.py` | `sdat2img`, 5 148 bytes, sha256 `35c39baf...046edeb9` | MIT (`sdat2img/LICENSE`) | `hw/vendor/fetch-vendor.sh` used to download it from the `master` branch, unpinned. The copy here is checked by hash on every run, so the vendor image is built from a known script. |
| `sources.tsv` | the inventory, one line per component | not a component | it is read by hand and by `tools/docs/check-third-party.sh` |

## What is not here, and cannot be

- `lpmake`, `lpdumps`, `lpunpack`: the repository `Rprop/aosp15_partition_tools`
  has no licence file. This project has no right to redistribute the binaries.
- The kernel source, the TWRP pack, the ArtisanROM zip, the vivo OTA and the
  GApps zip: trees and images of gigabytes, and files whose licence forbids or
  does not allow redistribution. They are pinned by commit or by SHA256 in
  `THIRD-PARTY.md`.
- The `baksmali` and `smali` jars: BSD-3-Clause allows a copy, but they are
  4.4 MB and 5.4 MB of Java and the build already checks their hashes. They are
  pinned in `THIRD-PARTY.md`.
