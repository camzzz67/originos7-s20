# OriginOS 7 pour le Samsung Galaxy S20 (x1s)

[English](README.md) | **Français** | [简体中文](README.zh-CN.md)

Port non officiel d'OriginOS 7 (Android 17, base vivo X500 `PD2609`) sur le
Samsung Galaxy S20, Exynos 990, appareil `x1s`.

Auteur : Matt (camzzz). TikTok :
[@flobrg59](https://www.tiktok.com/@flobrg59).

La page de référence est [`README.md`](README.md). Aucun démarrage sur
téléphone n'est enregistré dans ce dépôt. Les mesures, les contrôles et les
points inconnus sont dans [`docs/STATE.md`](docs/STATE.md) et
[`docs/ETAT-DES-FONCTIONS.md`](docs/ETAT-DES-FONCTIONS.md).

## Contenu de l'image

| Couche | Source |
|---|---|
| `system`, `product`, `system_ext` | vivo OriginOS 7, Android 17, X500, build `17.0.14.9.W10.V000L1` |
| `vendor`, `odm` | images d'usine Samsung du `x1s`, Android 11, `G981BXXSNHYB1`, pack ArtisanROM Aether 4.0.2 |
| `boot` | noyau compilé par ce dépôt (`kernel/`), épinglé dans `kernel/boot-pinned.txt` |
| `dtbo` | ArtisanROM Aether 4.0.2 |
| Recovery | TWRP pour `x1s`, installé séparément |

## Appareils

| Modèle | Nom de code | Support |
|---|---|---|
| SM-G980F (S20 4G) | `x1s` | Cible |
| SM-G981B (S20 5G) | `x1s` | Cible |
| SM-G985F / SM-G986B (S20+) | `y2s` | Non supporté |
| SM-G988B (S20 Ultra) | `z3s` | Non supporté |
| SM-G780F (S20 FE) | `r8s` | Non supporté |

## Prérequis et installation

Le bootloader doit être déverrouillé, avec le `vbmeta` du pack ArtisanROM. TWRP
doit déjà être installé sur le `x1s`. Il faut aussi le firmware Android 13
d'usine du modèle exact sur un PC pour Odin, une carte microSD ou une clé USB
(le formatage efface le stockage interne), et une batterie au-dessus de 50 %.

Les trois guides donnent les mêmes étapes et les mêmes noms de fichiers :
[`docs/INSTALL-FR.md`](docs/INSTALL-FR.md) en français,
[`docs/INSTALL.md`](docs/INSTALL.md) en anglais, et
[`docs/INSTALL-ES.md`](docs/INSTALL-ES.md) en espagnol.

Le zip écrit `super` en entier, table comprise, puis `boot`, puis `dtbo`. Il ne
réécrit pas `vbmeta`, `metadata`, `recovery` ni le bootloader. Le script sauve
`boot` et `dtbo` avant la première écriture. Les liens, tailles et empreintes du
build courant sont dans [`docs/DOWNLOAD.md`](docs/DOWNLOAD.md).

En cas d'échec : [`docs/QUE-FAIRE-SI-CA-NE-DEMARRE-PAS.md`](docs/QUE-FAIRE-SI-CA-NE-DEMARRE-PAS.md)
et [`RECOVERY.md`](RECOVERY.md).

## Documentation

Toutes les pages sont classées dans [`docs/INDEX.md`](docs/INDEX.md). Sujets
principaux : [`docs/CAMERA.md`](docs/CAMERA.md),
[`docs/FINGERPRINT.md`](docs/FINGERPRINT.md),
[`docs/NETWORK.md`](docs/NETWORK.md),
[`docs/BUILD.md`](docs/BUILD.md).

## Crédits

- **vivo** : système OriginOS 7, non distribué ici.
- **Samsung** : `vendor` et `odm` d'usine du `x1s`.
- **Android Artisan / ArtisanROM Aether** : pack `x1s`, `dtbo` et TWRP.
- **ArtisanKRNL** : noyau Linux 4.19 non-GKI.
- **redminote11tech** : port de référence `y2s`.
- **LineageOS**, **UN1CA**, **ExtremeROM** : tailles de référence et méthode de flash des partitions dynamiques.

Liste complète avec sources : [`CREDITS.md`](CREDITS.md).

## Licence

Les scripts et la documentation écrits pour ce projet sont sous GPL-3.0 ou
version ultérieure. Voir [`LICENSE`](LICENSE). Les fichiers propriétaires vivo,
Samsung ou Google ne sont pas redistribués et ne relèvent pas de cette licence.
Voir [`THIRD-PARTY.md`](THIRD-PARTY.md).

## Avertissement

Projet non officiel, sans lien avec vivo, Samsung ou ArtisanROM. Le flash
annule la garantie et déclenche Knox. Un mauvais flash peut rendre le téléphone
inutilisable. Vous flashez à vos risques. Voir [`DISCLAIMER.md`](DISCLAIMER.md).
