# Le port de référence S20+ (`y2s`) : ce qu'il fait, ce qu'il change

Le propriétaire a fourni un port déjà publié pour le Galaxy S20+ 5G (`y2s`),
par « redminote11tech ». Cette page mesure ce port octet par octet, le compare
à notre build `x1s`, et donne les changements concrets à faire chez nous.

| Item | Valeur |
|---|---|
| Page | <https://pixeldrain.com/u/Ue82KWZf> |
| Fichier | `OriginOS7_A17_y2s_S20Plus_Exynos990_by_redminote11tech.zip` |
| Taille | 5 920 663 078 octets |
| SHA256 | `fa4b7f4ccb4f55ad0094588c01babb159315d6ab31ed7f9d7846a7f363cb21e1` |
| Publié le | 2026-12-07 |
| Entrées ZIP | 98 (répertoire central ZIP64 lu par requêtes Range) |

Ce document décrit un zip tiers, pas notre build. Aucun journal de démarrage du
`y2s` n'a été fourni : le port est publié et il est mesuré, mais son
comportement au démarrage n'est pas documenté ici (§6.4).

## 1. Ce qui a été lu, et ce qui ne l'a pas été

Méthode : requêtes HTTP Range sur `https://pixeldrain.com/api/file/Ue82KWZf`.
Le zip n'a jamais été téléchargé en entier (5,9 Go).

| Partie | Lu | Non lu |
|---|---|---|
| Répertoire central | 100 % (98 entrées, offsets ZIP64) | — |
| `META-INF/.../update-binary` et `updater-script` | 100 % | — |
| `images/boot.img` (61 865 984 o) | 100 % : en-tête, noyau, ramdisk décompressé, `dtb` | — |
| `images/vendor.img.gz` (909 534 871 o) | 720 Mio sur 1 005,4 Mio décompressés : superbloc EROFS, arborescence, tous les petits fichiers en clair | `build.prop` (5 696 o) et `etc/vintf/manifest.xml` (17 795 o), compressés en pclusters, jamais atteints ; `libc.so`, `libselinux.so` |
| `images/system.img.gz` (4 486 410 610 o) | 1 Gio sur 7 061 Mio décompressés : superbloc ext4, **les 21 888 inodes**, l'arborescence de `/` et `/system`, `build.prop` (partiel) | dernière ~6 Gio : contenu de `bin/`, `etc/`, `framework/`, `lib/`, `app/` |

Deux conséquences à garder en tête : le `build.prop` du vendor et le
`target-level` de son `manifest.xml` n'ont pas été lus, et la liste complète des
fichiers envoyés dans `extras/` sur `/data` n'a pas été vérifiée.

## 2. Le zip et l'installeur

Trois images only, toutes en `stored` : `boot.img` (61 865 984 o),
`vendor.img.gz` (909 534 871 o), `system.img.gz` (4 486 410 610 o). Pas de
`super.img`, pas de `product`, `system_ext` ou `odm`.

`update-binary` est un shell de 3 588 octets ; `updater-script` fait 45 octets
(commentaire). Ce qu'il fait, dans l'ordre :

1. lit `ro.product.device` : `y2s*` ou `SM-G986B*`, sinon avertit et continue ;
2. `unzip -p images/boot.img | dd of=$BOOT_DEV bs=4M` ;
3. `unzip -p images/vendor.img.gz | gzip -dc | dd of=/dev/block/mapper/vendor` ;
4. `unzip -p images/system.img.gz | gzip -dc | dd of=/dev/block/mapper/system` ;
5. copie `extras/*` dans `/data/local/s20plus_preload`, chmod 755 ;
6. vide `/data/dalvik-cache` et `/cache/dalvik-cache`.

Il **ne touche pas** à la table `super` : pas de `update_dynamic_partitions`, pas
de `lpmake`, pas d'écriture de `super.img`. Il écrit trois partitions de la
table existante, en flux, sans contrôle de taille avant écriture.

## 3. `boot.img` : le ramdisk de notre `x1s`, plus deux changements

En-tête (version 2, page 2048) :

| Champ | Valeur |
|---|---|
| Taille fichier | 61 865 984 o (59,0 Mio) |
| Noyau | 44 021 776 o à `0x10008000` |
| Ramdisk | 689 490 o à `0x11000000` |
| Second | 0 |
| `dtb` | 340 940 o, adresse de chargement `0x10000000` |
| Nom (champ 16 o) | `SRPSG12A018KU` |
| `cmdline` | `androidboot.hardware=exynos990 loop.max_part=7` |
| `extra_cmdline` | vide |
| `os_version` brut | `0x200001a5` |

Pas de `androidboot.selinux=permissive`, pas de drapeau `verity`,
rien d'autre que la ligne ci-dessus. Le noyau se présente comme
`Linux version 4.19.325-cip119-st3-ArtisanKRNL-v4.0.1`, compilé le
`Sat Oct 17 08:14:57 UTC 2026` : même arbre, même date, même chaîne clang que
le `boot.img` d'ArtisanROM `x1s`. Les octets diffèrent dès le premier octet et
le noyau du port fait **133 120 octets de plus** (44 021 776 contre
43 888 656) : c'est une autre compilation du même arbre, pas le même binaire.

Le ramdisk est un gzip de 1 505 976 octets contenant 8 entrées :

```
-       0 755 debug_ramdisk
-       0 755 dev
-    2549 640 fstab.exynos990
- 1502320 750 init
-       0 755 mnt
-       0 755 proc
-      22 644 prop.default
-       0 755 sys
```

Trois faits mesurés, et ils comptent :

1. **Pas de `init.rc`**, pas de `init.environ.rc`, pas de `init.recovery.*`, pas
   de `init.exynos990.rc`. Le ramdisk ne porte que `init` et un `fstab`. C'est
   un ramdisk « générique » : `init` va lire sa configuration dans
   `/system/etc/init/hw/init.rc` après le montage de `/system`
   (system-as-root).
2. **`init` est identique, octet pour octet, à celui du `boot.img`
   d'ArtisanROM `x1s`** :
   `cbc52cccb51c35e45936894192d6b8caf0802073b682331eb828c3f84db07032`
   (1 502 320 o, mode 0750). Son `.note.android.ident` déclare
   `NT_VERSION = 0x1e`, soit **API 30 (Android 11)**. Le port n'a donc pas
   changé d'`init` : il utilise l'`init` Samsung Android 11 du S20.
3. `prop.default` fait 22 octets et une seule ligne :
   `ro.sf.lcd_density=600`. Le `boot.img` d'ArtisanROM n'a **aucun**
   `prop.default`.

Le `fstab.exynos990` du port (2 549 o) est celui d'ArtisanROM (2 493 o) avec
**deux changements** seulement, `diff` à l'appui :

```diff
 #<src>  <mnt_point>     <type>  <mnt_flags and options> <fs_mgr_flags>
+system	/system	ext4	ro	wait,logical,first_stage_mount
 system	/system	erofs	ro	wait,logical,first_stage_mount
-product	/product	erofs	ro	wait,logical,first_stage_mount
+product	/product	erofs	ro	nofail,logical,first_stage_mount
 vendor	/vendor	erofs	ro	wait,logical,first_stage_mount
 odm	/odm	erofs	ro	wait,logical,first_stage_mount
```

Ces deux lignes s'expliquent par le point suivant : leur `system` est **ext4**
(d'où la ligne `ext4` avant `erofs`), et ils n'écrivent **pas** de `product`
(d'où `nofail`, sinon le premier montage attend indéfiniment une partition qui
n'existe pas).

Le reste du fstab est le fstab Samsung `x1s` inchangé : `prism`, `optics`,
`metadata`, `cache`, `userdata` (f2fs, `checkpoint=fs,length=-20480`), `efs`,
`cpefs`, `misc`, `recovery`, `boot`, `keydata`, `keyrefuge`, vold `sdcard` et
`usb`. Aucune entrée `system_ext`, `avb=`, `verify`, ni `slotselect`.

Comparaison avec notre `boot.img` :

| | Port `y2s` | Notre `boot.img` (ArtisanROM 4.0.2 `x1s`) |
|---|---|---|
| Taille | 61 865 984 (59 Mio) | 67 108 864 (64 Mio) |
| En-tête | v2, page 2048 | v2, page 2048 |
| Noyau | 44 021 776 | 43 888 656 (autre compilation) |
| Ramdisk | 689 490, 8 entrées | 693 377, 7 entrées (pas de `prop.default`) |
| `init` | `cbc52ccc…` | `cbc52ccc…` (identique) |
| `fstab.exynos990` | 2 549 o, `system ext4` + `product nofail` | 2 493 o, `system erofs` + `product wait` |
| Densité | `ro.sf.lcd_density=600` | aucune |
| `dtb` | 340 940 | 340 940 |

## 4. `vendor.img` : un vendor Samsung Android 11 de `y2s`, pas une couche 17

Image EROFS (magie `e2e1f5e0` à l'offset 1024), 1 005,4 Mio
(1 054 269 440 o, 257 390 blocs de 4 Kio).

| Champ du superbloc | Valeur |
|---|---|
| `blkszbits` | 12 (4 Kio) |
| `feature_compat` | `0x7` (checksum + mtime + filtre xattr) |
| `feature_incompat` | `0x1` |
| `inos` | 1 902 |
| `root_nid` | 36 |
| `blocks` | 257 390 |
| `meta_blkaddr` | 0 |
| `build_time` | 1 640 995 200 (`2022-01-01 00:00:00Z`) |
| `uuid` | `469b669df4bd963c1b5b0100f8f7ad45` |
| Nom de volume | vide |

Arborescence de `/` : `apex/ app/ bin/ build.prop(5 696) default.prop(845)
etc/ firmware/ lib/ lib64/ odm→lien overlay/ saiv/ tee/
tima_measurement_info(257) ueventd.rc(13 567)`. `/overlay` contient les RRO
Samsung habituels de `vendor` (`ConnectivityOverlay`, `SoftapOverlay`,
`TetheringOverlay`, `TetheringOverlay_Gsi`,
`framework-res__auto_generated_rro_vendor.apk`).

Propriétés et politique, lues dans des fichiers **en clair** (données en ligne
dans l'inode) :

`/default.prop` (845 o, `hw/ref/vendor-default.prop.s20plus`) :

```
#
# ADDITIONAL VENDOR DEFAULT PROPERTIES
#
ro.vndk.version=30
ro.surface_flinger.has_wide_color_display=true
ro.surface_flinger.has_HDR_display=true
ro.surface_flinger.use_color_management=true
ro.vendor.power.timeslice=100
debug.sf.show_refresh_rate_overlay_render_rate=true
ro.surface_flinger.game_default_frame_rate_override=60
ro.surface_flinger.use_content_detection_for_refresh_rate=false
ro.surface_flinger.enable_frame_rate_override=true
persist.sys.usb.config=mtp,conn_gadget,adb
ro.zygote=zygote64
ro.logd.size.stats=64K
log.tag.stats_log=I
ro.bionic.arch=arm64
ro.bionic.cpu_variant=generic
ro.bionic.2nd_arch=arm
ro.bionic.2nd_cpu_variant=cortex-a15
persist.sys.dalvik.vm.lib.2=libart.so
dalvik.vm.isa.arm64.variant=generic
dalvik.vm.isa.arm64.features=default
dalvik.vm.isa.arm.variant=cortex-a15
dalvik.vm.isa.arm.features=default
```

`/etc/selinux/plat_sepolicy_vers.txt` = **`30.0`** (5 octets,
`hw/ref/vendor-plat_sepolicy_vers.txt`). Ce n'est pas `202604`, ni `7` : c'est
la version de mappage d'Android 11.

`/etc/selinux/vendor_sepolicy_version` = 211 octets, dont :

```
VE=SEPF_SM-G986B_12_0001
HS=d39d98c3051408c417fc69bb1f77122297a254cd081b1f5dfc080d6eda588609
PA=a6c32777c9bd98039bf618b2b1fba4248b45a1deee4693df78ffa9eeb1fd443a
BD=Thu Feb 27 10:17:41 2025
MP=SHA-256
MV=SHA-256
```

`SM-G986B` est le S20+ 5G (`y2s`). La date de build, `Thu Feb 27 2025`, est
celle de notre vendor `x1s` (`Thu Feb 27 09:56:40 KST 2025`) : les deux vendor
sortent de la même fournée Samsung de février 2025.

`/etc/vintf/compatibility_matrix.xml` (3 423 o) : aucune racine
`target-level`, `<vendor-ndk><version>30</version>` et
`<system-sdk><version>29</version>`, 12 HAL **toutes** `optional="true"`
(`android.frameworks.display|scheduler|sensorservice`,
`android.hardware.graphics.composer 2.1`, `android.hidl.allocator|manager|memory|token`,
`android.system.wifi.keystore`, `vendor.samsung.frameworks.codecsolution` AIDL,
`vendor.samsung.frameworks.security.dsms`,
`vendor.samsung.frameworks.security.ucm.crypto`).

`/etc/selinux` ne contient **aucune politique précompilée** : `plat_pub_versioned.cil`
(954 205 o), `vendor_sepolicy.cil` (1 470 342 o), `vendor_file_contexts`
(115 305 o), `vendor_hwservice_contexts` (10 970 o), `vendor_mac_permissions.xml`
(244 061 o), `vendor_property_contexts` (11 508 o), `vendor_seapp_contexts`
(6 358 o), `vendor_service_contexts` (3 388 o), `vndservice_contexts` (663 o),
`selinux_denial_metadata` (1 459 o), `sk/`. C'est la même situation que notre
vendor actuel : `init` n'a rien à charger de précompilé et doit compiler.

Conclusion du §4, en une ligne : **le vendor du port est un vendor Samsung
Android 11 de `y2s`, frère du nôtre, avec VNDK 30, une matrice sans
`target-level`, et aucune politique précompilée.** Ce port ne remplace pas la
couche matérielle par une couche Android 17. Il ne « corrige » donc pas le
`target-level`.

## 5. `system.img` : une image **ext4**, pas EROFS

C'est le fait le plus important du dossier. À l'offset 1024 on ne trouve pas la
magie EROFS `e2e1f5e0` mais le superbloc ext4 : `53 ef` (magie `0xEF53`) à
l'offset 1080.

| Champ ext4 | Valeur |
|---|---|
| Nom de volume | `system` (monté sur `/` au dernier montage) |
| Blocs | 1 851 970 × 4 096 = 7 585 669 120 o (7,06 Gio) |
| Inodes | 21 888, taille 256 o, 384 par groupe |
| Blocs libres | 5 293 (soit 21 Mio : l'image est **pleine**) |
| Inodes libres | 151 |
| Fonctionnalités | `ext_attr dir_index filetype extent flex_bg sparse_super large_file huge_file uninit_bg dir_nlink extra_isize` |
| Journal | **aucun** ; pas de `metadata_csum`, pas de `64bit` |
| Créée | `Mon Oct 19 19:26:06 2026` |
| Dernier montage | `Sun Dec 6 09:11:56 2026`, 33 montages |
| Dernière écriture | `Sun Dec 6 09:25:43 2026` |
| État | `not clean` |

Cette combinaison de fonctionnalités, sans journal, est celle de
`make_ext4fs` : l'image a été construite depuis une arborescence, pas depuis
une partition de téléphone.

Racine de l'image, telle que lue (les dates sont celles des inodes) :

```
  2 40755  4096 2026-10-19 19:26 .
 11 40700 16384 2026-10-19 19:26 lost+found
 12 40755  4096 2009-01-01 apex
 13 120777    11 2009-01-01 bin -> /system/bin
 14 40755  4096 2009-01-01 bootstrap-apex
 22 120777    11 2009-01-01 etc -> /system/etc
 23 40755  4096 2009-01-01 factory
 24 120777    16 2009-01-01 init -> /system/bin/init
 25 100750   621 2009-01-01 init.environ.rc
 26 100750  8033 2009-01-01 init.vivo.common.rc
 27 100750 125063 2009-01-01 init.vivo.rc
 28 100750  3621 2009-01-01 init.vivo.soc.rc
 50 120755    15 2009-01-01 product -> /system/product
 55 40755  4096 2026-12-04 17:02 system
... /system_dlkm /system_ext /vendor /tmp : entrées sans inode lisible
```

Deux remarques. **Les fichiers vivo gardent la date `2009-01-01 00:00`** (date
de reproductibilité de la build vivo) : tout ce qui porte une date 2026 a été
touché par le porteur. Et la racine porte à la fois la « ferme de liens »
(`bin`, `etc`, `init`, `product` → `/system/...`) et un vrai répertoire
`/system` : la racine de l'image est un rootfs, l'arborescence réelle est dans
`/system/`.

`/system`, lu en entier (noms et dates) :

```
 55 40755   4096 2026-12-04 17:02 .
 56 40755   4096 2009-01-01 apex
 98 40755   4096 2026-12-04 18:05 app
1013 40751  16384 2026-12-06 09:25 bin
393 100600  21689 2026-12-04 17:02 build.prop
1568 40755  4096 2009-01-01 custom
1837 40755  8192 2009-01-01 etc
... fonts framework lib lib64 media priv-app product res
    system_dlkm system_ext usr vendor vendor_overlay vgc-common xbin
```

- `/system/build.prop` : 21 689 octets, mode 0600, écrit le
  **2026-12-04 17:02**. Une ligne de son contenu a été lue :
  `ro.sf.lcd_density=600`. Le reste du fichier se trouve après la fenêtre de
  1 Gio et n'a pas été lu : `ro.product.device`, `ro.build.fingerprint` et
  `ro.vendor.*` restent inconnus.
- `/system/app` : 2026-12-04 18:05. Les `oat/arm64/` des applications portent
  des dates du **2026-12-04 18:48-18:49** avec des fichiers `.odex`, `.vdex` et
  `.art` (par exemple `AppBehaviorEngine.odex` 1 491 424 o,
  `BBKLauncher2.odex` 8 544 304 o, `AccessibilityEnhance.odex` 118 432 o).
  L'image contient donc du code **précompilé**.
- `/system/bin` : 2026-12-06 09:25.
- `/system/system_ext` et `/vendor`, `/system_dlkm`, `/tmp` existent comme
  répertoires vides à la racine : le port ne livre **aucune** de ces
  partitions. Leur contenu, s'il existe, n'est pas dans la fenêtre lue.
- `/system/vendor_overlay` existe (répertoire) ; son contenu n'a pas été lu.
- Aucun fichier `*.rc` propre au S20+ n'a été vu dans la fenêtre lue, et aucun
  mécanisme d'installation des `extras/` n'a été trouvé. Le port range ces
  fichiers dans `/data/local/s20plus_preload` ; le programme qui les installe
  n'est pas identifié.

## 6. Pourquoi ce port démarre, alors que notre image ne démarre pas

### 6.1 Ce que le diagnostic actuel affirme

`docs/VENDOR-LEVEL.md` §5 et `docs/VENDOR.md` §6 concluent : notre vendor
déclare Android 11 / SDK 30 / `target-level="4"`, Android 17 ne livre plus de
matrice pour ce niveau, la vérification VINTF échoue, donc le téléphone ne
démarre pas ; il faut un vendor reconstruit (`target-level` 7 ou 202604).

### 6.2 Ce que les octets du port disent

Le vendor du port est **de la même génération que le nôtre** : Android 11,
`ro.vndk.version=30`, `plat_sepolicy_vers.txt` = `30.0`, matrice sans
`target-level`, `vendor_sepolicy_version` de février 2025. Aucun des deux
vendor n'est au niveau 7. Et pourtant le port est publié comme démarrant.

Donc : **le `target-level` n'est pas, à lui seul, la cause du bootloop.**
C'est une conclusion par la mesure, pas une théorie : deux vendor de même
niveau, l'un publié comme fonctionnel, l'autre désigné comme la cause de notre
échec. Notre diagnostic nommait la mauvaise cause, ou une cause secondaire.

### 6.3 Ce que le port fait différemment, et qui peut expliquer le démarrage

Trois différences de structure, chacune vérifiée :

1. **Le `system` est ext4**, pas EROFS. Chaîne : `make_ext4fs` applique les
   `file_contexts` à la construction, l'`init` Android 11 du ramdisk monte un
   ext4 sans configuration supplémentaire, et le fstab du port a la ligne
   `system ext4` en premier. Notre build reconstruit un EROFS avec
   `-zlz4hc --mount-point=/system --file-contexts`, une chaîne que le port
   n'emprunte pas du tout.
2. **Un seul `system`, pas de `product`, `system_ext` ni `odm` écrits.** Le port
   écrit trois partitions (`boot`, `vendor`, `system`) et laisse la table
   `super` telle quelle. Notre zip écrit un `super.img` complet de 9 000 Mio
   avec cinq partitions. La `fstab` d'ArtisanROM n'a **aucune entrée
   `system_ext`** : chez nous, `system_ext` (357 175 296 o) est écrit mais
   aucun `fstab` ne le monte.
3. **Le `boot.img` est celui d'`x1s` réutilisé**, avec le même `init`
   (identique au nôtre) et un `fstab` modifié pour tolérer ce qui manque
   (`product` en `nofail`). Le port n'ajoute ni `androidboot.selinux=permissive`
   ni drapeau AVB.

Autrement dit, le port ne fait pas mieux que nous sur VINTF, sur SELinux ou sur
le noyau : **il en fait moins.** Il ne reconstruit pas la couche système, il
l'emballe dans un ext4 avec la ferme de liens de la racine, et il ne touche ni
à la table `super` ni à `odm`.

### 6.4 La réserve, et elle est grande

Rien ici ne prouve que le port démarre. Ce qui est mesuré : une image ext4
« not clean », 33 montages, une dernière écriture le 2026-12-06 09:25, et des
`.odex`/`.vdex`/`.art` datés du 2026-12-04 18:48 sous `/system/app`. Cela
montre que l'arborescence a été manipulée le 4 et le 6 décembre, et qu'un
compilateur ART a produit du code pour elle. Cela ne montre pas un
`sys.boot_completed=1` sur un `y2s`. Aucun `logcat`, aucun `last_kmsg`, aucune
`recovery.log` du port n'a été fourni.

## 7. Les différences concrètes, et le changement à faire chez nous

Par ordre de valeur. Chaque ligne dit quoi changer, et le risque.

| # | Différence mesurée | Changement dans notre dépôt | Risque |
|---|---|---|---|
| 1 | Le `system` du port est **ext4** ; le nôtre est EROFS reconstruit | Garder EROFS (nos labels sont vérifiés) mais **ajouter la ligne `system /system ext4 ro wait,logical,first_stage_mount` avant la ligne `erofs`** dans le ramdisk du `boot.img` : un montage raté de plus, un chemin de secours en plus | Faible. Coût : une tentative de montage. À faire dans un `boot.img` reconstruit, donc AVB et taille à contrôler |
| 2 | Le port ne livre **ni `product`, ni `system_ext`, ni `odm`** | Décider : soit fusionner `product` + `system_ext` dans `system` (gain 373 + 341 Mio, et `product` en `nofail`), soit **monter `system_ext`** en ajoutant son entrée `fstab`. Aujourd'hui nous écrivons 357 Mio que rien ne monte | Moyen. La fusion casse les chemins `/product` et `/system_ext` si le framework vivo les attend ; le port s'en sort par la ferme de liens de sa racine |
| 3 | Le `fstab` du port passe `product` en **`nofail`** | Passer `product` en `nofail` dans notre `fstab`, pour qu'une `product` absente ou illisible ne bloque pas le premier montage | Faible. Une `product` absente donne un système amputé, mais qui démarre |
| 4 | Le port **ne réécrit pas la table `super`** : trois `dd` en flux | Garder `super.img` (notre approche est plus sûre : une seule écriture, contrôle de taille) **mais** ajouter, comme le port, un `dd` de secours par partition quand `mapper/<p>` existe déjà | Moyen. Deux chemins d'écriture à maintenir ; ne pas activer par défaut |
| 5 | Le diagnostic « `target-level` 4 = bootloop » est **contredit** | Réécrire `docs/VENDOR-LEVEL.md` §5 et `docs/VENDOR.md` §6 : le niveau VINTF n'est pas prouvé fatal. Le remplacement du vendor redevient une **voie de repli**, pas la première étape | Faible côté code, élevé côté crédibilité : ces deux pages sont la base du plan actuel |
| 6 | `plat_sepolicy_vers.txt` du vendor = **`30.0`** | Vérifier sur notre arbre vivo que `/system/etc/selinux/mapping/30.0.cil` existe. `docs/SEPOLICY-VENDOR.md` §1 affirme que la version lue est `202604` : `init` se sert de **celle du vendor** pour choisir `mapping/<ver>.cil` | Élevé si le fichier manque : `init` compile puis échoue en `FATAL` (`Unable to open SELinux policy`) |
| 7 | Densité **600 dpi** posée dans `prop.default` du ramdisk | Poser `ro.sf.lcd_density=600` dans un `prop.default` du ramdisk, ou dans `system/build.prop` | Faible. Le S20 est aussi 1440×3200 ; l'échelle d'interface change |
| 8 | Le port utilise un noyau **différent** (même arbre, +133 120 o) | **Ne pas copier** ce noyau : il est compilé pour `y2s`. Garder `boot.img` d'ArtisanROM `x1s`, et noter que sa date de compilation est identique | Élevé si on copie : `dtb`, `RKP` et pilotes sont liés au modèle |
| 9 | Les `extras/` sont installés **au premier démarrage** depuis `/data/local/s20plus_preload` | Ne pas préinstaller nos APK dans `product` avant le premier démarrage réussi : les poser après, par le même principe (dossier sur `/data`), pour qu'un APK fautif ne bloque pas le boot | Moyen. Le programme d'installation du port n'a pas été identifié ; il faudrait écrire le nôtre |
| 10 | L'image du port contient du code **précompilé** (`oat/arm64/*.odex/.vdex/.art`) | Optionnel : ne pas précompiler. Le premier démarrage sera plus long, mais il dépendra moins du compilateur ART du téléphone | Faible |

Priorité recommandée, dans cet ordre : **6** (vérification de `mapping/30.0.cil`,
c'est la seule ligne qui peut tuer le boot sans trace), puis **1** et **3**
(deux lignes de `fstab`, coût quasi nul), puis **2** (décider du sort de
`system_ext`), puis **5** (corriger le dossier), puis le reste.

## 8. Ce qui reste incertain

- **Ni notre image ni le port `y2s` n'ont de journal de démarrage** : les deux
  affirmations sont du même ordre.
- `build.prop` et `manifest.xml` du vendor n'ont pas été lus (compressés, hors
  de la fenêtre lue). Le `target-level` exact du vendor du port est donc
  inconnu : entre 4 et 5, dans tous les cas très en dessous de 7.
- Le contenu de `system/bin`, `system/etc`, `system/framework` et
  `system/lib64` du port n'a pas été lu : les correctifs réels (propriétés,
  services désactivés, HAL retirés) peuvent s'y trouver.
- Le mécanisme d'installation des `extras/` n'est pas identifié.
- La valeur `plat_sepolicy_vers.txt` de **notre** vendor `x1s` n'a pas été
  relue ici : elle est supposée à `30.0` par analogie avec `y2s`, pas mesurée.
- Nous n'avons toujours pas de journal de notre propre échec (`pstore`,
  `last_kmsg`, `logcat`) : sans lui, la cause de notre bootloop reste une
  hypothèse, et ce document ne fait que retirer la plus mauvaise des causes
  possibles.

## Voir aussi

- [`hw/ref/reference-port.md`](../hw/ref/reference-port.md) : les fichiers tirés
  du port, avec leur provenance et leur empreinte.
- [`VENDOR-LEVEL.md`](VENDOR-LEVEL.md) : les valeurs brutes de notre vendor.
- [`SEPOLICY-VENDOR.md`](SEPOLICY-VENDOR.md) : l'empreinte de la précompilée.
- [`BOOT-DIAG.md`](BOOT-DIAG.md) : la collecte de preuves sur le téléphone.
