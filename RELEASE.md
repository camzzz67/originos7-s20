# Release : Origin OS 7 pour Samsung Galaxy S20 (x1s)

## 1. Téléchargements

| Fichier | Lien |
|---|---|
| `OriginOS7-S20.zip` (zip TWRP) | https://gofile.io/d/peMeclXz |
| `odin-pack.tar` (pack Odin) | https://gofile.io/d/pmuBYIHq |
| `odin-pack.tar.lz4` (pack Odin compressé) | https://gofile.io/d/Y4noJEtc |
| `OriginOS7-restore-super-x1s.zip` (table rom-v1 : cinq partitions aux tailles stock) | https://gofile.io/d/kGb6kGYi |

Pixeldrain : **refusé**. L'envoi anonyme demande une clé API
(`{"success":false,"value":"authentication_required"}`), et il n'y a pas de clé
ici. Aucun lien pixeldrain.

## 2. Tailles et empreintes

| Fichier | octets | sha256 | md5 rendu par GoFile |
|---|---|---|---|
| `OriginOS7-S20.zip` | 9 458 175 412 | `a524c4bec7e841b0784259f9a51b924a72b2c94db5af4294903e27e12f28350b` | `c52a60486b822ece9f7a70ca2ac8b86d` |
| `odin-pack.tar` | 9 458 165 760 | `834e3bd09cd2c11ef21104477355f86aa660c543f4b6cc4727c2d257bca66bae` | `8cbebf972829b0f599805d939ba751ae` |
| `odin-pack.tar.lz4` | 7 151 185 534 | `8d1d843f07f28acd4af64723e687a6eb42bb9c7fdd95e88a9225efed738f2385` | `ea833ca42caf5fae4a5b9c6962cd18c9` |
| `OriginOS7-restore-super-x1s.zip` | 69 622 | `7ea78178791d2817442d6e79d2ec9746275451086cb420b4e860a12f1ea4d03d` | `96c15872f24461fba496eb9ef6a4b465` |

GoFile renvoie, pour chaque envoi, la taille reçue et son md5. Les deux md5
ci-dessus sont **identiques** au md5 des fichiers locaux, et les deux tailles
sont exactes : les octets reçus sont les octets envoyés. Le sha256 est calculé
sur le fichier local. Il n'a pas pu être recalculé après re-téléchargement :
l'API de GoFile demande un compte premium pour lister puis télécharger un envoi
anonyme, et la page de téléchargement rend une page HTML, pas le fichier.

## 3. Le pack Odin

    tar -cf odin-pack.tar super.img boot.img dtbo.img

`tar -tf odin-pack.tar` liste les trois fichiers, dans cet ordre. Le pack se
relit donc.

Variante compressée : `odin-pack.tar.lz4`. Le binaire `lz4` n'est pas sur la
machine, et `pip install --user lz4` est refusé (PEP 668, environnement géré par
le système). Le module a donc été installé dans un venv, sans apt :

    python3 -m venv /tmp/lz4venv && /tmp/lz4venv/bin/pip install lz4

`work/lz4-pack.py` écrit la trame LZ4 (blocs liés de 4 Mio, somme de contrôle du
contenu) puis la relit aussitôt : les 9 458 165 760 octets du tar se relisent, et
le sha256 est identique, `834e3bd0…`. `tar -tf` sur le flux décompressé liste
`super.img`, `boot.img`, `dtbo.img`, code 0. La trame est celle du format LZ4
standard, pas la trame « legacy » du binaire `lz4 -l`.

## 4. Provenance de chaque image

| Image | octets dans le zip | sha256 | D'où elle vient |
|---|---|---|---|
| `super.img` | 9 382 658 048 | `35b917fd634f1eedb69766c5ead3dd5d16519d3a8fe2dc007e86251620275339` | `ci/make-super.sh`, cinq partitions, 52 Mio libres |
| `boot.img` | 67 108 864 | `df86ef85803f3baabf005d69143351b1aa046e8086b79748a0165b06f7f7f243` | pack Odin maison (`pomf2.lain.la/f/dkj7slic.md5`) |
| `dtbo.img` | 8 388 608 | `fe86294dc505eacafa5d5a8d372f7c68853c965ab91a48896e7da2b4f3ac4699` | même pack, empreinte de `docs/IMAGES.md` § 6 |

Dans la table de `super.img` :

| Partition | octets (image) | sha256 | D'où elle vient |
|---|---|---|---|
| `system` | 5 524 684 800 | `210b71848deed4cf27600fa3ff32e8b14d3aacb4fd90d5241d3cdf70f10bf85a` | arbre de l'OTA vivo, coupé de 5 857 681 343 octets (`docs/DEBLOAT.md`), `mkfs.erofs -zlz4hc,12 -E legacy-compress` |
| `system_ext` | 350 973 952 | `042c6b9efdf589cd41985dcf408c6cd812722481391d6cb5990555612671aeb1` | reconstruite de son arbre : l'image stock est en EROFS 5.4, que le noyau 4.19 ne monte pas |
| `product` | 391 634 944 | `8c12e29e90ce17f838d3d9f0f565edb2633350d402bdf0f1827c958bb26f015e` | arbre de l'OTA vivo, `mkfs.erofs -zlz4hc,12` |
| `vendor` | 1 072 431 104 | `1c08aef3b437d3b0356b958285d6960f85aa331015ad7a425d754dea48c321a2` | image d'usine, inchangée |
| `odm` | 540 672 | `3036ebe2d5265e24296e4b05bdcd043ae3372d85490efe3be1755d3263c8fdad` | image d'usine, inchangée |

L'installateur vient du dépôt : `assets/update-binary` (script `/sbin/sh`),
`assets/install-logical.sh`, `assets/check-super.sh`. Aucun fichier
d'ArtisanROM n'est nécessaire.

## 5. Contrôles passés sur ce zip exact

| Contrôle | Verdict |
|---|---|
| `tools/audit/audit-zip.sh` | **PASS**, 27 contrôles, 1 avertissement |
| `tools/preflight/preflight.py` | **PASS**, 14 PASS, 0 FAIL, 9 WARN |
| `tools/release/verify-zip.sh --announced-size 9458175412 --announced-sha256 a524c4be…` | **PASS** |

Les 9 WARN du préflight disent `non prouvé` : les fichiers `originos-fod.rc`,
`originos-display.rc`, `GCam` et `apns-conf.xml` ne sont pas dans `product`, et
deux DEX ne sont pas comparés sans arbre extrait. Ce sont des fichiers absents,
pas des contrôles désactivés.

## 6. État réel

**Établi** : un zip complet et cohérent, aux bonnes tailles, table `super`
relue, empreintes concordantes, pack Odin relu.

**Pas établi** : le démarrage, la batterie et les données mobiles. Aucun de ces
trois points n'a été mesuré, et ce document ne les affirme pas.

Pour restaurer le téléphone sans PC, voir `RECOVERY.md` (français, anglais,
espagnol) : il donne les commandes TWRP, les sorties attendues et les codes
d'erreur de l'installateur.

## 7. Le zip de restauration `super`

`OriginOS7-restore-super-x1s.zip` écrit une seule partition : `super`, sur
67 108 864 octets. Il y met la table de l'appareil, cinq partitions aux tailles
stock, chacune en un extent `zero` : les partitions lisent des zéros, et aucun
octet de la ROM précédente n'est lisible à travers cette table.

| partition | octets de la table |
|---|---|
| `system` | 7 258 865 664 |
| `system_ext` | 357 175 296 |
| `product` | 391 098 368 |
| `vendor` | 1 072 431 104 |
| `odm` | 540 672 |
| total | 9 080 111 104 (appareil : 9 437 184 000) |

Ces cinq tailles sont celles de la table rom-v1, écrite dans
`hw/partitions/device-layout.tsv`, et relues dans le zip construit par
`tools/super/lp-read.py` : la sortie du lecteur est reprise ci-dessus sans
retouche. Elles ne sont pas prouvées comme la table d'usine Samsung : aucune
image d'usine n'est dans ce dépôt, et ce document ne l'affirme pas.

Ce que le zip ne fait pas : il ne restaure aucun fichier, il n'écrit ni `boot`,
ni `dtbo`, ni `vbmeta`, ni `recovery`, ni bootloader, ni modem, ni EFS, et il ne
remet pas dans un état garanti un téléphone dont une partition a déjà été
écrasée : les octets au-delà des 64 premiers Mio de `super` restent où ils sont,
et un `boot`, un `dtbo` ou un `vendor` déjà écrit n'est pas réparé. Un appareil
avec cette table n'a pas de système et ne démarre pas Android avant
l'installation du zip ROM.

Construction : `bash tools/restore/build-restore-zip.sh` (Python 3 et `zip`,
`lpmake` non requis), puis les trois contrôles :

| Contrôle | Verdict |
|---|---|
| `tools/audit/audit-zip.sh` | **PASS**, 22 contrôles, 1 avertissement (`check-super.sh` ne vérifie que `super`) |
| `tools/preflight/preflight.py` | **PASS**, 10 PASS, 0 FAIL, 11 WARN |
| `tools/release/verify-zip.sh --announced-size 69622 --announced-sha256 7ea78178…` | **PASS** |

Les 11 WARN du préflight sont des `non prouvé` de contenu : ce zip ne porte
aucune image de partition à comparer à l'usine (C13, C04, C06 à C12), et deux
contrôles demandent un arbre extrait (C14, C15). Aucun contrôle n'a été
désactivé : `preflight` lit maintenant les extents `zero` et exige `boot.img` et
`dtbo.img` seulement quand l'installateur les écrit.

## 8. Mettre à jour le zip sans le reconstruire

Une correction d'installateur ne demande pas de refaire `super.img` ni les
9,4 Gio du zip. Elle remplace une entrée de l'archive ; le reste du zip ne
change pas.

```sh
# 1. l'état avant : empreinte du zip, entrée visée
sha256sum OriginOS7-S20.zip
unzip -l OriginOS7-S20.zip | grep -E 'install-logical|super.img'

# 2. remplacer l'entrée install-logical.sh, à la racine du zip
zip -j OriginOS7-S20.zip assets/install-logical.sh

# 3. les preuves
unzip -p OriginOS7-S20.zip install-logical.sh | sha256sum
sha256sum assets/install-logical.sh
unzip -l OriginOS7-S20.zip | tail -20
sha256sum OriginOS7-S20.zip
```

`zip -j` écrit le fichier sous son nom seul, à la racine : l'entrée reste
`install-logical.sh`, celle que `META-INF/com/google/android/update-binary`
extrait du zip. Les deux empreintes de l'étape 3 doivent être égales : c'est la
preuve que l'entrée relue est bien le fichier du dépôt. L'archive réécrit son
répertoire central et son CRC, donc l'empreinte du zip change ; celle de
`super.img` ne change pas, et `boot.img` n'est pas touché. `zip` écrit un
fichier temporaire à côté de l'archive : garde 10 Gio libres pour un zip de
9,4 Gio.

Après la mise à jour, les trois contrôles :

```sh
sh tools/release/verify-zip.sh OriginOS7-S20.zip
python3 tools/preflight/preflight.py OriginOS7-S20.zip
sh tools/docs/check-sizes.sh OriginOS7-S20.zip
```

Le troisième relit `FLASH-INFO.txt` et `check-super.sh` dans le zip : il échoue
quand les deux tailles ne sont pas celles-ci : 9 437 184 000 octets pour la
partition `super`, 9 382 658 048 octets pour l'image `super.img`. `FLASH-INFO.txt`
est écrit par `ci/build12.sh` : si le chiffre de la partition change, cette entrée
doit être remplacée aussi (`zip -j OriginOS7-S20.zip FLASH-INFO.txt`, avec la
sortie du build), sinon reconstruis le zip. Un zip plus ancien garde ses entrées et ne
voit pas les corrections du dépôt.
