# `hw/base/` — la base ArtisanROM, réparable depuis TWRP

Ce dossier construit `OriginOS7-base-x1s.zip`. Ce zip remet les quatre fichiers
de la couche matérielle ArtisanROM Aether 4.0.2 dans le téléphone, depuis TWRP,
sans PC et sans Odin : `boot`, `dtbo`, `vendor`, `odm`.

Il n'écrit rien d'autre. Ni `super`, ni la table GPT, ni le bootloader, ni la
recovery, ni `vbmeta`, ni le modem, ni EFS. Il n'efface et ne formate rien.

Ordre complet quand un flash a mal tourné : [docs/BASE.md](../../docs/BASE.md).

Les images viennent de la release du projet, et `tools/audit/audit-zip.sh`
relit leurs empreintes dans le zip. Le script écrit les quatre partitions
listées ci-dessous, et rien d'autre.

## Ce que contient le zip

| Fichier | Partition écrite | Taille | Source |
|---|---|---|---|
| `boot.img` | `/dev/block/by-name/boot` | 67 108 864 | fichier du zip de ROM |
| `dtbo.img` | `/dev/block/by-name/dtbo` | 8 388 608 | fichier du zip de ROM |
| `vendor.img` | `/dev/block/mapper/vendor` (sinon `by-name/vendor`) | 1 072 431 104 | partition logique dans `super.img` |
| `odm.img` | `/dev/block/mapper/odm` (sinon `by-name/odm`) | 540 672 | partition logique dans `super.img` |

`vendor` et `odm` sont dynamiques sur ce téléphone : ils vivent dans `super`.
Le zip écrit donc sur le périphérique `mapper` quand la table `super` est déjà
montée. Sans table `super`, il s'arrête et n'écrit rien : dans ce cas les deux
fichiers reviennent avec le zip de ROM, après la table.

## Contrôles avant la première écriture

1. modèle `SM-G980F` / `SM-G981B` et appareil `x1s`, sinon `E3004` ;
2. les quatre images sont présentes, sinon `E1000` ;
3. chaque image a le SHA256 et la taille de `images.sha256`, sinon `E1000` ;
4. chaque partition cible existe et est au moins aussi grande que son image,
   sinon `E1002` (`check-base.sh`) ;
5. `boot` et `dtbo` sont sauvegardés dans `/sdcard/OriginOS7-backup/`.

Après chaque écriture, la partition est relue et comparée à son SHA256. Un
échec arrête tout avant l'étape suivante.

## Construire

```sh
bash hw/base/build-base-zip.sh
```

Le script lit les images dans `work/base/`. Si elles manquent, il les extrait du
zip de ROM de la release `v0.1.0-pre` avec `extract-base.py` : `boot.img` et
`dtbo.img` sont des fichiers de ce zip, `vendor.img` et `odm.img` sont les
extents liblp des deux partitions logiques de `super.img`. Le zip est lu en
HTTP range : seuls les octets nécessaires sont téléchargés, rien n'est stocké
sauf les quatre images.

Avec des images déjà prêtes, ou un zip de ROM local :

```sh
bash hw/base/build-base-zip.sh --images work/base
bash hw/base/build-base-zip.sh --zip ~/OriginOS7-S20.zip
```

Le résultat va dans `out/OriginOS7-base-x1s.zip`. Deux constructions des mêmes
images donnent le même SHA256.

## Vérifier

```sh
bash tools/audit/audit-zip.sh --deep out/OriginOS7-base-x1s.zip
sh hw/base/selftest.sh out/OriginOS7-base-x1s.zip
```

`audit-zip.sh` reconnaît un zip de base : il exige `boot.img`, `dtbo.img`,
`vendor.img`, `odm.img` et `check-base.sh`, refuse toute écriture hors de
`boot`, `dtbo`, `vendor`, `odm` (et `super`, jamais présent ici), exige le
contrôle de taille avant la première écriture, le contrôle du modèle et une
relecture après chaque écriture.

`selftest.sh` rejoue l'installateur sur un faux `/dev/block` : mauvais modèle,
image manquante, image abîmée, partition absente, puis une installation
réussie.

## Installer

TWRP > `Install` > le zip > glisser pour confirmer. Ensuite la table `super`,
puis la ROM. Détail et ordre : [docs/BASE.md](../../docs/BASE.md).

## Limites

- Le zip ne répare pas la table GPT. Si une partition manque dans la table,
  c'est Odin et le firmware stock du modèle exact.
- Il ne remplace pas le zip de ROM : sans système, le téléphone ne démarre pas
  après lui. Il prépare seulement la couche matérielle.
- Le bootloader, le modem et EFS ne sont jamais touchés : un souci de ce côté
  ne se répare pas ici.
- Les images ne sont pas dans le dépôt (1,14 Go). Elles viennent de la release
  du projet et de l'empreinte de `base-images.sha256`.
