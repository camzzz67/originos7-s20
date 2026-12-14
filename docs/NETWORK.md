# Réseau, données et appels

État au 2026-12-12. Ce document dit ce qui est certain (documenté par une source
ou par le code AOSP), ce qui est probable et ce qui reste à vérifier sur
l'appareil. Rien ici n'est un résultat mesuré.

Fichiers associés : [`hw/ims/`](../hw/ims/README.md) pour la radio, la VINTF et
l'IMS ; [`hw/network/`](../hw/network/README.md) pour les APN et le contrôle de
la data au premier démarrage.

Ce document répond à cinq questions : ce qu'il faut pour que la data marche, ce
qui casse avec un framework vivo sur un vendor Samsung, comment garder le RIL
Samsung, ce qu'il faut pour les appels, et comment tester sur le téléphone.

---

## 0. Résumé honnête

| Point | Verdict | Pourquoi |
|---|---|---|
| Data et SMS en 4G | **probable** | Le framework Android 17 garde le repli HIDL `IRadio` 1.4/1.5, et le vendor Samsung expose cette interface. Deux obstacles restent : l'entrée VINTF et la configuration APN |
| Appels en mode circuit (CS) | **probable** sur 3G | Le chemin CS passe par le même RIL. En France la 2G est fermée, la 3G reste jusqu'en 2028-2029 |
| VoLTE | **difficile**, probablement non | Il faut trois choses à la fois, et deux manquent : une pile IMS liée au framework et le support modem/opérateur |
| VoWiFi | **improbable en l'état** | Même pile IMS, plus le profil ePDG de l'opérateur |
| IMEI | **probable** | L'IMEI est dans le modem et `/efs`, pas dans `system`. Il est lu par le RIL, pas par le framework |

Le point d'incertitude numéro un n'est pas le framework : c'est **ce que contient
exactement le vendor d'ArtisanROM**. Deux cas possibles, et ils changent la
méthode :

- vendor de type One UI 5 / Android 13 : radio **HIDL** `android.hardware.radio@1.4` ou `@1.5`, plus les extensions Samsung ;
- vendor reconstruit avec des blobs A556B (comme LineageOS 23/24 pour `x1s`) : radio **AIDL** `android.hardware.radio.*-V1-ndk` en version 1 ou 2.

La commande qui tranche est dans §5, étape 0 (`lshal | grep radio`). Ne rien
écrire avant de l'avoir lancée.

---

## 0.1 Le travail IMS déjà fait, et ce qui manque encore

Le dossier `hw/ims/` a préparé la partie radio. Rien n'est encore mesuré, mais la
chaîne est décrite et les outils existent.

| Déjà fait | Fichier | État |
|---|---|---|
| Diagnostic complet de l'appareil | `hw/ims/probe.sh` | prêt, jamais lancé |
| Matrice VINTF : retirer l'exigence AIDL, accepter le HIDL | `hw/ims/vintf/` | prêt |
| Propriétés radio candidates | `hw/ims/props/10-ims-port.prop` | aucune active |
| Surcharge `CarrierConfig` française | `hw/ims/carrierconfig/` | écrite, non compilée |
| APN français, data seulement | `hw/ims/apns/apns-conf-fr.xml` | incomplet, remplacé par `hw/network/apns/` |
| Plan de test numéroté | `hw/ims/test-plan.md` | prêt |
| Plan du service `sehradiomanager` | `hw/ims/compat/README.md` | plan seulement |
| Câblage radio dans le kit de boot | `hw/boot/04-radio-ims.sh` | simulation par défaut |

Ce qui manquait, et que `hw/network/` apporte :

1. **Des APN complets, MMS compris, présents avant le premier démarrage.**
   L'ancien fichier ne contenait que la data, laissait les MMS en commentaire et
   se copiait à la main.
2. **Un contrôle unique après démarrage.** `check-data.sh` dit si la SIM est
   vue, le réseau accroché, la data activée, l'APN présent, l'IP montée et
   internet joignable, avec une cause et une action à chaque échec.
3. **La liste de ce qui dépend de Samsung** (§4.3), pour arrêter d'attendre la
   VoLTE de ce port.

Ce qui manque encore, et qui ne s'écrit pas dans un fichier de configuration :

| Manque | Pourquoi | Conséquence |
|---|---|---|
| Liaison de l'`ImsService` au framework | la ressource `config_ims_mmtel_package` est dans `Telephony.apk` ; le nom du paquet vivo se lit sur le téléphone | sans elle, aucune pile IMS n'est appelée |
| Une pile IMS utilisable | celle de Samsung est signée Samsung et utilise les API Samsung ; celle de vivo attend un vendor vivo | pas de VoLTE |
| `sehradiomanager` compilé | se compile dans un arbre LineageOS, pas ici | icônes 5G / LTE+ dégradées |
| La preuve que le framework vivo garde le client HIDL | `RIL.java` AOSP le garde, un fork peut l'avoir retiré | si retiré, la data ne démarre pas du tout |

---

## 1. Ce qu'il faut pour que la data fonctionne

Le framework ne parle jamais au modem. Il parle à une **HAL radio**. Tout le
reste (APN, opérateur, SMS) passe par cette HAL.

### 1.1 La HAL radio

| Élément | Ce que le framework Android 17 attend | Dans le vendor Samsung `x1s` | Écart |
|---|---|---|---|
| Radio principale | AIDL `android.hardware.radio.{data,messaging,modem,network,sim,voice}` version 3 à 5 pour un appareil au niveau FCM 202604 ; `IRadioConfig` 3 à 5 | HIDL `android.hardware.radio@1.4::IRadio/slot1` et `slot2`, ou AIDL V1/V2 selon la base du vendor | Version absente ou trop basse. Le framework garde le repli HIDL 1.6/1.5/1.4 dans `RIL.java` (certain, code AOSP), donc le HIDL peut encore servir |
| SAP | `android.hardware.radio.sap.ISap/slot1` | `android.hardware.radio@1.2::ISap/slot1` | Présent en HIDL |
| Config SIM | `IRadioConfig/default` | `android.hardware.radio.config@1.1` (HIDL) | Présent, version ancienne |
| Extensions Samsung | Rien : AOSP ne les connaît pas | `vendor.samsung.hardware.radio@2.x::ISehRadio`, `...radio.bridge@2.0::ISehBridge`, `...radio.channel@2.0::ISehChannel` (instances `imsd`, `epdgd`) | Ignorées par le framework vivo. Conséquence : icône 5G, agrégation, état IMS et quelques fonctions Samsung perdus |

Sources : manifeste du device `exynos990-common` (LineageOS 19.1), matrices de
compatibilité AOSP 8 / 202404 / 202504 / 202604, `frameworks/opt/telephony/RIL.java`
(branche `android17-release`).

Le point important : **Android 17 n'a pas supprimé le client HIDL**. `RIL.java`
essaie `V1_6`, puis `V1_5`, puis `V1_4`, et n'utilise l'AIDL que si le proxy
AIDL est présent. Un vendor HIDL 1.4/1.5 peut donc, en théorie, piloter la
téléphonie d'OriginOS. Ce qui bloque d'abord est administratif : le **manifeste
VINTF** du vendor et la **matrice de compatibilité** du système vivo.

### 1.2 Les propriétés radio

| Propriété | Rôle | Présente dans le vendor Samsung | Ce que vivo attend |
|---|---|---|---|
| `vendor.sec.rild.libpath` | chemin de `libsec-ril.so`, lu par `rild` | oui | rien : c'est interne au vendor |
| `vendor.sec.rild.libpath2` | variante DSDS | selon le modèle | rien |
| `ro.vendor.epdg.support` | active le canal ePDG (VoWiFi) | oui (`true`) | rien |
| `ro.telephony.sim_slots.count` | nombre de slots connus du framework | à vérifier | à poser si le framework ne voit qu'un slot |
| `persist.radio.multisim.config` | mode mono/dual SIM | à vérifier | `dsds` seulement si deux SIM |
| `ro.telephony.default_network` | RAT préféré au boot | à vérifier | à poser si le téléphone reste en 2G |
| `persist.dbg.volte_avail_ovr` | force l'état VoLTE (débogage AOSP) | non | outil de test, pas un correctif |

Le vendor Samsung **n'utilise pas** `ro.telephony.ril_class` : le RIL est choisi
par `vendor.sec.rild.libpath` et par les fichiers `init.*.rc`. Recopier un
`ril_class` AOSP ne sert à rien.

Le vrai risque est ailleurs : le `build.prop` du système vivo peut poser des
propriétés `persist.radio.*` ou `ro.telephony.*` propres à vivo, qui écrasent
celles du vendor. À contrôler avec `getprop` avant de conclure.

### 1.3 La configuration opérateur

| Élément | Où | Utilisé par |
|---|---|---|
| Liste APN | `system/etc/apns-conf.xml`, `product/etc/apns-conf.xml` ou base `TelephonyProvider` | framework vivo. Le fichier vivo ne contient pas forcément les APN français |
| `CarrierConfig` | paquet `com.android.carrierconfig` (nom à relever chez vivo) + ses surcharges | framework vivo. Les valeurs Samsung du CSC ne sont pas lues |
| CSC Samsung | `/vendor/etc/csc/`, `floating_feature.xml`, `plmn_delta*.bin` | uniquement la pile Samsung (`com.sec.imsservice`, `SecTelephony`) |
| Config du RIL | `/vendor/etc/init/*ril*.rc`, `secril_config_svc` | `rild`, pas le framework |

Conséquence concrète : avec un système vivo, il faut fournir soi-même les APN
français et les valeurs `CarrierConfig` utiles. Le CSC Samsung, lui, continue de
s'appliquer côté modem (bandes, profils), ce qui est plutôt une bonne nouvelle.

Un APN manquant se voit tout de suite : `dumpsys telephony.registry` montre
`mDataConnectionState=DISCONNECTED` et `logcat -b radio` dit `apn not found`.

### 1.4 Le service IMS Samsung, et une correction importante

**Correction : le service IMS Samsung n'est pas dans le vendor.** Sur One UI, il
est dans le système :

| Paquet | Emplacement | Ce qu'il fait |
|---|---|---|
| `com.sec.imsservice` | `/system/priv-app/imsservice/` | implémentation `ImsService` / MmTel, `sharedUserId=android.uid.system`, signature Samsung |
| `com.sec.ims` | `ImsTelephonyService` selon le modèle | téléphonie IMS Samsung |
| `com.sec.sve` | système | moteur vidéo d'appel |
| `com.samsung.advp.imssettings` | système | réglages IMS |

Le vendor, lui, ne fournit que le **transport** : `ISehRadio`, `ISehBridge` et les
canaux `imsd` / `epdgd` de `vendor.samsung.hardware.radio.channel@2.0`.

Donc, dans ce port, **le service IMS Samsung est absent** : le système est vivo.
Et même si on copiait `imsservice.apk`, il ne démarrerait pas : il demande la
signature plateforme Samsung, `android.uid.system` et des API
`com.samsung.android.telephony.*` que le framework vivo n'a pas.

Ce que vivo attend à la place : **son propre `ImsService`**, dont le nom de
paquet est à relever sur l'image (`pm list packages | grep -i ims`), lié au
framework vivo, avec ses valeurs `CarrierConfig` et son APN IMS. Ce service
parle au RIL par l'interface standard, ou par des extensions vivo qui n'existent
pas dans le vendor Samsung.

### 1.5 Les APN français, présents dès le premier démarrage

`TelephonyProvider` lit `apns-conf.xml` **au premier démarrage**, au moment où
il crée sa base. Un fichier ajouté après n'est pas relu : il faut réinitialiser
les APN, ou effacer la base. C'est pourquoi le fichier est préparé pour l'image,
et pas pour une commande d'après coup.

Le fichier prêt est [`hw/network/apns/apns-fr.xml`](../hw/network/apns/apns-fr.xml)
: 20 blocs, tous les MNC français utiles, data **et** MMS. Les valeurs et leur
source sont dans
[`hw/network/apns/OPERATORS.md`](../hw/network/apns/OPERATORS.md) ; la source
unique est la liste APN de LineageOS 22.1, `prebuilt/common/etc/apns-conf.xml`.

| Opérateur | MNC | APN data | APN MMS | Centre MMS |
|---|---|---|---|---|
| Orange | 01 | `orange` | `orange.acte` | `http://mms.orange.fr`, proxy `192.168.10.200:8080` |
| Orange | 02 | `orange.fr` | `orange.acte` | idem |
| SFR | 09, 10 | `sl2sfr` | `mmssfr` | `http://mms1`, proxy `10.151.0.1:8080` |
| SFR | 11, 13 | `websfr` | `mmssfr` | idem |
| Bouygues | 20 | `mmsbouygtel.com` (data et MMS) | — | `http://mms.bouyguestelecom.fr/mms/wapenc`, proxy `62.201.129.226:8080` |
| Bouygues | 21, 88 | `ebouygtel.com` | `mmsbouygtel.com` | idem |
| Free | 15, 16 | `free` | `mmsfree` | `http://mms.free.fr`, sans proxy dans la source |

Deux pièges que la première version de `hw/ims/apns/` contenait :

- **208-11 et 208-13 ne vont pas sur `sl2sfr`** mais sur `websfr`. Recopier
  `sl2sfr` sur ces deux MNC casse la data.
- **Le proxy MMS d'Orange est `192.168.10.200`**, pas `192.168.10.106`.

Mise en place, avant de construire l'image :

```sh
bash hw/network/apns/build-apns-conf.sh \
  --base out/product/etc/apns-conf.xml --apply
bash hw/network/apns/build-apns-conf.sh --check out/product/etc/apns-conf.xml
```

La fusion retire les blocs dont le nom commence par `FR-`, ajoute les 20 blocs et
laisse le reste intact : le fichier vivo porte des APN de roaming qu'un
remplacement supprimerait. Le script refuse d'écrire si un bloc étranger change.

Le fichier vivo peut déjà contenir des APN français. Après fusion, il y a alors
des doublons pour le même MCC/MNC. Le framework choisit l'APN sélectionné par
l'utilisateur, sinon le premier qui correspond : un vieil APN vivo peut donc
l'emporter. À contrôler sur l'appareil :

```sh
adb shell content query --uri content://telephony/carriers \
  --projection name:apn:mcc:mnc:type:numeric | grep 208
```

Si un APN vivo inutilisable passe en premier, le désactiver dans les réglages
APN, ou retirer son bloc du fichier de l'arbre.

Si le téléphone a déjà démarré sans ces APN, dans l'ordre :

1. Réglages > Réseau > SIM > APN > menu > **Réinitialiser les APN**.
2. Ajouter l'APN à la main avec les valeurs du tableau.
3. En root : `rm /data/user_de/0/com.android.providers.telephony/databases/telephony.db*`,
   puis redémarrer.

### 1.6 Les fichiers vendor nécessaires à la radio

À contrôler présents dans le vendor extrait :

```
/vendor/bin/hw/rild
/vendor/bin/cbd
/vendor/bin/hw/secril_config_svc
/vendor/lib64/libsec-ril.so
/vendor/lib64/libril_sem.so
/vendor/lib64/libsecril-client.so
/vendor/lib64/libsemnativecarrierfeature.so
/vendor/lib64/vendor.samsung.hardware.radio@2.*.so
/vendor/lib64/vendor.samsung.hardware.radio.bridge@2.*.so
/vendor/lib64/vendor.samsung.hardware.radio.channel@2.*.so
/vendor/etc/vintf/manifest/*radio*.xml
/vendor/etc/init/*ril*.rc
/vendor/etc/init/init.baseband.rc
/vendor/etc/plmn_delta*.bin
/vendor/etc/floating_feature.xml
```

Les bibliothèques AIDL (si le vendor est récent) portent le nom
`vendor.samsung.hardware.radio.{data,messaging,sim,network,modem,voice}-V1-ndk.so`.

Pourquoi chacun compte : `rild` est le démon qui expose la HAL ; `libsec-ril.so`
contient le protocole Samsung ; `libril_sem.so` et `libsecril-client.so` sont ses
dépendances ; `plmn_delta*.bin` est la table des réseaux ; `floating_feature.xml`
active des fonctions modem. Un fichier manquant ne se voit pas au boot : il se
voit au premier appel RIL, avec `CANNOT_LOAD_RIL_LIB` ou `service not found`.

---

## 2. Ce qui casse concrètement

| Fonction | Ce qui casse | Symptôme | Diagnostic |
|---|---|---|---|
| IMEI | Rien, normalement : l'IMEI est dans le modem et `/efs`, lu par `IRadio.getDeviceIdentity` | `getImei()` renvoie `null`, « IMEI inconnu » dans À propos | `dumpsys telephony.registry \| grep -i imei`, `getprop ro.serialno`, `ls /efs` |
| Enregistrement réseau | Si la HAL ne se lie pas, aucun `ServiceState` | « Aucun service », pas de barres, pas de nom d'opérateur | `dumpsys telephony.registry`, `logcat -b radio`, `lshal` |
| Sélection d'opérateur | `IRadioNetwork.getAvailableNetworks` et `setNetworkSelectionMode` passent par la HAL ; en cas d'échec, la recherche manuelle échoue | La liste des réseaux reste vide, le choix manuel ne s'applique pas | `dumpsys phone \| grep -i network`, `logcat -b radio` |
| Data | APN vivo absent, ou `DataConnection` non enregistrée | 4G affichée mais pas d'IP ; « réseau mobile indisponible » | `dumpsys telephony.registry \| grep -i data`, `content query --uri content://telephony/carriers`, `dumpsys connectivity`, `ip addr` |
| SMS | SMSC absent de la carte SIM, ou `IRadioMessaging` non liée | Envoi en échec, code d'erreur dans l'app Messages | `dumpsys isms`, `logcat -b radio \| grep -i sms` |
| Appels CS | `IRadioVoice` non liée, ou route audio d'appel absente | L'appel sonne mais pas de son, ou échec immédiat | `dumpsys telecom`, `dumpsys audio`, `logcat -b radio` |
| Appels VoLTE | Pile IMS vivo non enregistrée auprès du modem | L'appel retombe en CS, ou échoue si plus de CS | `dumpsys telephony.registry \| grep -i ims`, `dumpsys ims` |
| Icône 5G / LTE+ | Extensions `ISehRadio` jamais appelées | Icône 4G simple, pas de 5G | `dumpsys telephony.registry` (champ `mNrState`) |

Les commandes qui servent à tout :

```sh
adb shell dumpsys telephony.registry        # état radio, data, appels, IMS
adb shell dumpsys phone                     # état interne du téléphone
adb shell dumpsys carrier_config            # valeurs CarrierConfig actives
adb shell dumpsys telephony.registry | grep -i -E 'imei|operator|data|ims'
adb logcat -b radio -d                      # journal RIL, le plus utile
adb shell getprop | grep -i -E 'radio|telephony|ril|ims|modem'
adb shell lshal | grep -i radio             # quelle HAL existe vraiment
```

`dumpsys telephony.registry` est le point de départ : il montre l'état vu par le
framework. `logcat -b radio` montre l'échange avec le modem. Si le second est
vide, la HAL n'est pas liée ; si le second parle mais que le premier ne bouge
pas, le problème est dans le framework ou l'APN.

---

## 3. Garder le RIL Samsung et le faire accepter par le framework vivo

Ordre de priorité. Chaque étape se teste seule.

### Étape A — ne rien ajouter (le moins de risque)

Le framework Android 17 essaie HIDL 1.6, 1.5, 1.4 avant l'AIDL. Si le vendor est
HIDL et que le manifeste est accepté, la téléphonie peut démarrer sans pont.
C'est le premier test à faire, et il ne coûte qu'un `lshal` et un `logcat`.

### Étape B — les entrées VINTF

Deux fichiers, deux côtés :

1. **Manifeste du vendor** : doit déclarer `android.hardware.radio` 1.4/1.5,
   `radio.config` 1.1 et les extensions Samsung. Sur un vendor stock, il existe
   déjà dans `/vendor/etc/vintf/manifest/`. Le fichier
   [`hw/ims/vintf/device_manifest_radio.xml`](../hw/ims/vintf/device_manifest_radio.xml)
   est la référence de ce qui doit s'y trouver.
2. **Matrice de compatibilité du système vivo** : c'est elle qui exige l'AIDL.
   Le script
   [`hw/ims/vintf/patch_fcm_radio.py`](../hw/ims/vintf/patch_fcm_radio.py)
   retire les entrées AIDL radio et ajoute les entrées HIDL. Il travaille sur une
   copie, en dry-run par défaut.

Sans cette étape, `checkvintf` signale une incompatibilité. Le téléphone peut
démarrer quand même, mais `system_server` refuse alors les HAL non déclarées.

### Étape C — SELinux et propriétés

`system_server` doit pouvoir interroger `hal_samsung_radio`. Les règles sont dans
[`hw/ims/sepolicy/radio_vendor.te`](../hw/ims/sepolicy/radio_vendor.te). Elles
sont **à n'ajouter qu'après une ligne `avc: denied`** qui nomme le type : les
noms exacts (`hal_samsung_radio`, `hal_samsung_radio_default`) viennent du vendor
et ne sont pas vérifiés ici.

Les propriétés vont dans
[`hw/ims/props/10-ims-port.prop`](../hw/ims/props/10-ims-port.prop). Aucune
n'est active : chaque ligne doit d'abord prouver qu'elle est lue.

### Étape D — le service de compatibilité `sehradiomanager`

Les extensions Samsung ne sont jamais appelées par un framework AOSP. LineageOS a
écrit un service pour cela : `sehradiomanager`, dans
`hardware/samsung/ril/sehradiomanager`, avec un profil `hidden`/`vendor`. C'est
lui qui rend les barres de signal, l'icône LTE+ et la 5G avec un RIL stock.

Ce service **ne s'injecte pas** : il se compile dans un arbre LineageOS 24, puis
on copie le binaire, son `.rc` et son fragment de manifeste dans le vendor. Le
plan, les fichiers attendus et les limites sont dans
[`hw/ims/compat/README.md`](../hw/ims/compat/README.md).

À savoir : LineageOS patche aussi `frameworks/opt/telephony` pour Samsung. Ces
patches ne sont pas dans OriginOS, et on ne peut pas les y mettre sans recompiler
le framework vivo. Donc `sehradiomanager` seul ne suffira probablement pas. Il
faut un test avant de s'y engager.

### Étape E — le pont AIDL (si le vendor est HIDL et que B échoue)

Écrire un service AIDL `android.hardware.radio.data` & co. qui traduit vers
`IRadio@1.4` est un vrai projet C++ : sept interfaces, les callbacks, la
gestion des slots, les erreurs. Ce n'est pas un fichier de configuration. Ce
n'est pas dans le périmètre de ce dépôt aujourd'hui. La seule alternative
réaliste est de prendre un vendor Samsung qui expose déjà l'AIDL, ce qui n'existe
pas pour l'Exynos 990.

---

## 4. Les appels

### 4.1 Appels GSM / circuit (CS)

Un appel CS ne demande **ni IMS ni `CarrierConfig` VoLTE**. Il demande :

1. une SIM enregistrée sur le réseau ;
2. `IRadioVoice.dial` liée (même HAL que la data) ;
3. une route audio d'appel : le HAL audio Samsung doit router le son vers
   l'écouteur et le micro, ce qui passe par `audio.primary` et le profil
   `voice-call` du vendor ;
4. le service `telecom` et l'app téléphone du système vivo.

En France, au 12 décembre 2026, la 2G est fermée (Orange depuis le 20 octobre,
SFR et Bouygues en décembre). **Un appel GSM pur n'est donc plus possible sur ces
réseaux.** Il reste le repli CS en 3G, prévu jusqu'en 2028-2029 selon l'Arcep.
Free n'a pas de 2G propre et loue la 3G d'Orange.

Conséquence : « au moins les appels GSM » est un objectif daté. Sur Orange, SFR
et Bouygues, un appel sans VoLTE ne passera que tant que la 3G existe.

### 4.2 VoLTE : trois conditions à réunir

| Condition | Détail | État ici |
|---|---|---|
| 1. Une pile IMS liée au framework | un APK `ImsService` qui implémente `MmTelFeature`, enregistré auprès du framework vivo, avec les permissions IMS | **absent** : la pile Samsung est côté système et ne démarre pas sur vivo ; la pile vivo attend un vendor vivo |
| 2. La configuration opérateur | `carrier_volte_available_bool`, APN `ims`, provisionnement de la ligne, profil IMS de l'opérateur | **à écrire** : les valeurs AOSP pour Orange, SFR, Bouygues et Free ne contiennent aucun réglage IMS |
| 3. Le support modem et vendor | canaux `imsd` de `vendor.samsung.hardware.radio.channel@2.0`, profil CSC/NV de l'opérateur dans le modem | **probable** : le transport existe, le profil dépend du CSC chargé |

Les trois doivent être vrais en même temps. Deux manquent. C'est pourquoi la
VoLTE est classée « difficile » et non « probable ».

Les fichiers CarrierConfig français sont dans
[`hw/ims/carrierconfig/`](../hw/ims/carrierconfig/README.md). Ils activent la
disponibilité VoLTE et coupent le Wi-Fi calling, qui n'est pas supporté. Ils ne
créent pas la pile IMS : sans condition 1, ils ne changent rien de visible.

### 4.3 Ce qui dépend de Samsung et ne viendra pas de vivo

Cette section répond à une question simple : qu'est-ce qu'on ne peut pas
fournir, même avec un port parfait côté système ?

| Fonction | Ce dont elle dépend | Fourni par vivo ? | Résultat attendu |
|---|---|---|---|
| Data 4G / 4G+ | HAL radio + APN + modem | oui, par la HAL standard | **oui** |
| SMS / MMS | `IRadioMessaging` + SMSC + APN MMS | oui | **oui** |
| Appel en mode circuit | `IRadioVoice` + 3G | oui | **oui tant que la 3G existe** |
| IMEI | modem et `/efs`, lus par le RIL | oui | **oui** |
| VoLTE (appel en 4G) | pile IMS **Samsung** (`com.sec.imsservice`, signature plateforme Samsung, API `com.samsung.android.telephony.*`), canaux `imsd` | **non** | perdu |
| VoWiFi | même pile + ePDG Samsung | **non** | perdu |
| Appel vidéo (ViLTE) | même pile IMS | **non** | perdu |
| Icône 5G, agrégation, état IMS détaillé | extensions `vendor.samsung.hardware.radio@2.x::ISehRadio` | non appelées par AOSP | perdu, sauf `sehradiomanager` + patches framework |
| Profil opérateur CSC (options VoLTE/VoNR) | `floating_feature.xml`, `plmn_delta*.bin`, lus par les services Samsung | partiellement | les profils modem restent, les options d'écran disparaissent |

Pourquoi la VoLTE ne peut pas venir de vivo : le framework lie **un**
`ImsService` par son nom de paquet. Celui de vivo attend un vendor vivo ; celui
de Samsung demande la signature plateforme Samsung et des API que le framework
vivo n'a pas. Copier l'APK Samsung ne suffit donc pas, et réécrire une pile IMS
est un projet, pas un fichier.

Ce qu'on garde, en clair : **data, SMS, MMS, et appels en 3G**. Ce qu'on perd :
**VoLTE, VoWiFi, appel vidéo, et les icônes 5G**. En France fin 2026, la 2G est
fermée : sans VoLTE, un appel ne passe que si la 3G est encore là, prévue
jusqu'en 2028-2029 selon l'Arcep. Quand la 3G s'arrêtera sur le réseau de
l'opérateur, les appels ne passeront plus sur ce port.

Cette liste n'est pas un aveu d'échec : c'est le périmètre. Un téléphone qui a
la data, les SMS et les appels 3G est utilisable au quotidien aujourd'hui.

---

## 5. Plan de test sur l'appareil

Le plan complet, avec les décisions à chaque étape, est dans
[`hw/ims/test-plan.md`](../hw/ims/test-plan.md). Résumé :

| Étape | Commande clé | Décision |
|---|---|---|
| 0. Quelle HAL ? | `lshal \| grep radio` | HIDL → voie A. AIDL V1/V2 → voie B. Rien → la HAL radio n'est pas là |
| 1. Le RIL tourne ? | `ps -A \| grep rild`, `logcat -b radio` | Pas de `rild` : regarder `init.*.rc` et les bibliothèques |
| 2. La SIM est vue ? | `dumpsys telephony.registry` | Pas de `mSimState` : HAL `IRadioSim` ou VINTF |
| 3. Enregistrement ? | `dumpsys telephony.registry \| grep operator` | Pas d'opérateur : VINTF, SELinux, ou bandes |
| 4. Data ? | `ip addr`, `ping 1.1.1.1` | Pas d'IP : APN, puis `dumpsys connectivity` |
| 5. SMS ? | envoi réel, `logcat -b radio` | Échec : SMSC et `IRadioMessaging` |
| 6. Appel CS ? | appel réel, `dumpsys telecom` | Pas de son : route audio, pas d'appel : `IRadioVoice` |
| 7. VoLTE ? | `dumpsys telephony.registry \| grep -i ims` | `NOT_REGISTERED` : condition 1 ou 3 absente |

Une étape ne passe à « OK » qu'après un usage réel, pas après un `dumpsys`.

### 5.1 L'ordre au premier démarrage, en une commande

Le document court à suivre sur le téléphone est
[`hw/network/FIRST-BOOT.md`](../hw/network/FIRST-BOOT.md). Sa commande unique :

```sh
bash hw/network/check-data.sh --wifi-off
```

Elle enchaîne six contrôles et s'arrête au premier échec logique :

| # | Contrôle | Ce qu'elle lit | Si ça échoue, première action |
|---|---|---|---|
| 1 | Carte SIM | `gsm.sim.state` | tester la SIM ailleurs, puis `logcat -b radio` |
| 2 | Réseau accroché | `gsm.operator.numeric`, `gsm.network.type` | `lshal \| grep radio`, recherche manuelle |
| 3 | Données activées | `mobile_data`, mode avion | `svc data enable` |
| 4 | APN | base `content://telephony/carriers` | §1.5, réinitialiser les APN |
| 5 | Adresse IP | interface `rmnet*` | `logcat -b radio \| grep -i pdp` |
| 6 | Internet | ping IP puis nom | `dumpsys connectivity`, DNS privé |

Les deux tests qui restent à faire à la main : un SMS envoyé et reçu, un appel
avec son dans les deux sens. Le script lit l'état, il ne prouve pas l'usage.

---

## 6. Certitudes

| Affirmation | Niveau | Preuve |
|---|---|---|
| Android 17 garde le client HIDL `IRadio` 1.4/1.5/1.6 | **certain** | `RIL.java`, branche `android17-release` |
| La matrice FCM 202604 exige l'AIDL radio en version 3 à 5 | **certain** | `compatibility_matrix.202604.xml` |
| Le S20 Exynos expose HIDL `IRadio` + `ISehRadio` + canaux IMS | **certain** pour la base One UI 5 ; **à confirmer** pour le vendor ArtisanROM | manifeste `exynos990-common`, `lshal` sur l'appareil |
| Le service IMS Samsung est un APK système, pas un composant vendor | **certain** | liste d'apps Knox, manifeste `imsservice` |
| La 2G est fermée en France fin 2026 | **certain** | Arcep, opérateurs |
| LineageOS ajoute `sehradiomanager` et des patches téléphonie pour garder le RIL Samsung | **certain** | dépôt `android_hardware_samsung` |
| `sehradiomanager` seul suffit sur OriginOS | **à tester** | patches framework absents |
| L'IMEI survit au changement de système | **probable** | il est dans le modem et `/efs` |
| Les APN vivo contiennent les opérateurs français | **à tester** | dépend de l'image X500 |
| Les valeurs CarrierConfig écrites ici sont celles des opérateurs | **à tester** | elles viennent d'AOSP et du bon sens, pas d'un dump Samsung |

---

## 7. Ce qui a été écrit

Dans le dépôt, pour ce sujet :

| Fichier | Rôle |
|---|---|
| `docs/NETWORK.md` | ce document |
| `hw/ims/README.md` | index du dossier, ce qui est prêt et ce qui ne l'est pas |
| `hw/ims/props/10-ims-port.prop` | propriétés radio, aucune active |
| `hw/ims/vintf/device_manifest_radio.xml` | ce que le vendor doit déclarer, en référence |
| `hw/ims/vintf/framework_compatibility_matrix_radio.xml` | fragment HIDL à ajouter à la matrice vivo |
| `hw/ims/vintf/patch_fcm_radio.py` | patche la matrice : retire l'AIDL, ajoute le HIDL, dry-run par défaut |
| `hw/ims/sepolicy/radio_vendor.te` | règles SELinux, à n'ajouter qu'après un `avc: denied` |
| `hw/ims/sepolicy/file_contexts.add` | contextes des fichiers ajoutés |
| `hw/ims/carrierconfig/` | surcharge `CarrierConfig` pour Orange, SFR, Bouygues, Free |
| `hw/ims/apns/apns-conf-fr.xml` | première version des APN, data seulement. Remplacée par `hw/network/apns/` |
| `hw/network/apns/apns-fr.xml` | 20 APN français, data et MMS, une source par bloc |
| `hw/network/apns/OPERATORS.md` | valeurs exactes, sources, points dérivés |
| `hw/network/apns/build-apns-conf.sh` | fusionne les APN dans l'image, contrôle, sauvegarde |
| `hw/network/check-data.sh` | six contrôles en une commande, cause et action |
| `hw/network/FIRST-BOOT.md` | ordre de vérification après le premier démarrage |
| `hw/network/selftest.sh` | teste les scripts sans téléphone |
| `hw/ims/compat/README.md` | plan du service `sehradiomanager` |
| `hw/ims/probe.sh` | collecte l'état radio de l'appareil dans `probe-report/` |
| `hw/ims/inject/inject.sh` | injecte le kit dans un arbre extrait, dry-run par défaut |
| `hw/ims/test-plan.md` | plan de test numéroté, avec les décisions |

**Prochaine action** : brancher le S20, démarrer sous OriginOS 7, puis lancer
`bash hw/network/check-data.sh --wifi-off`. Si le contrôle 1 ou 2 échoue, lancer
`hw/ims/probe.sh` : la première ligne à lire est `lshal | grep radio`, elle
décide de toute la suite (HIDL, AIDL, ou rien).

Les APN doivent être dans l'image **avant** ce démarrage. Si le build ne les a
pas fusionnés, la première chose à faire après le flash est la réinitialisation
des APN de §1.5.
