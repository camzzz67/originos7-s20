# Origin OS 7 pour Samsung Galaxy S20

[English](README.md) | **Français** | [简体中文](README.zh-CN.md)

> **Page archivée.** Ce texte est l'ancienne traduction française. Les liens,
> les tailles et les empreintes qu'il donne ne sont plus tenus à jour. Il
> annonce aussi une licence MIT : la licence du dépôt est GPL-3.0 ou version
> ultérieure, voir [`LICENSE`](LICENSE). La référence est
> [`README.md`](README.md).

[![Build](https://github.com/florojidfj/originos7-s20/actions/workflows/build.yml/badge.svg)](https://github.com/florojidfj/originos7-s20/actions/workflows/build.yml)
[![Statut](https://img.shields.io/badge/statut-pr%C3%A9--release-orange)](#statut)
[![Android](https://img.shields.io/badge/Android-17-3ddc84)](https://www.android.com)
[![Licence](https://img.shields.io/badge/licence-MIT-lightgrey)](LICENSE)

Port non officiel d'OriginOS 7 (vivo, Android 17) sur le Samsung Galaxy S20
(Exynos 990). Fait par **camzzz** — TikTok : [@flobrg59](https://www.tiktok.com/@flobrg59).

> **Première pré-release : [v0.1.0-pre](https://github.com/florojidfj/originos7-s20/releases/tag/v0.1.0-pre).**
> Lis la section [Statut](#statut) avant de flasher quoi que ce soit.

## Téléchargement

**Un seul fichier. On le flashe dans TWRP, on redémarre.**

Cette page archivée ne donne plus de lien, de taille ni d'empreinte. Les
chiffres du dernier build sont écrits par le build dans
[docs/DOWNLOAD.md](docs/DOWNLOAD.md) ; la page de référence est
[`README.md`](README.md).

## Principe

Le S20 est un téléphone Exynos 990 sorti sous One UI 2. OriginOS 7 ne sort que
sur des téléphones vivo, et aucun vivo n'utilise ce processeur. Le projet prend
donc le système vivo et l'installe sur la couche matérielle Samsung :

| Couche | Source |
|---|---|
| `system`, `product`, `system_ext` | vivo OriginOS 7, Android 17 |
| `vendor`, `odm` | images d'usine Samsung du `x1s` |
| `boot` | noyau compilé par ce dépôt (`kernel/`) |
| `dtbo` | ArtisanROM Aether 4.0.2 |
| Recovery | TWRP pour `x1s` |

C'est la méthode du port ColorOS 16 pour ce téléphone : on garde le matériel
Samsung, on remplace le système Android.

## Appareils

| Modèle | Nom de code | Support |
|---|---|---|
| SM-G980F (S20 4G) | `x1s` | Cible |
| SM-G981B (S20 5G) | `x1s` | Cible |
| SM-G985F / SM-G986B (S20+) | `y2s` | Non supporté |
| SM-G988B (S20 Ultra) | `z3s` | Non supporté |
| SM-G780F (S20 FE) | `r8s` | Non supporté |

## Statut

Cette page archivée ne recopie plus de mesures : elles changeaient à chaque
build. Le détail mesuré, réécrit par le build, est dans
[docs/STATUS.md](docs/STATUS.md).

## Fonctions

Le build refuse le zip quand un contrôle échoue : les images se montent et
portent leurs labels SELinux, chaque image système est lue par le noyau du même
zip, les cinq partitions tiennent dans `super`, et `images.sha256` donne la
taille et l'empreinte de chaque fichier. Voir [docs/STATUS.md](docs/STATUS.md).

Couche par couche, ce que le build prépare : affichage HIDL
([docs/AFFICHAGE-HIDL.md](docs/AFFICHAGE-HIDL.md)), caméra
([docs/CAMERA.md](docs/CAMERA.md)), empreinte ([docs/FINGERPRINT.md](docs/FINGERPRINT.md)),
radio ([docs/NETWORK.md](docs/NETWORK.md)).

## Installation

La pré-release est un zip TWRP unique. On le flashe, on formate les données, on
redémarre. Le script sauve `boot` et `dtbo` dans `/sdcard/OriginOS7-backup/`
avant d'écrire. Trois guides, mêmes étapes : [docs/INSTALL.md](docs/INSTALL.md)
en anglais, [docs/INSTALL-FR.md](docs/INSTALL-FR.md) en français,
[docs/INSTALL-ES.md](docs/INSTALL-ES.md) en espagnol.

## Compilation

Tout tourne sur GitHub Actions, sans PC :

1. Onglet **Actions**.
2. Choisis **Build Origin OS 7 for S20**.
3. Clique **Run workflow**.
4. Télécharge l'artefact à la fin du run.

Compilation locale : [docs/BUILD.md](docs/BUILD.md).

## Crédits

- **Android Artisan / ArtisanROM Aether** — vendor, kernel et pack TWRP Exynos 990.
- **LineageOS** — device tree `x1s`, utilisé comme référence de taille.
- **UN1CA / ExtremeROM** — méthode de flash des partitions dynamiques.
- **vivo** — système OriginOS 7, non distribué ici.

## Avertissement

Projet non officiel. Sans lien avec vivo ou Samsung. Le flash annule la garantie
et déclenche Knox. Un mauvais flash peut bloquer le téléphone. Tu flasches à tes
risques. Aucun fichier propriétaire vivo ou Samsung n'est stocké dans ce dépôt.

## Licence

MIT pour les scripts et la documentation de ce dépôt. Voir [LICENSE](LICENSE).
