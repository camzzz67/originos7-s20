# Remettre la base ArtisanROM en état, depuis TWRP

Ce document dit ce qui existe vraiment pour la base ArtisanROM du S20, ce qui
manque, et dans quel ordre remettre les choses en état quand un flash a mal
tourné. Le zip concerné est `OriginOS7-base-x1s.zip`, construit par
[`hw/base/`](../hw/base/README.md).

Les fichiers sont vérifiés par empreinte et le zip passe l'audit. Ce document
décrit l'état de la base ArtisanROM, pas un téléphone.

## 1. Constat : ce qui est disponible

Tout ce qui suit a été mesuré, pas supposé. Le zip de ROM de la release
`v0.1.0-pre` a été lu en HTTP range (4 parties, 7 607 841 539 octets) ; chaque
image a été extraite et son SHA256 comparé à l'`images.sha256` du zip lui-même.

### Dans le dépôt

Aucun binaire. `.gitignore` refuse `*.img`, `*.zip` et `*.tar`. Il n'y a ni
`boot.img`, ni `dtbo.img`, ni `vendor.img`, ni `odm.img`.

### Dans les releases GitHub

| Release | Fichier | Taille | Rôle |
|---|---|---|---|
| `v0.1.0-pre` | `OriginOS7-S20.zip.part00` … `part03` + `sha256.txt` | 7 607 841 539 octets au total | le zip de ROM complet |
| `restore-v1.0.0` | `OriginOS7-restore-super-x1s.zip` | 69 065 octets | la table `super` vide |

Aucune image de base n'y est publiée en fichier séparé.

### Dans le zip de ROM (release `v0.1.0-pre`)

| Fichier | Taille | SHA256 | État |
|---|---|---|---|
| `boot.img` | 67 108 864 | `df86ef85803f3baabf005d69143351b1aa046e8086b79748a0165b06f7f7f243` | fichier du zip, extrait et vérifié |
| `dtbo.img` | 8 388 608 | `fe86294dc505eacafa5d5a8d372f7c68853c965ab91a48896e7da2b4f3ac4699` | fichier du zip, extrait et vérifié |
| `vendor.img` | 1 072 431 104 | `1c08aef3b437d3b0356b958285d6960f85aa331015ad7a425d754dea48c321a2` | **pas un fichier** : partition logique dans `super.img` |
| `odm.img` | 540 672 | `3036ebe2d5265e24296e4b05bdcd043ae3372d85490efe3be1755d3263c8fdad` | **pas un fichier** : partition logique dans `super.img` |

`super.img` (9 382 658 048 octets) contient cinq partitions liblp. La table a
été lue dans ses métadonnées. **C'est la table de la release `rom-v1`**, pas
celle qu'écrit le build : `ci/make-super.sh` écrit sa propre table, avec des
tailles prises sur les images et arrondies à 1 Mio, et l'installateur remplace
`super` en une passe. Les tailles ci-dessous restent la référence de la table
d'origine, et `ci/images-fit.sh` les affiche pour information. Voir
[IMAGES.md](IMAGES.md) §8 et `hw/partitions/device-layout.tsv` :

| Partition | Taille | Extent linéaire (octet de départ) |
|---|---|---|
| `system` | 7 258 865 664 | 1 048 576 |
| `system_ext` | 357 175 296 | 7 260 340 224 |
| `product` | 391 098 368 | 7 617 904 640 |
| `vendor` | 1 072 431 104 | 8 009 023 488 |
| `odm` | 540 672 | 9 081 716 736 |

`extract-base.py` lit ces extents et écrit `vendor.img` et `odm.img` sans
stocker `super.img` (9,4 Go) sur le disque. Les deux empreintes obtenues sont
identiques à celles que le zip de ROM annonce dans `images.sha256` : la copie
est la bonne.

### Dans les archives non téléchargées ici

| Fichier | Taille | SHA256 | Où |
|---|---|---|---|
| `ArtisanROM_OFFICIAL_4.0.2_20261017_x1s-sign.zip` | 6 686 271 094 | `2acf62dcc3fcc32dc01186d455015b24c3af9ffb4a085696abbd841447e1d0c4` | pixeldrain `rdFK8ZWq`, source des images |
| `ArtisanROM_SM-G980F_SM-G981B_20260202.tar` | 69 021 696 | `654cfcb2e6ef72cfe2a1f0af6f9728711ccc61a4ec4a630173588a5f5741794d` | pixeldrain `J9kMZ5zY`, pack Odin |

Ces deux fichiers ne sont pas nécessaires ici : les quatre images sont déjà
dans le zip de ROM du projet, et le pack Odin ne contient que `recovery.img` et
`vbmeta.img`.

### Ce qui manque

- Les quatre images ne sont pas stockées comme fichiers dans le dépôt ni dans
  une release : elles sont dans le zip de ROM (`boot`, `dtbo`) et dans sa
  `super.img` (`vendor`, `odm`). C'est ce que le nouveau zip de base publie.
- Rien ne manque pour `boot`, `dtbo`, `vendor` et `odm` : les quatre sont
  obtenus et vérifiés.
- `vbmeta` et la recovery ne sont pas dans la base. Ils viennent du pack Odin,
  qui demande un PC. Une recovery cassée ne se répare donc pas depuis TWRP.
- La table GPT ne se répare pas ici. Si une partition manque dans la table,
  c'est Odin et le firmware stock du modèle exact.

## 2. Le zip de base

| Item | Valeur |
|---|---|
| Fichier | `OriginOS7-base-x1s.zip` |
| Taille | 938 658 219 octets |
| SHA256 | `64328c19d74e9c1869b00ca010b77ead20ae7a51a2004c8824b332b5500383f4` |
| Écrit | `boot`, `dtbo`, `vendor`, `odm` |
| N'écrit jamais | `super`, table GPT, bootloader, recovery, `vbmeta`, modem, EFS |
| Audit | `VERDICT: PASS`, 37 contrôles, 0 avertissement |

Contrôles avant la première écriture : modèle (`SM-G980F` / `SM-G981B`,
appareil `x1s`), présence des quatre images, SHA256 et taille de chaque image,
présence et taille de chaque partition cible, sauvegarde de `boot` et `dtbo`
dans `/sdcard/OriginOS7-backup/`. Après chaque écriture, la partition est relue
et comparée à son SHA256. Un échec arrête tout avant l'étape suivante.

`vendor` et `odm` sont dynamiques : ils vivent dans `super`. Le zip écrit sur
`/dev/block/mapper/vendor` et `/dev/block/mapper/odm` si la table est montée,
sinon sur `/dev/block/by-name/vendor` et `/dev/block/by-name/odm`. Sans aucune
table, il s'arrête avec `E1002` et n'écrit rien.

## 3. L'ordre, quand un flash a mal tourné

Trois étapes, dans cet ordre. Chacune est un zip séparé, flashé dans TWRP.

| Ordre | Zip | Ce qu'il remet en état | Où le prendre |
|---|---|---|---|
| 1 | `OriginOS7-base-x1s.zip` | `boot`, `dtbo`, `vendor`, `odm` | release `base-v1.0.0` |
| 2 | `OriginOS7-restore-super-x1s.zip` | la table `super` : valide et vide | release `restore-v1.0.0` |
| 3 | `OriginOS7-S20.zip` | `super` (la table et les cinq partitions), `boot`, `dtbo` | release `v0.1.0-pre` |

### Pourquoi cet ordre

1. **La base d'abord.** `boot` et `dtbo` sont des partitions physiques : le zip
   les écrit directement. C'est le seul moment où `vendor` et `odm` peuvent
   être écrits séparément, et seulement si la table `super` est encore valide.
   Si elle ne l'est pas, le zip s'arrête sans rien écrire de faux.
2. **La table ensuite.** Le zip de restauration remplace la table `super` par
   une table valide et vide. Il n'écrit que la partition `super`. Après lui, il
   n'y a plus de système : `vendor` et `odm` ne sont plus montés, et c'est
   normal.
3. **La ROM en dernier.** Le zip de ROM écrit `super` en une passe : une table
   complète, avec `system`, `system_ext`, `product`, `vendor` et `odm`. Il remet
   donc `vendor` et `odm` une seconde fois, avec les mêmes valeurs, puis `boot`
   et `dtbo`.

La conséquence à retenir : après l'étape 2, un zip de base ne peut plus écrire
`vendor` et `odm` (pas de table). Si le téléphone n'a qu'un `boot` ou un `dtbo`
abîmé, l'étape 1 suffit et les étapes 2 et 3 ne sont pas nécessaires.

### Quand sauter une étape

| Symptôme | Étapes |
|---|---|
| Boucle après le logo, TWRP fonctionne, la table `super` liste encore les partitions | 1, puis 3 |
| Table `super` abîmée, partitions dynamiques absentes, TWRP fonctionne | 2, puis 3 |
| Écran noir, aucune partition listée par TWRP | Odin et le firmware stock : la table GPT est atteinte |
| Système vivant, seul `boot` à remettre (Magisk, mauvais noyau) | 1 |

## 4. Les commandes

### Vérifier le fichier téléchargé

```sh
sha256sum OriginOS7-base-x1s.zip
```

La valeur doit être
`64328c19d74e9c1869b00ca010b77ead20ae7a51a2004c8824b332b5500383f4`.

### Installer dans TWRP

1. Copier `OriginOS7-base-x1s.zip` sur la carte microSD ou la clé USB.
2. TWRP > `Install` > choisir le zip > glisser pour confirmer.
3. Lire l'écran : `done: boot, dtbo, vendor and odm are the ArtisanROM 4.0.2 files.`
4. Enchaîner avec l'étape 2 ou 3 si nécessaire. Ne pas redémarrer sur le
   système après l'étape 1 seule : le système n'est pas remis en état par ce
   zip.

### Depuis un PC, avec `adb` et TWRP

```sh
adb push OriginOS7-base-x1s.zip /sdcard/
adb shell twrp install /sdcard/OriginOS7-base-x1s.zip
```

### Reconstruire et vérifier le zip

```sh
bash hw/base/build-base-zip.sh
bash tools/audit/audit-zip.sh --deep out/OriginOS7-base-x1s.zip
sh hw/base/selftest.sh out/OriginOS7-base-x1s.zip
```

`build-base-zip.sh` lit les images dans `work/base/` ; si elles manquent, il
les extrait du zip de ROM de la release `v0.1.0-pre` avec `extract-base.py`.
L'audit doit afficher `VERDICT: PASS`. Le selftest rejoue l'installateur sur un
faux `/dev/block` : mauvais modèle, image manquante, image abîmée, partition
absente, puis une installation complète.

## 5. Ce que ce dispositif ne fait pas

- Il ne répare pas la table GPT, et il ne remplace pas Odin quand une partition
  physique a disparu de la table.
- Il n'écrit jamais le bootloader, le modem, EFS ou `vbmeta`. Un téléphone qui
  ne passe plus le download mode ne se répare pas ici.
- Il ne remet pas la recovery : le pack Odin la contient, et il demande un PC.
- Il ne dit rien de ce que fera le téléphone après un flash.
