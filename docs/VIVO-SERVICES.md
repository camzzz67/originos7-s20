# Les services vivo sur le S20 : la liste exacte

État au 2026-12-13. Tout est lu dans l'**image vivo réelle** : l'OTA OriginOS 7
du 2026-09-19. « certain » = lu dans un fichier ; « attendu » = découle d'un
fait mesuré.

## 1. Ce qui a été lu

| Objet | Valeur mesurée |
|---|---|
| OTA | 13 180 678 179 octets, `payload.bin` non compressé à l'octet 61 du zip |
| en-tête | magie `CrAU`, version 2, manifeste 36 153 o, signature 267 o, données à +36 444 |
| `system` | 9 803 005 952 o, 293 opérations `REPLACE_ZSTD` de 32 Mio |
| `system_ext` | 357 175 296 o, 11 opérations |
| `product` | 398 643 200 o, 12 opérations |
| `odm` | 47 099 904 o, 2 opérations |
| contrôle | SHA-256 de chaque opération comparé au `data_sha256_hash` du manifeste |
| `system/build.prop` | SDK 37, release 17, `ro.system.build.fingerprint=vivo/PD2609/PD2609:17/CP2A.260605.016/…` |
| outil | `erofs-utils` 1.9.4 (`dump.erofs`, `fsck.erofs`) |

`odm`, `system_ext` et `product` ont été lus en entier. `system` a été lu par
tranches (opérations 0–5, 12, 26, 27, 42, 44, 52, 72, 88, 95, 101, 104, 109,
112, 113, 186–209, 218–232, 243, 273, 276, 282) : l'image fait 9,8 Go et la
machine n'a pas cette place. Non lu : `framework.jar` (blocs hors tranches),
le `vendor` Samsung (absent de l'OTA vivo) et `init_boot`.

## 2. Les services vivo déclarés dans `init`

`/system/etc/init` contient **91 fichiers `.rc`**, tous chargés au démarrage.
**22 sont des services vivo** qui ne peuvent pas marcher sur le `vendor`
Samsung.

| Fichier `.rc` | Service | Classe | Lancé sans propriété ? |
|---|---|---|---|
| `vivocameraserver.rc` | `vivocameraserver` | main | oui, `onrestart class_restart cameraWatchdog` |
| `vspflinger.rc` | `vspflinger` | main | oui |
| `vivoperfservice.rc` | `vendor.vivoperfservice` | main | oui |
| `vivosymphonyservice.rc` | `vendor.vivosymphonyservice` | main | oui, `u:r:artd:s0` |
| `netboosterd.rc` | `netboosterd` | main | oui |
| `bbk_atrace.rc` | `bbk_atrace` | main | oui |
| `mediavivocodec.rc` | `media.vivocodec` | main | oui |
| `vendor.vivo.hardware.camera.cameralog@1.0-service.rc` | `hal_cameralog_default` | main | oui |
| `vendor.factory.hardware.vivoatcmd-service.rc` | `vivoatcmd-hal-1` | hal | oui |
| `misctrl.rc` | `misctrl` | core | oui, `oneshot` |
| `dcdiming.rc` | `dcdiming` | core | oui, par `init.svc.surfaceflinger=running` |
| `vivonrtservice.rc` | `vivo_nrt_service` | core | non : `persist.vivo.nrtservice=true` |
| `roundphone.rc` | `roundphone` | core | non : `disabled` |
| `virtual_camera.hal.rc` | `virtual_camera` | core | non : `disabled` |
| `vendor.vivo.hardware.nativecamera.provider@1.0-service.rc` | `hal_nativecamera_default` | main | non : `persist.sys.nativecamera=1` |
| `vspr.rc` | `vsp_service` | main | non : `persist.vivo.vspservice=1` |
| `aisealhostservice.rc` | `aisealhostservice` | — | non : `sys.boot_completed=1` et `service.aiseal.enable=1` |
| `hidservice.rc` | `hidservice` | — | non : `disabled` |
| `customcenter.rc` | `customcenter` | — | non : `disabled` |
| `anywherecontrol.rc` | `anywherecontrol` | main | non : `disabled` |
| `blank_screen.rc` | `blank_screen` | — | non : aucun `class` |
| `catselog.rc` | `catselog` | main | non : `persist.vendor.vivo.catselog=start` |

Restent en place, non touchés :

| Fichier | Pourquoi |
|---|---|
| `vdfs.rc` | système de fichiers distribué vivo, lié au partage que le propriétaire garde |
| `dmesgd.rc` | service AOSP (en-tête « Copyright (C) 2022 The AOSP ») |

`system_ext/etc/init` contient 29 `.rc` MediaTek (`aee_aed`, `mdlogger`,
`thermald`, `mobile_log_d`, `consyslogger`, `wificond`, `hwservicemanager`…).
Ce sont des services de la plateforme vivo, pas des services vivo nommés : hors
du script, et le propriétaire ne les a pas demandés.

## 3. AIDL et matrice de compatibilité

`/system/etc/vintf/manifest.xml` et ses 16 fragments déclarent 25 noms. Ceux de
vivo : `android.frameworks.vivocameraservice.service`,
`vendor.factory.hardware.vivoatcmd`, `vendor.vivo.hardware.camera.cameralog`,
`…camera.provider`, `…camera.vop`, `…camera3rd.provider`,
`…nativecamera.provider`, `…osccamera.provider`, `vivo.sensor.cwbnotify`.

Quatre services **s'enregistrent en AIDL sans être déclarés** :

| Service | Ligne du `.rc` | Déclaré ? |
|---|---|---|
| `aisealhostservice` | `interface aidl aiseal_host` | non |
| `customcenter` | `interface aidl customcenter` | non |
| `hidservice` | `interface aidl hidservice` | non |
| `virtual_camera` | `interface aidl virtual_camera` et `…ICameraProvider/virtual/0` | non |

C'est le cas que le porteur a vu sur un port réel : `addService` répond
`LOG(FATAL)`, `servicemanager` meurt, l'affichage avec lui. **Attendu ici, non
revérifié sur l'appareil.** `aisealhostservice` est le plus dangereux : il
démarre à `sys.boot_completed=1`, quand `SystemUI` se lance.

## 4. `addService` dans les jarres

Chaînes des `classes*.dex` de `services.jar` (38 433 461 o, même empreinte que
`docs/BOOT-PATCHES.md` §4.7) et de `vivo-services.jar` (20 247 556 o).

Services enregistrés par le framework vivo : `vivo_behavior_service`,
`vivo_rrm`, `pogokeyboard`, `vivoArtKeeperService`, `aonService`.

HAL vivo appelées, sans implémentation sur un `vendor` Samsung :
`vendor.vivo.hardware.vperf.IVPerf/default`, `…vcode.IVcode/default`,
`…bspservice.IBSPService/default`, `…vlight.IVlight/default`,
`…bbkts.IBbktsAidl/default`, `…pogokeyboard.IPogoKeyboard/default`,
`…vmediametrics.IVMediaMetrics/default`, `…vivodispcolor.IVivoDispColorAdapter/default`,
`…omnipotentservice.IOmnipotentService/default`.

Ces appels échouent proprement (service absent) : ils ne tuent pas
`system_server`. Le risque `LOG(FATAL)` est du côté des services qui
s'enregistrent. `framework.jar` n'a pas été lu : la liste peut être incomplète.

## 5. Le classement

| Classe | Services | Décision |
|---|---|---|
| Indispensable au système vivo | `servicemanager`, `vold`, `keystore2`, `surfaceflinger`, `zygote`, `vdfs` | garder |
| Nécessaire au port | `apexd`, `installd`, `netd`, `lmkd`, `logd`, `hwservicemanager` | garder |
| Utile mais non bloquant | `vivocameraserver`, `hal_cameralog_default`, `hal_nativecamera_default`, `vivoatcmd-hal-1` | utiles quand la caméra vivo marchera ; aujourd'hui ils bouclent |
| Inutile sur un Samsung | `bbk_atrace`, `netboosterd`, `catselog`, `anywherecontrol` | neutraliser |
| Nuisible sur un Samsung | `vspflinger`, `vsp_service`, `dcdiming`, `vivosymphonyservice`, `vivoperfservice`, `vivonrtservice`, `misctrl`, `roundphone`, `media.vivocodec`, `virtual_camera`, `aisealhostservice`, `customcenter`, `hidservice`, `blank_screen` | neutraliser |

### Le détail, service par service

| Service | Fichier | Conséquence observée ou attendue |
|---|---|---|
| `vspflinger` | `vspflinger.rc` | second flinger d'affichage vivo ; le S20 est piloté par `surfaceflinger` et le composer Samsung. **Attendu** : écran noir ou clignotement |
| `dcdiming` | `dcdiming.rc` | gradation d'écran vivo, redémarrée à chaque changement de `surfaceflinger`. **Attendu** : boucle de redémarrage, scintillement |
| `vsp_service` | `vspr.rc` | moteur de rendu VSP vivo, sans pipeline vivo. **Attendu** : échec, journal plein |
| `vendor.vivosymphonyservice` | `vivosymphonyservice.rc` | tourne sous `u:r:artd:s0`. **Attendu** : refus SELinux ou arrêt immédiat |
| `vendor.vivoperfservice` | `vivoperfservice.rc` | lit des nœuds de performance vivo absents du noyau Samsung. **Attendu** : erreurs en boucle |
| `vivo_nrt_service` | `vivonrtservice.rc` | ordonnanceur NRT vivo, noyau vivo. **Attendu** : échec |
| `misctrl` | `misctrl.rc` | `class core`, `root`, lit la partition `misc` au format vivo. **Attendu** : échec au tout début du démarrage |
| `roundphone` | `roundphone.rc` | géométrie d'écran rond vivo ; la dalle du S20 est plate. **Attendu** : rien d'utile |
| `media.vivocodec` | `mediavivocodec.rc` | codecs vivo absents du `vendor` Samsung. **Attendu** : échec au démarrage |
| `virtual_camera` | `virtual_camera.hal.rc` | enregistre deux AIDL non déclarées. **Attendu** : `LOG(FATAL)` si démarré |
| `aisealhostservice` | `aisealhostservice.rc` | enregistre `aiseal_host`, non déclaré, **à la fin du démarrage**. **Attendu** : écran noir juste après l'animation |
| `customcenter` | `customcenter.rc` | enregistre `customcenter`, non déclaré. **Attendu** : `LOG(FATAL)` s'il est activé |
| `hidservice` | `hidservice.rc` | enregistre `hidservice`, non déclaré. **Attendu** : `LOG(FATAL)` s'il est activé |
| `vivocameraserver` | `vivocameraserver.rc` | `onrestart class_restart cameraWatchdog` ; sans HAL caméra vivo. **Attendu** : redémarrage en boucle de la classe caméra |
| `hal_cameralog_default` | `vendor.vivo.hardware.camera.cameralog@1.0-service.rc` | HAL de journal caméra, `class main`, démarrée à chaque boot. **Attendu** : échec de lien |
| `hal_nativecamera_default` | `vendor.vivo.hardware.nativecamera.provider@1.0-service.rc` | fournisseur caméra natif vivo. **Attendu** : échec, inutile ici |
| `vivoatcmd-hal-1` | `vendor.factory.hardware.vivoatcmd-service.rc` | HAL AT de production, `class hal` démarrée au boot. **Attendu** : échec |
| `bbk_atrace` | `bbk_atrace.rc` | enveloppe `atrace` BBK, aucun journal BBK. **Certain** : inutile |
| `netboosterd` | `netboosterd.rc` | accélérateur réseau vivo, extensions `netd` vivo. **Attendu** : inutile |
| `catselog` | `catselog.rc` | journaux de l'eSE vivo ; l'eSE du S20 est Samsung. **Attendu** : échec |
| `anywherecontrol` | `anywherecontrol.rc` | télécommande vivo, `disabled`. **Certain** : inutile |
| `blank_screen` | `blank_screen.rc` | aide vivo d'écran noir, sans `class`. **Certain** : n'a pas à rester |

La neutralisation est la même partout : le fichier est renommé
`<nom>.rc.off`. `init` ne lit pas ce qui ne finit pas par `.rc`. Aucun contenu
n'est coupé, et `--revert` remet le nom d'origine. Un commentaire ligne par
ligne se décale au premier changement d'image ; un renommage, non.

## 6. Le dégraissage demandé

Ce qui **reste**, sur la demande du propriétaire :

| Élément | Chemin | Taille mesurée |
|---|---|---|
| Partage vivo | `system/priv-app/VivoShare` + `vdfs.rc` | 44,0 Mio |
| Boutique | `system/app/BBKAppStore` | 90,6 Mio |
| Cloud | `system/app/BBKCloud` | 59,1 Mio |
| Thèmes | `system/app/VivoThemeRes` | 158,0 Mio |
| Musique | `VivoMusicWidgetMix`, `VivoMusicMixCard` | non mesuré |
| Clavier | `system/priv-app/JoviIme` | non mesuré |

Ce qui **part** (`--with-packages`, 11 paquets) :

| Paquet | Octets | Pourquoi |
|---|---|---|
| `VivoBrowser` | 125 689 747 | navigateur vivo, demandé par le propriétaire |
| `Vivo3rdAlgoService` | 29 605 547 | algorithmes ISP vivo absents ; boucle et fige la galerie |
| `VivoUnionApk` | 109 200 667 | SDK de régie publicitaire BBK |
| `VivoGptAgent` | 204 917 778 | agent GPT vivo, cloud chinois |
| `vivogamespace` | 47 303 037 | espace de jeux BBK |
| `vivoPay` | 22 413 893 | paiement vivo |
| `com.vivo.quickpay` | 643 368 | QuickPay, derrière vivo Pay |
| `IqooPowerSaving` | 8 906 951 | économie d'énergie iQOO |
| `vivoDemoVideo` | 6 880 647 | vidéos de démonstration |
| `Goodix9916_thp_RawCheck` | 2 647 817 | autotest dalle tactile Goodix 9916 vivo |
| `Goodix9916_thp_SensorCheck` | 2 159 922 | idem |
| **total** | **560 369 374** | **534,4 Mio** |

**CarLife n'est pas dans cette image**, comme `VivoWallet`, `VivoShop`,
`VivoCommunity`, `VivoGuide` et `VivoAIGC` : absents de `system/app`,
`system/priv-app`, `system_ext` et `product`. Rien à retirer, c'est dit plutôt
qu'inventé. Rien d'autre n'est retiré.

## 7. Compteurs avant et après

| Compteur | Avant | Après |
|---|---|---|
| fichiers `.rc` actifs dans `/system/etc/init` | 91 | 69 |
| services vivo de la liste, actifs | 22 | 0 |
| dont lancés sans propriété | 11 | 0 |
| services AIDL vivo enregistrés sans déclaration VINTF | 4 | 0 |
| paquets vivo de la liste présents | 11 | 0 |
| octets des paquets | 560 369 374 (534,4 Mio) | 0 |
| nouveaux fichiers | — | 22 `.rc.off` (quelques Kio) |

La taille gagnée dans l'image est **inférieure** à 534,4 Mio : `system.img` est
compressé en LZ4HC. Le gain exact demande deux reconstructions avec
`mkfs.erofs -zlz4hc` et n'a pas été mesuré.

## 8. Le script

```sh
bash hw/vivo/neutralize-boot-services.sh --tree /mnt/system --check
bash hw/vivo/neutralize-boot-services.sh --tree /mnt/system --apply
bash hw/vivo/neutralize-boot-services.sh --tree /mnt/system --apply --with-packages
bash hw/vivo/neutralize-boot-services.sh --tree /mnt/system --revert
```

| Garantie | Comment |
|---|---|
| arbre inconnu refusé | il faut `ro.build.version.sdk=37`, `ro.system.build.fingerprint=vivo/`, `system/etc/init/hw/init.rc` et `system/etc/init/vdfs.rc`. Sinon code 3, dans tous les modes |
| idempotent | l'état se lit dans le nom `.rc.off` et dans le manifeste de sauvegarde ; un second `--apply` répond `deja neutralise` |
| `--check` n'écrit rien | aucune écriture avant `--apply` |
| retour exact | `--revert` renomme les `.rc.off` et replace les paquets |
| sauvegarde | `../vivo-off-<arbre>/`, refusée si elle est dans l'arbre |
| cible absente | code 2, sauf si le script l'a déjà déplacée |

Essai sur un arbre d'essai avec les vrais `.rc` : `--check` (24 fichiers dans
l'arbre), `--apply` (33 changements), second `--apply` (0 changement),
`--revert` (33 éléments remis), arbre inconnu (code 3). Le script n'a pas été
lancé sur l'image montée du téléphone : elle n'est pas sur la machine.

## 9. Ce qui reste incertain sans téléphone

| Point | Pourquoi | Comment le lever |
|---|---|---|
| Les 22 services sont-ils la cause de l'écran noir ? | le `LOG(FATAL)` est la règle, pas une mesure sur ce port ; SELinux peut arrêter le service avant l'enregistrement | `adb logcat -b all`, chercher `avc: denied` et « not declared » |
| `aisealhostservice` est-il le premier fautif ? | il démarre à `sys.boot_completed=1`, comme `SystemUI` | démarrer avec `service.aiseal.enable=0` et comparer |
| Le `vendor` Samsung ajoute-t-il des services vivo ? | le `vendor` n'est pas dans l'OTA vivo | `grep -r vivo /vendor/etc/init` sur le téléphone |
| La liste `addService` est-elle complète ? | `framework.jar` n'a pas été lu | extraire `framework.jar` et refaire la recherche |
| Le gain en octets d'image | compression EROFS non refaite | `mkfs.erofs -zlz4hc` avant et après |
| Les 29 `.rc` MediaTek | hors demande, non traités | les neutraliser un par un, avec un log |
