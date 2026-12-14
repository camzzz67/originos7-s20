# `hw/ref/` — les fichiers tirés du port de référence S20+ (`y2s`)

Ce dossier ne contient que des fichiers **texte**, extraits du port publié pour
le S20+ 5G par « redminote11tech ». Aucun binaire, aucune image, aucun APK.
Ce qui ne peut pas tenir en texte (noyau, ramdisk, images) reste hors du dépôt :
il est mesuré dans [`docs/REFERENCE-PORT-S20PLUS.md`](../../docs/REFERENCE-PORT-S20PLUS.md).

## 1. La source

| Item | Valeur |
|---|---|
| Page | <https://pixeldrain.com/u/Ue82KWZf> |
| API | `https://pixeldrain.com/api/file/Ue82KWZf` |
| Fichier | `OriginOS7_A17_y2s_S20Plus_Exynos990_by_redminote11tech.zip` |
| Taille | 5 920 663 078 octets |
| SHA256 | `fa4b7f4ccb4f55ad0094588c01babb159315d6ab31ed7f9d7846a7f363cb21e1` |
| Date de publication | 2026-12-07 |

Lecture par requêtes HTTP Range sur le répertoire central ZIP64 : le zip n'a
jamais été téléchargé en entier. Le `boot.img` a été lu en entier (61 865 984 o,
`stored`). Le `vendor.img.gz` a été décompressé en flux jusqu'à 720 Mio sur
1 005,4 Mio. Le `system.img.gz` a été lu à hauteur de 1 Gio sur 7 061 Mio.

## 2. Les fichiers de ce dossier

| Fichier | Taille | SHA256 | Où il vient dans le port |
|---|---|---|---|
| `fstab.exynos990.s20plus` | 2 549 | `846a760272af8df02f98e3eac8c8ffd7f94d4fee2cd8cc18c332598368a322b1` | `images/boot.img` → ramdisk gzip → `cpio` → `fstab.exynos990` |
| `prop.default.s20plus` | 22 | `40621d78500fb421e1a44700f026dbb54a5acb69213e3446837b577c031ec699` | même ramdisk → `prop.default` |
| `vendor-default.prop.s20plus` | 845 | `26888a0a4ec25bd12534a7b77702cd45be9aaaa670d7a29904c7ebccb5a51861` | `images/vendor.img.gz` → EROFS → `/default.prop` (données en ligne, non compressées) |
| `vendor-plat_sepolicy_vers.txt` | 5 | `166983be04e2ab397fc7a70bb60a516b1cfd42a5ec6dd356df01ae63a8500ec0` | `images/vendor.img.gz` → EROFS → `/etc/selinux/plat_sepolicy_vers.txt` |
| `fstab.exynos990.x1s-artisan` | 2 493 | `31e10181c213af25bad8f01aedb7dc62ab7b46c1f4b31a4b3b131e6b94e4c579` | `boot.img` d'ArtisanROM Aether 4.0.2 `x1s` (<https://pixeldrain.com/u/rdFK8ZWq>), pour la comparaison |

Les quatre premiers fichiers sont les octets du port, sans retouche : ils ont
été écrits par `cp` ou par une redirection directe de l'extracteur, puis
relus par `sha256sum`. Le cinquième n'est pas dans le port : c'est notre
référence, sans laquelle le `diff` du `fstab` ne veut rien dire.

## 3. Ce que ces fichiers disent

### `fstab.exynos990.s20plus`

Le `fstab` du port est celui d'ArtisanROM `x1s` avec deux changements :

```diff
+system	/system	ext4	ro	wait,logical,first_stage_mount
 system	/system	erofs	ro	wait,logical,first_stage_mount
-product	/product	erofs	ro	wait,logical,first_stage_mount
+product	/product	erofs	ro	nofail,logical,first_stage_mount
```

La ligne `ext4` existe parce que le `system` du port **est** une image ext4.
Le `nofail` sur `product` existe parce que le port n'écrit pas de `product`.

Point qui compte pour nous : **il n'y a aucune ligne `system_ext`**, ni dans ce
`fstab`, ni dans celui d'ArtisanROM. Une image `system_ext` écrite dans `super`
n'est donc montée par personne.

### `prop.default.s20plus`

```
ro.sf.lcd_density=600
```

22 octets, une ligne. Ce fichier n'existe pas dans le `boot.img`
d'ArtisanROM : le port l'a ajouté au ramdisk.

### `vendor-default.prop.s20plus`

845 octets. Il porte `ro.vndk.version=30` — le seul endroit où la valeur a été
lue dans le port, avec `plat_sepolicy_vers.txt` —, puis les propriétés
SurfaceFlinger et bionic d'un vendor Android 11.

### `vendor-plat_sepolicy_vers.txt`

```
30.0
```

C'est la version de mappage SELinux que le vendor déclare. `init` s'en sert
pour choisir `/system/etc/selinux/mapping/30.0.cil` : si ce fichier n'existe
pas côté système vivo, la compilation de politique échoue, et `init` s'arrête
en `FATAL`.

### `fstab.exynos990.x1s-artisan`

Le fichier que notre zip flashe aujourd'hui, puisque nous prenons le `boot.img`
d'ArtisanROM tel quel. `system` en `erofs`, `product` en `wait`.

## 4. Ce qui n'est pas ici, et pourquoi

| Fichier du port | Raison |
|---|---|
| `init.rc`, `init.environ.rc`, `init.exynos990.rc`, `init.recovery.*` | **Ils n'existent pas.** Le ramdisk du port ne contient que 8 entrées : `debug_ramdisk/`, `dev/`, `fstab.exynos990`, `init`, `mnt/`, `proc/`, `prop.default`, `sys/`. Le port ne fournit aucun `init.rc` : la configuration vient de `/system/etc/init/hw/init.rc`, et les fichiers `init.vivo*.rc` de l'image, qui n'ont pas été lus |
| `vendor/build.prop` | 5 696 octets, stocké en pclusters LZ4 compactés. Aucun bloc de la fenêtre lue (720 Mio) ne s'en décompresse : `ro.vendor.build.version.sdk`, `ro.vendor.build.fingerprint` restent inconnus |
| `vendor/etc/vintf/manifest.xml` | 17 795 octets, même situation : le `target-level` du port n'a pas été lu |
| `vendor/etc/vintf/compatibility_matrix.xml` | 3 423 octets, lu **en clair** et cité dans `docs/REFERENCE-PORT-S20PLUS.md` §4, mais pas recopié ici : c'est du XML de 3,4 Kio dont la recopie à la main ne serait pas la preuve des octets |
| `vendor/etc/selinux/vendor_sepolicy_version` | 211 octets, lu en clair, cité dans le §4 du même document (`VE=SEPF_SM-G986B_12_0001`, `BD=Thu Feb 27 10:17:41 2025`) |
| `system/build.prop` | 21 689 octets, écrit dans l'image ext4 au-delà de la fenêtre de 1 Gio. Une seule ligne a été lue : `ro.sf.lcd_density=600` |
| Noyau, `dtb`, `vendor.img`, `system.img` | Binaires et images : hors du dépôt, par la règle du projet (`.gitignore` refuse `*.img`, `*.zip`) |

## 5. Comment refaire la mesure

Les outils ne sont pas dans le dépôt (ils font ~200 lignes et servent une
fois). L'ordre qui a marché :

1. lire le répertoire central ZIP64 par requêtes Range, noter l'offset de
   chaque entrée (`PK\x01\x02`, extra 0x0001) ;
2. `boot.img` : en-tête v2 à l'offset 0, noyau à `page_size`, ramdisk à
   `page_size + arrondi(noyau, 2048)`, `dtb` après le ramdisk
   (l'adresse `0x10000000` est une adresse de chargement, pas un offset) ;
   ramdisk = gzip de `cpio` `newc` ;
3. `vendor.img.gz` : décompresser en flux et **garder** les premiers 720 Mio ;
   le superbloc EROFS est à l'offset 1024, `root_nid` dans le superbloc, inodes
   de 32 octets à `meta_blkaddr * 4096 + nid * 32` ;
4. `system.img.gz` : décompresser en flux, garder 1 Gio, puis lire le
   superbloc ext4 (magie `0xEF53` à 1080), la table des groupes au bloc 1, les
   inodes de 256 octets, et les dates des inodes : `i_mtime` à l'offset 16.
   Les fichiers vivo portent `2009-01-01 00:00`, donc tout ce qui est daté 2026
   a été touché par le porteur.

## Voir aussi

- [`docs/REFERENCE-PORT-S20PLUS.md`](../../docs/REFERENCE-PORT-S20PLUS.md) : la
  mesure complète, les différences et les changements à faire.
- [`docs/BOOT-DIAG.md`](../../docs/BOOT-DIAG.md) : la collecte de preuves sur
  le téléphone, qui reste la seule façon de conclure sur notre bootloop.
