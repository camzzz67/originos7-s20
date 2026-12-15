# `third_party/`

This folder holds the small third-party files that this port needs and may
redistribute under their licences. The full component list, including
components pinned only by URL and hash, is in
[`../THIRD-PARTY.md`](../THIRD-PARTY.md). The machine-readable copy is
[`sources.tsv`](sources.tsv).

## Rules

1. A file goes here only when its licence allows redistribution. Each folder
   carries the licence text of its component.
2. A file that is not here must be named in `THIRD-PARTY.md` with its version,
   provenance and SHA256. VM images and multi-hundred-megabyte firmware stay
   outside; the hash identifies the file.

## Contents

| Path | Component | Licence | Reason kept |
|---|---|---|---|
| `sdat2img/sdat2img.py` | `sdat2img`, 5 148 bytes, sha256 `35c39baf...046edeb9` | MIT (`sdat2img/LICENSE`) | `hw/vendor/fetch-vendor.sh` used to download it from the `master` branch without a pin. Every run checks this copy by hash, so the vendor image is built from a known script. |
| `sources.tsv` | the inventory, one line per component | not a component | read by hand and by `tools/docs/check-third-party.sh` |

## Not kept here

- `lpmake`, `lpdumps`, `lpunpack`: the `Rprop/aosp15_partition_tools` repository
  has no licence file. This project has no right to redistribute the binaries.
- The kernel source, TWRP pack, ArtisanROM zip, vivo OTA and GApps zip: these
  are multigigabyte trees and images, and their licences forbid or do not allow
  redistribution. They are pinned by commit or SHA256 in `THIRD-PARTY.md`.
- The `baksmali` and `smali` jars: BSD-3-Clause allows a copy, but they are
  4.4 MB and 5.4 MB of Java and the build already checks their hashes. They are
  pinned in `THIRD-PARTY.md`.
