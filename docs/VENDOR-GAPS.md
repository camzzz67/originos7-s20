# Écarts entre le `vendor` LineageOS 24.0 et un système Android 17

Ce document mesure ce qui manque entre le `vendor` de LineageOS 24.0 `x1s` et
un système Android 17. Il donne les noms exacts, la version, le caractère
`required` ou `optional`, puis le correctif et son test sur les vraies images.

Toutes les valeurs ci-dessous viennent de fichiers extraits, pas d'une fiche de
ROM. Les outils sont dans [`hw/vendor/gaps/`](../hw/vendor/gaps/README.md).

## 0. Ce qui a été lu, et ce qui ne l'a pas été

| Objet | Source | Taille | Identité |
|---|---|---|---|
| `vendor` LineageOS 24.0 `x1s` | `lineage-24.0-20261211-nightly-x1s-signed.zip` | 253 452 288 o | sha256 `6c2103a1…95246a` |
| matrices et manifeste du `vendor` | `vendor/etc/vintf/` extrait (EROFS) | 1 matrice, 1 manifeste, 31 fragments | voir §1 |
| `system` LineageOS 24.0 (Android 17) | même zip, `system.new.dat.br` → `system.img` | 1 197 543 424 o | ext4, `ro.build.version.sdk=37` |
| matrices du système | `system/etc/vintf/compatibility_matrix.7.xml` | 223 512 o, 99 `<hal>` | `level="7" type="framework"` |
| manifeste du système | `system/etc/vintf/manifest.xml` + 10 fragments | 18 entrées après filtre de niveau | `type="framework"` |

**Le système vivo Android 17 est lisible depuis le 2026-12-13.** Il vient de
l'OTA `PD2609` du 2026-09-19, téléchargé par plages HTTP, jamais en entier :
36 444 o d'en-tête et de manifeste, puis 882 723 429 o d'opérations (35 sur
12 971 539 606, soit 6,8 % du payload). Ce qui a été lu côté vivo :

| Objet vivo | Lu | Preuve |
|---|---|---|
| `system/etc/vintf/manifest.xml` + 15 fragments | oui, entiers | `/system/etc/vintf/manifest/` |
| `system_ext/etc/vintf/manifest.xml` + 2 fragments | oui, entiers | `/etc/vintf/manifest/` |
| `/system/bin`, `/system_ext/bin` | 396 binaires | `--framework-root` de l'outil |
| `hwservicemanager` | oui, entier (136 760 o) | `system_ext/bin/hwservicemanager` |
| noms de `/system/lib64` | 1 256 noms | listing seul, fichiers non lus |
| `compatibility_matrix.*.xml` de vivo | **non** | compression par blocs non décodée, voir §9.10 |

Le substitut LineageOS 24.0 reste utile pour un point : c'est lui qui a servi à
valider l'outil avant que le système vivo ne soit lisible. Les chiffres du §1 et
du §3 décrivent cette paire-là. Le §2bis et le §8ter ci-dessous décrivent la
vraie paire : `vendor` LineageOS 24.0 et système vivo.

## 1. Les deux matrices, en chiffres

| | `vendor` LineageOS (matrice d'appareil) | Système Android 17 (matrice framework) |
|---|---|---|
| Fichier | `vendor/etc/vintf/compatibility_matrix.xml` | `system/etc/vintf/compatibility_matrix.7.xml` |
| Racine | `<compatibility-matrix version="9.0" type="device">` | `<compatibility-matrix version="9.0" type="framework" level="7">` |
| `target-level` | absent (il est dans `manifest.xml`, `target-level="7"`) | 7 |
| Entrées `<hal>` | 9, toutes `required` | 99 éléments, **0 `optional`** |
| Entrées après découpage par interface | 9 | 127 |
| `<system-sdk>` | `37` | satisfait : le manifeste système déclare 29 à 37 |
| `<vendor-ndk>` | absent des deux côtés | absent |
| `<kernel>` | absent | `4.14.336` et `4.19.325` selon la config |

Le manifeste du `vendor` est `<manifest version="9.0" type="device" target-level="7">` :
13 entrées dans `manifest.xml`, 31 fragments dans `manifest/`, 83 entrées au
total. `target-level="7"` est exactement le plus petit niveau pour lequel un
système Android 17 livre encore une matrice. **Ce point est réglé** : c'est la
raison du choix LineageOS dans [`VENDOR.md`](VENDOR.md).

## 2. Sens 1 — le `vendor` exige, le système ne sert pas

Neuf entrées sont `required` dans la matrice d'appareil. Trois sont servies par
le système Android 17 : `android.frameworks.sensorservice@1.0::ISensorManager/default`
(HIDL, `max-level="8"`), `android.hidl.memory@1.0::IMapper/ashmem` et
`android.system.wifi.keystore@1.0::IKeystore/default` (`max-level="7"`).

**Cinq ne sont pas servies, et la sixième l'est :**

| Entrée exigée | Version | État | Preuve côté système |
|---|---|---|---|
| `android.frameworks.displayservice@1.0::IDisplayService/default` | 1.0 | **required**, non servie | aucune bibliothèque `android.frameworks.displayservice*` dans `system/lib64`, aucun binaire, aucune offre |
| `android.frameworks.schedulerservice@1.0::ISchedulingPolicyService/default` | 1.0 | **required**, non servie | aucune bibliothèque, aucun binaire, aucune offre |
| `android.hardware.graphics.composer@2.1::IComposer/vr` | 2.1 | **required**, non servie | aucun manifeste ne déclare `/vr` ; le `vendor` a `2.4/default` |
| `android.hidl.allocator@1.0::IAllocator/ashmem` | 1.0 | **required**, non servie | aucun service ne l'enregistre, ni `system/bin` ni `system_ext/bin` |
| `android.hidl.manager@1.0::IServiceManager/default` | 1.0 | **required, servie** | symboles `android::hidl::manager::V1_0::IServiceManager` dans `hwservicemanager` |
| `android.hidl.token@1.0::ITokenManager/default` | 1.0 | **required**, non servie | `hwservicemanager` refuse de l'enregistrer — voir §2bis |

Deux corrections sur ce tableau, mesures a l'appui : `hidl.manager` est en
realite **servie** par `hwservicemanager` (symboles `V1_0`, chaine
`Failed to register hwservicemanager with itself.`), et `hidl.token` n'est
**pas** servie (chaine `Not registering android.hidl.token service because it
is no longer supported`). Le detail, entree par entree, est au §2bis.

## 3. Sens 2 — le système exige, le `vendor` ne déclare pas

La matrice framework 7 marque 127 entrées (99 éléments) comme obligatoires. Le
manifeste du `vendor` en couvre 42. **85 ne sont pas déclarées.** Ce chiffre
paraft élevé, et il l'est : la matrice 7 d'AOSP 17 est un modèle complet, qui
exige presque toutes les HAL, y compris automobile, TV et UWB. Aucune image
d'appareil ne la respecte en entier. Le `vendor` LineageOS, lui, n'en déclare
pas 85.

Les plus importantes, celles qui touchent ce téléphone :

| Entrée exigée par la matrice 7 | Version | Déclaré par le `vendor` ? |
|---|---|---|
| `android.hardware.gatekeeper@1.0::IGatekeeper/default` | 1.0 | non — le `vendor` a l'AIDL `android.hardware.gatekeeper.IGatekeeper/default` |
| `android.hardware.nfc@1.2::INfc/default` | 1.2 | non — AIDL `android.hardware.nfc.INfc/default` |
| `android.hardware.radio@1.5-6::IRadio/slot1`, `slot2`, `slot3` | 1.5 à 1.6 | non — AIDL `radio.network`, `radio.data`, … `slot1`/`slot2`, pas de `slot3` |
| `android.hardware.radio@1.2::ISap/slot1`, `slot2` | 1.2 | non — AIDL `radio.sap.ISap/slot1`, `slot2` |
| `android.hardware.sensors@1.0,2.0-1::ISensors/default` | 1.0, 2.0-2.1 | non — AIDL `android.hardware.sensors.ISensors/default` v3 |
| `android.hardware.thermal@2.0::IThermal/default` | 2.0 | non — AIDL `android.hardware.thermal.IThermal/default` v3 |
| `android.hardware.usb@1.0-3::IUsb/default` | 1.0 à 1.3 | non — AIDL `android.hardware.usb.IUsb/default` v3 |
| `android.hardware.wifi@1.3-6::IWifi/default` | 1.3 à 1.6 | non — AIDL `android.hardware.wifi.IWifi/default` |
| `android.hardware.security.keymint.IKeyMintDevice/default` | 1-2 | non — le `vendor` a `android.hardware.keymaster@4.0` |
| `android.hardware.health.storage.IStorage/default` | 1 | non |
| `android.hardware.power.IPower/default` | 2-3 | AIDL `v7` : **plus haut** que la plage exigée |
| `android.hardware.light.ILights/default` | 1-2 | non déclaré |
| `android.hardware.vibrator.IVibratorManager/default` | 1-2 | non déclaré (le `vendor` a `IVibrator/default` v2) |

La liste complète des 85 est dans le rapport JSON produit par l'outil (§6).
Elle contient aussi `atrace`, `automotive.*`, `tv.*`, `uwb`, `weaver`,
`broadcastradio`, `contexthub`, `dumpstate`, `oemlock`, `rebootescrow`,
`renderscript`, `media.omx`, `media.c2@1.0`, `soundtrigger3`, `secure_element`,
`authsecret`, `confirmationui`, `identity`, `input.processor`, `ir`,
`neuralnetworks`, `biometrics.face`, `biometrics.fingerprint@2.1-3`,
`boot@1.2`, `gnss.IGnss` (AIDL), `graphics.allocator` (AIDL),
`camera.provider@2.4-7` (HIDL) et `radio.config`.

## 4. Sens 3 — le système sert, le `vendor` ne demande pas

Quatorze HAL du système ne sont demandées par aucune entrée de la matrice
d'appareil. Aucune n'est un problème : un `vendor` n'a pas à réclamer une HAL
dont il n'a pas besoin. Ce sont des avertissements seulement.

```
android.system.net.netd@1.1::INetd/default
android.system.net.netd.INetd/default v1
android.system.suspend.ISystemSuspend/default v1
android.system.vold.IVold/default v1
android.system.keystore2.IKeystoreService/default v6
android.frameworks.stats.IStats/default v2
android.frameworks.cameraservice.service@2.2::ICameraService/default
android.frameworks.cameraservice.service.ICameraService/default v3
android.frameworks.devicestate.IDeviceStateService/default v1
android.frameworks.location.altitude.IAltitudeService/default v2
android.frameworks.vibrator.IVibratorControlService/default v1
android.hardware.media.c2@1.2::IComponentStore/software
android.hardware.media.c2.IComponentStore/software v2
netutils-wrapper 1.0
```

## 5. Sens 4 — le `vendor` déclare, mais rien ne l'implémente

Avec cinq alias vérifiés à la main, **aucune** entrée déclarée n'est sans
implémentation. Les alias sont réels, pas des exceptions de complaisance :

| Paquet déclaré | Binaire qui le sert, présent dans `vendor/bin/hw/` |
|---|---|
| `android.hardware.radio`, `android.hardware.radio.sap` | `rild` |
| `vendor.samsung.hardware.radio.*` | `sehradiomanager` |
| `android.hardware.graphics.composer3` | `android.hardware.composer.hwc3-service.slsi` |
| `android.hardware.media.c2` | `samsung.hardware.media.c2-service` |

Sans ces alias, l'outil signale 33 entrées : 31 de radio (un seul binaire porte
tout le paquet) et 2 dont le binaire ne porte pas le nom du paquet. C'est une
limite de la recherche par nom, pas une absence de service.

## 2bis. Les six entrées, sur la vraie paire (système vivo + `vendor` LineageOS)

Pair mesurée le 2026-12-13 : `vendor` LineageOS 24.0 `x1s` (`vendor.img`,
253 452 288 o, sha256 `6c2103a1…95246a`) et système vivo `PD2609` Android 17
tiré de l'OTA. **Ce n'est pas le système qui exige ces six entrées, c'est la
matrice d'appareil du `vendor`** ; le système ne fait que servir ou refuser.

| Entrée exigée | Déclarée par vivo ? | Servie par un binaire vivo ? | Action | Risque |
|---|---|---|---|---|
| `android.frameworks.displayservice@1.0::IDisplayService/default` | **non** : aucun des 19 manifestes vivo ne la nomme, aucune bibliothèque dans les 1 256 noms de `/system/lib64` | non : aucun binaire ne porte le nom du paquet | **retirer** | sans conséquence : aucun binaire du `vendor` ne lie la bibliothèque |
| `android.frameworks.schedulerservice@1.0::ISchedulingPolicyService/default` | **non** : même constat | non | **retirer** | sans conséquence : même raison |
| `android.hardware.graphics.composer@2.1::IComposer/vr` | **non** : aucun manifeste vivo ne déclare de `composer`, ni `2.1`, ni l'instance `vr` | non : voir la limite du §9.10 | **retirer** | sans conséquence pour `/vr` ; l'affichage du `vendor` passe par `hwc3` AIDL, non mesuré |
| `android.hidl.allocator@1.0::IAllocator/ashmem` | **oui** : fragment `etc/vintf/manifest/android.hidl.allocator@1.0-service.xml`, `max-level="8"` | déclaré ; le service `ashmem` est donc annoncé par vivo | **servir** | plus de risque : vivo déclare le service que le `vendor` exige |
| `android.hidl.manager@1.0::IServiceManager/default` | **oui**, mais à la version 1.2 : `etc/vintf/manifest.xml`, `@1.2::IServiceManager/default` | oui : `hwservicemanager` porte les symboles `V1_2` et la chaîne « Failed to register hwservicemanager with itself. » | **servir** (l'outil écrit `remplacer 1.2`, voir §9.10) | nul : la version 1.2 couvre une exigence de 1.0 |
| `android.hidl.token@1.0::ITokenManager/default` | **oui** : `etc/vintf/manifest.xml`, `@1.0::ITokenManager/default`, `max-level="8"` | **non** : le même binaire dit « Not registering android.hidl.token service because it is no longer supported » | **retirer** (déclarée, mais refusée à l'exécution) | le `vendor` lie `lib64/libmedia_omx.so` ; cet échec existe déjà avant tout changement |

Ce que la vraie paire change par rapport au système LineageOS :

1. **`hidl.allocator` est déclarée par vivo.** Le système du zip ne la servait
   pas ; le refus annoncé au §9.8 tombe. Le seul client du `vendor`
   (`bin/hw/android.hardware.neuralnetworks@1.3-service.eden-drv`) trouvera un
   service.
2. **`hidl.token` est déclarée par vivo, et refusée par vivo.** Le manifeste
   de vivo annonce `@1.0::ITokenManager/default` ; son `hwservicemanager`
   contient la chaîne `Not registering android.hidl.token service because it is
   no longer supported`. La déclaration est donc périmée : VINTF dit « servie »,
   le binaire refuse. C'est la même conclusion que sur LineageOS, avec une
   preuve de plus, côté vivo cette fois. Depuis le 2026-12-13, l'outil lit ce
   refus avant l'offre : l'action est **retirer**, pas servir.
3. **`displayservice` et `schedulerservice` restent absentes des deux côtés.**
   Rien ne change pour elles.
4. **`composer@2.1/vr` reste sans objet.** Aucun manifeste vivo ne déclare
   l'instance `vr`.

Preuves par fichier, sur la paire LineageOS 24.0 (`vendor` + `system` du zip),
conservées pour mémoire :

| Entrée | Code présent ? | Qui l'appelle ? | Peut-on la servir ? |
|---|---|---|---|
| `frameworks.displayservice@1.0` | **non** : aucune bibliothèque `android.frameworks.displayservice*` dans `system/lib64`, aucun binaire, aucune entrée de manifeste | personne : aucun fichier du `vendor` ne la cite hors de la matrice (`grep -a` sur tout l'arbre) | **non** : le code a quitté AOSP et le `vendor` ne le livre pas |
| `frameworks.schedulerservice@1.0` | **non** : idem, aucune bibliothèque, aucun binaire | personne : seul `compatibility_matrix.xml` nomme le paquet | **non** : même raison |
| `composer@2.1::IComposer/vr` | oui, mais pas cette instance : le `vendor` sert `android.hardware.graphics.composer@2.4::IComposer/default` (`manifest.xml`) et `android.hardware.graphics.composer3` AIDL v3 (`manifest/hwc3-default.xml`). Le binaire `android.hardware.composer.hwc3-service.slsi` lie `composer@2.4`, `composer@2.1-resources` et `composer@2.2-resources` | personne : aucune instance `vr` dans un manifeste, et `hwc3` ne demande que `default` | **non, et sans objet** : `/vr` est l'instance du casque, elle n'existe sur aucun chemin de ce téléphone |
| `hidl.allocator@1.0::IAllocator/ashmem` | la bibliothèque existe des deux côtés (`vendor/lib64` **et** `system/lib64` : `android.hidl.allocator@1.0.so`), mais aucun service ne l'enregistre : pas de binaire `*allocator*` dans `system/bin`, pas dans `system_ext/bin`, et `hwservicemanager` ne la déclare pas | `lib{64}/hw/android.hardware.soundtrigger@2.3-impl.so` et `bin/hw/android.hardware.neuralnetworks@1.3-service.eden-drv` : les deux la lient en `DT_NEEDED` | **non** : l'interface est là, le service qui doit répondre ne l'est pas |
| `hidl.manager@1.0::IServiceManager/default` | **oui** : `hwservicemanager` (lien `system/bin` → `system_ext/bin`), symboles `android::hidl::manager::V1_0::IServiceManager`, chaîne « register hwservicemanager with itself » | tout client HIDL, donc le `vendor` entier : 49 HAL HIDL | **oui, déjà servie** : l'entrée est légitime et doit rester `required` |
| `hidl.token@1.0::ITokenManager/default` | le binaire existe et dit l'inverse : `Not registering android.hidl.token service because it is no longer supported`, plus `Failed to register ITokenManager with hwservicemanager.` | `lib{64}/libgui.so`, `lib{64}/libmedia_omx.so`, `libstagefright_bufferqueue_helper.so` lient `android.hidl.token@1.0-utils.so` | **non** : Android 17 refuse explicitement de l'enregistrer |

Trois conséquences que la première version de ce document ratait :

1. **`hidl.manager` est servie.** L'ancien outil la comptait comme bloquante
   parce qu'il ne lit que les manifestes et pas le binaire. Écrire
   `optional="true"` dessus contournait une exigence qui était déjà tenue.
2. **`hidl.token` n'est pas servie.** C'est l'inverse de la note du §2, et la
   preuve est une chaîne dans le binaire, pas une déduction.
3. **`composer@2.1/vr` n'a pas de sens sur ce téléphone.** Le `vendor` déclare
   `2.4/default`, et la matrice framework 7 ne demande que `default`. `/vr` est
   une entrée héritée de l'arbre commun `universal9830`, recopiée dans la
   matrice et jamais servie.

Ce que le §2 annonçait comme « six entrées non servies » est donc : **cinq**
non servies, et **une** servie mais invisible pour un outil qui ne lit que les
manifestes. Sur la vraie paire vivo, la dernière lecture donne **quatre**
retraits, **quatre** services déclarés et **une** réécriture de version inutile
(§8quater).

## 6. Ce qui arrête le démarrage, et ce qui ne l'arrête pas

La crainte de [`VENDOR.md`](VENDOR.md) §5 était : « si le système vivo ne sert
pas ces HAL, la vérification échoue dans l'autre sens ». **La mesure ne
confirme pas cette crainte comme blocage de démarrage.**

Ce que la mesure montre, sur la vraie paire LineageOS 24.0 (`vendor` + `system`) :

| Fait mesuré | Valeur |
|---|---|
| `system/bin/init`, bibliothèques liées | 19 `NEEDED` : `libbase`, `libcutils`, `libext4_utils`, `libfs_mgr`, `libgsi`, `liblog`, `liblogwrap`, `liblp`, `libprocessgroup*`, `libselinux`, `libunwindstack`, `libutils`, `libvendorsupport`, `libc++`, `libc`, `libm`, `libdl` — **pas `libvintf`** |
| chaîne `vintf` dans `init` | aucune |
| `system/bin/checkvintf` | **absent** |
| `system/bin/vintf` | présent, lié à `libvintf` : c'est l'outil manuel |
| ligne `vintf` dans `system/etc/init/*.rc` | aucune |
| le manifeste système sert-il les entrées du §2 ? | non (4 servies, 5 non) |
| cette paire est-elle publiée ? | oui, c'est le build officiel `x1s` de LineageOS |

Autrement dit : **la vérification croisée de `libvintf` n'est pas dans le chemin
de démarrage de cette génération.** Le code existe toujours
(`system/libvintf/VintfObject.cpp`, `checkCompatibility()` traite les deux sens
comme `INCOMPATIBLE`), mais `init` ne l'appelle pas et aucun binaire de contrôle
n'est lancé au démarrage. La vérification a lieu au build, à la génération d'un
paquet OTA et dans les tests VTS.

Conséquence pratique : les 5 entrées non servies du §2 et les 85 du §3 **ne
bloquent pas le démarrage**. Le correctif du §7 reste utile — il rend la paire
conforme si un contrôle strict est lancé, et il coûte une ligne par entrée —
mais il ne faut pas en attendre un démarrage. Le §2bis montre qu'une de ces
entrées n'a pas besoin d'être touchée du tout : `hidl.manager` est servie.

Ce qui peut réellement arrêter le démarrage, par ordre de probabilité :

| # | Cause | Pourquoi | État de la preuve |
|---|---|---|---|
| 1 | **Politique SELinux** | le `vendor` porte `etc/selinux/precompiled_sepolicy` lié à l'empreinte `ff3041d3…e51ad` de *son* système. Le système vivo aura une autre empreinte, donc la politique précompilée sera refusée ; `init` doit alors reconstruire depuis `vendor_sepolicy.cil` (423 637 o, présent) et la politique plateforme vivo. | probable, à mesurer |
| 2 | **Runtime HIDL côté système** | 49 des HAL déclarées par le `vendor` sont HIDL. Elles ont besoin de `hwservicemanager` et `libhidlbase`/`libhwbinder` sur le système. Le système Lineage les a ; celui de vivo peut les avoir retirés. | à vérifier : `ls /system/bin/hwservicemanager` et `getprop ro.boot.hardware` |
| 3 | **HAL Samsung remplacées** | le `vendor` Lineage n'est pas le `vendor` Samsung : audio, caméra, empreinte, radio et composer sont des implémentations AOSP/Lineage. Le framework vivo appelle ses propres services. | voir §8 |
| 4 | **`odm`** | pas de partition `odm` dans la table `super` du build ; l'`odm` Android 11 resté en place ne sert à rien et peut gêner. | déjà écrit dans `VENDOR.md` |

## 7. Le correctif

[`hw/vendor/gaps/fix-vendor-matrix.py`](../hw/vendor/gaps/fix-vendor-matrix.py)
lit la matrice d'appareil du `vendor`, trouve les entrées `required` que le
manifeste système ne sert pas, et les rend non bloquantes. Il ne touche à rien
d'autre : ni version, ni interface, ni commentaire, ni indentation.

```sh
# lecture seule, code de sortie 3 s'il reste une entrée bloquante
python3 hw/vendor/gaps/fix-vendor-matrix.py \
    --matrix  work/x/lv/etc/vintf/compatibility_matrix.xml \
    --framework-manifest work/x/ls/vintf/manifest.xml \
    --device-manifest work/x/lv/etc/vintf/manifest.xml --check

# écriture : optional="true" sur chaque entrée bloquante
python3 hw/vendor/gaps/fix-vendor-matrix.py ... --apply --mode optional

# écriture : suppression des blocs <hal> (quand l'interface n'existe pas du tout)
python3 hw/vendor/gaps/fix-vendor-matrix.py ... --apply --mode remove

# retour en arrière
python3 hw/vendor/gaps/fix-vendor-matrix.py --matrix ... --revert
```

Garanties du script :

- `--check` ne modifie rien et sort 3 quand une entrée bloque ;
- `--apply` garde l'original dans `<fichier>.orig` et écrit
  `<fichier>.gapfix.json` (empreintes, mode, liste exacte des entrées) ;
- après écriture il relit le fichier : XML valide, nombre d'entrées attendu,
  ensemble modifié égal à l'ensemble prévu, aucune entrée hors cible modifiée ;
- `--expect "a, b, c"` échoue si la liste changée n'est pas exactement celle-là ;
- `--revert` remet l'original et vérifie son sha256 ;
- `--manifest` existe aussi, en mode `--remove` seulement (une entrée de
  manifeste ne peut pas être `optional`).

Un second outil, [`vintf_matrix.py`](../hw/vendor/gaps/vintf_matrix.py), produit
la comparaison dans les quatre sens et un rapport JSON. C'est lui qui a produit
les chiffres de ce document.

## 7bis. `serve-required.py` : servir d'abord, retirer ensuite

[`hw/vendor/gaps/serve-required.py`](../hw/vendor/gaps/serve-required.py)
remplace l'approche du §7. Pour chaque entrée `required` de la matrice
d'appareil, il choisit une action dans cet ordre :

| Ordre | Action | Condition, lue dans les fichiers |
|---|---|---|
| 1 | `servir` | le manifeste système offre l'entrée, version compatible (règle HIDL/AOSP) |
| 2 | `remplacer` | le système offre le même nom, la même interface et la même instance, à une autre version : la ligne `<version>` est réécrite sur celle qui est offerte |
| 3 | `retirer` | un binaire système refuse explicitement le service (`Not registering <paquet> service…`), ou l'instance n'est déclarée par aucun manifeste, ou aucune implémentation n'existe |
| 4 | `servir` | un binaire système porte le paquet, en clair ou en nom manglé C++ (`7android4hidl7manager`) |

Le risque de chaque `retirer` n'est pas deviné : l'outil lit les `DT_NEEDED`
de tout l'arbre `vendor` (analyse ELF en Python, sans `readelf`) et nomme les
fichiers qui lient l'interface. Trois verdicts possibles, jamais « incertain » :

- `servie - aucun changement` ;
- `retiree, sans consequence pour X : …` ;
- `retiree, casse probablement X (fichiers)`.

```sh
ARGS="--matrix work/v/root/etc/vintf/compatibility_matrix.xml \
      --device-manifest  work/v/root/etc/vintf/manifest.xml \
      --framework-manifest work/s/root/etc/vintf/manifest.xml \
      --framework-root   work/s/root \
      --vendor-root      work/v/root"

python3 hw/vendor/gaps/serve-required.py $ARGS --list    # tableau seul
python3 hw/vendor/gaps/serve-required.py $ARGS --check   # defaut, sort 3 si la matrice doit changer
python3 hw/vendor/gaps/serve-required.py $ARGS --apply
python3 hw/vendor/gaps/serve-required.py --matrix … --revert
```

Garanties :

- `--check` ne modifie rien et sort 3 dès qu'une entrée n'est pas servie ;
- `--apply` garde l'original dans `<fichier>.orig` et écrit
  `<fichier>.serve-required.json` (empreintes, actions, risques) ;
- avant d'écrire, il relit le résultat : XML valide, nombre d'entrées égal à
  `avant - retraits`, version remplacée réellement offerte, aucune autre entrée
  modifiée, et **aucune entrée encore exigée sans offre ni implémentation** ;
- il refuse `--apply` sans `--framework-root` : une absence de preuve dans un
  arbre partiel n'est pas une preuve d'absence ;
- `--revert` remet l'original et vérifie son sha256.

`fix-vendor-matrix.py` reste intact : c'est la comparaison, et son mode
`optional` reste disponible pour les entrées du §3.

## 8. Test sur la vraie image

Fichiers réels : matrice d'appareil et manifeste du `vendor` LineageOS 24.0,
manifeste du système LineageOS 24.0. Aucune écriture sur le téléphone.

| Étape, avec `fix-vendor-matrix.py` | Résultat |
|---|---|
| `--check` avant | **6 entrées bloquantes**, code 3 |
| `--apply --mode optional` | `entries 9 -> 9`, `changed 6`, `VERIFY OK`, `BLOCKING after: 0` |
| `--check` après | code 0, `BLOCKING 0` |
| `diff` | exactement 6 lignes changées, `optional="true"` ajouté, rien d'autre |
| `target-level` du manifeste | **`7`**, manifeste non touché (sha256 identique) |
| `--revert` | sha256 `eefdf065…829086`, identique à l'original, `VERIFY OK` |
| `--apply --mode remove` sur une copie | `entries 9 -> 3`, 6 blocs retirés |
| `--expect` faux / juste | `VERIFY FAILED` code 2, fichier non écrit / accepté |

Empreintes de la matrice d'appareil : originale
`eefdf0657bcbfd194b8d7ca75282d4584e058d0a7d4dd39ae87029f33a829086`, après
`optional` `231e4abccbeb19222fc91242383dc5d7bac1f71bc0185f3ace47a29d8218f7a1`,
après `remove` `a6519214dd28531e…` (9 → 3 entrées).

Les trois essais de `serve-required.py` sur les mêmes fichiers sont au §8bis.

## 8bis. `serve-required.py` sur les vraies images

Mêmes fichiers réels, même journée. Le `vendor.img` a été retéléchargé et
affiché : 253 452 288 o, sha256 `6c2103a1…95246a`, identique au §0. Le système
est le LineageOS 24.0 Android 17 du même zip. Sortie réelle, non retouchée :

```
exit 3
entrees 9, requises 9 - 4 servir, 5 retirer
A CHANGER 5 entree(s) : 5 retiree(s), 0 remplacee(s)
```

Le tableau complet, ligne par ligne avec preuve et risque, est au §2bis. Les
quatre lignes `servir` (`sensorservice`, `hidl.manager`, `hidl.memory`,
`wifi.keystore`) sont la sortie complète de l'outil, pas un résumé.

`--apply` sur la vraie matrice :

```
$ python3 hw/vendor/gaps/serve-required.py $ARGS --apply
exit 0
ECRIT work/v/root/etc/vintf/compatibility_matrix.xml
  sauvegarde  work/v/root/etc/vintf/compatibility_matrix.xml.orig
  etat        work/v/root/etc/vintf/compatibility_matrix.xml.serve-required.json
  sha256      eefdf0657bcbfd19 -> 8573bdc181ec9b40
  entrees     9 -> 4 (5 retiree(s), 0 remplacee(s))
VERIFY OK

$ python3 hw/vendor/gaps/serve-required.py $ARGS --check
exit 0
SERVED toutes les entrees requises sont servies - rien a changer
```

Le même fichier, avec l'ancien outil, en lecture seule :

```
$ python3 hw/vendor/gaps/fix-vendor-matrix.py --matrix … --framework-manifest … --check
BLOCKING 6
exit 3
```

Les deux outils ne disent pas la même chose, et c'est le point : l'ancien
compte `hidl.manager` comme un manque (il ne lit que les manifestes), le
nouveau la voit servie dans le binaire et la garde. Sur les cinq autres, ils
sont d'accord : il n'y a rien à servir.

Cette exécution date d'avant les corrections du §8quater. Depuis, sur cette
paire aussi, `composer@2.1::IComposer/vr` passerait de `servir` à `retirer` :
le binaire en cause est le même `surfaceflinger`. Ce n'est pas re-mesuré ici.

## 8ter. `serve-required.py` sur la vraie paire, par l'outil et par les images

Deux exécutions sur la même paire : `vendor` LineageOS 24.0 (`vendor.img`) et
système vivo extrait d'abord en arbre, puis lu directement dans les images.

Sortie réelle, arbre vivo (manifestes lus dans `/system/etc/vintf` et
`/etc/vintf`, 396 binaires scannés), **non retouchée**, après les deux
corrections du 2026-12-13 (§8quater) :

```
exit 3
entrees 9, requises 9
ENTREE                                                                     ACTION     RISQUE
android.frameworks.displayservice@1.0::IDisplayService/default             retirer    retiree, sans consequence pour l'affichage (evenements d'ecran) : aucun binaire du vendor ne la lie
android.frameworks.schedulerservice@1.0::ISchedulingPolicyService/default  retirer    retiree, sans consequence pour l'audio (priorite des threads audio) : aucun binaire du vendor ne la lie
android.frameworks.sensorservice@1.0::ISensorManager/default               servir     servie - aucun changement
android.hardware.graphics.composer@2.1::IComposer/vr                       retirer    retiree, sans consequence pour l'affichage : cette instance n'existe pas ici, le vendor declare android.hardware.graphics.composer@2.4::IComposer/default
android.hidl.allocator@1.0::IAllocator/ashmem                              servir     servie - aucun changement
android.hidl.manager@1.0::IServiceManager/default                          remplacer  remplacee par la version 1.2 que le systeme sert - le bus HIDL (hwservicemanager) recoit cette version
android.hidl.memory@1.0::IMapper/ashmem                                    servir     servie - aucun changement
android.hidl.token@1.0::ITokenManager/default                              retirer    retiree, casse probablement le partage de tampons graphiques (libgui, libmedia_omx) (lib64/libmedia_omx.so) - cet echec existe deja avant le retrait
android.system.wifi.keystore@1.0::IKeystore/default                        servir     servie - aucun changement

A CHANGER 5 entree(s) : 4 retiree(s), 1 remplacee(s)
```

La commande, sans extraction préalable :

```sh
python3 hw/vendor/gaps/serve-required.py \
    --matrix           work/vendor/root/etc/vintf/compatibility_matrix.xml \
    --device-manifest  work/vendor/root/etc/vintf/manifest.xml \
    --framework-manifest work/vivo/framework/system/etc/vintf/manifest.xml \
    --framework-manifest work/vivo/framework/etc/vintf/manifest.xml \
    --framework-root   work/vivo/framework \
    --vendor-root      work/vendor/root --check
```

Et la même chose **en lisant les images**, sans extraire 9,8 Go :

```sh
python3 hw/vendor/gaps/serve-required.py \
    --system-img work/system.img --system-img work/system_ext.img \
    --vendor-img work/vendor/vendor.img --check
```

Sortie réelle de la seconde commande : la même table, à l'octet près (`diff`
vide), code 3, en 51 s sur 9,8 Go + 0,36 Go + 0,25 Go d'images. `--matrix`,
`--device-manifest` et `--framework-manifest` ne sont pas donnés : l'outil les
lit dans les images.

Deux faux positifs de la version précédente, corrigés et tenus par des tests
(§8quater) :

- `composer@2.1::IComposer/vr` était jugé `servir` parce qu'un binaire contenait
  la chaîne `android.hardware.graphics.composer`. Deux binaires la portent :
  `system_ext/bin/aee_aed`, l'outil de journal de crash de vivo, et
  `system/bin/surfaceflinger`, qui appelle `getHwComposer` en client. Aucun ne
  sert la HAL. Un binaire ne compte plus que s'il porte aussi le nom de
  l'interface et celui d'une méthode, et ces deux noms sont écartés
  explicitement, avec la raison écrite dans le code ;
- `hidl.token` était jugé `servir` parce que le manifeste de vivo la déclare,
  alors que le `hwservicemanager` de vivo refuse de l'enregistrer. Le refus est
  maintenant lu avant l'offre : le manifeste ne sauve plus une HAL que le
  processus qui l'enregistrerait refuse.

## 8quater. Les deux faux positifs, corrigés le 2026-12-13

Deux verdicts de §2bis venaient de l'outil, pas des fichiers. Les deux sont
corrigés, et neuf tests les tiennent ([`test-serve-required.py`](../hw/vendor/gaps/test-serve-required.py),
`python3 hw/vendor/gaps/test-serve-required.py`, 9 tests, `OK`).

### `composer@2.1::IComposer/vr`

L'outil comptait un binaire comme implémentation dès qu'il contenait le nom du
paquet. Deux binaires vivo le contiennent : `system_ext/bin/aee_aed` (l'outil de
journal de crash, qui recopie les noms de HAL qu'il collecte) et
`system/bin/surfaceflinger` (le composeur d'affichage, qui appelle
`getHwComposer` en **client**). Aucun ne sert la HAL.

La règle est maintenant : le nom du paquet ne suffit pas. Le binaire doit porter
aussi le nom de l'interface et celui d'une méthode (`getHwComposer` pour
`IComposer`, `getSensorList` pour `ISensorManager`, …). Deux noms restent exclus
en toutes circonstances, avec la raison écrite dans le code : `aee_aed` et
`surfaceflinger`. Le verdict devient **retirer**, et la raison est la bonne :
le `vendor` déclare `2.4::IComposer/default`, jamais `/vr`.

Tests : `test_package_name_alone_is_not_a_client` (nom seul → retirer),
`test_interface_without_a_method_is_not_a_client` (paquet + interface → pas un
serveur), `test_a_real_client_carries_the_method` (les trois → servir),
`test_crash_log_that_only_names_the_package_is_not_a_client` (aee_aed écarté),
`test_the_display_compositor_is_a_client_not_a_server` (surfaceflinger écarté),
`test_the_vendor_instance_is_still_the_reason_to_remove`.

### `hidl.token@1.0::ITokenManager/default`

L'offre du manifeste était lue avant tout le reste. Elle gagnait, alors que le
`hwservicemanager` de vivo dit, dans son propre texte : « Not registering
android.hidl.token service because it is no longer supported ».

La règle est maintenant : un refus explicite d'un binaire passe avant l'offre.
Une HAL déclarée mais refusée à l'exécution est retirée comme une HAL inutile,
avec le risque nommé (`lib64/libmedia_omx.so` la lie). Le verdict devient
**retirer**, preuve `system_ext/bin/hwservicemanager refuse explicitement ce
service`.

Tests : `test_refusal_beats_the_manifest_offer` (offre satisfaisante + refus →
retirer), `test_without_the_refusal_the_offer_still_serves` (garde-fou : même
offre, pas de refus → servir).

### Ce qui ne change pas

`hidl.manager@1.0` reste **remplacer 1.2** : c'est ce que demande la liste de
démarrage, même si la règle AOSP rend cette réécriture inutile (§9.11). Le test
`test_manager_keeps_the_version_rewrite` le fige.

### Suite : la liste de démarrage

La sortie ci-dessus est écrite dans
[`hw/vendor/gaps/boot-services.tsv`](../hw/vendor/gaps/boot-services.tsv), et
[`apply-gaps.sh`](../hw/vendor/gaps/apply-gaps.sh) l'applique à un arbre ou lit
l'image. Le détail, les garanties et la limite sont dans
[`VENDOR-BOOT-SERVICES.md`](VENDOR-BOOT-SERVICES.md).

## 9. Ce qui reste cassé, même après le correctif

1. **Les 85 entrées du §3.** Le `vendor` ne les déclare pas. Le correctif du §7
   ne les crée pas : il ne sait que rendre le côté `vendor` moins exigeant. Si
   un jour un contrôle strict tourne, c'est ce sens qui échouera, pas l'autre.
2. **Les HAL Samsung remplacées.** Le `vendor` Lineage fournit `rild` (AIDL v2),
   `android.hardware.camera.provider-service.samsung`,
   `android.hardware.biometrics.fingerprint-service.samsung`,
   `android.hardware.composer.hwc3-service.slsi`, l'audio AOSP et l'empreinte
   AIDL v4. Ce ne sont pas les services Samsung d'Android 11. Tout ce que le
   framework vivo attend d'un `vendor` Samsung (extensions `vendor.samsung.*`,
   `sepolicy` Samsung, propriétés `ro.vendor.*` Samsung) est remplacé par du
   Lineage. Le port doit donc viser un système qui accepte une couche AOSP.
3. **`ro.board.api_level`.** Le `vendor` Lineage le porte à `202604` (mesuré
   dans `build.prop`), mais la propriété `ro.vendor.api_level` reste absente.
   Un système Android 17 la lit pour décider des compatibilités ; à défaut il
   retombe sur `ro.board.api_level`.
4. **`odm`.** Aucun `odm` Android 17. Laisser l'`odm` Android 11 en place est le
   choix le moins risqué, et c'est ce que fait le zip de `hw/vendor/`.
5. **La vérification VINTF elle-même.** Sur le système vivo, on ne sait pas si
   un contrôle strict est lancé au démarrage (vivo peut avoir ajouté le sien).
   Le correctif couvre ce cas ; il ne prouve rien.
6. **Le démarrage.** Rien dans ce document ne remplace un essai sur le
téléphone.
7. **Le système vivo.** Ses manifestes et 396 de ses binaires sont lus (§2bis,
   §8ter). Ce qui reste non lu : ses matrices de compatibilité, et les binaires
   dont les blocs LZ4 ne se décodent pas (§9.10). Un verdict « absent » repose
   donc sur les manifestes et sur le jeu de binaires décodés, pas sur la totalité
   de `/system/bin`.
8. **`hidl.allocator` et `hidl.token`.** L'allocateur n'est plus un retrait :
   vivo le déclare (§2bis), le risque annoncé tombe. Le jeton reste refusé par
   vivo lui-même, et le `vendor` le lie (`lib64/libmedia_omx.so`). Ce qui n'est
   pas prouvé, c'est ce que fait un client à l'exécution ; la mesure s'arrête
   aux fichiers.
9. **`composer@2.1/vr`.** Le retrait est prouvé inoffensif pour l'instance
   `vr`, pas pour l'affichage en général. L'affichage dépend de `hwc3` AIDL v3
   et de `composer@2.4/default`, deux chemins que ce document ne teste pas.
10. **Trois limites de lecture, nommées.** (a) Les matrices vivo
    (`compatibility_matrix.{7,8,202404,202504,202604,device}.xml`) ne sont pas
    décodées : elles sont compressées par blocs EROFS avec index compactés sur
    2 octets, et le lecteur de ces essais n'a pas su les défaire. Elles ne
    servent pas au verdict, qui n'utilise que les manifestes. (b) 213 fichiers
    du `vendor` et une partie de `/system/bin` ont des blocs LZ4 « décalés » que
    le lecteur n'a pas défaits ; ils sont comptés absents par l'outil, alors
    qu'ils existent. (c) Les bibliothèques de `/system/lib64` de vivo pour ces
    interfaces sont connues par leur nom seulement (`android.hidl.allocator@1.0.so`,
    `android.hidl.token@1.0.so`, `android.hidl.memory@1.0.so`,
    `android.hardware.graphics.composer@2.1.so` à `@2.4.so`), pas par leur
    contenu.
11. **`hidl.manager` : l'outil écrit 1.2.** La règle AOSP veut qu'une offre
    `@1.2` couvre une exigence `@1.0`. `vintf_matrix.satisfies` ne lit la plage
    que si la matrice écrit `1.0-1.2` ; sur `1.0` seul, il conclut à une
    réécriture. L'action est inutile mais inoffensive : la matrice demanderait
    alors 1.2, que vivo sert. Elle n'est pas corrigée ici pour ne pas changer
    les chiffres des §1, §3 et §8.

## 10. Reproduire

Extraction réellement utilisée le 2026-12-13 (Linux, sans root) :

```sh
curl -L -o lineage.zip https://mirrorbits.lineageos.org/full/x1s/20261211/lineage-24.0-20261211-nightly-x1s-signed.zip
sha256sum lineage.zip        # e2ad35f2…465480, identique au §0
unzip -o lineage.zip vendor.new.dat.br vendor.transfer.list system.new.dat.br system.transfer.list system_ext.new.dat.br system_ext.transfer.list
python3 -c 'import brotli,sys; open(sys.argv[2],"wb").write(brotli.decompress(open(sys.argv[1],"rb").read()))' vendor.new.dat.br vendor.new.dat
python3 sdat2img.py vendor.transfer.list vendor.new.dat vendor.img
sha256sum vendor.img         # 6c2103a1…95246a, identique au §0
fsck.erofs --extract=work/vendor/root vendor.img        # erofs-utils 1.7.1, deb extrait sans root
debugfs -R "rdump /system/etc/vintf root/etc/vintf" system.img   # ext4, lecture seule
debugfs -R "cat /system/etc/vintf/manifest.xml" system.img
debugfs -R "cat /bin/hwservicemanager" system_ext.img > hwservicemanager
```

`hwservicemanager` n'est pas dans `system.img` : `/system/bin/hwservicemanager`
est un lien vers `/system/system_ext/bin/hwservicemanager`. Il faut donc
`system_ext.img` pour lire le binaire qui décide de `hidl.manager` et de
`hidl.token`.

Côté vivo, l'OTA se lit par plages et par blocs, sans les 13 Go :

```sh
# 1. l'en-tête et le manifeste du payload (36 444 o), pour connaître les
#    opérations et leurs plages
curl -r 61-36504 -o payload-hdr.bin '<lien OTA vivo>'

# 2. une seule opération, quand un fichier tombe dedans
curl -r <61+36444+offset>-<…+longueur-1> -o op.bin '<lien OTA vivo>'
zstd -d -c op.bin > op.raw          # l'opération est REPLACE_ZSTD (type 14)

# 3. les images reconstruites se lisent directement avec l'outil
python3 hw/vendor/gaps/serve-required.py \
    --system-img work/system.img --system-img work/system_ext.img \
    --vendor-img work/vendor/vendor.img --check
```

Les blocs sont des blocs EROFS de 4 096 o. Les fichiers sont soit en clair
(`layout 2`, données en ligne), soit compressés par blocs LZ4 (`layout 3`).
Mesures du 2026-12-13 : 35 opérations, 882 723 429 o sur 12 971 539 606 (6,8 %),
soit 0,88 Gio avec l'en-tête et une sonde de 64 Mio. Une exécution en mode image
sur les trois images prend 51 s.

La configuration du premier démarrage, elle, s'applique sans mesurer :

```sh
bash hw/vendor/gaps/apply-gaps.sh --check  --tree <vendor extrait>
bash hw/vendor/gaps/apply-gaps.sh --apply  --tree <vendor extrait>
bash hw/vendor/gaps/apply-gaps.sh --revert --tree <vendor extrait>
bash hw/vendor/gaps/apply-gaps.sh --check  --vendor-img vendor.img \
    --system-img system.img --system-img system_ext.img
```

Ensuite :

```sh
bash hw/vendor/fetch-vendor.sh                    # vendor.img, 253 Mo, vérifié
# extraire l'image (EROFS) puis :
python3 hw/vendor/gaps/vintf_matrix.py \
    --device-matrix        <extrait>/etc/vintf/compatibility_matrix.xml \
    --device-manifest      <extrait>/etc/vintf/manifest.xml \
    --framework-manifest   <système>/etc/vintf/manifest.xml \
    --framework-matrix     <système>/etc/vintf/compatibility_matrix.7.xml \
    --vendor-root          <extrait> --device-level 7 \
    --alias android.hardware.radio=rild \
    --alias vendor.samsung.hardware.radio=sehradiomanager \
    --alias android.hardware.radio.sap=rild \
    --alias android.hardware.graphics.composer3=android.hardware.composer.hwc3-service.slsi \
    --alias android.hardware.media.c2=samsung.hardware.media.c2-service \
    --json rapport.json --check
```

Pour reconstruire `vendor.img` après le correctif, il faut `mkfs.erofs`
(`erofs-utils` 1.9.4) :

```sh
mkfs.erofs -zlz4hc,12 --mount-point=/vendor \
    --file-contexts=<extrait>/etc/selinux/vendor_file_contexts \
    vendor-fixed.img <extrait>
```

La taille obtenue doit rester sous 1 072 431 104 octets, la place que la table
`super` donne à `vendor`. Le correctif ajoute quelques octets seulement.

## 10. Notre paire : système vivo Android 17 et vendor d'usine `x1s`

La question qui décide du port n'est pas le niveau VINTF, c'est la liste des
HAL que les binaires du système appellent. Ce qui suit porte sur nos deux
images : le système vivo `PD2609` (Android 17) et le vendor d'usine du `x1s`
(Android 11, `target-level` 4, VNDK 30) que `ci/build15.sh` livre.

### 10.1 Les 18 HAL qui comptent

Source vendor : `VENDOR-LEVEL.md` §2 et §3. Source système : `HAL-HIDL-ET-AIDL.md`
§2, qui lit la matrice AOSP niveau 7 ligne par ligne, et les mesures dans
`/system/lib64`, `service-wifi.jar` et `libbluetooth_jni.so`.

| HAL | Vendor `x1s` | Adaptateur HIDL dans l'image vivo | Verdict |
|---|---|---|---|
| `graphics.allocator` | HIDL 2.0 | oui, choisi selon la version du mapper (`AFFICHAGE-HIDL.md` §3.2) | bon |
| `graphics.composer` | HIDL 2.3 | oui, `HidlComposerHal.cpp` conservé | bon |
| `graphics.mapper` | HIDL 2.1 passthrough | oui, `Gralloc2Mapper` | bon |
| `audio` | HIDL 6.0 | oui au niveau 7 (`HAL-HIDL-ET-AIDL.md` §2) | bon au niveau 7, absent de la matrice 202604 |
| `power` | AIDL `IPower` | — (déjà AIDL) | bon |
| `keymaster` 4.0 | HIDL 4.0 | oui, `keystore2` par `km_compat` (`FINGERPRINT.md` §1) | bon |
| `gatekeeper` 1.0 | HIDL 1.0 | oui, matrice niveau 7 `:242-244` | bon |
| `sensors` 2.0 | HIDL 2.0 | oui, matrice `:632-635` | bon |
| `bluetooth` 1.0 | HIDL 1.0 | oui, 54 chaînes `HIDL::IBluetoothHci` | bon |
| `wifi` 1.4 | HIDL 1.4 | oui, classes `WifiHalHidlImpl` | bon, sous réserve du supplicant |
| `drm` 1.3 | HIDL 1.3 | oui, matrice `:223-225` | bon |
| `camera.provider` 2.6 | HIDL 2.6 | oui, matrice `:176-178` | bon côté HAL, application vivo perdue |
| `fingerprint` 2.1 | HIDL 2.1 | oui, matrice niveau 7 | HAL joignable, TA vivo absente du TEE Exynos |
| `neuralnetworks` 1.3 | HIDL 1.3 | inconnu | non décide au boot |
| `media.c2` 1.0 | HIDL 1.0 | inconnu, le système a aussi l'AIDL `software` | non décide au boot |
| `vibrator` | AIDL `IVibrator`, HIDL 2.2 | partiel : `IVibratorManager` absent | vibration simple probable, gestionnaire absent |
| `health` 2.0/2.1 | HIDL 2.0 et 2.1 | **non**, matrice `:315-321` AIDL seul | **perdu : jauge batterie** |
| `radio` `IRadio` 1.5 | HIDL 1.5 + 1.2 | **non**, matrice `:506-560` AIDL, seul `ISap` reste HIDL | **perdu : données mobiles et appels** |

### 10.2 Ce qui est prouvé, ce qui est supposé

- **Prouvé par les fichiers** : 13 des 18 HAL ont un chemin HIDL accepté par la
  matrice niveau 7, ou un chemin AIDL déjà servi par le vendor (`power`).
  `gatekeeper`, `sensors`, `bluetooth`, `wifi`, `drm`, `audio`, `camera` et
  `keymaster` sont dans ce cas.
- **Prouvé par les fichiers** : deux HAL n'ont aucun client HIDL dans le
  système, `health` et `radio`. La jauge batterie et les données mobiles n'ont
  donc pas d'interlocuteur.
- **Supposé** : que le système vivo applique la matrice AOSP niveau 7 ligne par
  ligne. Sa propre matrice n'a pas été extraite (`HAL-HIDL-ET-AIDL.md` §8).
- **Décidable seulement au démarrage** : `neuralnetworks`, `media.c2`, le
  supplicant Wi-Fi HIDL contre celui de vivo, et `IVibratorManager`.

### 10.3 Le verdict

Sur 18 HAL critiques : **13 joignables**, **2 perdues** (`health`, `radio`),
**1 partielle** (`vibrator`), **2 non décidées** (`neuralnetworks`, `media.c2`).

- Chance d'atteindre l'écran d'accueil avec ce vendor : **40 à 50 %**.
- Si le système atteint l'écran : écran et tactile probables, Wi-Fi probable,
  Bluetooth probable, son probable, caméra vivo perdue, empreinte improbable,
  verrouillage d'écran à vérifier, **pas de données mobiles**, jauge batterie
  absente.

Ces deux nombres sont une lecture de fichiers, pas une mesure sur téléphone.
Le prochain pas est un démarrage : `lshal`, `logcat` filtré sur `init`, `vold`,
`keystore2` et `system_server`, puis les trois points de
`DIAGNOSTIC-PREMIER-BOOT.md` §0bis.
