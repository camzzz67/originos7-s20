# La téléphonie sous Android 17 : HIDL ou AIDL ?

Question : notre vendor Samsung ne déclare `IRadio` qu'en HIDL 1.5. Le système
vivo Android 17 acceptera-t-il ce chemin, ou faut-il de l'AIDL ? Si non, pas
d'appels, pas de SMS, pas de données mobiles : le port ne sert à rien.

**Réponse : oui, la téléphonie peut fonctionner.** Android 17 garde le chemin
HIDL dans son propre RIL. Ce document le prouve par le code AOSP, par le jar de
vivo et par les symboles de ses bibliothèques.

Ce document corrige la conclusion du document
[`HAL-HIDL-ET-AIDL.md`](HAL-HIDL-ET-AIDL.md) §5 et §7 : la matrice de
compatibilité exige l'AIDL, mais le code d'exécution, lui, essaie l'HIDL en
premier.

## 1. Le jar, extrait et mesuré

`/system/framework/telephony-common.jar` du payload `PD2609` :

| Propriété | Valeur |
|---|---|
| taille | 7 123 533 o |
| sur disque dans l'image EROFS | 4 177 920 o (compression 58,65 %) |
| nid | 234697600 |
| blocs de données à l'offset | 7 353 380 864 |
| contenu | `META-INF/MANIFEST.MF`, `classes.dex` de 6 714 756 o, et les fichiers de numérotation `com/android/internal/telephony/phonenumbers/carrier/data/*` |

Extraction : image creuse de 9 488 829 479 o, remplie par les seules plages
utiles (bloc de métadonnées à l'offset 7 510 323 200, données à
7 353 380 864), puis `fsck.erofs` 1.9.4 `--nid=234697600`. Un seul dex.

## 2. Les classes et les chaînes du dex

Classes présentes dans `classes.dex` :

| Descripteur | Occurrences |
|---|---:|
| `com/android/internal/telephony/RIL` | 2 (+175 `RIL$…` pour les classes internes) |
| `com/android/internal/telephony/RadioIndication` | 1 (+2 internes) |
| `com/android/internal/telephony/RadioResponse` | 1 (+3 internes) |
| `com/android/internal/telephony/HalVersion` | 1 |

Interfaces HIDL appelées :

| Descripteur | Occurrences |
|---|---:|
| `android/hardware/radio/V1_6/IRadio` | 3 |
| `android/hardware/radio/V1_5/IRadio` | 1 |
| `android/hardware/radio/V1_4/IRadio` | 1 |

Types HIDL aussi présents, par exemple `V1_5/RegStateResult`, `V1_6/CellInfo`,
`V1_6/QosSession`, `V1_6/SlicingConfig`.

Interfaces AIDL présentes, pour comparaison : `radio/data/IRadioData`,
`radio/config/IRadioConfig`, `radio/messaging/IRadioMessaging`,
`radio/ims/IRadioIms`, avec leurs `…Indication` et `…Response`.

Constantes de version : `RADIO_HAL_VERSION_1_4`, `1_5`, `1_6`, `2_0`.

Chaînes de journalisation du dex, qui trahissent le chemin :

```
getRadioProxy
IRadio <1.4 is no longer supported.
getRadioProxy: mRadioProxy for 
getRadioProxy: set mRadioProxy for 
```

La phrase « IRadio <1.4 is no longer supported. » est la phrase exacte du RIL
d'Android 17. Pour l'écrire, il faut avoir essayé 1.6, 1.5 et 1.4 en HIDL.

## 3. Le code AOSP, ligne par ligne

`frameworks/opt/telephony/src/java/com/android/internal/telephony/RIL.java`,
branche `main`, 6 393 lignes :

```java
728        mRadioProxy = android.hardware.radio.V1_6.IRadio.getService(
729                HIDL_SERVICE_NAME[mPhoneId], true);
730        mHalVersion.put(HAL_SERVICE_RADIO, RADIO_HAL_VERSION_1_6);
...
736            mRadioProxy = android.hardware.radio.V1_5.IRadio.getService(
737                    HIDL_SERVICE_NAME[mPhoneId], true);
738            mHalVersion.put(HAL_SERVICE_RADIO, RADIO_HAL_VERSION_1_5);
...
745            mRadioProxy = android.hardware.radio.V1_4.IRadio.getService(
746                    HIDL_SERVICE_NAME[mPhoneId], true);
747            mHalVersion.put(HAL_SERVICE_RADIO, RADIO_HAL_VERSION_1_4);
...
753        if (mRadioProxy == null) {
754            riljLoge("IRadio <1.4 is no longer supported.");
```

L'import HIDL est toujours en tête du fichier :

```java
35  import android.hardware.radio.V1_0.IRadio;
```

L'AIDL n'est utilisé que si la version atteint 2.0 :

```java
708        if (mHalVersion.containsKey(HAL_SERVICE_RADIO)
709                && mHalVersion.get(HAL_SERVICE_RADIO).greaterOrEqual(RADIO_HAL_VERSION_2_0)) {
710            return null;
```

et les services AIDL par fonction (`android.hardware.radio.data.IRadioData`,
`:854`, `radio.network.IRadioNetwork`, `:899`, etc.) ne sont cherchés
qu'ensuite. Avec un `IRadio@1.5`, `mHalVersion` vaut 1.5, donc le RIL utilise
le proxy HIDL et ses `RadioIndication`/`RadioResponse` HIDL (`:1161-1162`).

## 4. Les bibliothèques du système vivo

| Fichier | Octets | Rôle |
|---|---:|---|
| `android.hardware.radio@1.5.so` | 1 428 288 | client HIDL |
| `android.hardware.radio@1.6.so` | 1 656 496 | client HIDL |
| `android.hardware.radio.config@1.1.so` | 235 440 | client HIDL |
| `android.hardware.radio-V5-ndk.so` | 51 408 | **types AIDL seulement** |

Contenu de `android.hardware.radio-V5-ndk.so`, extrait et lu : les chaînes sont
`android.hardware.radio`, `android.hardware.radio.RadioConst`,
`android.hardware.radio.RadioResponseInfo`,
`android.hardware.radio.RadioResponseInfoModem`, `android8hardware5radio`.
Aucune `IRadioNetwork`, aucune `IRadioData`, aucun `IRadioConfig`. C'est une
bibliothèque de types communs, pas un client : le client, c'est le jar Java.

## 5. Ce que le système vivo déclare en VINTF

`/system/etc/vintf/manifest.xml` : 2 718 o, `<manifest version="9.0"
type="framework">`, **13 entrées `<hal>`** et 14 fragments dans `manifest/`.
Aucune entrée `android.hardware.radio`, ni dans le fichier, ni dans les
fragments. Les entrées présentes sont `android.frameworks.sensorservice`,
`android.hidl.memory`, `android.system.net.netd`,
`android.system.wifi.keystore`, `netutils-wrapper`, et les services caméra
`vendor.vivo.hardware.camera.*`.

C'est normal : ce manifeste est de type `framework`, il liste ce que le système
**fournit**. La radio est une HAL **côté appareil**, donc déclarée par le
manifeste du vendor — le nôtre la déclare (`IRadio/slot1`, `IRadio/slot2`,
`ISap/slot1`, `ISap/slot2`, `IRadioConfig`). Ce que le framework *exige* est
écrit dans sa matrice de compatibilité, pas dans ce fichier.

## 6. Verdict et conditions

**La téléphonie peut fonctionner avec notre vendor HIDL `IRadio@1.5` /
`ISap@1.2` / `IRadioConfig@1.1`.** Trois preuves : le RIL vivo contient
`V1_4/IRadio`, `V1_5/IRadio`, `V1_6/IRadio` et la phrase « IRadio <1.4 is no
longer supported. » ; le RIL AOSP 17 appelle `V1_6`, puis `V1_5`, puis `V1_4`
en HIDL avant tout AIDL (`RIL.java:728-754`) ; le système vivo garde les
clients HIDL `radio@1.5.so` (1 428 288 o) et `radio@1.6.so` (1 656 496 o).

Conditions exactes, toutes vérifiables :

| Condition | État |
|---|---|
| le démon vendor `android.hardware.radio@1.5-service` démarre et sert `IRadio/slot1` et `/slot2` | à vérifier au boot |
| `IRadioConfig@1.1` et `ISap@1.2` servent aussi | déclarés dans le manifeste |
| `ro.radio.noril=no` dans le vendor | mesuré : `vendor/build.prop:104` |
| SELinux autorise le domaine `rild`/`phone` à joindre `hal_radio` | nos `vendor_hwservice_contexts` viennent de Samsung, la politique vivo connaît `hal_radio` ; non vérifié |
| la matrice niveau 7 réclame aussi l'AIDL `radio.network`, `radio.data`, `radio.sim` | absent chez nous : `checkvintf` peut signaler un manque, mais le RIL choisit HIDL à l'exécution |

Le dernier point est la seule réserve sérieuse : un contrôle VINTF au démarrage
peut journaliser une HAL obligatoire manquante. Il n'empêche pas le RIL de
lier l'HIDL, puisque la version 1.5 est inférieure à 2.0.

## 7. Ce que je n'ai pas pu vérifier

- Le lien HIDL n'est pas observé à l'exécution : il est déduit du code et des
  fichiers.
- Le dex n'est pas décompilé : je lis les descripteurs et les chaînes, pas la
  condition exacte qui choisit la version.
- La politique SELinux vivo pour `hal_radio` : non lue.
- La matrice de compatibilité de vivo (`compatibility_matrix.7.xml`,
  103 664 o) : extraction échouée.
- Le comportement de `checkvintf` sur ce couple : outil non exécuté.
