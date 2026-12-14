# Les autres HAL du vendor face à Android 17

Question : notre `vendor` (Android 11, `G981BXXSNHYB1`) déclare ses HAL en
HIDL. Android 17 les accepte-t-il encore, ou faut-il de l'AIDL ?

**Résultat mesuré :** AOSP 17 n'a supprimé aucun paquet HIDL. Ce qui a changé
est la **matrice de compatibilité framework niveau 7** : elle ne réclame plus
l'HIDL pour `power`, `vibrator`, `light`, `memtrack`, `health`, et pour `radio`
elle ne garde que `ISap`. Pour les autres, elle **exige toujours l'HIDL** :
audio 6.0, caméra 2.4-7, capteurs 2.0-2.1, keymaster 4.0, gatekeeper 1.0,
bluetooth 1.0-1, wifi 1.3-6, thermal 2.0, usb 1.0-3, drm 1.3-4, cas 1.1-2.

C'est le **système vivo** qui tourne sur le téléphone. Ses modules Wi-Fi et
Bluetooth sont des APEX, extraits et mesurés ici. Le Wi-Fi natif est en AIDL,
mais son service Java garde aussi le chemin HIDL. La conclusion « Wi-Fi ne
marchera pas » écrite dans la version précédente de ce document était **trop
forte** : elle s'appuyait sur l'absence de `.so`, et un client HIDL en Java n'a
pas besoin de `.so` par interface.

Mesures faites ici :

| Objet | Source | Taille |
|---|---|---:|
| manifeste du `vendor` | `vendor.img` de `base-v1.0.0`, extrait par `fsck.erofs` | `manifest.xml` 17 795 o, + 35 fragments |
| HAL déclarées | les 36 fichiers XML, lus par `ElementTree` | **92 entrées** |
| matrice framework 7 | `hardware/interfaces/compatibility_matrices/compatibility_matrix.7.xml` (branche `main`) | 799 lignes |
| `/system/lib64` du système vivo | payload `PD2609`, lu par HTTP Range | 1 254 entrées |
| APEX Wi-Fi | `system/apex/com.android.wifi.apex` | 53 755 904 o |
| service Wi-Fi Java | `service-wifi.jar` dans cet APEX | 6 521 401 o |
| APEX Bluetooth | `system/apex/com.android.bt.apex` | 41 205 760 o |
| APEX téléphonie | `system/apex/com.android.telephonycore.apex` | 4 296 704 o |

Comment les APEX ont été lus : ces fichiers sont compressés dans l'image
EROFS du système vivo. Une image creuse de 9 488 829 479 o a été remplie par
les seules plages utiles, puis `fsck.erofs` 1.9.4 (Alpine edge, `--path=`) a
extrait le fichier, décompressé. L'APEX est une archive ZIP dont la charge est
`apex_payload.img`, une ext4 lue par `debugfs`.

## 1. Ce que le vendor déclare

48 entrées `<hal>` dans `manifest.xml`, 92 au total avec les fragments.

| HAL | `format` | Version | Interface | Fichier |
|---|---|---|---|---|
| `android.hardware.audio` | hidl | 6.0 | `IDevicesFactory` | `manifest.xml` |
| `android.hardware.audio.effect` | hidl | 6.0 | `IEffectsFactory` | `manifest.xml` |
| `android.hardware.camera.provider` | hidl | 2.6 | `ICameraProvider` | `manifest.xml` |
| `android.hardware.sensors` | hidl | 2.0 | `ISensors` | `android.hardware.sensors@2.0-multihal.xml` |
| `android.hardware.keymaster` | hidl | 4.0 | `IKeymasterDevice` | `manifest.xml` |
| `android.hardware.gatekeeper` | hidl | 1.0 | `IGatekeeper` | `manifest.xml` |
| `android.hardware.radio` | hidl | 1.5 | `IRadio` `/slot1`, `/slot2` | `vendor.samsung.hardware.radio_manifest_2_30.xml` |
| `android.hardware.radio` | hidl | 1.2 | `ISap` `/slot1`, `/slot2` | idem |
| `android.hardware.radio.config` | hidl | 1.1 | `IRadioConfig` | idem |
| `android.hardware.bluetooth` | hidl | 1.0 | `IBluetoothHci` | `manifest.xml` |
| `android.hardware.wifi` | hidl | 1.4 | `IWifi` | `android.hardware.wifi@1.0-service.xml` |
| `android.hardware.wifi.hostapd` | hidl | 1.2 | `IHostapd` | `android.hardware.wifi.hostapd.xml` |
| `android.hardware.wifi.supplicant` | hidl | 1.3 | `ISupplicant` | `manifest.xml` |
| `android.hardware.power` | **aidl** | — | `IPower/default` | `power-samsung.xml` |
| `android.hardware.thermal` | hidl | 1.0 et 2.0 | `IThermal` | `vendor.samsung.hardware.thermal@1.0-manifest.xml` |
| `android.hardware.vibrator` | **aidl** | — | `IVibrator/default` | `vendor.samsung.hardware.vibrator-default.xml` |
| `vendor.samsung.hardware.vibrator` | hidl | 2.2 | `ISehVibrator` | `manifest.xml` |
| `android.hardware.light` | **aidl** | — | `ILights/default` | `lights-default-sec.xml` |
| `android.hardware.memtrack` | hidl | 1.0 | `IMemtrack` | `manifest.xml` |
| `android.hardware.health` | hidl | 2.0 et 2.1 | `IHealth` | `manifest.xml` + `android.hardware.health@2.1-samsung.xml` |
| `android.hardware.usb` | hidl | 1.3 | `IUsb` | `android.hardware.usb@1.3-service.coral.xml` |
| `android.hardware.drm` | hidl | 1.0, 1.3 | `IDrmFactory`, `ICryptoFactory` | `manifest.xml` + 2 fragments |
| `android.hardware.cas` | hidl | 1.2 | `IMediaCasService` | `android.hardware.cas@1.2-service-lazy.xml` |
| `android.hardware.soundtrigger` | hidl | 2.0 | `ISoundTriggerHw` | `manifest.xml` |

## 2. HAL par HAL : l'HIDL du vendor passe-t-il ?

Le fichier de matrice est
`hardware/interfaces/compatibility_matrices/compatibility_matrix.7.xml`.

| HAL | Ligne de matrice | Verdict |
|---|---|---|
| audio | `:10-13` hidl 6.0 et 7.0-1 | accepté |
| camera.provider | `:176-178` hidl 2.4-7 | accepté |
| sensors | `:632-635` hidl 1.0, 2.0-1 | accepté |
| keymaster | `:370-373` hidl 3.0, 4.0-1 | accepté |
| gatekeeper | `:242-244` hidl 1.0 | accepté |
| radio | `:506-560` aidl ; `:574-581` hidl `ISap` 1.2 seul | `IRadio` HIDL retiré |
| bluetooth | `:136-138` hidl 1.0-1 | accepté |
| wifi | `:768-770` hidl 1.3-6 | accepté par AOSP |
| power | `:491-493` aidl seul | HIDL retiré |
| thermal | `:673-675` hidl 2.0 seul | accepté |
| vibrator | `:736-746` aidl seul | HIDL retiré |
| light | `:405-411` aidl seul | HIDL retiré |
| memtrack | `:444-450` aidl seul | HIDL retiré |
| health | `:315-321` aidl seul | HIDL retiré de la matrice |
| usb | `:713-715` hidl 1.0-3 | accepté |
| drm | `:223-225` hidl 1.3-4 | accepté |
| cas | `:192-194` hidl 1.1-2 | accepté |
| soundtrigger | `:641-643` hidl 2.3 | nous avons 2.0 |

## 3. Le Wi-Fi : le natif est AIDL, le service Java garde l'HIDL

### 3.1 La partie native de l'APEX

`com.android.wifi.apex`, 53 755 904 o, charge ext4 de 53 563 392 o. `/lib64` :

| Fichier | Octets |
|---|---:|
| `android.hardware.wifi.common-V2-ndk.so` | 51 584 |
| `android.hardware.wifi.supplicant-V5-ndk.so` | 681 544 |
| `android.system.wifi.mainline_supplicant-ndk.so` | 218 456 |
| `libservice-wifi-jni.so` | 35 376 |
| `libvivowifi-service.so` | 763 496 |

`/bin/wpa_supplicant_mainline` : 3 603 568 o. Aucun `wifi@1.x.so`. Symboles
`aidl7android8hardware4wifi…supplicant` dans la bibliothèque et le démon. La
**partie native** est donc AIDL seulement.

### 3.2 La partie Java, elle, a encore les deux chemins

`/javalib` de l'APEX :

| Fichier | Octets |
|---|---:|
| `vivo-service-wifi.jar` | 22 405 720 |
| `service-wifi.jar` | 6 521 401 |
| `framework-wifi.jar` | 1 731 865 |

`service-wifi.jar` contient `classes.dex` (6 517 844 o). Classes lues dans le
dex :

| Classe HIDL | Classe AIDL |
|---|---|
| `WifiHalHidlImpl` | `HostapdHalAidlImpl` |
| `WifiChipHidlImpl` | `SupplicantStaIfaceHalAidlMainlineImpl` |
| `WifiStaIfaceHidlImpl` | `SupplicantStaIfaceHalAidlVendorImpl` |
| `WifiApIfaceHidlImpl` | `SupplicantStaIfaceHalAidlBase` |
| `WifiNanIfaceHidlImpl` | |
| `WifiRttControllerHidlImpl` | |
| `HostapdHalHidlImpl` | |
| `SupplicantStaIfaceHalHidlImpl` | |

Chaînes du même dex, qui montrent le choix à l'exécution :

```
HIDL service available for the Wifi Vendor HAL.
AIDL service available for the Wifi Vendor HAL.
No HIDL or AIDL service available for the Wifi Vendor HAL.
No HIDL or AIDL service available for SupplicantStaIfaceHal.
No HIDL or AIDL service available for hostapd.
Got zero HIDL supplicant ifaces. Stopping supplicant HIDL startup.
HIDL service declared: 
AIDL service declared: 
```

Le dex porte aussi les descripteurs `android/hardware/wifi/V1_0` à `V1_6`.
`/system/framework` contient `android.hidl.base-V1.0-java.jar` (12 906 o) et
`android.hidl.manager-V1.0-java.jar` (29 978 o), et **pas** de
`android.hardware.wifi-V1_4-java.jar` : les stubs Java de `IWifi` sont donc
dans le service lui-même.

### 3.3 Ce qui devrait être vrai pour que le secours marche

1. Le service HIDL du vendor démarre : `android.hardware.wifi@1.4-service`
   doit tourner comme démon `vendor`, et `hwservicemanager` doit l'enregistrer.
2. La version servie doit tomber dans la plage acceptée : 1.3 à 6 d'après
   `cm7.xml:768-770`, et nous avons 1.4.
3. SELinux doit autoriser le domaine du service Wi-Fi système à joindre
   `hal_wifi_default`. Nos `vendor_hwservice_contexts` viennent de Samsung et
   la politique vivo connaît `hal_wifi` : plausible, non vérifié.
4. Le supplicant doit être le bon. Vivo lance son propre
   `wpa_supplicant_mainline` en AIDL ; pour l'HIDL, c'est le binaire du vendor
   `android.hardware.wifi.supplicant@1.3-service` qui doit servir. Deux
   supplicants sur la même puce, c'est le risque réel : le code prévient
   « Got zero HIDL supplicant ifaces. Stopping supplicant HIDL startup ».
5. Le hostapd HIDL 1.2 doit servir pour le partage de connexion, distinct du
   Wi-Fi client.

**Plausible** : oui, le code de liaison existe et journalise explicitement le
cas HIDL. **Prouvé** : non.

## 4. Bluetooth, extrait et mesuré

`com.android.bt.apex`, 41 205 760 o, charge de 41 005 056 o. Dossiers `app/`,
`etc/`, `javalib/`, `lib64/`. Pas de `bin/`.

| Fichier `/lib64` | Octets |
|---|---:|
| `libbluetooth_jni.so` | 17 327 448 |
| `libaudioprocess.so` | 829 408 |
| `libopus_osmo.so` | 526 952 |
| `libleaudio_proprietary.so` | 417 160 |
| `liblc3.so` | 162 112 |
| `libbmr.so` | 152 752 |

Pas de `bluetooth@1.x.so`, mais **54 chaînes `HIDL::IBluetoothHci`** dans
`libbluetooth_jni.so` (`initialize::client`, `initialize::passthrough`,
`close::server`, `getHashChain::passthrough`). Les stubs sont liés en statique.
La pile référence aussi `bluetooth.audio@2.0` et `@2.1`, qui correspondent aux
fragments 2.1 de notre vendor.

## 5. Téléphonie et données cellulaires

`com.android.telephonycore.apex`, 4 296 704 o, ne contient que `etc/`,
`javalib/`, `priv-app/` : pas de `lib64/`, pas de `bin/`.

Dans `/system/lib64` : `radio@1.5.so` (1 428 288), `radio@1.6.so` (1 656 496),
`radio.config@1.1.so` (235 440), et `android.hardware.radio-V5-ndk.so`
(51 408, AIDL types communs). Dans `/system/framework` :
`telephony-common.jar` 7 123 533 o — **non lu**.

La matrice AOSP niveau 7 exige l'AIDL `radio.network`, `radio.data`,
`radio.sim`, `radio.messaging`, `radio.config`, `radio.modem`
(`cm7.xml:506-560`) et ne garde en HIDL que `ISap` (`:574-581`). Notre vendor
ne déclare aucun de ces services AIDL.

Les données cellulaires ne passent **pas** par le chemin du Wi-Fi : elles
passent par le RIL, donc par `android.hardware.radio`. Les deux sont
indépendants. Conséquence pratique : si le Wi-Fi échoue **et** que le RIL AIDL
manque, il n'y a **aucun accès Internet**, ni en Wi-Fi, ni en données mobiles.

## 6. Ce que la référence `y2s` dit du Wi-Fi

Recherche faite sur XDA, Telegram, sites de téléchargement, YouTube et TikTok.

- **Aucun fil XDA** pour ce port OriginOS 7 S20/S20+. Les fils S20 trouvés
  concernent d'autres ROM (ColorOS 16, ExtremeROM).
- **Aucune vidéo YouTube** de cet auteur sur ce port.
- **Aucun message Telegram lisible** : l'auteur écrit « put in my tg ports »
  mais ne publie pas le nom du canal. `t.me/redminote11tech` est un canal russe
  sans rapport.
- Les seules déclarations de l'auteur sont des légendes TikTok
  ([@redminote11.tech](https://www.tiktok.com/@redminote11.tech)) :
  « OriginOS 7 ported for s20+ / Y2S, put in my tg ports » et « yes the
  ultrasonic fingerprint works ». **Wi-Fi n'est jamais cité**, ni en bien ni en
  mal. Les commentaires TikTok sont derrière une connexion.

Donc la référence **ne prouve rien sur le Wi-Fi**. Une ROM qui démarre avec
l'écran n'est pas une ROM dont le Wi-Fi fonctionne. Le seul indice indirect est
le port ColorOS 16 du même modèle, d'un autre auteur, qui liste « Wifi » et
« Mobile data » comme fonctionnels — ROM et auteur différents, donc non
transposable.

## 7. Verdict final

**Wi-Fi : incertain, plus probablement oui que non.** Le service Java de vivo
garde les classes HIDL et la journalisation « HIDL service available for the
Wifi Vendor HAL ». La matrice Android 17 exige encore l'HIDL wifi 1.3-6, et
notre vendor sert 1.4. Ce qui reste à prouver : que le service vendor démarre,
que SELinux laisse passer, et que le supplicant HIDL prenne la main sur celui
de vivo.

**Données cellulaires : plutôt non.** Le RIL d'Android 17 attend l'AIDL et
notre vendor n'offre que `IRadio@1.5` HIDL.

**Ce que cela veut dire pour l'utilisateur :** si les deux échouent, le
téléphone n'a **aucun Internet**. Il reste un appareil hors ligne : appareil
photo, écran, appel d'urgence selon le modem. C'est la promesse honnête à
faire aujourd'hui. Il faut tester le Wi-Fi en premier, avant d'annoncer le port.

**Bluetooth : marchera**, 54 symboles `HIDL::IBluetoothHci` dans la pile, même
version 1.0 que le vendor.

**Le reste :** audio 6.0, caméra 2.6/3.x, capteurs 2.0-2.1, keymaster 4.0,
gatekeeper 1.0, drm 1.3-1.4 : matrice et client présents. `memtrack@1.0` HIDL
et `soundtrigger@2.0` : non servis. `usb@1.3`, `cas@1.2`, `thermal@2.0`,
`ISehCameraProvider@4.0` : incertains.

## 8. Ce que je n'ai pas pu vérifier

- Rien n'est observé à l'exécution : tout ce qui suit est lu dans les fichiers.
- Le `classes.dex` de `service-wifi.jar` n'a pas été décompilé : je lis des
  chaînes et des noms de classes, pas la condition exacte du choix AIDL/HIDL.
- La politique SELinux vivo pour `hal_wifi` : non lue.
- `telephony-common.jar` (7 123 533 o) : non extrait, donc le RIL de vivo n'est
  pas mesuré.
- La matrice de compatibilité de vivo (`compatibility_matrix.7.xml`,
  103 664 o) : extraction échouée.
- Le canal Telegram de l'auteur : nom inconnu, donc son avis sur le Wi-Fi
  reste hors d'atteinte.
