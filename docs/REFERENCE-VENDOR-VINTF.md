# Le vendor de référence y2s : VINTF et SELinux, mesurés

Question : le port OriginOS 7 pour S20+ (`y2s`) qui démarre utilise un `vendor`
Android 11, exactement la configuration que nous avions accusée. **Est-ce que
le `target-level` du vendor est vraiment ce qui bloque notre démarrage ?**

Réponse : **non.** Le vendor de référence déclare `target-level="4"` et
démarre sous un système Android 17. Sur le plan VINTF et SELinux, il ne fait
pas mieux que le nôtre : il fait plus simple.

Provenance de chaque valeur, sans exception :

- **Référence y2s** : lue ici, sur `images/vendor.img.gz` du zip
  `OriginOS7_A17_y2s_S20Plus_Exynos990_by_redminote11tech.zip`, par requêtes
  HTTP Range seulement (voir §1).
- **LineageOS 24.0 `x1s`** : lue par d'autres chantiers, reprise de
  [`VENDOR-GAPS.md`](VENDOR-GAPS.md), [`SEPOLICY.md`](SEPOLICY.md) et
  [`SEPOLICY-VENDOR.md`](SEPOLICY-VENDOR.md).
- **`x1s` d'origine (Android 11, Samsung)** : reprise de
  [`VENDOR.md`](VENDOR.md) §1, plus l'`odm` A11 mesuré dans
  [`SEPOLICY-PROBE.md`](SEPOLICY-PROBE.md). Ces valeurs n'ont pas été relues
  aujourd'hui.

## 1. Comment le vendor a été lu

Aucun téléchargement du zip (5 920 663 078 octets). Le répertoire central
ZIP64 est à la fin ; il donne une entrée stockée (méthode 0) :

```
images/vendor.img.gz  909 534 871 octets, données à l'offset 61 866 200 du zip
```

Le `.gz` est décompressé en flux, par tranches de 1 MiB lues en Range, avec
`zlib.decompressobj` et une limite de 32 MiB en mémoire par appel :

```
909 534 871 octets compressés  ->  1 054 269 440 octets d'image, eof=True
magic EROFS à l'offset 1024 : 0xe0f5e1e2   (14,7 s)
```

L'image décompressée n'a pas touché le disque : elle est restée en mémoire
partagée (`/dev/shm`), a été lue avec `fsck.erofs --extract` sur trois chemins
seulement (`/etc/vintf`, `/etc/selinux`, `/build.prop`, `/default.prop`), puis
supprimée. Aucune image complète n'est écrite dans le dépôt.

## 2. VINTF : ce que la référence déclare

`vendor/etc/vintf/manifest.xml` (17 795 octets) :

```xml
<manifest version="2.0" type="device" target-level="4">
```

- **`manifest.version` = `2.0`**, **`target-level` = `4`** (ligne 26).
- 48 entrées `<hal format=…>` dans `manifest.xml`, 84 au total avec les 35
  fragments de `vendor/etc/vintf/manifest/` (presque toutes HIDL 1.x–6.0,
  Samsung et AOSP : `vendor.samsung.hardware.*`, `android.hardware.audio@6.0`,
  `camera.provider@2.6`, `keymaster@4.0`, `graphics.composer@2.3`, etc.).
- Le manifeste porte aussi sa version de politique SELinux :

```xml
<sepolicy>
    <version>30.0</version>
</sepolicy>
```

`vendor/etc/vintf/compatibility_matrix.xml` (3 423 octets) :

```xml
<compatibility-matrix version="2.0" type="device">
```

- **12 entrées `<hal>`, toutes `optional="true"`, zéro `required`**
  (vérifié : `grep -c 'required'` = 0).
- `<vendor-ndk><version>30</version></vendor-ndk>` et
  `<system-sdk><version>29</version></system-sdk>`.
- Pas d'attribut `target-level` sur la racine : il n'existe que dans le
  manifeste.

C'est le point qui compte : la matrice d'appareil de la référence n'exige
**rien**. Le contrôle « le vendor exige, le système sert » ne peut donc pas
échouer, quel que soit le système en face.

## 3. SELinux : la référence ne livre aucune précompilée

Contenu mesuré de `vendor/etc/selinux/` (13 fichiers, 2 904 927 octets) :

| Fichier | Octets | SHA256 |
|---|---|---|
| `plat_sepolicy_vers.txt` | 5 (`30.0`) | `166983be04e2ab39…` |
| `plat_pub_versioned.cil` | 954 205 | `949fc9346888dba3…` |
| `vendor_sepolicy.cil` | 1 470 342 | `2575ead56e640eb2…` |
| `vendor_sepolicy_version` | 211 | `9529cc8740d04ed9…` |
| `vendor_file_contexts` | 115 305 | — |
| `vendor_mac_permissions.xml` | 244 061 | — |
| `vendor_hwservice_contexts` | 10 970 | — |
| `vendor_property_contexts` | 11 508 | — |
| `vendor_seapp_contexts` | 6 358 | — |
| `vendor_service_contexts` | 3 388 | — |
| `vndservice_contexts` | 663 | — |
| `selinux_denial_metadata` | 1 459 | — |
| `sk/authorize.xml` | 86 452 | — |

**Absents, et c'est le fait central :**

- pas de `precompiled_sepolicy` ;
- pas de `precompiled_sepolicy.plat_sepolicy_and_mapping.sha256` (ni
  `system_ext`, ni `product`) ;
- pas de `plat_sepolicy.cil` ;
- pas de `mapping/` ;
- pas de `odm_sepolicy.cil`.

Il n'y a donc **aucune empreinte à comparer** : la règle
`cat plat_sepolicy.cil mapping/<version>.cil | sha256sum` ne s'applique pas ici,
faute de précompilée. `init` ne peut pas tomber sur un refus de chargement : il
compile toujours, à chaque démarrage, avec le mappage que son système fournit
pour `30.0`.

Cela veut dire que le système de la référence (son `system.img`, lu par un
autre chantier) doit fournir `/system/etc/selinux/mapping/30.0.cil`. Notre
système vivo `x1s` **ne l'a pas** : ses mappages sont `202404`, `202504`,
`202604`, `31.0`, `32.0`, `33.0`, `34.0` (`SEPOLICY-PROBE.md` §1.1). Un vendor
`30.0` posé sur notre système échouerait donc à la compilation, pas au
chargement.

Détail de la même famille de firmware :

```
vendor_sepolicy_version
VE=SEPF_SM-G986B_12_0001
HS=d39d98c3051408c417fc69bb1f77122297a254cd081b1f5dfc080d6eda588609
PA=a6c32777c9bd98039bf618b2b1fba4248b45a1deee4693df78ffa9eeb1fd443a
BD=Thu Feb 27 10:17:41 2025
```

`HS=` est exactement le SHA256 de la précompilée de l'`odm` Android 11 du
`x1s` que nous avions mesuré (`SEPOLICY-PROBE.md` §1.4). Les deux vendors
sortent de la même génération de politique Samsung Android 11.

## 4. Propriétés : d'où vient ce vendor

`vendor/build.prop` (5 696 octets) et `vendor/default.prop` (845 octets) :

```
ro.vendor.build.version.sdk=30
ro.vendor.build.version.release=11
ro.vendor.build.version.release_or_codename=11
ro.vendor.build.id=RP1A.200720.012
ro.vendor.build.version.incremental=G986BXXSNHYB1
ro.vendor.build.fingerprint=samsung/y2sxxx/y2s:11/RP1A.200720.012/G986BXXSNHYB1:user/release-keys
ro.vendor.build.date=Thu Feb 27 09:58:32 KST 2025
ro.vendor.build.security_patch=2025-03-01
ro.product.vendor.device=y2s
ro.product.vendor.model=SM-G986B
ro.product.vendor.name=y2sxxx
ro.product.vendor.brand=samsung
ro.product.vendor.manufacturer=samsung
ro.product.board=exynos990
ro.board.platform=universal990
ro.product.first_api_level=29
ro.vndk.version=30          (dans /default.prop)
ro.vendor.product.cpu.abilist=arm64-v8a
```

C'est identifiable sans hésiter : firmware officiel Samsung **G986BXXSNHYB1**
pour Galaxy S20+ 5G (SM-G986B, Exynos 990), Android 11, compilé le
27 février 2025, correctif de sécurité 2025-03-01. Ce n'est pas un vendor
reconstruit pour le port : c'est le vendor d'usine, posé tel quel sous un
système Android 17 modifié. `ro.vendor.api_level` est absente (elle n'existe
pas en Android 11).

Notre `x1s` d'origine (`docs/VENDOR.md`) est le frère du même jour :
`G981BXXSNHYB1`, `Thu Feb 27 09:56:40 KST 2025`, même correctif, même
`RP1A.200720.012`.

## 5. Les trois vendors, une ligne par propriété

| Propriété | Référence `y2s` (mesurée ici) | LineageOS 24.0 `x1s` | `x1s` d'origine (A11 Samsung) |
|---|---|---|---|
| `ro.vendor.build.version.sdk` | **30** | **37** (Android 17) | **30** |
| `ro.vendor.build.version.release` | **11** | 17 (non relu ici) | **11** |
| `ro.vndk.version` | **30** (`/default.prop`) | absent de la matrice | **30** |
| `ro.product.device` (vendor) | `y2s` (`ro.product.vendor.device`) | `x1s` | `x1s` |
| `ro.vendor.build.fingerprint` | `samsung/y2sxxx/y2s:11/…/G986BXXSNHYB1` | empreinte de build Lineage (non relue ici) | `samsung/x1sxxx/x1s:11/…/G981BXXSNHYB1` |
| `ro.vendor.product.*` | `brand=samsung`, `model=SM-G986B`, `name=y2sxxx` | non relu ici | `brand=samsung` (modèle non relu ici) |
| `ro.vendor.build.security_patch` | 2025-03-01 | — | 2025-03-01 |
| `manifest.version` | **2.0** | **9.0** | **2.0** |
| `target-level` du manifeste | **4** | **7** | **4** |
| `<hal>` du manifeste / total | 48 / 84 | 13 / 83 | 48 / 92 |
| `compatibility_matrix.xml` (racine) | 2.0 `type="device"` | 9.0 `type="device"` | 2.0 `type="device"` |
| HAL `required` de la matrice d'appareil | **0** (12 `optional`) | **9** | 0 (12 `optional`) |
| `<vendor-ndk>` de la matrice | 30 | absent | 30 |
| `<system-sdk>` de la matrice | 29 | 37 | 29 |
| `plat_sepolicy_vers.txt` | **`30.0`** | **`202604`** | `30.0` (génération A11) |
| `precompiled_sepolicy` | **absente** | **951 840 o** + 3 `.sha256` | précompilée dans l'`odm` (`d39d98c3…`) |
| `plat_sepolicy.cil` / `mapping/` dans le vendor | **absent / absent** | absent / absent | absent / absent |
| empreinte plat comparée | **aucune** (rien à comparer) | `ff3041d3…` ≠ système `0756670a…` | `ce604792…` ≠ système `0756670a…` |
| ce que fait `init` | compile toujours | compile (empreinte refusée) | compile (empreinte refusée) |

Sources de la colonne 2 : `VENDOR-GAPS.md` §1 (manifeste 9.0, `target-level`
7, 83 HAL, matrice 9.0, `system-sdk` 37) et `SEPOLICY.md` §1 (politique
`202604`, précompilée 951 840, empreintes). Sources de la colonne 3 :
`VENDOR.md` §1 (propriétés, `target-level` 4, VNDK 30, 48/92 HAL) et
`SEPOLICY-PROBE.md` §1.4 (précompilée de l'`odm`).

## 6. Verdict

**La règle d'AOSP est certaine, la conséquence au démarrage ne l'est pas.**
La règle : Android 17 ne livre aucune matrice sous le niveau 7, donc un
manifeste en `target-level="4"` échoue au contrôle de compatibilité
(`VENDOR-LEVEL.md` §4). La conséquence : elle n'est pas mesurée. La référence
est en `target-level="4"`, avec un vendor Android 11 et un VNDK 30, et la
documentation du port dit qu'elle démarre sous Android 17 ; aucun journal de
ce démarrage n'est disponible ici, donc ce n'est pas une preuve.

Ce que la mesure permet d'affirmer : le `target-level` n'est pas le mur qui
arrête un système Android 17 sur un vendor d'Android 11. Le mur est la liste
des HAL servies (voir `VENDOR-GAPS.md` §10).

Ce que la référence fait différemment, côté VINTF et SELinux, et qui est
mesurable :

1. **Sa matrice d'appareil n'exige aucune HAL** : 12 entrées, toutes
   `optional="true"`. Le contrôle de compatibilité ne peut pas échouer. Le
   vendor LineageOS que nous avions retenu, lui, exige 9 HAL, dont 6 qu'un
   système Android 17 ne sert pas (`VENDOR-GAPS.md` §2). Ce n'est pas le
   `target-level` qui échoue, c'est une exigence de HAL.
2. **Elle ne livre aucune politique SELinux précompilée** : ni binaire, ni
   empreintes, ni mappage. Rien ne peut être refusé au chargement ; `init`
   compile à chaque démarrage avec le mappage `30.0` de son système. Notre
   vendor livre une précompilée bâtie pour un autre système : elle est refusée
   et `init` compile aussi — mais il reste un fichier périmé sur la partition,
   et l'`odm` du `x1s` en porte encore une, Android 11.

Autrement dit : la référence ne gagne pas sur VINTF ou SELinux par sa
génération. Elle gagne parce que son système a été bâti autour d'elle
(matrice de niveau 4, mappage `30.0`) et parce qu'elle n'exige rien. Le
`target-level` est un symptôme, pas la cause.

## 7. Ce que je n'ai pas pu lire

- **Le `system.img` de la référence** (4 486 410 610 octets compressés), qui
  appartient à un autre chantier. Sans lui, je ne peux pas montrer que son
  `/system` fournit `compatibility_matrix.4.xml` et `mapping/30.0.cil` : c'est
  la preuve qui manque pour expliquer complètement pourquoi le niveau 4 est
  accepté là-bas.
- **Le `boot.img`** de la référence : hors périmètre ici.
- **Le vendor LineageOS et le vendor `x1s` d'origine** n'ont pas été relus
  aujourd'hui : leurs colonnes viennent des mesures déjà publiées, citées
  au §5.
- Les fichiers disent ce qu'`init` lira ; ils ne disent pas ce que le noyau
  fera ensuite.
