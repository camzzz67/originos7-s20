# `hw/vendor/` — remplacer le `vendor` par une image Android 17

Ce dossier construit `OriginOS7-vendor-x1s.zip`. Ce zip écrit la partition
`vendor` — et `odm` quand on lui donne une image `odm` vérifiée — pour remplacer
la couche matérielle Android 11 du port par une couche Android 17.

Pourquoi c'est nécessaire, avec les valeurs brutes :
[docs/VENDOR.md](../../docs/VENDOR.md).

L'image est mesurée et vérifiée : taille, empreinte, manifeste VINTF et
politique SELinux précompilée sont relus depuis le fichier.

## Ce que contient le zip

| Fichier | Partition écrite | Taille | Source |
|---|---|---|---|
| `vendor.img` | `/dev/block/mapper/vendor` (sinon `by-name/vendor`) | 253 452 288 | LineageOS 24.0 `x1s`, build 20261211 |
| `odm.img` | `/dev/block/mapper/odm` (sinon `by-name/odm`) | facultatif | aucune source Android 17 vérifiée |

Valeurs de l'image `vendor` : `ro.vendor.build.version.sdk=37`,
`ro.vendor.build.id=CP2A.260605.016`, manifeste VINTF
`version="9.0" target-level="7"`, pas de VNDK.

L'`odm` n'est pas remplacé par défaut. Le `vendor` LineageOS n'utilise pas de
partition `odm` (le contenu est un répertoire `vendor/odm` de 28 Ko), et l'`odm`
actuel ne porte qu'une politique SELinux Android 11. Voir
[docs/VENDOR.md §5](../../docs/VENDOR.md).

## Contrôles avant la première écriture

1. modèle `SM-G980F` / `SM-G981B` et appareil `x1s`, sinon `E3004` ;
2. `vendor.img` présent et SHA256 + taille conformes à `images.sha256`,
   sinon `E1000` ;
3. `images.sha256` conforme à `vendor-images.sha256`, sinon `E1000` ;
4. la partition cible existe et est au moins aussi grande que l'image,
   sinon `E1002` (`check-vendor.sh`) ;
5. `vendor` courant sauvegardé dans `/sdcard/OriginOS7-backup/` quand la place
   le permet.

Après l'écriture, la partition est relue et comparée à son SHA256, puis `odm`
est écrit de la même façon s'il est présent.

## Construire

```sh
bash hw/vendor/fetch-vendor.sh          # ~1,2 Go, vérifie le zip et vendor.img
bash hw/vendor/build-vendor-zip.sh      # lit work/vendor/, écrit out/
```

`fetch-vendor.sh` télécharge le zip officiel LineageOS 24.0 `x1s` du
2026-12-11, vérifie son SHA256, extrait `vendor.new.dat.br`, le décompresse
(brotli), l'étend avec `sdat2img`, puis vérifie le SHA256 de `vendor.img`.

`build-vendor-zip.sh` refuse une image qui ne correspond pas à
`vendor-images.sha256`, et refuse un `odm.img` sans ligne dans ce manifeste.
Deux constructions des mêmes images donnent le même SHA256.

## Vérifier

```sh
bash tools/audit/audit-zip.sh --deep out/OriginOS7-vendor-x1s.zip
sh hw/vendor/selftest.sh out/OriginOS7-vendor-x1s.zip
```

Le selftest rejoue l'installateur sur un faux `/dev/block` : mauvais modèle,
image absente, image abîmée, partition trop petite, puis une installation
complète avec sauvegarde du `vendor` courant.

L'audit lit ce zip comme un **vendor package** : `vendor.img`, `check-vendor.sh`,
`images.sha256`, `FLASH-INFO.txt` et les deux fichiers `META-INF` sont exigés ;
`boot.img`, `dtbo.img`, `super.img`, `check-base.sh` et `check-super.sh` sont
refusés ; seules les écritures vers `vendor` et `odm` sont autorisées, avec
contrôle du résultat, contrôle de taille avant la première écriture et
relecture après.

## Installer et revenir en arrière

TWRP > `Install` > le zip. Le téléphone doit déjà avoir la table `super` de la
ROM (sinon `E1002`, rien n'est écrit).

Retour : flasher `OriginOS7-base-x1s.zip` de la release `base-v1.0.0`, qui
remet le `vendor` et l'`odm` ArtisanROM.

## Limites

- Le zip ne répare pas la table `super` ni la table GPT.
- Il ne remplace ni le noyau (`boot`), ni `dtbo`, ni `vbmeta`.
- Il ne remplace pas la politique SELinux du système : c'est un sujet séparé.
- Rien n'est prouvé tant qu'un S20 n'a pas démarré avec cette image.
