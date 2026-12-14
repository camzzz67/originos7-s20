# Niveau du vendor : les valeurs réelles

Mesures du 2026-12-12. Toutes les valeurs ci-dessous viennent des images de la
release, pas d'un nom de fichier ni d'une fiche de firmware. Les images ont été
lues par requêtes HTTP range : le zip de ROM n'a pas été téléchargé en entier.

## 0. Ce qui a été lu, et la preuve que c'est le bon vendor

| Release | Fichier | Taille | Rôle |
|---|---|---|---|
| `v0.1.0-pre` | `OriginOS7-S20.zip.part00` … `part03` | 7 607 841 539 octets | zip de ROM, contient `super.img` |
| `v0.1.0-pre` | `super.img` (dans le zip) | 9 382 658 048 octets, deflate | image dynamique, 5 partitions |
| `base-v1.0.0` | `OriginOS7-base-x1s.zip` | 938 658 219 octets | contient `vendor.img` et `odm.img` |
| `base-v1.0.0` | `vendor.img` | 1 072 431 104 octets | EROFS, `blkszbits` 12 |
| `base-v1.0.0` | `odm.img` | 540 672 octets | EROFS |

`super.img` porte 5 partitions (métadonnées LP, secteur de 512 octets) :
`system` 7 258 865 664, `system_ext` 357 175 296, `product` 391 098 368,
`vendor` 1 072 431 104 (extent physique 8 009 023 488 → 9 081 454 592),
`odm` 540 672.

Ce sont les tailles de la **table de partitions** de `rom-v1`, pas celles des
images que le build produit : au run du 2026-12-13, `system.img` fait
7 313 661 952 octets et `product.img` 587 452 416. Les deux dépassent donc leur
partition, et `ci/images-fit.sh` refuse ce zip. Le détail image par image, avec
la source et les marqueurs : [IMAGES.md](IMAGES.md).

Le `vendor` lu dans `super.img` et celui de `base-v1.0.0` sont le même fichier :

| Image | SHA256 | Déclaré dans |
|---|---|---|
| `vendor.img` | `1c08aef3b437d3b0356b958285d6960f85aa331015ad7a425d754dea48c321a2` | `images.sha256` du zip de ROM **et** du zip de base |
| `odm.img` | `3036ebe2d5265e24296e4b05bdcd043ae3372d85490efe3be1755d3263c8fdad` | idem |

Les deux releases embarquent donc le même vendor et le même odm. Le reste des
mesures ci-dessous vient de ce vendor (les deux chemins donnent le même octet).

## 1. `vendor/build.prop`

Lignes exactes, numérotées comme dans le fichier :

```
  3  ro.product.first_api_level=29
  4  ro.vendor.build.security_patch=2025-03-01
 12  ro.vendor.build.date=Thu Feb 27 09:56:40 KST 2025
 14  ro.vendor.build.fingerprint=samsung/x1sxxx/x1s:11/RP1A.200720.012/G981BXXSNHYB1:user/release-keys
 15  ro.vendor.build.id=RP1A.200720.012
 18  ro.vendor.build.version.incremental=G981BXXSNHYB1
 19  ro.vendor.build.version.release=11
 20  ro.vendor.build.version.release_or_codename=11
 21  ro.vendor.build.version.sdk=30
 24  ro.product.vendor.device=x1s
```

| Propriété demandée | Ligne | Valeur brute |
|---|---|---|
| `ro.vendor.build.version.sdk` | 21 | `30` |
| `ro.vendor.build.version.release` | 19 | `11` |
| `ro.vendor.build.id` | 15 | `RP1A.200720.012` |
| `ro.vendor.build.fingerprint` | 14 | `samsung/x1sxxx/x1s:11/RP1A.200720.012/G981BXXSNHYB1:user/release-keys` |
| `ro.vendor.product.device` | — | **absente** du fichier (seule la ligne 24 existe : `ro.product.vendor.device=x1s`) |
| `ro.vendor.api_level` | — | **absente** du fichier, absente aussi de `vendor/default.prop` et de `odm/etc/build.prop` |

`grep -rn "ro.vendor.product.device\|ro.vendor.api_level\|ro.board.api_level"
sur tout le vendor et tout l'odm extraits ne renvoie rien.

**Les deux mesures se réconcilient.** Le vendor se déclare Android 11 / SDK 30,
avec un `build.id` Android 11 (`RP1A.200720.012`). Seuls le nom, la date de
build et le patch reprennent la PDA Samsung de mars 2025
(`G981BXXSNHYB1`, `2025-03-01`). Un vendor Android 13 de Samsung porterait un
`build.id` `TP1A…` et `sdk=33`. La recherche qui dit « `G981BXXSNHYB1` =
Android 13 / SDK 33 » décrit le firmware stock ; elle ne décrit pas cette
partition vendor. Le chat qui a lu Android 11 / SDK 30 avait raison sur la
valeur, et la recherche a raison sur le firmware d'origine de la PDA.

## 2. `vendor/etc/vintf/manifest.xml`

Ligne exacte :

```
 26  <manifest version="2.0" type="device" target-level="4">
```

`target-level` = **4** (soit Android 10).

HAL dans ce fichier : 48 entrées, dont 47 HIDL et 1 AIDL. Les versions
répétées (`6.0` deux fois) et l'en-tête qui liste `manifest.xml` vingt fois
viennent de la fusion des fragments ; c'est dans le fichier, tel quel.

| HAL (nom déclaré) | Format | Version | Transport |
|---|---|---|---|
| android.hardware.audio | HIDL | 6.0 | hwbinder |
| android.hardware.audio.effect | HIDL | 6.0 | hwbinder |
| android.hardware.biometrics.face | HIDL | 1.0 | hwbinder |
| android.hardware.biometrics.fingerprint | HIDL | 2.1 | hwbinder |
| android.hardware.bluetooth | HIDL | 1.0 | hwbinder |
| android.hardware.camera.provider | HIDL | 2.6 | hwbinder |
| android.hardware.configstore | HIDL | 1.1 | hwbinder |
| android.hardware.drm | HIDL | 1.0 (fqname 1.3) | hwbinder |
| android.hardware.gatekeeper | HIDL | 1.0 | hwbinder |
| android.hardware.gnss | HIDL | 2.1, 1.1 | hwbinder |
| android.hardware.graphics.allocator | HIDL | 2.0 | hwbinder |
| android.hardware.graphics.composer | HIDL | 2.3 | hwbinder |
| android.hardware.graphics.mapper | HIDL | 2.1 | passthrough |
| android.hardware.health | HIDL | 2.0 | hwbinder |
| android.hardware.keymaster | HIDL | 4.0 | hwbinder |
| android.hardware.media.omx | HIDL | 1.0 | hwbinder |
| android.hardware.memtrack | HIDL | 1.0 | hwbinder |
| android.hardware.neuralnetworks | HIDL | 1.3 | hwbinder |
| android.hardware.renderscript | HIDL | 1.0 | passthrough |
| android.hardware.secure_element | HIDL | 1.2 | hwbinder |
| android.hardware.soundtrigger | HIDL | 2.0 | hwbinder |
| android.hardware.thermal | HIDL | 1.0, 2.0 | hwbinder |
| vendor.samsung.hardware.audio | HIDL | 1.0 | hwbinder |
| vendor.samsung.hardware.biometrics.face | HIDL | 3.0, 2.0 | hwbinder |
| vendor.samsung.hardware.biometrics.fingerprint | HIDL | 3.0 | hwbinder |
| vendor.samsung.hardware.bluetooth | HIDL | 2.0 | hwbinder |
| vendor.samsung.hardware.bluetooth.a2dp | HIDL | 1.0 | hwbinder |
| vendor.samsung.hardware.bluetooth.a2dpsink | HIDL | 1.0 | hwbinder |
| vendor.samsung.hardware.bluetooth.audio | HIDL | 2.1 | hwbinder |
| vendor.samsung.hardware.gnss | HIDL | 2.1 | hwbinder |
| vendor.samsung.hardware.miscpower | HIDL | 2.0 | hwbinder |
| vendor.samsung.hardware.security.drk | HIDL | 2.0 | hwbinder |
| vendor.samsung.hardware.security.sem | HIDL | 1.0 | hwbinder |
| vendor.samsung.hardware.security.skpm | HIDL | 1.0 | hwbinder |
| vendor.samsung.hardware.security.wsm | HIDL | 1.0 | hwbinder |
| vendor.samsung.hardware.snap | AIDL | — (fqname `ISehSnap/default`, `ISehSnap/secsnap`) | — |
| vendor.samsung.hardware.sysinput | HIDL | 1.3 | hwbinder |
| vendor.samsung.hardware.tlc.blockchain | HIDL | 1.0 | hwbinder |
| vendor.samsung.hardware.tlc.payment | HIDL | 1.0 | hwbinder |
| vendor.samsung.hardware.tlc.ucm | HIDL | 2.0 | hwbinder |
| vendor.samsung.hardware.vibrator | HIDL | 2.2 | hwbinder |
| vendor.samsung.hardware.wifi.supplicant | HIDL | 3.1 | hwbinder |
| vendor.samsung_slsi.hardware.ExynosA2DPOffload | HIDL | 3.0 | hwbinder |
| vendor.samsung_slsi.hardware.ExynosHWCServiceTW | HIDL | 1.0 | hwbinder |
| vendor.samsung_slsi.hardware.configstore | HIDL | 1.0 | hwbinder |
| vendor.samsung_slsi.hardware.eden_runtime | HIDL | 1.0 | hwbinder |
| vendor.samsung_slsi.hardware.epic | HIDL | 1.0 | hwbinder |
| vendor.samsung_slsi.hardware.geoTransService | HIDL | 1.0 | hwbinder |

## 3. Fragments et matrice de compatibilité du vendor

`vendor/etc/vintf/manifest/` contient 35 fichiers, 44 entrées HAL : 38 HIDL et
6 AIDL. Aucun fragment ne porte de `target-level`.

| Fragment | HAL déclaré |
|---|---|
| `android.hardware.cas@1.2-service-lazy.xml` | android.hardware.cas 1.2, HIDL hwbinder |
| `android.hardware.dumpstate@1.1-service-lazy.xml` | android.hardware.dumpstate 1.1, HIDL hwbinder |
| `android.hardware.health@2.1-samsung.xml` | android.hardware.health (fqname `@2.1::IHealth/default`), HIDL hwbinder ; vendor.samsung.hardware.health 2.0, HIDL hwbinder |
| `android.hardware.sensors@2.0-multihal.xml` | android.hardware.sensors 2.0, HIDL hwbinder |
| `android.hardware.usb@1.3-service.coral.xml` | android.hardware.usb 1.3, HIDL hwbinder |
| `android.hardware.wifi.hostapd.xml` | android.hardware.wifi.hostapd 1.2, HIDL hwbinder |
| `android.hardware.wifi@1.0-service.xml` | android.hardware.wifi 1.4, HIDL hwbinder |
| `deviceManifest.xml` | vendor.samsung.hardware.camera.provider 4.0, HIDL hwbinder |
| `engmode_manifest.xml` | vendor.samsung.hardware.security.engmode 1.0, HIDL hwbinder |
| `hyper-default-sec.xml` | vendor.samsung.hardware.hyper, AIDL (`ISehHyPer/default`) |
| `lights-default-sec.xml` | android.hardware.light, AIDL (`ILights/default`) |
| `manifest.xml` | android.hardware.wifi.supplicant 1.3, HIDL hwbinder |
| `manifest_android.hardware.drm@1.3-service.clearkey.xml` | android.hardware.drm 1.3 (`ICryptoFactory`, `IDrmFactory` clearkey), HIDL hwbinder |
| `manifest_android.hardware.drm@1.3-service.widevine.xml` | android.hardware.drm 1.3 (widevine), HIDL hwbinder |
| `manifest_vendor.samsung.hardware.security.widevine.keyprov@1.0-service.xml` | vendor.samsung.hardware.security.widevine.keyprov 1.0, HIDL hwbinder |
| `mppserver.xml` | vendor.samsung.hardware.media.mpp, AIDL (`ISehMppStore/default`) |
| `power-samsung.xml` | android.hardware.power, AIDL (`IPower/default`) |
| `sec.android.hardware.nfc@1.2-service.xml` | android.hardware.nfc 1.2 ; vendor.samsung.hardware.nfc 2.0, HIDL hwbinder |
| `sec_c2_manifest_default.xml` | android.hardware.media.c2 1.0, HIDL hwbinder |
| `vaultkeeper_manifest.xml` | vendor.samsung.hardware.security.vaultkeeper 2.0, HIDL hwbinder |
| `vendor.samsung.hardware.authfw@1.0-manifest.xml` | vendor.samsung.hardware.authfw 1.0, HIDL hwbinder |
| `vendor.samsung.hardware.hqm@1.0-manifest.xml` | vendor.samsung.hardware.hqm 1.0, HIDL hwbinder |
| `vendor.samsung.hardware.radio.exclude.slsi.xml` | vendor.samsung_slsi.hardware.radio, HIDL hwbinder |
| `vendor.samsung.hardware.radio_manifest_2_30.xml` | android.hardware.radio.deprecated ; android.hardware.radio 1.5 (`slot1`, `slot2`) et 1.2 `ISap` ; android.hardware.radio.config 1.1, HIDL hwbinder |
| `vendor.samsung.hardware.security.hdcp.wifidisplay-default.xml` | vendor.samsung.hardware.security.hdcp.wifidisplay, AIDL |
| `vendor.samsung.hardware.sehradio_manifest_2_30.xml` | vendor.samsung.hardware.radio 2.2 ; .radio.channel 2.0 ; .radio.bridge 2.0, HIDL hwbinder |
| `vendor.samsung.hardware.thermal@1.0-manifest.xml` | android.hardware.thermal 1.0/2.0 ; vendor.samsung.hardware.thermal 1.0, HIDL hwbinder |
| `vendor.samsung.hardware.tlc.ddar@1.0-manifest.xml` | vendor.samsung.hardware.tlc.ddar 1.0, HIDL hwbinder |
| `vendor.samsung.hardware.tlc.hdm@1.1-manifest.xml` | vendor.samsung.hardware.tlc.hdm 1.1, HIDL hwbinder |
| `vendor.samsung.hardware.tlc.iccc@1.0-manifest.xml` | vendor.samsung.hardware.tlc.iccc 1.0, HIDL hwbinder |
| `vendor.samsung.hardware.tlc.snap@1.0-manifest.xml` | vendor.samsung.hardware.tlc.snap 1.0, HIDL hwbinder |
| `vendor.samsung.hardware.vibrator-default.xml` | android.hardware.vibrator, AIDL (`IVibrator/default`) |
| `vendor.samsung.hardware.wifi.hostapd.xml` | vendor.samsung.hardware.wifi.hostapd 3.0, HIDL hwbinder |
| `vendor.samsung.hardware.wifi@2.0-service.xml` | vendor.samsung.hardware.wifi 2.3, HIDL hwbinder |
| `vendor.samsung_slsi.hardware.ofi@2.1-service.xml` | vendor.samsung_slsi.hardware.ofi 2.1, HIDL hwbinder |

`vendor/etc/vintf/compatibility_matrix.xml` (matrice côté appareil) :

```
<compatibility-matrix version="2.0" type="device">
```

- pas d'attribut `target-level` sur la racine ;
- `<vendor-ndk><version>30</version></vendor-ndk>` ;
- `<system-sdk><version>29</version></system-sdk>` ;
- 12 HAL, toutes `optional="true"`, dont 11 HIDL et 1 AIDL
  (`vendor.samsung.frameworks.codecsolution`).

`odm` n'a aucun fichier VINTF : `find odm_out -path '*vintf*'` ne renvoie rien.

## 4. Ce qu'exige un système Android 17

- `target-level` d'Android 17 : **202604** (`C = 202604` dans
  `system/libvintf/include/vintf/Level.h`, branche `android17-release`).
- Matrice correspondante :
  `compatibility_matrix.202604.xml`, racine
  `level="202604" type="framework"` : 92 HAL, **0 HIDL**, 90 obligatoires.
- L'image système Android 17 embarque les matrices `7`, `8`, `202404`,
  `202504`, `202604` (`compatibility_matrices/Android.bp`). Aucune ne porte le
  niveau 4. C'est une règle de `checkvintf`, pas une condition de démarrage :
  voir le point 1.
- Un appareil qui sort avec Android 17 doit déclarer `202604`. Un appareil mis
  à jour garde son niveau, mais il doit exister une matrice pour ce niveau.

Comparaison avec ce vendor :

1. `target-level="4"` : Android 17 ne livre plus de matrice pour ce niveau.
   `checkvintf` échoue avec `Cannot find framework matrix at FCM version 4`.
   Le message vient de `checkDeprecation()`, qui ne retient que les matrices
   dont le niveau est **égal** à celui du `vendor`
   (`system/libvintf/VintfObject.cpp:1009-1016`) ; une matrice sans attribut
   `level` n'est remplie qu'ensuite, dans `CompatibilityMatrix::combine()`
   (`CompatibilityMatrix.cpp:348-352`). Ce n'est donc pas un contrôle de
   démarrage : `REFERENCE-VENDOR-VINTF.md` §6 mesure un port qui démarre avec
   ce même niveau 4, et son système n'a pas de matrice de niveau 4
   (`STOCK-VENDOR-X1S.md` §5). Le port livre
   `hw/vintf/compatibility_matrix.4.xml`, une matrice vide avec `level="4"` :
   elle ne demande rien au `vendor` et rend la paire cohérente pour le
   contrôleur. Le `vendor` garde sa vraie valeur.
2. Si le niveau était remonté à `202604` sans toucher aux HAL : la matrice
   `202604` ne contient aucun HIDL, donc **les 47 entrées HIDL de
   `manifest.xml` et les 38 entrées HIDL des fragments sont refusées**
   (audio 6.0, audio.effect 6.0, camera.provider 2.6, keymaster 4.0,
   health 2.0, graphics.allocator 2.0, graphics.composer 2.3,
   graphics.mapper 2.1 passthrough, drm, gatekeeper, gnss, nfc, radio,
   sensors, thermal, usb, wifi, soundtrigger, memtrack, neuralnetworks…).
3. Les remplacements AIDL obligatoires manquent : `android.hardware.audio.core`,
   `android.hardware.bluetooth`, `android.hardware.camera.provider`,
   `android.hardware.graphics.composer3`, `android.hardware.graphics.allocator`,
   `android.hardware.security.keymint`, `android.hardware.health`,
   `android.hardware.sensors`, `android.hardware.wifi`,
   `android.hardware.radio.*`, `android.hardware.power.stats`, et le HAL natif
   `mapper` 5.0.
4. Seules trois HAL AOSP déjà en AIDL passent la barrière du format :
   `android.hardware.power`, `android.hardware.light`,
   `android.hardware.vibrator`. Aucune ne déclare de version, donc la version
   exigée par la matrice ne peut pas être confirmée.
5. `ro.vendor.api_level` est absente : le vendor ne déclare pas de niveau d'API
   vendor, alors qu'un appareil Android 17 doit en avoir un.

## 5. Conclusion

**Non, la base n'est pas conforme à un système Android 17** : elle se déclare
Android 11 / SDK 30 avec `target-level="4"`, alors que le niveau Android 17 est
202604 et que 7 est la plus ancienne matrice livrée. C'est un verdict de
conformité, pas de démarrage : aucun composant du démarrage ne lit ce niveau
(la référence de niveau 4 démarre), et `checkvintf` seul s'en sert. Le démarrage
se décide sur les HAL et sur leur lien (voir `VENDOR-GAPS.md` §10 et
`HAL-HIDL-ET-AIDL.md`).

Il manque : un vendor reconstruit au niveau 202604 avec ses HAL AOSP en AIDL
(audio, bluetooth, caméra, composer3, allocator + mapper 5.0, keymint, health,
sensors, wifi, radio, power.stats), et la propriété `ro.vendor.api_level`.
