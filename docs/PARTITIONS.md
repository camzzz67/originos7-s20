# Tailles de partitions de `x1s`

Ce document sépare trois choses : ce qui est mesuré sur l'appareil, ce qui vient
d'une source publique, et ce qui reste inconnu. Les valeurs sont dans
[`hw/partitions/device-layout.tsv`](../hw/partitions/device-layout.tsv).

Appareil concerné : SM-G981B, `x1s`, bootloader `G981BXXSNHYB1` (Android 13),
CSC `BOG`, `RP SWREV: B:23 K:23 S:23`.

## 1. Mesuré sur l'appareil

| Partition | Octets | MiB | Comment |
|---|---|---|---|
| `boot` | 61 865 984 | 59 | `blockdev --getsize64 /dev/block/by-name/boot` |
| `super` | 9 437 184 000 | 9 000 | `blockdev --getsize64 /dev/block/by-name/super` |

Le chiffre de `boot` est confirmé par le symptôme du flash : un `dd` d'une image
de 67 108 864 octets s'arrête à `59+0 records out` avec `No space left on
device`. 59 MiB = 61 865 984 octets.

## 2. Ce qui vient d'une source

| Valeur | Source |
|---|---|
| `boot` = 61 865 984 | LineageOS, `android_device_samsung_universal9830-common`, `BOARD_BOOTIMAGE_PARTITION_SIZE` |
| `recovery` = 69 009 408 | même fichier, `BOARD_RECOVERYIMAGE_PARTITION_SIZE` |
| `dtbo` = 8 388 608 | même fichier, `BOARD_DTBOIMG_PARTITION_SIZE` |
| `super` = 9 437 184 000 | même fichier, `BOARD_SUPER_PARTITION_SIZE` |
| groupe logique = 9 432 989 696 | même fichier, `BOARD_SAMSUNG_DYNAMIC_PARTITIONS_SIZE` |
| `super` = 9 437 184 000, groupe = 9 432 989 696 | ExtremeROM, `target/x1s/config.sh` (Android 13) : `TARGET_SUPER_PARTITION_SIZE`, `TARGET_SUPER_GROUP_SIZE` |
| métadonnées liblp : 4 Kio réservés, 2 géométries de 4 Kio, 2 slots de 65 536 octets, copie de sauvegarde de chaque métadonnée | AOSP, `system/core/fs_mgr/liblp/metadata_format.h` et `builder.cpp` |

Liens :

- <https://raw.githubusercontent.com/LineageOS/android_device_samsung_universal9830-common/refs/heads/lineage-24.0/BoardConfigCommon.mk>
- <https://raw.githubusercontent.com/ExtremeXT/ExtremeROM/2056320784b7d1d88f9e7025f86f7bbd39945d6b/target/x1s/config.sh>
- <https://android.googlesource.com/platform/system/core/+/refs/heads/main/fs_mgr/liblp/include/liblp/metadata_format.h>

Aucun des deux projets ne publie un dump brut du PIT du SM-G981B. Les tailles
sont données comme venant du PIT d'usine et des block devices de l'appareil.

## 3. CSC et révision SW

**Les tailles ne changent ni avec le CSC ni avec la révision SW.**

- Un seul PIT couvre le SM-G981B européen (`SM-G981B PICASSO3_EUR_OPEN.pit`) ;
  aucun PIT par CSC (BOG, EUX, BTU, DBT, AUT) n'est publié pour ce modèle.
- Les mêmes deux valeurs servent pour un firmware Android 13 `AUT` (ExtremeROM)
  et pour des appareils en `G98xBXXSNHYB1`, révision 22.
- Sur cet appareil, CSC `BOG`, révision 23, `boot` mesuré = 61 865 984, la même
  valeur que la constante LineageOS.

Ce qui n'est pas prouvé : je n'ai trouvé aucune comparaison octet par octet de
deux PIT (BOG contre EUX, ou révision 22 contre 23). L'absence de différence est
donc appuyée sur trois faits concordants, pas sur un diff de PIT.

Conséquence : un `boot.img` de 67 108 864 octets ne rentre pas parce que le
build l'a fait à 64 MiB (c'est le `boot.img` du pack ArtisanROM, recopié tel
quel), pas parce que le build a été fait pour un autre firmware. C'est la
recette qu'il faut corriger : produire un `boot` de 61 865 984 octets au plus.
`kernel/build-kernel.sh` et `ci/build12.sh` refusent déjà au-delà.

## 4. Les 4 MiB de `super`

    super      9 437 184 000 octets   (9 000 MiB)   la partition
    groupe     9 432 989 696 octets   (8 996 MiB)   le maximum du groupe logique
    écart          4 194 304 octets   (4 MiB)

`lpmake --device super:` veut la taille de la partition. Le dépôt a longtemps
donné 9 432 989 696 à cet endroit : c'est le maximum du groupe
(`group_basic`), pas la partition. Avec cette valeur, la géométrie liblp de
l'image déclare un appareil de 8 996 MiB ; le téléphone en a 9 000, et le
contrôle `Block device super size mismatch` de liblp échoue.

Où passent les 4 MiB :

| Élément | Octets |
|---|---|
| zone de métadonnées, du début au premier extent (mesuré dans `super.img` : le premier extent commence à 1 048 576) | 1 048 576 |
| reste des 4 MiB, non utilisé | 3 145 728 |
| total | 4 194 304 |

La zone réellement écrite par liblp dans la première MiB est plus petite :
4 096 octets réservés + 2 géométries de 4 096 + 2 slots de 65 536 avec leur
copie = 274 432 octets. Le premier extent est aligné à 1 MiB, donc 1 MiB est
occupée. Les 3 MiB restantes sont une marge Samsung, pas des métadonnées.

Table de l'image livrée (release `rom-v1`, lue dans les métadonnées liblp, voir
[IMAGES.md](IMAGES.md) §8) :

| Partition logique | Octets |
|---|---|
| `system` | 7 258 865 664 |
| `system_ext` | 357 175 296 |
| `product` | 391 098 368 |
| `vendor` | 1 072 431 104 |
| `odm` | 540 672 |
| somme | 9 080 111 104 |

L'image `super.img` livrée fait 9 382 658 048 octets : partition 9 437 184 000
moins la marge de 52 MiB que garde le build. Le dernier extent finit à
9 082 257 408 ; après lui, 300 400 640 octets de l'image sont vides. Cette marge
ne touche pas les métadonnées : elles continuent de déclarer 9 437 184 000.

## 5. Ce qui reste inconnu

- Aucun dump brut du PIT du SM-G981B : les tailles viennent de l'appareil et de
  deux projets publics, pas de la table d'usine elle-même.
- Aucun `lpdump` public d'un `x1s` : les métadonnées d'usine ne sont pas
  vérifiées ; la table ci-dessus est celle de la ROM livrée (`rom-v1`).
- Aucun diff de PIT entre CSC, ni entre révision 22 et 23.
- Les tailles de `metadata`, `userdata`, `persist` ne sont pas mesurées ici.
