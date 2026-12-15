# Licences of the look pack

This folder ships inside the zip as `licenses/`. It lists what ships, under which licence, and where the source is.

## Shipped in the zip

| File | Author | Licence | Source |
|---|---|---|---|
| `Lawnchair.apk` | the Lawnchair team and contributors | Apache-2.0 (`LICENSE.txt` of the repository: "Copyright (c) 2005-2008, The Android Open Source Project / Copyright (c) 2024, Lawnchair") | <https://github.com/LawnchairLauncher/lawnchair> `v15.0.0-beta3.0` |
| `Inter-var.ttf` | The Inter Project Authors | SIL Open Font License 1.1 (`OFL-Inter.txt`) | <https://github.com/google/fonts/tree/main/ofl/inter> |
| `wallpapers/originos7-light.png`, `originos7-dark.png` | this project | MIT, the licence of the repository | drawn by `wallpapers/gen-wallpapers.py`, no third-party image |
| `sounds/origin-*.wav` | this project | MIT | made by `sounds/gen-tones.py`, no sample |

Apache-2.0 and the OFL allow redistribution inside a ROM with the notices kept. Therefore this folder is in the zip. Lawnchair ships unmodified: the file is the release asset, byte for byte, checked against the SHA-256 in `hw/look/sources.tsv`. Its source is the repository above at the named tag.

## Not shipped, and why

| Work | Owner | Reason |
|---|---|---|
| OriginOS icons, wallpapers, sounds, launcher, `vivo Sans` | vivo | proprietary; no licence allows a copy |
| Lawnicons 2.19.0 (Apache-2.0) | Lawnchair team | allowed, but a monochrome outline set is not the OriginOS look; 39.5 MB of icons for a look it does not give (see `docs/LOOK.md` section 2) |
| Arcticons (CC BY-SA 4.0) | Arcticons contributors | allowed with attribution, but monochrome line art, same reason |
| Nova, Smart Launcher, paid icon packs | their authors | proprietary, no redistribution |

The rule of `hw/look/sources.tsv` is that a row with `redist=no` stops the build. No vivo file is in this repository, and none is fetched.
