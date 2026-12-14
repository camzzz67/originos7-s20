# État des fonctions : ce que le build fournit, et ce qui manque

Tout vient de la lecture des fichiers : les images du système vivo, le vendor
Samsung, le code d'Android 17. Ce document dit ce que le build met en place et
ce qui manque dans les fichiers. Il ne tranche rien sur le téléphone : il
n'annonce pas un démarrage, et il n'en refuse pas un non plus.

Ce document rassemble les mesures du chantier : [`VNDK-APEX.md`](VNDK-APEX.md),
[`VENDOR-INIT.md`](VENDOR-INIT.md), [`AFFICHAGE-HIDL.md`](AFFICHAGE-HIDL.md),
[`SYSTEM-EXT.md`](SYSTEM-EXT.md), [`PRODUCT.md`](PRODUCT.md),
[`HAL-HIDL-ET-AIDL.md`](HAL-HIDL-ET-AIDL.md), [`TELEPHONIE.md`](TELEPHONIE.md)
et [`CAMERA.md`](CAMERA.md).

## 1. Ce que le build met dans l'image

| Fonction | Ce que le build fournit | Preuve en une ligne |
|---|---|---|
| Chaîne de démarrage | `boot.img` compilé depuis `kernel/`, empreinte épinglée dans `kernel/boot-pinned.txt` ; `dtbo` d'ArtisanROM ; `vbmeta` patché | `ci/kernel-boot.sh`, `ci/build16.sh` ; en CI les cinq images se montent et tous les fichiers ont un label SELinux (`STATUS.md`) |
| Affichage | le framework vivo et le compositeur HIDL 2.3 du vendor, accepté par Android 17 | `HidlComposerHal.cpp` |
| Politique de sécurité | vendor niveau 30, le système fournit `mapping/30.0.cil` | `docs/SEPOLICY.md` |
| Montage des partitions | `system`, `product`, `vendor`, `odm` montés ; `system_ext` hors du fstab | `vendor/etc/fstab.exynos990:6-9` |
| adb | `adbd` du système vivo et le service USB du vendor | `docs/DIAG.md` |
| Wi-Fi | `service-wifi.jar` (6 521 401 o) garde `WifiHalHidlImpl`, `WifiChipHidlImpl`, `SupplicantStaIfaceHalHidlImpl` et journalise « HIDL service available for the Wifi Vendor HAL » | `service-wifi.jar` |
| Bluetooth | 54 symboles `HIDL::IBluetoothHci` dans `libbluetooth_jni.so` | `libbluetooth_jni.so` |
| Téléphonie et données | le RIL d'Android 17 essaie HIDL `V1_6`, `V1_5`, `V1_4` avant l'AIDL | `RIL.java:728-754` |
| Audio | mêmes noms des deux côtés : `android.hardware.audio@6.0::IDevicesFactory/default` ; `vendor/etc/audio_policy_configuration.xml` (9 122 o) déclare `primary` 3.0 (ligne 8) et `a2dpsink` 2.0 (ligne 117), que nous ne modifions pas | `audio_policy_configuration.xml` |
| Caméra | la voie vivo est liée en dur ; la voie HIDL 2.6 Samsung reste possible : voir `CAMERA.md` | `cameraserver`, `CAMERA.md` |
| Capteurs | `sensors@2.1.so` (185 680 o), exigé par `cm7.xml:632-635` | `sensors@2.1.so` |
| Empreinte | framework vivo et HAL Samsung 2.3 ; le lien entre les deux reste à écrire | `FINGERPRINT.md` |
| Play Store | GApps injectées dans `product` avant `mkfs.erofs` | `GAPPS-MAGISK.md` |
| Root | `boot.img` patché par Magisk | `ROOT-MAGISK.md` |
| Applis vivo gardées | la liste du dégraissage garde les services indispensables | `DEBLOAT.md` |

### 1.1 Détail caméra

`cameraserver` (4 498 312 o) est lié en dur à la pile vivo :
`vendor.vivo.hardware.camera.provider@1.0.so` (218 552 o, dans
`system_ext/lib64`), `vivodevice`, `vif`, `vivoreprocess`. Le **service** de ce
fournisseur vit dans la partition vendor de vivo, que nous remplaçons par
celle de Samsung. Trois conséquences :

- la voie vivo `IVivoCameraProvider` ne trouve pas son service ;
- l'application photo vivo attend ses services ;
- la voie HIDL standard reste ouverte : notre vendor déclare
  `android.hardware.camera.provider` **2.6**, et le binaire connaît 2.4 à 2.7
  et lie `camera.device@3.3` à `3.7`.

GCam est l'app à essayer. Piste à confronter sur le téléphone, sans garantie :
`persist.sys.nativecamera=1`, qui démarre le fournisseur `nativecamera` de
vivo présent dans le système.

## 2. Ce qui manque dans les fichiers

- **La certification Play.** Bootloader déverrouillé et `vbmeta` patché : Play
  Integrity refuse « appareil certifié ». Le dépôt ne peut pas le changer.
- **La VoLTE et la VoWiFi.** L'IMS de vivo attend la radio de vivo.
- **L'application photo vivo.** Voir §1.1. La caméra Samsung ou GCam passent
  par la voie HIDL ; l'app vivo, elle, attend ses services.
- **Le Wi-Fi sans service vendor.** Le système sait lui parler ; s'il n'y a pas
  de service en face, il n'y a rien à joindre. Et sans Wi-Fi ni données, le
  téléphone n'a aucun Internet.
- **Le chargeur rapide, le NFC, la carte microSD, Always On Display, le
  déverrouillage par le visage.** Ces points passent par le vendor Samsung ;
  le dépôt ne les configure pas.
- **La mise à jour OTA de vivo.** Elle écraserait le port ; ne pas la lancer.

## 3. Ce que fait l'installateur

- **Il n'écrit que les cinq partitions logiques, `boot` et `dtbo`.** Les cinq
  images vont dans `/dev/block/mapper/<nom>`, dans la table `super` que le
  téléphone a déjà. Ni bootloader, ni recovery, ni `vbmeta`, ni `metadata`, ni
  modem, ni EFS.
- **Il ne touche pas à `super`.** Le zip ne porte pas `super.img` ; il ne
  contient pas de `lpmake` non plus. `super.img` est construit par
  `ci/build12.sh` pour prouver que les tailles tiennent, puis laissé dehors.
- **Il vérifie avant d'écrire.** Il résout les cinq appareils, lit la taille
  réelle de chaque partition et la compare à l'image ; un contrôle qui échoue
  arrête tout avant la première écriture, avec un code 30 à 41.
- **Il relit après écriture.** Chaque partition est relue et son sha256 est
  comparé à `images.sha256`.
- **`boot` et `dtbo` sont sauvegardés avant la première écriture**, sur la
  carte mémoire et sur la mémoire interne (`docs/INSTALL.md`).
- **Le retour arrière se fait sans PC pour le démarrage** : TWRP, `Install
  Image`, `boot.img`, puis `dtbo.img`, puis `Format Data`. Les partitions
  système gardent la ROM ; le retour complet au firmware Samsung demande Odin
  et un PC.
- **La recovery reste utilisable** : le zip ne la remplace pas.

### 3.1 Deux précautions à ne pas oublier

- **Ne jamais retirer `system_ext/lib64/vendor.vivo.hardware.camera.*.so`.**
  Sans elles, `cameraserver` ne se charge même pas : ce sont des liens `NEEDED`
  du binaire, pas des options. Les garder même si l'app photo vivo est retirée.
- **La neutralisation ne coupe que des fichiers `.rc`.**
  `hw/vivo/targets/services-off.tsv` liste 22 fichiers de `/system/etc/init` ;
  `neutralize-boot-services.sh --apply` les renomme en `.rc.off` et déplace
  des paquets. Aucun `.so` n'est touché. Ne pas étendre cette liste aux
  bibliothèques : désactiver un service ne doit pas emporter sa bibliothèque.

## 4. Comment lire les colonnes

- **Ce que le build fournit** : les fichiers, services et configurations
  présents dans les images produites par ce dépôt.
- **Preuve** : le fichier, la ligne ou le script qui établit la ligne. Une
  ligne sans preuve de fichier ne va pas dans ce tableau.

Rien ici ne décrit un résultat d'appareil : ce document ne dit ni que le
système démarre, ni qu'il ne démarre pas.
