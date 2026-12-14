# Le `vendor` : ce qui bloque, ce qui le remplace

Le port garde le `vendor` Samsung pour faire tourner le système vivo Android 17.
Ce document mesure ce `vendor`, dit ce qu'Android 17 exige, donne les sources
possibles, compare les voies et recommande une seule.

Tout ce qui suit a été mesuré le 2026-12-12 en extrayant les images. Les mesures
portent sur les fichiers de ce document.

Ce document-ci tranche : il compare les sources et recommande une voie. Les
valeurs brutes, ligne par ligne, sont dans [`VENDOR-LEVEL.md`](VENDOR-LEVEL.md)
(sections 0 à 5). Là où les deux documents se répètent, les chiffres sont les
mêmes : ils viennent des mêmes images.

## 1. Le `vendor` actuel, mesuré

Source : `OriginOS7-base-x1s.zip` de la release `base-v1.0.0`
(938 658 219 octets), qui contient `vendor.img` et `odm.img` en clair.

```sh
unzip -o OriginOS7-base-x1s.zip vendor.img odm.img -d work/current
# vendor.img 1 072 431 104 octets, sha256 1c08aef3...8c321a2
# odm.img       540 672 octets, sha256 3036ebe2...3c8fdad
work/local/usr/bin/fsck.erofs --extract=work/x/current-vendor work/current/vendor.img
```

Les deux images sont EROFS (LZ4, blocs de 4 KiB).

| Valeur | `vendor` actuel (ArtisanROM Aether 4.0.2) |
|---|---|
| `ro.vendor.build.version.sdk` | **30** |
| `ro.vendor.build.version.release` | 11 |
| `ro.vendor.build.id` | `RP1A.200720.012` |
| `ro.vendor.build.version.incremental` | `G981BXXSNHYB1` |
| `ro.vendor.build.fingerprint` | `samsung/x1sxxx/x1s:11/RP1A.200720.012/G981BXXSNHYB1:user/release-keys` |
| `ro.vendor.build.security_patch` | 2025-03-01 |
| `ro.vendor.build.date` | `Thu Feb 27 09:56:40 KST 2025` |
| manifeste VINTF | `<manifest version="2.0" type="device" target-level="4">` |
| `ro.vndk.version` | **30** |
| `lib/vndk` | présent |
| entrées `<hal>` (manifeste seul / avec fragments) | 48 / 92 |
| APEX Samsung dans `vendor/apex` | 5 (authfw, face, fingerprint, camera unihal, wifi broadcom) |
| taille de la partition | 1 072 431 104 octets |

Le diagnostic est donc confirmé : **un `vendor` Android 11, SDK 30,
target-level 4**, avec le VNDK 30. Le patch de sécurité est récent
(2025-03-01), mais la génération de l'image ne l'est pas.

`odm.img` (540 672 octets, 10 fichiers) ne contient que des propriétés et une
politique SELinux précompilée Android 11 :

```
odm/etc/build.prop
odm/etc/selinux/precompiled_sepolicy
odm/etc/selinux/precompiled_sepolicy.plat_sepolicy_and_mapping.sha256
...
```

## 2. Ce qu'exige Android 17

Le niveau VINTF de chaque version Android est écrit dans libvintf :

```cpp
// system/libvintf/include/vintf/Level.h, branche android17-release
O = 1, O_MR1 = 2, P = 3, Q = 4, R = 5,
S = 6, T = 7, U = 8,
V = 202404, B = 202504, C = 202604, D = 202704,
```

`T` = Android 13 = **7**. Le dépôt du framework Android 17 embarque les
matrices suivantes :

```
# hardware/interfaces/compatibility_matrices/Android.bp, android17-release
SYSTEM_MATRIX_DEPS_A17 = [ 7, 8, 202404, 202504, 202604, device.xml ]
```

7 est donc la plus ancienne matrice livrée par le framework Android 17, et la
matrice de niveau 4 n'est plus livrée. Cela ne veut pas dire qu'un `vendor` de
niveau 4 ne démarre pas : c'est `checkvintf` qui refuse la paire, et ce contrôle
n'est pas sur le chemin de `init`. La référence `y2s` démarre avec un `vendor`
de niveau 4 (`REFERENCE-VENDOR-VINTF.md` §6).

Ce que fait `checkDeprecation()`, dans `system/libvintf/VintfObject.cpp` :

```cpp
// matrices whose level == deviceLevel
if (targetMatrices.empty()) {
    *error = "Cannot find framework matrix at FCM version " + to_string(deviceLevel) + ...
    return NAME_NOT_FOUND;
}
```

Le contrôle échoue donc avec `Cannot find framework matrix at FCM version 4`.
Il ne retient que les matrices du niveau exact, et le remplissage d'une matrice
sans attribut `level` se fait plus tard, dans `CompatibilityMatrix::combine()`
(`CompatibilityMatrix.cpp:348-352`) : c'est pourquoi la matrice de niveau 4 du
port doit porter `level="4"`. Les matrices d'un niveau **supérieur** à
l'appareil, elles, sont ajoutées en option (`addAllAsOptional`), d'où le fait
qu'un `vendor` de niveau 7 reste valide sur un système 17.

Correction sur le VNDK, pour rester exact : le VNDK est déprécié depuis
AOSP 15, mais notre système est en Android 17 et les APEX VNDK **30 à 34
restent livrés** pour les `vendor` existants (`packages/modules/vndk/apex/Android.bp` sur `main`). Le VNDK 30 du
`vendor` actuel n'est donc pas le premier blocage. Le niveau 4 n'en est pas un
non plus : le premier blocage mesuré est le lien des HAL, que l'APEX VNDK 30
traite (`VNDK-APEX.md`, préflight `C15`), puis les interfaces que le framework
17 demande et que ce vendor ne sert pas.

## 3. Source stock Android 13 pour SM-G980F

### Ce qui existe

| Item | Valeur |
|---|---|
| Build | `G980FXXSNHYB1` (CSC `G980FOXMNHYB1`, OXM multi-CSC, XEF inclus) |
| Version | One UI 5.1, Android 13, SDK 33 |
| Patch de sécurité | 2025-03-01 |
| Bootloader | bit `N` (23), pas de retour en arrière possible |
| Taille annoncée | 6,9 Go (SamFW) ; 7 412 218 216 octets (archive.org) |

Liens :

| Hôte | Lien | Contrainte |
|---|---|---|
| archive.org (miroir tiers, même build) | <https://archive.org/download/fwatlas-samsung-sm-g980f-g980fxxsnhyb1/SM-G980F_G980FXXSNHYB1_G980FOXMNHYB1.zip> | aucun compte, HTTP Range, reprise `-C -` |
| SamFW | <https://samfw.com/firmware/SM-G980F/XEF/G980FXXSNHYB1> | lien généré au clic, 2 h de validité |
| SamFrew | <https://samfrew.com/download/Galaxy__S20__/bh3j/XEF/G980FXXSNHYB1/G980FOXMNHYB1> | captcha, pas de reprise |
| SamMobile | <https://www.sammobile.com/samsung/galaxy-s20/firmware/SM-G980F/XEF/download/G980FXXSNHYB1/1913349/> | compte obligatoire |
| Samsung FUS | `samloader-rs` / Bifrost | outil, pas de lien direct |

Métadonnées lues sur archive.org le 2026-12-12
(`https://archive.org/metadata/fwatlas-samsung-sm-g980f-g980fxxsnhyb1`), et non
recopiées d'un forum :

```
SM-G980F_G980FXXSNHYB1_G980FOXMNHYB1.zip  7412218216  md5 6e77df8acde092389c5489f82a98338d
                                                      sha1 f81ae5f8a600b1c40ebae50cb913401271e9084f
6 fichiers dans le zip
```

### Structure de l'AP : le `vendor` n'est pas un fichier

Liste des entrées de l'AP tar de ce build :

```
boot.img.lz4  recovery.img.lz4  dtbo.img.lz4  super.img.lz4 (5,5 Go)
userdata.img.lz4  vbmeta.img.lz4  vbmeta_samsung.img.lz4
dqmdbg.img.lz4  misc.bin.lz4  meta-data/fota.zip
```

Il n'y a **ni `vendor.img.lz4` ni `odm.img.lz4`** : sur ce téléphone à
partitions dynamiques, `vendor` et `odm` sont des partitions logiques dans
`super.img.lz4`.

### Procédure exacte, à faire sur une machine avec 15 Go libres

```sh
# 1. télécharger (7,4 Go, reprise possible)
curl -L -C - -O https://archive.org/download/fwatlas-samsung-sm-g980f-g980fxxsnhyb1/SM-G980F_G980FXXSNHYB1_G980FOXMNHYB1.zip
sha1sum SM-G980F_G980FXXSNHYB1_G980FOXMNHYB1.zip   # f81ae5f8a600b1c40ebae50cb913401271e9084f

# 2. ouvrir le zip, lire les cinq tars
unzip SM-G980F_G980FXXSNHYB1_G980FOXMNHYB1.zip
tar -tvf AP_G980FXXSNHYB1_G980FXXSNHYB1_MQB93107064_REV01_user_low_ship_MULTI_CERT_meta_OS13.tar.md5

# 3. sortir super.img
tar -xf AP_G980FXXSNHYB1_..._meta_OS13.tar.md5 super.img.lz4
lz4 -d super.img.lz4 super.img
file super.img                      # "sparse" -> simg2img, sinon brut
simg2img super.img super.raw        # seulement si le fichier est sparse

# 4. sortir les deux partitions logiques
lpunpack --partition=vendor super.raw out/
lpunpack --partition=odm    super.raw out/
```

`lpmake`/`lpunpack` statiques : `Rprop/aosp15_partition_tools` (voir
[docs/SOURCES.md](SOURCES.md)). `lz4` : paquet `lz4`. `simg2img` :
`android-sdk-libsparse-utils`.

### Ce qu'il faut mesurer tout de suite après l'extraction

```sh
ls -l out/vendor.img out/odm.img
sha256sum out/vendor.img out/odm.img
dump.erofs out/vendor.img | head            # ou fsck.erofs --extract=dir
grep -a -o 'target-level="[0-9]*"' out/vendor.img
grep -a -o 'ro.vendor.build.version.sdk=[0-9]*' out/vendor.img
```

Deux chiffres décident :

1. `target-level` doit valoir **7** (`ro.vendor.build.version.sdk=33`).
2. la taille de `vendor.img` doit rester **≤ 1 072 431 104 octets**, la place
   que la table `super` de la ROM donne à `vendor`. Au-delà, il faut une
   nouvelle table `super` et donc reconstruire la ROM entière.

### Pourquoi ce n'est pas téléchargé ici

7,4 Go pour deux images, et aucun moyen de vérifier le `vendor` sans extraire
tout le `super` de 5,5 Go. Le miroir archive.org répond, mais un test de lecture
en HTTP Range sur son index central a dépassé 3 minutes. La procédure ci-dessus
est donc la voie propre pour une machine locale.

## 4. Source LineageOS 24.0 `x1s` : obtenue et mesurée

LineageOS 24.0 (Android 17) est la version officielle actuelle pour `x1s`, et
elle démarre sur ce téléphone avec le firmware stock Android 13.

| Item | Valeur |
|---|---|
| Fichier | `lineage-24.0-20261211-nightly-x1s-signed.zip` |
| Taille | 1 222 111 228 octets |
| SHA256 | `e2ad35f2f789182b351649c0c3b017ef1c65eb2a5d485fd66f16749b02465480` |
| URL | <https://mirrorbits.lineageos.org/full/x1s/20261211/lineage-24.0-20261211-nightly-x1s-signed.zip> |
| `vendor` dans le zip | `vendor.new.dat.br` 171 582 813 octets + `vendor.transfer.list` |

Extraction (script [`hw/vendor/fetch-vendor.sh`](../hw/vendor/fetch-vendor.sh)) :

```sh
bash hw/vendor/fetch-vendor.sh
# brotli -d vendor.new.dat.br -> vendor.new.dat
# sdat2img vendor.transfer.list vendor.new.dat vendor.img
```

Résultat mesuré :

| Valeur | `vendor` LineageOS 24.0 |
|---|---|
| taille | **253 452 288 octets** |
| SHA256 | `6c2103a13647cba3166ba19744908745ea0db5bb876f116261b48d653195246a` |
| `ro.vendor.build.version.sdk` | **37** (release 17) |
| `ro.vendor.build.id` | `CP2A.260605.016` |
| manifeste VINTF | `<manifest version="9.0" type="device" target-level="7">` |
| `ro.vndk.version` | absent (pas de répertoire `lib/vndk`) |
| entrées `<hal>` (manifeste seul / avec fragments) | 13 / 61 |
| `odm` | un répertoire de 28 Ko dans `vendor/odm`, pas de partition |
| table `super` du build | `system`, `vendor`, `product`, `system_ext` (pas d'`odm`) |

Métadonnées lues dans `META-INF/com/android/metadata` du zip :

```
post-build=samsung/x1sxxx/x1s:11/RP1A.200720.012/G981BXXSNHYB1:user/release-keys
post-build-incremental=68fb09925d
post-sdk-level=37
post-security-patch-level=2026-12-01
ota-type=BLOCK
pre-device=x1s
```

Les deux images `vendor` viennent des mêmes blobs Samsung `x1s`, mais celle de
LineageOS est compilée pour Android 17.

## 5. Comparaison honnête

| Critère | Stock Android 13 | LineageOS 24.0 | Actuel (Android 11) |
|---|---|---|---|
| `target-level` | 7 | 7 | **4** |
| Génération | Android 13 | **Android 17** | Android 11 |
| Matrice framework 17 | 7 = la plus ancienne acceptée | 7 = la plus ancienne acceptée | **aucune** |
| Taille `vendor` | inconnue, souvent > 1,1 Go | **253 Mo, tient partout** | 1 072 431 104 |
| `odm` assorti | oui (partition) | non (répertoire dans `vendor`) | oui (Android 11) |
| Téléchargement | 7,4 Go | 1,2 Go | déjà là |
| HAL Samsung | complètes (APEX compris) | AOSP + blobs `x1s`, 61 entrées | complètes |

Points qui comptent, y compris contre la solution recommandée :

- **La matrice d'appareil de LineageOS exige des HAL du système.**
  `vendor/etc/vintf/compatibility_matrix.xml` (version 9.0) déclare
  **requis** : `android.frameworks.displayservice`,
  `android.frameworks.schedulerservice`, `android.frameworks.sensorservice`,
  `android.hardware.graphics.composer`, `android.hidl.allocator`,
  `android.hidl.manager`, `android.hidl.memory`, `android.hidl.token`,
  `android.system.wifi.keystore`. Ces HAL HIDL du framework ont disparu des
  systèmes récents : si le système vivo 17 ne les sert pas, la vérification
  échoue dans l'autre sens. La matrice d'ArtisanROM les marque tous
  `optional`, justement.
  Conséquence : avec le `vendor` LineageOS, il faut s'attendre à devoir
  remplacer `vendor/etc/vintf/compatibility_matrix.xml` par une version où ces
  entrées sont `optional`, donc à reconstruire `vendor.img` avec `mkfs.erofs`.
- **SELinux.** Le `vendor` LineageOS porte une politique précompilée liée à
  *sa* politique système (`precompiled_sepolicy.plat_sepolicy_and_mapping.sha256`
  = `ff3041d3…e51ad`). Le système vivo a d'autres empreintes. La politique
  précompilée du `vendor` ne sera donc pas chargée telle quelle. Le `vendor`
  actuel n'a même pas de politique précompilée : il ne fournit que
  `vendor_sepolicy.cil`. C'est un chantier séparé, quelle que soit la source.
- **`odm`.** Aucune source Android 17 fiable de l'`odm` de partition. L'`odm`
  actuel ne contient qu'une politique précompilée Android 11 ; l'écrire à côté
  d'un `vendor` 17 n'a pas de sens. Laisser `odm` en place est le choix le
  moins risqué, et c'est ce que fait le zip décrit plus bas.
- **`vendor` stock Android 13.** C'est la réponse la plus propre côté VINTF
  (7 est exactement la plus petite matrice livrée, et les matrices Samsung
  marquent généralement les vieux HAL du framework en `optional`). Mais sa taille est
  inconnue, son téléchargement fait 7,4 Go, et il reste une génération 13
  derrière le système 17 : aucune interface n'a été mise à jour pour 17.

## 6. Recommandation

**Prendre le `vendor` de LineageOS 24.0 `x1s` comme couche matérielle du port.**
C'est la seule source obtenue et mesurée qui coche les trois cases dures :
target-level 7, même génération qu'Android 17, et 253 Mo qui tiennent dans la
table `super` existante (1 072 431 104 octets pour `vendor`).

Le `vendor` stock Android 13 reste la **voie de repli documentée**, pas la
première : elle demande 7,4 Go, sa taille peut dépasser la place disponible
(et forcerait une nouvelle table `super`), et elle apporte une couche Android 13
dans un système 17.

L'ordre de travail :

1. Flasher `OriginOS7-vendor-x1s.zip` (section 7) sur la base actuelle.
2. Lire `logcat` et `dmesg`. Si VINTF cite `android.frameworks.*` ou
   `android.hidl.*`, remplacer la matrice d'appareil par une version
   `optional` et reconstruire `vendor.img` (`mkfs.erofs -zlz4hc,12
   --mount-point=/vendor --file-contexts=…`).
3. Si le `vendor` LineageOS ne démarre pas, extraire le `vendor` stock
   Android 13 (section 3), mesurer sa taille, et le tester seulement si elle
   tient dans 1 072 431 104 octets.
4. Revenir en arrière avec `OriginOS7-base-x1s.zip` (release `base-v1.0.0`) à
   tout moment.

## 7. Le zip de remplacement

[`hw/vendor/`](../hw/vendor/README.md) construit `OriginOS7-vendor-x1s.zip`.

| Item | Valeur |
|---|---|
| Écrit | `vendor` **seul** par défaut (pas d'`odm` Android 17 vérifié) |
| Écrit si fourni | `odm`, quand `work/vendor/odm.img` est présent et vérifié |
| N'écrit jamais | `boot`, `dtbo`, `super`, table GPT, bootloader, recovery, `vbmeta`, modem, EFS |
| Contrôles | modèle `SM-G980F`/`SM-G981B` + `x1s`, SHA256 et taille des images, taille réelle des partitions avant la première écriture, relecture après écriture |
| Sauvegarde | `vendor` courant dans `/sdcard/OriginOS7-backup/` si la place le permet |

```sh
bash hw/vendor/fetch-vendor.sh
bash hw/vendor/build-vendor-zip.sh
bash tools/audit/audit-zip.sh --deep out/OriginOS7-vendor-x1s.zip
sh hw/vendor/selftest.sh out/OriginOS7-vendor-x1s.zip
```

Résultat mesuré le 2026-12-12 :

| Item | Valeur |
|---|---|
| Fichier | `out/OriginOS7-vendor-x1s.zip` |
| Taille | 194 916 615 octets |
| SHA256 | `b52520df39b43eb0450badb84196e337b87d92471d77419b8fa38edc4d6f4d3a` |
| Audit | `VERDICT: PASS`, 24 contrôles, 0 avertissement |
| Selftest | 15 / 15 (mauvais modèle, image absente, image abîmée, partition trop petite, installation complète, audit) |

Le zip n'est pas dans le dépôt : `.gitignore` refuse `*.zip` et `*.img`. Il se
reconstruit à l'identique (`build-vendor-zip.sh` fixe les dates) et se publie
comme l'asset d'une release, par exemple
`gh release upload vendor-v1.0.0 out/OriginOS7-vendor-x1s.zip`.

`audit-zip.sh` reconnaît ce paquet comme un **vendor package** : il exige
`vendor.img`, `check-vendor.sh`, les deux fichiers `META-INF`, `images.sha256`
et `FLASH-INFO.txt`, refuse la présence de `boot.img`, `dtbo.img`, `super.img`,
`check-base.sh` et `check-super.sh`, et n'autorise que les écritures vers
`vendor` et `odm`.

## 8. Ce qui n'est pas vérifié

- Le `vendor` LineageOS et un `vendor` stock Android 13 n'ont pas de mesure sur
  téléphone. Le zip est vérifié, pas flashé.
- La taille du `vendor` stock Android 13 n'est pas connue : elle décide de la
  faisabilité de cette voie.
- La matrice du système vivo 17 n'est pas connue : le système n'est pas
  téléchargé ici. On ne peut donc pas dire si les HAL requis par la matrice
  LineageOS existent côté système.
- Le comportement SELinux des deux politiques précompilées n'est pas mesuré.
