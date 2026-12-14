# Ce que le système de référence contient vraiment

Mesuré le 2026-12-14 sur l'archive du port S20+ publié par redminote11tech, et
sur rien d'autre. Chaque chiffre de cette page vient d'un fichier lu ; aucun
n'est repris d'un ancien chat. Là où la mesure n'a pas pu aller, c'est écrit.

## 0. L'archive

| | |
|---|---|
| Lien | <https://pixeldrain.com/u/Ue82KWZf> |
| Nom | `OriginOS7_A17_y2s_S20Plus_Exynos990_by_redminote11tech.zip` |
| Taille | 5 920 663 078 octets |
| SHA256 | `fa4b7f4ccb4f55ad0094588c01babb159315d6ab31ed7f9d7846a7f363cb21e1` |
| Octets lus deux fois | le `sha256sum` du fichier assemblé, et le `hash_sha256` de l'API pixeldrain : identiques |

Téléchargé en huit plages parallèles avec `curl -r`, puis assemblé ; l'empreinte
couvre le fichier entier, pas une plage.

## 1. Ce que l'archive contient

| Chemin | Taille | Nature |
|---|---|---|
| `images/boot.img` | 61 865 984 | image `boot` |
| `images/system.img.gz` | 4 486 410 610 | gzip de `system.img` |
| `images/vendor.img.gz` | 909 534 871 | gzip de `vendor.img` |
| `extras/apks/` | 13 APK | Play Store, Firefox, Open Camera, Fossify (téléphone, contacts, SMS), BBKCalculator, BBKWeather, VivoGallery |
| `extras/libs/` | les `.so` de BBKWeather et VivoGallery | |

**Correction de la consigne :** l'archive ne contient **pas** `system_ext.img`
ni `product.img`. `system_ext/` et `product/` sont deux **dossiers à
l'intérieur** de `system.img`. Le port ne découpe pas le système en cinq
partitions logiques ; il en met une seule, plus `vendor` et `boot`.

## 2. Les trois images, mesurées

| Image | Octets | Lecture |
|---|---|---|
| `system.img` | 7 585 669 120 | ext4, volume `system`, 1 851 970 blocs de 4 096 |
| `system.img`, blocs libres | 5 293 blocs = 21 680 128 (20,7 MiB) | **0,29 % libre** : l'image est pleine |
| `vendor.img` | 1 054 269 440 | EROFS, LZ4, non lu ici (voir §7) |
| `boot.img` | 61 865 984 | image `boot` du port |

Le système fait donc 7,06 GiB et il ne reste que 20,7 MiB. Une coupe de 237 MiB
n'est pas un confort sur cette image : c'est la seule marge.

Répartition réelle des dossiers, mesurée en extrayant les fichiers :

| Dossier | Octets | MiB |
|---|---|---|
| `system/app` | 1 219 345 622 | 1 162,9 |
| `system/priv-app` | 802 940 445 | 765,7 |
| `system/system_ext` | 198 187 941 | 189,0 |
| `system/product` | 856 461 417 | 816,8 |
| `system/custom` | 486 293 687 | 463,8 |
| **total des cinq** | **3 563 229 112** | **3 397,6** |

Les 3,6 GiB et quelques qui manquent pour atteindre 7,06 GiB sont le framework,
les bibliothèques, les polices, les `apex` et les ressources : rien qui se coupe.

Le système contient **222 dossiers de paquets** dans `app`, `priv-app`,
`system_ext/app`, `system_ext/priv-app`, `product/app`, `product/priv-app` :
2 474 888 388 octets (2 360,2 MiB) en tout.

`build.prop` dit : `ro.build.version.sdk=37`, `ro.build.version.release=17`,
`ro.vivo.os.version=17.0`, `ro.vivo.os.build.display.id=OriginOS 7`.

## 3. La caméra : il n'y a aucune app caméra

Les 273 APK du système ont été ouverts, leur `AndroidManifest.xml` (XML binaire)
analysé, et chaque `intent-filter` comparé aux six actions caméra.

| Action | Paquets qui la déclarent dans un filtre |
|---|---|
| `android.media.action.STILL_IMAGE_CAMERA` | **aucun** |
| `android.media.action.STILL_IMAGE_CAMERA_SECURE` | **aucun** |
| `android.intent.action.VIDEO_CAPTURE` | **aucun** |
| `android.media.action.IMAGE_CAPTURE` | aucun filtre caméra ; la chaîne apparaît seulement dans `AiWidgetGenerate` et `EmergencyInfo` |

Autrement dit :

- `/system/app/AlphaCamera` **n'existe pas** dans ce système, et aucun dossier
  ne porte ce nom ailleurs ;
- il n'y a **aucun GCam** : ni `product/app/GCam`, ni paquet `com.google.android.GoogleCamera` ;
- il n'y a **aucune app photo vivo** : le port a déjà retiré l'app caméra ;
- `FloatingCamera` (7,7 MiB, `priv-app`) n'est pas une app photo : ses filtres
  sont `BOOT_COMPLETED`, trois actions SIM et `com.android.camera.ACTION_LIVE_EFFECT_VALID`.

Conclusion mesurée : sur ce système, une app photo ajoutée par le port ne prend
la place d'aucune autre. Il n'y a pas de conflit de priorités entre AlphaCamera,
GCam et Open Camera, parce qu'il n'y a ni AlphaCamera ni GCam.

`docs/CAMERA.md` §92 écrit que `/system/app/AlphaCamera` existe encore. La
mesure le contredit. La caméra était tranchée, donc cette page n'a pas été
modifiée ; c'est signalé ici.

## 4. Le dégraissage : ce qui existe sous les noms écrits

`ci/fit.txt` sort du `system` quatre dossiers. Mesure :

| Chemin | Dans le système de référence | Taille réelle |
|---|---|---|
| `custom/app/JoviCopilot` | **présent** | 237,2 MiB (248 719 966 octets) |
| `custom/priv-app/Baidu` | absent | — |
| `custom/app/vivogame` | absent | — |
| `custom/app/IqooSecure` | absent | — |

La taille de `JoviCopilot` dans `ci/fit.txt` (237 MiB) est donc juste. Les trois
autres dossiers n'existent pas dans ce port : son auteur les a déjà retirés.
Absent d'un port déjà dégraissé ne prouve pas absent de l'OTA vivo dont notre
arbre vient, donc ces lignes restent dans `ci/fit.txt` : elles ne coupent rien
si le dossier manque, et elles coupent si l'arbre réel le porte.

`hw/vivo/targets/packages-off.tsv` : sur onze chemins, **trois existent** dans
ce système.

| Chemin | Taille réelle |
|---|---|
| `system/app/IqooPowerSaving` | 8,5 MiB |
| `system/app/vivoDemoVideo` | 6,7 MiB |
| `system/app/com.vivo.quickpay` | 0,6 MiB |
| `system/priv-app/VivoBrowser`, `system/app/Vivo3rdAlgoService`, `VivoUnionApk`, `VivoGptAgent`, `vivogamespace`, `vivoPay`, `Goodix9916_thp_RawCheck`, `Goodix9916_thp_SensorCheck` | absents de ce port |

Quand le navigateur est là, ce port le nomme `priv-app/BrowserActivity`, pas
`VivoBrowser` : le nom de l'application n'est pas le nom du dossier.

## 5. Les 22 services neutralisés

Vingt des vingt-deux fichiers `.rc` sont là, au chemin attendu
`/system/etc/init/<nom>.rc` :

    aisealhostservice customcenter hidservice roundphone virtual_camera.hal
    anywherecontrol bbk_atrace blank_screen catselog dcdiming mediavivocodec
    misctrl netboosterd vendor.factory.hardware.vivoatcmd-service
    vendor.vivo.hardware.camera.cameralog@1.0-service
    vendor.vivo.hardware.nativecamera.provider@1.0-service vivocameraserver
    vivonrtservice vspr

Deux sont **absents** : `vivoperfservice.rc` et `vspflinger.rc`. Le script les
cherche, ne les trouve pas, et le dit : il ne casse rien en les neutralisant.

## 6. `health` et `radio` : requis, pas fournis par le framework

| Fichier | `android.hardware.health` | `android.hardware.radio.*` |
|---|---|---|
| `system/etc/vintf/compatibility_matrix.202504.xml` | 1 | 9 (`config`, `data`, `ims`, `ims.media`, `messaging`, `modem`, `network`, `sap`, …) |
| `system/etc/vintf/compatibility_matrix.202604.xml` | 1 | 10 (`sim` en plus) |
| `system/etc/vintf/manifest.xml` (2 119 octets) | 0 | 0 |
| `system/etc/vintf/manifest/*.xml` | 0 | 0 |

Les deux sont donc **exigés** par la matrice de compatibilité du système, et
**aucun fragment du framework** ne les déclare : ils doivent venir du `vendor`.
C'est ce que la matrice supposait, et la mesure le confirme côté système.

## 7. Le `vendor`, et ce qui reste hors de portée

`vendor.img` est en **EROFS** (LZ4). Cette machine n'a ni `fsck.erofs`, ni
`dump.erofs`, ni `extract.erofs`, ni `7z`, ni `bsdtar`, et n'a pas les droits
pour monter une image. Donc :

- **non mesuré** : les services HIDL `gatekeeper` et `keymaster` du `vendor` de
  ce pack, et donc le secours HIDL sur lequel repose le montage de `/data` ;
- **non mesuré** : le `vendor` Samsung d'ArtisanROM, qui est celui que la ROM
  utilise. Il n'est pas dans cette archive ; celui-ci est le `vendor` vivo.

Ce qui est mesuré pour `/data` s'arrête donc à ceci : le système exige
`android.hardware.health` et `android.hardware.radio` par sa matrice, et ne les
fournit pas lui-même.

## 8. Le look, vu dans le vrai `build.prop`

`ro.surface_flinger.supports_background_blur=1` est **déjà** dans le
`build.prop` du système de référence : vivo l'active lui-même. La ligne de
`hw/ui/props/10-anim.prop` ne l'ajoute donc pas, elle le confirme, et
`ci/look.sh` la réécrit avec la même valeur.

`ro.vivo.os.version=17.0` et `ro.vivo.os.build.display.id=OriginOS 7` sont les
deux marqueurs que `hw/look/apply-look.sh` demande : sur un arbre réel, il
reconnaît le système et écrit les réglages. Dans le rehearsal, l'arbre factice
ne les a pas, et `ci/look.sh` le dit (`SKIP settings (REHEARSE)`).

## 9. Ce que cette mesure ne dit pas

- Elle ne dit rien des cinq partitions de notre build : notre zip écrit
  `system`, `system_ext`, `product`, `vendor`, `odm` à partir de l'OTA PD2609 ;
  ce port en fait une seule image `system`. Les tailles de nos images erofs ne
  se déduisent pas de celles-ci.
- Elle ne dit rien du démarrage : aucun de ces fichiers ne prouve qu'une ROM
  démarre sur un S20.
- Elle ne remplace pas `ci/rehearse.sh`, qui construit un arbre factice : ce
  rehearsal ne peut pas tourner sur cette archive sans les droits root, les
  outils erofs et l'OTA source.
