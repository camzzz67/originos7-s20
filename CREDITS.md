# Crédits

## Projet

**camzzz** (Matt) : port, scripts de construction, documentation.
TikTok : [@flobrg59](https://www.tiktok.com/@flobrg59).

## Base système

**vivo OriginOS 7**, Android 17, pris sur le vivo X500 (`PD2609`), build
`17.0.14.9.W10.V000L1`. Ce sont les partitions `system`, `product` et
`system_ext`. Le fichier n'est pas redistribué ici ; l'origine et la taille sont
dans [`docs/SOURCES.md`](docs/SOURCES.md).

## Couche matérielle

**Samsung**, pour le vendor et l'odm d'usine du Galaxy S20 `x1s`, Android 11,
build `G981BXXSNHYB1`. Ces images sont fournies par le pack **ArtisanROM Aether
4.0.2** (`x1s`), qui apporte aussi `boot`, `dtbo` et la base TWRP :
<https://github.com/ArtisanROM/ArtisanROM>. Les images Samsung et ArtisanROM ne
sont pas redistribuées dans ce dépôt ; voir [`docs/VENDOR.md`](docs/VENDOR.md).

## Noyau

**ArtisanKRNL**, Linux 4.19.325 non-GKI, `-ArtisanKRNL-v5.0.0`, dépôt
<https://github.com/Android-Artisan/android_kernel_samsung_exynos990>, branche
`bpf111`. Compilation, tables de fréquence et retour arrière :
[`docs/KERNEL.md`](docs/KERNEL.md).

## Port de référence

**redminote11tech**, port d'OriginOS 7 pour le S20+ (`y2s`), publié le
2026-12-07 sous le nom
`OriginOS7_A17_y2s_S20Plus_Exynos990_by_redminote11tech.zip`. Il sert de
référence pour le `fstab`, les propriétés du vendor et les valeurs du VNDK. Les
fichiers texte extraits sont dans `hw/ref/`, la mesure complète dans
[`docs/REFERENCE-PORT-S20PLUS.md`](docs/REFERENCE-PORT-S20PLUS.md).

## Outils

- **erofs-utils** : `mkfs.erofs` et `fsck.erofs` pour construire et relire les
  images EROFS.
- **lz4** : compression `-zlz4hc` des images EROFS.
- **mkbootimg** : assemblage de `boot.img` (en-tête v2, pages de 2048 octets).
- **mkdtimg** : assemblage de `dtb.img` et `dtbo.img`.
- **payload-dumper-go** : extraction des partitions de l'OTA vivo.
- **lpmake** et **lpunpack** (builds statiques de `Rprop/aosp15_partition_tools`) :
  construction et relecture de `super.img`.
- **sdat2img** (`xpirt/sdat2img`) et **brotli** : conversion du vendor et de
  l'odm de données sparse en images brutes.
- **Magisk** : patch de `boot.img` pour le root.
- **TWRP** : recovery utilisé par l'installateur.

Versions, usage et paquets : [`docs/SOURCES.md`](docs/SOURCES.md),
[`docs/BUILD.md`](docs/BUILD.md) et [`docs/KERNEL.md`](docs/KERNEL.md).

## Méthode

La méthode de flash des partitions dynamiques vient des projets **UN1CA** et
**ExtremeROM**. La disposition des partitions et les tailles de référence
viennent de l'arbre de périphérique **LineageOS** pour `x1s`.

## Licences

Les scripts et la documentation de ce dépôt sont sous GPL-3.0 ou version
ultérieure, voir [`LICENSE`](LICENSE). Le noyau ArtisanKRNL garde sa propre
licence, GPL-2.0. Les fichiers vivo, Samsung et Google restent la propriété de
leurs ayants droit et ne sont pas redistribués. Les fichiers tiers du module
look gardent leur licence : Lawnchair (Apache-2.0), police Inter (SIL OFL 1.1).
