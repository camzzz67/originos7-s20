# D'où vient chaque image, et ce qu'elle pèse vraiment

Une image par image : le fichier d'entrée, la ligne du script qui la produit,
sa taille réelle telle que produite, et deux ou trois fichiers lus dedans pour
prouver qu'elle n'est pas vide.

Les tailles « produites » et les empreintes viennent d'un vrai run de build, le
**2026-12-13 à 18:33 UTC**, lu dans `reports/last-run.md` aux sections 17, 18,
21, 22 et 23. Ce ne sont pas des estimations, et ce n'est pas le contenu d'un
arbre factice.

## 1. `system.img`

| | |
|---|---|
| Entrée | `work/vivo/root/system` (ou `.../system/system`), l'arbre extrait de `work/dl/vivo/system.img` par `ci/build2.sh` |
| Ligne | `ci/build9.sh:64` : `sudo mkfs.erofs -zlz4hc -E legacy-compress --mount-point=/system --file-contexts="$FC" "$O/system.img" "$S"` |
| Produite | **7 313 661 952 octets** (6,81 GiB), sha256 `adde103904d747bce4e2a4d5749bf118df242e75b2c70f56f1491f1a3bcb43b4` |
| Partition | 7 258 865 664 octets |
| Marqueurs | `etc/build.prop`, `framework/framework.jar`, `bin/app_process64` (`u:object_r:zygote_exec:s0`), `priv-app/Settings/Settings.apk` ; `system scan: 120 files, 120 labeled, 0 without label` |

## 2. `system_ext.img`

| | |
|---|---|
| Entrée | `work/dl/vivo/system_ext.img`, la partition de l'OTA vivo téléchargée par `ci/build2.sh:35` (`payload-dumper-go -p system,product,system_ext`) |
| Ligne | `ci/build12.sh:36` : `cp "$SE" "$O/system_ext.img"` — l'image de l'OTA est **recopiée telle quelle**, pas reconstruite |
| Produite | **357 175 296 octets** (340,6 MiB), sha256 `5b60383b102257b080bb2acabd0ca552ac8b0452489351912fa512950337f902` |
| Partition | 357 175 296 octets (identique : c'est la même image) |
| Marqueurs | `etc/build.prop` (`u:object_r:system_file:s0`), `etc/selinux/system_ext_file_contexts` (`file_contexts_file`), `apex/com.android.compos.apex`, `apex/com.android.vndk.v31.apex`, `app/ATMWifiMeta/ATMWifiMeta.apk` ; `system_ext scan: 120 files, 120 labeled, 0 without label` ; `system_ext vs stock: 120 common files, 120 same label, 0 different` |

Si l'OTA est trouvée mais ne donne pas `system_ext`, `ci/build12.sh:41`
reconstruit l'image de l'arbre. Le log du run montre la première branche
(`system_ext from .../work/dl/vivo/system_ext.img`).

## 3. `product.img`

| | |
|---|---|
| Entrée | `work/vivo/root/product` (arbre extrait de `work/dl/vivo/product.img`), puis coupé par les étapes 6 et 7 |
| Ligne | `ci/build7.sh:147` : `sudo mkfs.erofs -zlz4hc -E legacy-compress --mount-point=/product --file-contexts=/tmp/product_file_contexts.mp "$O/product.img" "$P"` |
| Produite | **587 452 416 octets** (560,2 MiB), sha256 `bf0f16926e72129044631421eccb37e2d87a1931cfe88473b1ec86885fe14ec3` |
| Partition | 391 098 368 octets |
| Marqueurs | `etc/build.prop`, `etc/selinux/product_file_contexts`, `priv-app/Phonesky/Phonesky.apk`, `app/GCam/LMC8.4_R15_ruler.apk`, `app/GoogleCalendarSyncAdapter/oat/arm64/…vdex` ; `product scan: 120 files, 120 labeled, 0 without label` ; `product vs stock: 96 common files, 96 same label, 0 different` |

## 4. `vendor.img`

| | |
|---|---|
| Entrée | `vendor.img` de la release `base-v1.0.0` (`OriginOS7-base-x1s.zip`, 938 658 370 octets), téléchargée par `ci/build15.sh:18` |
| Ligne | `ci/build15.sh` : extraction de l'entrée `vendor.img` puis contrôle d'empreinte ; le log dit `vendor.img: factory image, unchanged` |
| Produite | **1 072 431 104 octets** (1 022,7 MiB), sha256 `1c08aef3b437d3b0356b958285d6960f85aa331015ad7a425d754dea48c321a2` |
| Partition | 1 072 431 104 octets (identique) |
| Marqueurs | `build.prop` (`u:object_r:vendor_file:s0`), `bin/hw/android.hardware.audio.service` (`hal_audio_default_exec`), `apex/com.samsung.android.camera.unihal.signed.apex` ; `vendor scan: 120 files, 120 labeled, 0 without label` |

## 5. `odm.img`

| | |
|---|---|
| Entrée | `odm.img` de la même release `base-v1.0.0` |
| Ligne | `ci/build15.sh`, même extraction, `odm.img: factory image, unchanged` |
| Produite | **540 672 octets** (528 Kio), sha256 `3036ebe2d5265e24296e4b05bdcd043ae3372d85490efe3be1755d3263c8fdad` |
| Partition | 540 672 octets (identique) |
| Marqueurs | `etc/build.prop` (`vendor_configs_file`), `etc/fs_config_files`, `etc/passwd`, `etc/NOTICE.xml.gz` ; `odm scan: 10 files, 10 labeled, 0 without label` |

## 6. `boot.img` et `dtbo.img`

| | |
|---|---|
| Entrée | `kernel/out/<tag>/boot.img`, le noyau compilé ici, récupéré par `ci/kernel-boot.sh` (artefact du dernier run vert de `kernel.yml`) ou, à défaut, `work/dl/artisan/boot.img` |
| Ligne | `ci/build12.sh:44` : `BOOT="${KERNEL_BOOT:-$A/boot.img}"` |
| Produite | `boot` **44 994 560 octets**, sha256 `3521f615624f182a12c5104c6711f33352ea6ee9857286aca359e75dd9013652` ; `dtbo` **8 388 608 octets**, sha256 `fe86294dc505eacafa5d5a8d372f7c68853c965ab91a48896e7da2b4f3ac4699` |
| Limite | partition `boot` : **61 865 984 octets** (59 MiB) ; marge **16 871 424 octets** |
| Marqueurs | `verify-boot.py` : en-tête v2, pages 2048, section noyau identique à `Image`, ramdisk gzip, `dtb.img` à une entrée, `max-freq` attendu dans le DTB de base |

## 6.1 La partition `boot` fait 59 MiB, pas 64

La taille utile de `boot` sur cet appareil :

| Source | Valeur |
|---|---|
| `blockdev --getsize64 /dev/block/by-name/boot` sur le SM-G981B, firmware `G981BXXSNHYB1` | **61 865 984 octets** |
| `BOARD_BOOTIMAGE_PARTITION_SIZE` de `android_device_samsung_universal9830-common/BoardConfigCommon.mk`, branches `lineage-23.0` et `lineage-23.2` | **61 865 984 octets** |
| `boot.img` publié par LineageOS pour `x1s` (2026-12-04) : `content-length` | **61 865 984 octets** (l'image est calée sur la partition) |

Les trois sources donnent le même octet. Le bootloader du S20 lit l'en-tête `ANDROID!`
puis charge le noyau ; rien n'oblige l'image à remplir la partition. Une image
**plus petite** passe. Une image plus grande n'est pas écrite du tout :

```
dd if=boot.img of=/dev/block/by-name/boot
  No space left on device
  59+0 records out
```

59 Mo de 64 : les 5 Mo restants n'existent pas sur la partition, et le `boot`
précédent reste en place. C'est exactement ce qui s'est produit avec le pack qui
portait le `boot.img` d'ArtisanROM.

## 6.2 Ce que contenait le `boot.img` de 64 MiB

Le fichier de `work/dl/artisan/boot.img` fait 67 108 864 octets (64 MiB). Son
en-tête v2, lu avec `struct.unpack_from('<10I', …)`, donne :

| Champ | Valeur |
|---|---|
| `kernel_size` | 43 888 656 octets |
| `ramdisk_size` | 693 377 octets |
| `page_size` | 2048 |
| `header_version` | 2 |
| `dtb_size` | 340 940 octets, à l'offset 44 587 008 |
| `dtb_addr` | 0x10000000 |
| octets utiles (en-tête + noyau + ramdisk + DTB) | 44 927 948 |

Après les données utiles, le fichier porte la chaîne `SEANDROIDENFORCE` à
44 929 024, un pied `AVB0` à 44 933 120, puis **des zéros jusqu'à 67 108 864**,
fermés par le pied `AVBf` dans les derniers 64 octets. Sur les 22,5 Mo de la fin,
un seul bloc de 64 Kio n'est pas nul : celui du pied AVB. Autrement dit, le
noyau ne pèse pas 64 MiB : le fichier est **calé sur 67 108 864 octets**
(64 MiB) et signé par AVB pour cette taille. Ce calage vient du build
d'ArtisanROM, pas de `kernel/build-kernel.sh`.

Deux conséquences :

- couper les zéros ne suffit pas : le pied `AVBf` est le dernier bloc du
  fichier et décrit l'image entière ; le tronquer laisse une signature fausse ;
- notre image n'a pas ce problème : `mkbootimg` écrit l'en-tête, le noyau, le
  ramdisk et le DTB, puis s'arrête. Elle fait 45 Mo, sans remplissage, sans AVB.

## 6.3 Ce qui n'a pas eu besoin d'être réduit

L'ordre demandé était : recompression, retrait de `debug_config` et des modules,
puis dégraissage. Mesures faites avant de toucher au noyau :

| Levier | Effet mesuré | Décision |
|---|---|---|
| Noyau gzip ou lz4 dans `boot.img` | changerait le contrat de chargement : en en-tête v2 il n'y a pas de champ de compression, et le bootloader charge `kernel` tel quel à `0x00008000` | **non fait** : inutile ici, risqué |
| Retrait de `CONFIG_SEC_DEBUG_*`, pstore, ramoops | quelques centaines de Kio ; ce sont les traces de `last_kmsg` qui servent à diagnostiquer un échec | **non fait** : le gain ne paie pas la perte |
| Dégraissage du noyau (pilotes inutilisés) | non mesuré ; risque de casser un HAL du `vendor` ArtisanROM | **non fait** |
| Build dédié « rev 23 » | la partition ne change pas de taille entre `lineage-23.0` et `lineage-23.2` | **inutile** |
| Noyau compilé ici, non calé sur la partition | **44 994 560 octets**, soit 16 871 424 octets sous la limite | **retenu** |

La marge de 16 871 424 octets absorbe aussi la variante `ROOT_DRIVER=ksunext`
(le pilote KernelSU-Next est déjà dans l'arbre et se compile dans le noyau).

## 7. Ce qui était faux

**Aucune image n'est vide ou inventée.** Les cinq existent, ont une empreinte,
et 120 fichiers de chacune portent un label SELinux, avec la même comparaison
contre l'image d'origine : `system=PASS system_ext=PASS product=PASS vendor=PASS odm=PASS`.

Mais trois documents donnaient de faux nombres, et un point de pipeline était
faux.

| Faux | Où | Réel |
|---|---|---|
| `product.img` = 391 098 368 o (373 MiB) « section 17 » | `docs/GAPPS-MAGISK.md:30` | 587 452 416 o (560,2 MiB) dans la section 17 du run du 2026-12-13 |
| « Partitions du dernier build : 9 080 111 104 o », « marge 336 MiB » | `docs/GAPPS-MAGISK.md:29-31` | somme 9 331 261 440 o, marge **101 728 256 o = 97 MiB** |
| `system` 7 258 865 664 / `product` 391 098 368 présentés comme les tailles du build | `docs/VENDOR-LEVEL.md:18` | ce sont les tailles de la **table de partitions** de `rom-v1`, pas celles des images produites |
| `system_ext` et `product` « découpés du système vivo » | consigne de départ | faux : l'OTA vivo livre trois partitions séparées (`payload-dumper-go -p system,product,system_ext`), et ce port les prend telles quelles. Le port S20+ de référence, lui, a tout mis dans une seule `system.img` ext4 |

## 8. Deux images dépassaient leur partition, et ce que le build fait maintenant

`assets/install-logical.sh` a deux chemins. Un zip qui porte `super.img` écrit
cette image en une passe sur `/dev/block/by-name/super`. Un zip qui ne la porte
pas écrit chaque image dans `/dev/block/mapper/<name>`, et **refuse** alors
quand l'image est plus grande que la partition (`die 35`). Il ne redimensionne
rien dans les deux cas. Le zip publié prend le premier chemin : il écrit `super`
en entier, table comprise, puis `boot`, puis `dtbo`.

| Image | Produite | Partition | Dépassement |
|---|---|---|---|
| `system.img` | 7 313 661 952 | 7 258 865 664 | **+54 796 288 o (52,3 MiB)** |
| `product.img` | 587 452 416 | 391 098 368 | **+196 354 048 o (187,3 MiB)** |
| `system_ext.img` | 357 175 296 | 357 175 296 | 0 |
| `vendor.img` | 1 072 431 104 | 1 072 431 104 | 0 |
| `odm.img` | 540 672 | 540 672 | 0 |

Deux images sur cinq ne tiennent pas dans la table de partitions enregistrée
dans `hw/partitions/device-layout.tsv` (les tailles de `super.img` de
`rom-v1`, lues par `tools/super/lp-read.py` ; provenance au §9). Sur un téléphone qui porte
encore cette table, l'installation s'arrêtait au premier de ces deux noms, avant
d'avoir écrit quoi que ce soit.

Le build ne se sert plus de cette table. `ci/make-super.sh` écrit une table
neuve avec les outils liblp (`lpmake`, version android-15.0.0_r25) :

| Élément | Valeur |
|---|---|
| Taille de la partition `super` | 9 437 184 000 octets (9 000 Mio), la partition du S20 |
| Marge gardée libre | 52 Mio (54 525 952 octets) |
| `system` | 7 313 817 600 octets (image 7 313 661 952, arrondie à 1 Mio) |
| `system_ext` | 357 564 416 (image 357 175 296) |
| `product` | 588 251 136 (image 587 452 416) |
| `vendor` | 1 072 693 248 (image 1 072 431 104) |
| `odm` | 1 048 576 (image 540 672) |
| Total | 9 333 374 976 octets |
| Métadonnées | 65 536 octets, 2 slots, groupe `main` |
| Taille de l'image `super.img` | 9 382 658 048 octets (8 948 Mio) : la partition moins 52 Mio |

La somme tient dans la partition : 9 333 374 976 + 54 525 952 =
9 387 900 928 < 9 437 184 000, soit 49 283 072 octets de plus que l'image
produite (47 Mio). Rien n'est coupé. `ci/build12.sh` relit la table
de `super.img` avec `tools/super/lp-read.py` et refuse un fichier dont une
partition n'a pas la taille de son image. `ci/images-fit.sh` vérifie que
`super.img` tient dans la partition `super` et affiche l'ancienne table pour
information seulement.

L'installateur (`assets/install-logical.sh`) écrit ce fichier en une passe sur
`/dev/block/by-name/super`, après avoir lu la taille réelle de la partition. Le
chemin image par image reste dans le script, pour un zip qui ne porte pas
`super.img`.

## 9. Ce qui reste mesurable nulle part

- Les cinq images de la section 10 : elles ont été construites et mesurées sur
  cette machine le 2026-12-14, puis effacées. Les chiffres de la section 10 sont
  donc des mesures ; ceux des sections 1 à 8 viennent du log du run du
  2026-12-13, et leurs images ne sont plus sur cette machine.
- Le `vendor` en EROFS de l'archive S20+ : aucun outil EROFS sur cette machine,
  donc ses services `gatekeeper` et `keymaster` restent non lus.
- Le `super.img` de la vraie ROM : il n'est pas produit ici, faute des cinq
  images. `ci/super-selftest.sh` construit un banc de cinq petites images et
  relit sa table ; c'est un banc, pas la ROM, et son empreinte n'est pas celle
  d'une release.
- La table de partitions réellement présente sur le téléphone : elle dépend du
dernier `super` écrit, pas d'un fichier du dépôt.

## 10. Les cinq images, construites et mesurées le 2026-12-14

Ce qui suit est **mesuré sur cette machine** : `stat -c%s` et `sha256sum` sur
chaque fichier de `out/`, avant qu'il ne soit effacé.

| Image | octets | sha256 |
|---|---|---|
| `system` | 5 524 684 800 | `210b71848deed4cf27600fa3ff32e8b14d3aacb4fd90d5241d3cdf70f10bf85a` |
| `system_ext` | 350 973 952 | `042c6b9efdf589cd41985dcf408c6cd812722481391d6cb5990555612671aeb1` |
| `product` | 391 634 944 | `8c12e29e90ce17f838d3d9f0f565edb2633350d402bdf0f1827c958bb26f015e` |
| `vendor` | 1 072 431 104 | `1c08aef3b437d3b0356b958285d6960f85aa331015ad7a425d754dea48c321a2` |
| `odm` | 540 672 | `3036ebe2d5265e24296e4b05bdcd043ae3372d85490efe3be1755d3263c8fdad` |
| `super` | 9 382 658 048 | `35b917fd634f1eedb69766c5ead3dd5d16519d3a8fe2dc007e86251620275339` |

Comment chacune a été obtenue :

- `system` : arbre `work/vivo/root/system/system` (13 761 051 806 octets) extrait
  de l'image `system` de l'OTA vivo, **coupé** de 5 857 681 343 octets (voir
  `docs/DEBLOAT.md`), puis
  `mkfs.erofs -zlz4hc,12 -E legacy-compress --mount-point=/system --file-contexts=…/plat_file_contexts`.
  `fsck.erofs` sur le résultat : code 0. Une seule passe de compression.
- `product` : arbre `work/vivo/root/product` (526 253 955 octets) extrait de
  l'image `product` de l'OTA (398 643 200 octets, sha256
  `a27190ef81d845c4f196c59241950530cfaa16f8b91b0aca138449415098617c`), puis
  `mkfs.erofs -zlz4hc,12 -E legacy-compress --mount-point=/product`.
- `vendor` et `odm` : les fichiers déjà vérifiés le 2026-12-14 à 13:08, sha256
  identiques à ceux des sections 4 et 5. Rien n'a été reconstruit.
- `system_ext` : **reconstruite**, et ce point a une raison mesurée. L'image
  stock de l'OTA (357 175 296 octets, sha256
  `5b60383b102257b080bb2acabd0ca552ac8b0452489351912fa512950337f902`, celle des
  sections 2 et 8) a été refusée par le garde-fou EROFS :

  ```
  FAIL: feature_incompat = 0x1 (LZ4_0PADDING): 4.19 has no feature_incompat field
  FAIL: 701 inode(s) use data layout 3 (compacted indexes)
  RESULT: FAIL - this image will not boot on a 4.19 kernel
  ```

  L'image stock est en EROFS du format 5.4 ; le noyau 4.19 du pack ne sait pas
  la monter. Elle a donc été reconstruite de son arbre — **c'est le seul fichier du lot qui n'est pas celui de l'OTA** —
  (`work/vivo/root/system_ext`, 709 544 529 octets) avec les mêmes options que
  les autres, et le garde-fou l'accepte (`RESULT: OK - the 4.19 staging driver
  can read this image`). `system` et `product` passent le même garde-fou avec
  `kernel/out/stock/ikconfig.txt` pour configuration.

### Le plafond de `system`, avec ces tailles

La règle demandée, appliquée aux tailles mesurées ci-dessus :

```
9 382 658 048   image super (partition 9 437 184 000 moins 52 Mio)
− 350 973 952   system_ext
− 391 634 944   product
−1 072 431 104  vendor
−      540 672  odm
−  67 108 864   garde supplémentaire de 64 Mio
= 7 499 968 512 plafond de system.img
```

`ci/make-super.sh` arrondit chaque partition à 1 Mio au-dessus. Avec cet
arrondi, la place réellement laissée à `system` est de **7 497 318 400 octets**
(7 149 Mio) :

```
9 382 658 048 − 1 817 182 208 (351 272 960 + 392 167 424 + 1 072 693 248 + 1 048 576) − 67 108 864 = 7 498 366 976
7 498 366 976 − 1 048 576 (arrondi de system lui-même) = 7 497 318 400
```

`system.img` mesure 5 524 684 800 octets : il reste **1 972 633 600 octets**
sous ce plafond arrondi. Une seule passe de compression a suffi ; il n'y a pas
eu de deuxième ni de troisième passe.

Pour mémoire, l'essai du 2026-12-14 à 12:34 sur l'arbre **non coupé** avait
écrit 9 638 772 736 octets (`work/mkfs-system.log`, dernière ligne
`Build completed.`) : à cette taille, l'image dépassait le plafond de
2 138 804 224 octets. C'est cet écart que la coupe de `docs/DEBLOAT.md` ferme.

### Le tableau de `super`, relu

`ci/make-super.sh` a été relancé sur ces cinq images. `lpdumps` a lu le
tableau, puis `tools/super/lp-read.py` l'a vérifié :

```
partition system       5524946944 bytes  group main  attributes 0x1  extents 1  at sector 2048
partition system_ext    351272960 bytes  group main  attributes 0x1  extents 1  at sector 10792960
partition product       392167424 bytes  group main  attributes 0x1  extents 1  at sector 11491328
partition vendor       1072693248 bytes  group main  attributes 0x1  extents 1  at sector 12257280
partition odm             1048576 bytes  group main  attributes 0x1  extents 1  at sector 14352384
TABLE OK: 5 partition(s) at the expected sizes
```

`ci/images-fit.sh` : `FIT-IMAGES PASS: super.img 9382658048 bytes fits the super
partition, 54525952 bytes free`.

Un défaut de `tools/super/lp-read.py` a été corrigé au passage : il lisait
l'image entière en mémoire (`MemoryError` sur 9,4 Go) ; il ne lit plus que la
zone de métadonnées.

### Ce que ces mesures ne disent pas

Aucune de ces images n'a été flashée ni démarrée. Le garde-fou EROFS lit un
fichier de configuration du noyau, il ne monte rien. Les marqueurs des sections
1 à 5 n'ont pas été relus sur ces nouvelles images, sauf `fsck.erofs` (code 0
sur `system` et `product`).

### Les blocs `vendor` et `odm` dans `super.img`

`preflight.py` refuse ces deux partitions (`C13`) parce que leur empreinte dans
`super.img` n'est pas celle de l'image d'usine. Mesure : `lpunpack -p vendor -p
odm out/super.img` écrit deux fichiers de la taille de la **partition** (1 072 693 248
et 1 048 576 octets). Dans ces fichiers :

| Partition | Octets de l'image | sha256 | Reste |
|---|---|---|---|
| `vendor` | 1 072 431 104 | `1c08aef3b437d3b0356b958285d6960f85aa331015ad7a425d754dea48c321a2` | 262 144 octets, tous à zéro |
| `odm` | 540 672 | `3036ebe2d5265e24296e4b05bdcd043ae3372d85490efe3be1755d3263c8fdad` | 507 904 octets, tous à zéro |

Les deux empreintes sont **identiques** à celles d'usine, octet pour octet. Le
reste est le remplissage zéro de l'arrondi à 1 Mio par `ci/make-super.sh`. Le
contenu est intact ; c'est le contrôle qui compare la partition remplie à
l'image nue.

### Le zip final et les trois contrôles

`out/OriginOS7-S20.zip`, écrit dans `out/` avec des liens durs pour les trois
images : aucun octet d'image n'est copié deux fois sur le disque.
**9 458 175 412 octets**, sha256
`a524c4bec7e841b0784259f9a51b924a72b2c94db5af4294903e27e12f28350b`, 13 entrées.
Le détail des tailles, les liens d'envoi et les empreintes de transfert sont dans
`RELEASE.md`.

| Entrée | octets | sha256 |
|---|---|---|
| `super.img` | 9 382 658 048 | `35b917fd634f1eedb69766c5ead3dd5d16519d3a8fe2dc007e86251620275339` |
| `boot.img` | 67 108 864 | `df86ef85803f3baabf005d69143351b1aa046e8086b79748a0165b06f7f7f243` |
| `dtbo.img` | 8 388 608 | `fe86294dc505eacafa5d5a8d372f7c68853c965ab91a48896e7da2b4f3ac4699` |
| `check-super.sh` | 1 356 | `EXPECTED=9382658048` |
| `images.sha256` | 257 | les trois lignes ci-dessus |
| `FLASH-INFO.txt` | 964 | les trois tailles, les cinq partitions de la table et les deux totaux |
| `install-logical.sh` | 8 291 | `assets/install-logical.sh` |
| `META-INF/com/google/android/update-binary` | 6 134 | `assets/update-binary`, shell |
| `META-INF/com/google/android/updater-script` | 482 | `assets/updater-script.shell`, sans edify |

La ligne `boot.img` de ce tableau est le fichier de 64 MiB du §6.2, celui qui
ne rentre pas dans la partition : ce zip-là ne portait pas encore le noyau
compilé ici (voir §6.1).

`boot.img` et `dtbo.img` viennent du pack Odin maison
(`https://pomf2.lain.la/f/dkj7slic.md5`, qui est une archive tar) : c'est le
`dtbo` du noyau du projet, magie `d7b7ab1e`. Le pack donne 8 388 608 octets et
`fe86294d…`, l'empreinte de la section 6 ; les 1 115 448 octets annoncés sont la
taille du fichier `dtbo.img` produit par `kernel/build-kernel.sh`, pas celle de
la partition du pack.

Le zip est autonome : `META-INF/com/google/android/update-binary` est un script
`/sbin/sh` écrit dans ce dépôt. Il vérifie le modèle, sauvegarde `boot` et `dtbo`
sur `/sdcard`, lance `check-super.sh`, puis `install-logical.sh` (dont il
propage le code 35 / 39 / 41 / 42 / 43 / 45), écrit `boot` et `dtbo`, et relit
les trois empreintes. Ses journaux : `/tmp/update-binary.log` et
`/tmp/install-logical.log`. Aucun fichier d'ArtisanROM n'est nécessaire.

L'`updater-script` de ce zip est un squelette, et c'est voulu : avec un
`update-binary` shell, TWRP ne lit pas l'edify, et les deux ensemble seraient
deux installateurs dont un mort. Le script edify de `assets/updater-script`
reste dans le dépôt pour un zip edify (`ci/build12.sh`).

| Contrôle | Verdict |
|---|---|
| `tools/audit/audit-zip.sh out/OriginOS7-S20.zip` | **PASS**, 27 contrôles, 1 avertissement (`check-super.sh` ne vérifie que `super`) |
| `python3 tools/preflight/preflight.py out/OriginOS7-S20.zip` | **PASS**, 14 PASS, 0 FAIL, 9 WARN (`non prouvé` sur des fichiers de fonctionnalités absents) |
| `tools/release/verify-zip.sh out/OriginOS7-S20.zip --announced-size 9458175412 --announced-sha256 a524c4be…` | **PASS** |

Deux contrôles de `preflight.py` ont été corrigés pour ce passage, sans baisser
aucun seuil :

- **`C13`** accepte maintenant une image d'usine *suivie de zéros de
  remplissage*. Le balayage calcule, dans la même passe, l'empreinte des
  `size` premiers octets de la partition et vérifie que le reste est nul. Un
  octet différent dans l'image, ou un octet non nul après elle, échoue encore.
  Avant, il comparait la partition remplie à l'image nue et refusait à tort.
- **`Z11`** refuse toujours un `update-binary` edify absent, et applique
  désormais aux zips shell les mêmes règles qu'aux zips edify : garde de
  modèle, seules les cibles `super`, `boot` et `dtbo`, chaque écriture contrôlée,
  `check-super.sh` avant la première écriture, `install-logical.sh` lancé avec
  abandon si refus, relecture après l'écriture.

Aucun de ces trois contrôles n'a flashé ni démarré le zip.

## 9. D'où viennent les cinq tailles de `hw/partitions/device-layout.tsv`

Ces cinq nombres sont les tailles de la table `super` de la release `rom-v1`.
Ils ont été lus dans les métadonnées liblp de son image, pas déduits des images
de partition :

| partition | octets | début de l'extent |
|---|---|---|
| `system` | 7 258 865 664 | 1 048 576 |
| `system_ext` | 357 175 296 | 7 260 340 224 |
| `product` | 391 098 368 | 7 617 904 640 |
| `vendor` | 1 072 431 104 | 8 009 023 488 |
| `odm` | 540 672 | 9 081 716 736 |
| total | 9 080 111 104 | appareil : 9 437 184 000 |

| Élément | Valeur |
|---|---|
| Fichier source | `super.img` de la release `rom-v1`, 9 382 658 048 octets |
| sha256 de ce fichier | `35b917fd634f1eedb69766c5ead3dd5d16519d3a8fe2dc007e86251620275339` |
| Lecteur | `tools/super/lp-read.py` (format liblp 10.0), recoupé par `lpdump` |
| Fichier du dépôt qui les écrit | `hw/partitions/device-layout.tsv` |
| Image de restauration qui les porte | `tools/restore/make-stock-super.py` → `OriginOS7-restore-super-x1s.zip` |

Ce `super.img` de `rom-v1` est l'image construite par ce dépôt, avec `lpmake` ;
sa table porte ces cinq tailles. Le dépôt ne garde pas la commande exacte du
build `v0.1.0-pre` : il garde les cinq nombres et leurs débuts d'extent, ce qui
suffit à les relire et à les refaire. **Aucune source d'usine ne les confirme**,
et rien ici ne prouve qu'elles viennent d'usine. La
recherche du 2026-12-14 est écrite dans `TESTING.md` §5 : OTA vivo, pack
ArtisanROM, pack Odin du dépôt, archive du port S20+ — aucune ne porte de table
d'usine. Le firmware Samsung du `x1s` n'est pas dans le dépôt, et le dépôt ne
donne aucune URL pour le télécharger.

La seule table d'usine certaine est celle que le téléphone porte : `lpdump
--slot 0 /dev/block/by-name/super`, avant tout flash. Ces cinq nombres se
corrigent alors avec `python3 tools/restore/make-stock-super.py`, qui prend les
tailles en paramètre.
## 11. EROFS on-disk format: what the bytes say

Written 14 December 2026. This section compares the format the build writes with
the format the pinned kernel reads. The zip of the ROM was not on the machine
that wrote this section, so the bytes below were produced with the same tool
version and the same commands as the build, not read from the zip. The limits of
that method are in 11.5.

### 11.1 How each image is written

| Image | Command | Source |
|---|---|---|
| `system.img` | `mkfs.erofs -zlz4hc -E legacy-compress --mount-point=/system --file-contexts=…/plat_file_contexts` | `ci/build9.sh:64` |
| `product.img` | `mkfs.erofs -zlz4hc -E legacy-compress --mount-point=/product --file-contexts=…/product_file_contexts` | `ci/build7.sh:147` |
| `system_ext.img` | `mkfs.erofs -zlz4hc -E legacy-compress --mount-point=/system_ext` | `ci/make-super.sh:71` |
| `vendor.img`, `odm.img` | no `mkfs.erofs`: the images of the base release, copied byte for byte | `ci/build15.sh` |

`ci/build2.sh` installs `erofs-utils` from the Ubuntu 24.04 archive. That
package is `erofs-utils 1.7.1-1build2`, and it is the version used below.

### 11.2 The superblock, field by field

Read at offset 1024, 128 bytes. The struct is the one of the pinned kernel,
`fs/erofs/erofs_fs.h` at `0fc53c9a`.

| Field | Offset | Measured | Kernel rule |
|---|---|---|---|
| `magic` | 0 | `0xE0F5E1E2` | must be `0xE0F5E1E2` (`super.c:279`) |
| `checksum` | 4 | present | not checked by this kernel |
| `feature_compat` | 8 | `0x7` (`sb_csum`, `mtime`, `xattr_filter`) | not checked at all: `super.c` never tests this field |
| `blkszbits` | 12 | `12` (4096 bytes) | must be 12 (`super.c:294`) |
| `sb_extslots` | 13 | `0` | accepted |
| `root_nid` | 14 | `38` | accepted |
| `blocks` | 36 | 299 for a 1 224 704-byte image | accepted |
| `meta_blkaddr` | 40 | `0` (metadata after the superblock, inside block 0) | accepted |
| `xattr_blkaddr` | 44 | `0` (no shared xattr area) | accepted |
| `feature_incompat` | 80 | **`0x0`** | any bit outside `0x3` is refused |
| `lz4_max_distance` | 84 | `65535` | accepted |

The mask of the pinned kernel is three lines of `erofs_fs.h`:

```c
#define EROFS_FEATURE_INCOMPAT_LZ4_0PADDING  0x00000001
#define EROFS_FEATURE_INCOMPAT_COMPR_CFGS    0x00000002
#define EROFS_ALL_FEATURE_INCOMPAT \
	(EROFS_FEATURE_INCOMPAT_LZ4_0PADDING | EROFS_FEATURE_INCOMPAT_COMPR_CFGS | EROFS_FEATURE_INCOMPAT_BIG_PCLUSTER)
```

`super.c:119` refuses the mount when `feature & ~EROFS_ALL_FEATURE_INCOMPAT` is
not zero: "unidentified incompatible feature %x, please upgrade kernel version".
The build writes `0x0`, which is inside the mask. **No incompatible feature is
set, so the kernel has nothing to refuse.**

### 11.3 The compressed data layout

With `-E legacy-compress`, the build writes the old per-file compression layout.
Read back from the image with `dump.erofs --path=/etc/big.txt`:

| Image | Features line | Layout of a 3 MB compressed file | Ratio |
|---|---|---|---|
| `system.img` (`-E legacy-compress`) | `sb_csum mtime xattr_filter` | `Layout: 1` | 0.41 % |
| `system-nolegacy.img` (no flag) | `sb_csum mtime 0padding` | `Layout: 3` | 0.41 % |

The pinned `erofs_fs.h` accepts four data layouts: 0 plain, 1 legacy
compression, 2 inline, 3 compression. Both images are therefore readable; the
flag is kept because a stock 4.19 kernel that still ships `drivers/staging/erofs`
reads layout 1 only.

The same read-back shows `Xattr size: 16` on the labeled image: the SELinux label
is in the image, and `CONFIG_EROFS_FS_XATTR=y` with `CONFIG_EROFS_FS_SECURITY=y`
are in the kernel config of the pinned `boot.img` (docs/KERNEL.md 8.1).

### 11.4 Compression, xattr, dedupe

| Feature | State in our image | Kernel |
|---|---|---|
| Compression | on, LZ4HC, `feature_incompat 0x0` with `-E legacy-compress` | `CONFIG_EROFS_FS_ZIP=y`, `CONFIG_LZ4_DECOMPRESS=y` |
| xattr | per-inode, 16 bytes for a labeled file | `CONFIG_EROFS_FS_XATTR=y`, `CONFIG_EROFS_FS_SECURITY=y` |
| dedupe | off: no bit, `mkfs` reports "total deduplicated bytes: 0" | not needed |

### 11.5 What this proves, and what it does not

Proven by reading bytes:

- the superblock the build writes has magic `0xE0F5E1E2`, 4096-byte blocks and
  `feature_incompat 0x0`;
- the pinned kernel refuses nothing in that superblock: its mask is `0x3`, its
  block size rule is 12, and its accepted layouts cover 1;
- a compressed file of the image is layout 1, with its SELinux xattr inside.

Not proven here:

- that the zip of the ROM holds exactly these bytes. The zip was not on the
  machine, and no release asset carries it yet. The next ROM build reads the
  layout of `out/system.img` back (see the defect in 11.6) and `ci/build12.sh`
  reads the table of `super.img`; neither prints the superblock features yet;
- the bytes of `vendor.img` and `odm.img` in today's `out/`. Section 11.7 reads
  what the build measured on those two files on 13 December 2026; the images
  themselves were not on the machine that wrote section 11.

### 11.6 A defect in the layout read-back

`ci/build9.sh:70` reads the inode layouts with a loop over
`for nid in range(inos)`. That loop is wrong: on the images measured here the
root inode has nid 38 and a file inode has nid 38016, while `inos` is 7. The loop
reads the zeroed start of the metadata area, so it reports layout 0 for every
inode and the warning for layout 3 can never fire. A working version walks nids
up to `blocks * blocksize / 32`, or asks `dump.erofs --path=<file> <image>` for
the layout of a known compressed file.

### 11.7 `vendor` and `odm` are EROFS too

No `mkfs.erofs` writes these two images: `ci/build15.sh` copies them byte for
byte from the base zip, and stops when a byte differs. Their format is the format
of the factory images. The run of 13 December 2026 read them back with
`ci/images-check.sh`, which prints the superblock of every image; this is what it
wrote (`reports/last-run.md`, section 24, run `2026-12-13T18:42:46`):

| Image | Size | sha256 | Superblock read | `fsck.erofs` |
|---|---|---|---|---|
| `vendor.img` | 1 072 431 104 | `1c08aef3…c321a2` | magic `0xE0F5E1E2` ok, block size 4096, `feature_incompat 0x1` | exit 0 |
| `odm.img` | 540 672 | `3036ebe2…c3c8fdad` | magic `0xE0F5E1E2` ok, block size 4096, `feature_incompat 0x1` | exit 0 |

Both are EROFS, not ext4. `ci/images-check.sh:63` tests the four bytes at offset
1024 against `e2e1f5e0`, the byte order of `0xE0F5E1E2`; an ext4 image has no
EROFS superblock there, and the stage would have printed "not EROFS" and failed
the build. `fsck.erofs` returned 0 on both files.

`feature_incompat 0x1` is `LZ4_0PADDING`, one of the three bits of the pinned
kernel mask `0x3` (section 11.2). The factory images are therefore inside what
the pinned kernel reads.

Consequences for the mount table of `fstab.exynos990`:

- the first row of `vendor` and the first row of `odm` are `erofs`, which is the
  format of the files: the `ext4` and `f2fs` rows under them are never reached;
- the kernel side is in the pinned `boot.img`: `CONFIG_EROFS_FS=y`,
  `_XATTR=y`, `_SECURITY=y`, `_ZIP=y`, `CONFIG_LZ4_DECOMPRESS=y`
  (docs/KERNEL.md 8.1);
- there is nothing to run `e2fsck -n` on in this build: no ext4 image is packed.
  The ext4 code is still needed for `prism`, `optics`, `metadata`, `cache`,
  `efs`, `cpefs`, `keydata` and `keyrefuge`, which the same table mounts as ext4.

The two SHA-256 values above are the ones `ci/build15.sh` pins, so a vendor or an
odm that is not the factory file stops the build before an image is packed.
