# Remettre la table `super` d'origine

Ce document décrit le zip de restauration `OriginOS7-restore-super-x1s.zip` :
ce qu'il écrit, ce qu'il ne répare pas, et comment le construire et le vérifier.

## Ce qui existait avant

La mécanique de table de partitions de l'ancien zip de ROM était une liste
d'opérations (`dynamic_partitions_op_list`) puis `map_partition()` pour écrire
chaque partition. `ci/build12.sh` l'a supprimée : un échec au milieu laissait la
table à moitié écrite et le téléphone en boucle. Le zip de ROM écrit maintenant
`super.img` en une seule fois, métadonnées comprises.

Le zip décrit ici reprend cette leçon : une seule écriture, sur une seule
partition, avec une image dont la table est valide.

## Ce que le zip écrit

| Partition | Contenu |
|---|---|
| `super` | la table de l'appareil : cinq partitions aux tailles stock, aucune donnée |

| Partition de la table | Octets |
|---|---|
| `system` | 7 258 865 664 |
| `system_ext` | 357 175 296 |
| `product` | 391 098 368 |
| `vendor` | 1 072 431 104 |
| `odm` | 540 672 |
| total | 9 080 111 104 (appareil : 9 432 989 696) |

Chaque partition est un seul extent `zero` : elle lit des zéros, et aucun octet
de la ROM précédente n'est lisible à travers cette table. Les partitions sont
inscriptibles, donc un installateur qui écrit chaque image dans sa partition peut
s'en servir ensuite.

Ces cinq tailles sont celles de la table `rom-v1`, écrite dans
`hw/partitions/device-layout.tsv`. **Ce n'est pas la table d'usine prouvée** :
aucune image d'usine n'est dans ce dépôt. La seule table certaine est celle du
téléphone, lue par `lpdump --slot 0 /dev/block/by-name/super` avant le flash.

Rien d'autre n'est écrit. Le zip ne contient ni `boot`, ni `dtbo`, ni `vbmeta`,
ni `recovery`.

Pourquoi pas `boot` et `dtbo` : la table ne contient aucun fichier, donc le
téléphone ne peut pas démarrer Android avec ce zip, même avec un bon `boot`.
C'est le zip de ROM qui écrit `super`, puis `boot`, puis `dtbo`. Les images
ArtisanROM ne sont pas dans ce dépôt, et [CREDITS.md](../CREDITS.md) dit
qu'elles ne sont pas redistribuées ici : le zip ne les embarque pas.

## Ce qu'il ne répare pas

- La table GPT du téléphone. Si `boot`, `dtbo`, `vbmeta` ou `super` manque, il
  faut Odin et le firmware stock du SM-G980F.
- Le bootloader, le modem, l'EFS, la recovery : ils ne sont jamais touchés.
- Le système : la table n'a aucune donnée. Il faut flasher une ROM.
- Un `boot`, un `dtbo` ou un `vendor` déjà écrasé : ce zip ne le remet pas dans
  son état d'origine. Les octets au-delà des 64 premiers Mio de `super` restent
  où ils sont ; la table ne pointe sur aucun d'eux.

## Le zip publié

| | |
|---|---|
| Lien | https://gofile.io/d/kGb6kGYi |
| Taille | 69 622 octets |
| sha256 | `7ea78178791d2817442d6e79d2ec9746275451086cb420b4e860a12f1ea4d03d` |
| md5 rendu par GoFile | `96c15872f24461fba496eb9ef6a4b465` |

## Construire

```
bash tools/restore/build-restore-zip.sh
```

Le zip va dans `out/OriginOS7-restore-super-x1s.zip`. Les horodatages des
fichiers sont fixés avant le `zip -X -9`, donc deux constructions des mêmes
fichiers donnent le même fichier.

L'image `super` est écrite par `tools/restore/make-stock-super.py`, champ par
champ, depuis `metadata_format.h` de liblp : géométrie, deux slots, groupes
`default` et `main`, block device `super`, cinq partitions, une extent `zero`
chacune. Le script de construction relit ensuite l'image avec
`tools/super/lp-read.py` et compare les cinq tailles ; il s'arrête si une taille
diffère.

## Vérifier

```
bash tools/audit/audit-zip.sh --deep out/OriginOS7-restore-super-x1s.zip
bash tools/preflight/preflight.py out/OriginOS7-restore-super-x1s.zip
bash tools/release/verify-zip.sh out/OriginOS7-restore-super-x1s.zip \
  --announced-size 69622 --announced-sha256 7ea78178…
sh tools/restore/selftest.sh
```

`audit-zip.sh` reconnaît deux sortes de zip : edify (le zip de ROM) et shell
(`update-binary` en `/sbin/sh`, comme `hw/magisk/zip`). Les règles sont les
mêmes : seules `super`, `boot` et `dtbo` peuvent être écrites, chaque écriture
doit contrôler son résultat, le contrôle de taille passe avant la première
écriture, le modèle est vérifié, et une relecture suit l'écriture.

`preflight.py` lit la table : il accepte les extents `zero` (`Z06`), ne compare
pas la fin d'une telle partition à la taille de l'image (`Z07`), et ne demande
`boot.img` et `dtbo.img` que si l'installateur les écrit (`Z02`, `Z11`).

`selftest.sh` construit le zip, puis exécute son installateur sur un faux
`/dev/block` : mauvais modèle, `super.img` absent, `super.img` abîmé, puis une
installation réussie avec `boot` et `dtbo` intacts.

## Installer

Dans TWRP : `Install`, choisir le zip, glisser pour confirmer. L'installateur :

1. vérifie le modèle (`SM-G980F` / `SM-G981B`, device `x1s`) ;
2. vérifie que `super.img` est présent et que son SHA256 est celui annoncé ;
3. lit la taille réelle de `super` et s'arrête si elle est trop petite ;
4. sauvegarde `boot` et `dtbo` dans `/sdcard/OriginOS7-backup/` ;
5. écrit `super.img` sur `/dev/block/by-name/super` ;
6. relit la partition et compare le SHA256.

Un échec à une étape arrête tout : rien après n'est écrit.

Depuis l'ordinateur, avec `recover-pc` :

```
cd tools/pc-test
sh recover-pc.sh --restore-zip ~/OriginOS7-restore-super-x1s.zip --sha256 <hex>
```

Puis flasher le zip de ROM.

## Après

La table est de nouveau celle de l'appareil, sans système : le téléphone reste
dans TWRP. Flasher `OriginOS7-S20.zip`, puis `Reboot > System`.
