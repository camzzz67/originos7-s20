# Plan de test réseau et appels, sur l'appareil

Chaque étape se fait dans l'ordre. Une étape échouée arrête le plan : la
suivante n'a pas de sens. Une étape ne passe à OK qu'après un usage réel.

Prérequis : boot réussi, ADB actif, SIM française insérée, forfait actif.

```sh
adb devices
adb shell getprop ro.product.model     # SM-G980F ou SM-G981B
```

---

## Étape 0 — quelle HAL radio existe ?

```sh
adb shell lshal | grep -i -E 'radio|sap'
adb shell ls /vendor/etc/vintf/manifest/ | grep -i radio
```

| Résultat | Voie |
|---|---|
| `android.hardware.radio@1.4` ou `@1.5` | voie A : framework HIDL. Continuer à l'étape 1 |
| `android.hardware.radio.data-V1` ou V2 | voie B : AIDL ancien. La version est sous celle exigée (3 à 5) : la matrice doit être assouplie |
| rien, ou `lshal` vide | le vendor n'a pas démarré, ou `rild` a échoué. Voir étape 1 |

**Décision** : ne rien injecter avant d'avoir ce résultat.

---

## Étape 1 — le démon radio tourne-t-il ?

```sh
adb shell ps -A | grep -i -E 'rild|cbd|secril'
adb logcat -b radio -d | head -100
```

| Observation | Cause probable | Action |
|---|---|---|
| `rild` absent | `init.*.rc` du vendor non lancé, ou bibliothèque manquante | `adb shell dmesg \| grep -i rild`, puis vérifier `libsec-ril.so` |
| `rild` présent, logcat radio vide | l'interface n'est pas déclarée, ou le framework ne la cherche pas | entrées VINTF : `docs/NETWORK.md` §3 étape B |
| `service not found` dans logcat | la HAL n'est pas enregistrée | `lshal`, puis manifeste vendor |
| `avc: denied` | SELinux | ajouter la règle exacte, pas une règle large |

---

## Étape 2 — la SIM est-elle vue ?

```sh
adb shell dumpsys telephony.registry | grep -i -E 'mSimState|mSimCount|iccid|mSubscriberId'
```

| Attendu | Si absent |
|---|---|
| `mSimState=READY`, un ICCID | HAL SIM non liée, ou `IRadioConfig` absente, ou SIM mal lue |

Noter : `mSimState`, l'opérateur, le numéro de la carte. Ne pas écrire l'ICCID
dans un rapport public.

---

## Étape 3 — enregistrement réseau

```sh
adb shell dumpsys telephony.registry | grep -i -E 'mOperatorNumeric|mServiceState|mNetworkType'
adb shell getprop | grep -i -E 'gsm.sim.operator|gsm.operator'
```

| Attendu | Si absent |
|---|---|
| un MCC/MNC (`20801`, `20810`, `20815`, `20820`), un état `IN_SERVICE` | bandes non supportées, VINTF, SELinux, ou antenne hors de portée |

Tester aussi la recherche manuelle dans Réglages > Réseau > Opérateurs. Si la
liste reste vide, `IRadioNetwork.getAvailableNetworks` ne répond pas : c'est un
problème de HAL, pas d'antenne.

---

## Étape 4 — data

```sh
adb shell content query --uri content://telephony/carriers --projection name:apn:mcc:mnc:type
adb shell dumpsys telephony.registry | grep -i -E 'mDataConnectionState|mDataConnectionApn'
adb shell ip addr show
adb shell ping -c 2 1.1.1.1
```

| Attendu | Si absent |
|---|---|
| APN de l'opérateur présent, état `CONNECTED`, une IP sur `rmnet*`, ping OK | APN manquant : injecter `apns/apns-conf-fr.xml`. APN présent mais pas d'IP : `logcat -b radio` |

Sans ping mais avec IP : vérifier DNS (`getprop net.dns1`) et l'APN `supl`.

---

## Étape 5 — SMS

Envoyer un SMS réel vers un autre téléphone, puis en recevoir un.

```sh
adb shell dumpsys isms | head -40
adb logcat -b radio -d | grep -i -E 'sms|smsc'
```

| Attendu | Si échec |
|---|---|
| envoi et réception OK | SMSC absent : le lire sur la SIM (`*#*#4636#*#*`), ou `IRadioMessaging` non liée |

---

## Étape 6 — appel en mode circuit (CS)

Appeler un numéro fixe, puis se faire rappeler.

```sh
adb shell dumpsys telecom | grep -i -E 'call|state'
adb shell dumpsys audio | grep -i -E 'mode|call'
adb logcat -b radio -d | grep -i -E 'dial|call'
```

| Attendu | Si échec |
|---|---|
| l'appel sonne, le son passe dans les deux sens | pas d'appel : `IRadioVoice` ; appel sans son : route audio d'appel du vendor |

Rappel : en France fin 2026, la 2G est fermée. Un échec CS peut venir du réseau,
pas du téléphone. Vérifier `mNetworkType` : s'il n'y a que LTE et pas de 3G, il
n'y a pas de repli CS.

---

## Étape 7 — VoLTE

```sh
adb shell dumpsys telephony.registry | grep -i -E 'ims|volte'
adb shell dumpsys carrier_config | grep -i -E 'volte|wfc'
```

| Attendu | Si échec |
|---|---|
| `IMS_REGISTERED`, option VoLTE visible, appel maintenu en 4G | `NOT_REGISTERED` : pile IMS absente, ou profil opérateur absent du modem |

Ne pas conclure trop vite : une option visible ne prouve pas un appel VoLTE. Il
faut un appel réel qui reste en LTE, avec l'icône VoLTE.

---

## Étape 8 — stabilité

Redémarrer trois fois, puis refaire les étapes 3, 4 et 6.

| Observation | Cause probable |
|---|---|
| la radio ne revient pas après un redémarrage | ordre d'init du vendor, ou propriété `persist.radio.*` écrasée |
| l'IMEI disparaît | `/efs` non monté, ou RIL non lié : ce n'est pas un effacement |
| la data tombe en veille | politique d'économie d'énergie vivo sur le RIL |

Noter chaque redémarrage dans `docs/ETAT-DES-FONCTIONS.md` et `docs/ETAT-DES-FONCTIONS.md`, avec le
journal.

---

## Journaux à joindre à un rapport

```sh
hw/ims/probe.sh -o probe-report
```

Le dossier contient `summary.txt` et tous les `dumpsys`. Joindre aussi
`logcat -b radio` complet autour de l'incident, et l'heure exacte du test.
