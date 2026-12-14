# Premier démarrage : vérifier le réseau, dans l'ordre

Document court. À suivre une fois, juste après le premier démarrage réussi.
Une étape ne passe à OK qu'après un usage réel, pas après une commande.

Prérequis : le téléphone a démarré, ADB est actif, une SIM française est dedans,
le forfait est actif.

## 1. La commande unique

```sh
bash hw/network/check-data.sh --wifi-off
```

`--wifi-off` coupe le Wi-Fi pendant le test, puis le rallume. Sans lui, le test
internet peut réussir par le Wi-Fi alors que la data mobile est morte.

Le script fait six contrôles, dans cet ordre, et s'arrête de compter au premier
échec logique :

| # | Contrôle | Ce qu'il lit |
|---|---|---|
| 1 | Carte SIM | `gsm.sim.state`, MCC/MNC de la SIM |
| 2 | Réseau accroché | `gsm.operator.numeric`, `gsm.network.type` |
| 3 | Données activées | mode avion, `mobile_data` |
| 4 | APN | base `content://telephony/carriers` pour ce MCC/MNC |
| 5 | Adresse IP | interface `rmnet*` / `ccmni*` et son IPv4 |
| 6 | Internet | ping `1.1.1.1`, puis résolution d'un nom |

Sortie attendue quand tout va bien :

```
Données mobiles : OK — les 6 contrôles passent.
```

Chaque échec affiche deux lignes : `cause probable` et `action`.

## 2. Si un contrôle échoue

Traiter **le premier** échec. Les suivants en découlent presque toujours.

| Symptôme | Cause probable | Action |
|---|---|---|
| « aucun téléphone ne répond à adb » | câble de charge seule, débogage USB coupé, autorisation refusée | câble d'origine, Options développeur > Débogage USB, accepter sur l'écran |
| SIM `ABSENT` | SIM mal insérée, ou HAL SIM non liée | tester la SIM dans un autre téléphone, puis `adb shell logcat -b radio -d \| grep -i sim` |
| SIM `PIN_REQUIRED` | carte verrouillée | saisir le code sur l'écran, relancer le script |
| SIM `NOT_READY` | lecture en cours, ou HAL SIM non liée | attendre 30 s; sinon `bash hw/ims/probe.sh` |
| aucun MCC/MNC | HAL radio non liée, bandes, ou pas de couverture | `adb shell lshal \| grep -i radio`; recherche manuelle des réseaux |
| type `EDGE` ou `GPRS` | la 2G est fermée en France, le téléphone s'accroche mal | forcer LTE/3G dans Réglages > Réseau |
| « mode avion actif » | mode avion | `adb shell cmd connectivity airplane-mode disable` |
| « données mobiles coupées » | réglage `mobile_data=0` | `adb shell svc data enable` |
| « aucun APN pour 208xx » | `apns-conf.xml` absent ou non lu au premier démarrage | voir §3, puis reconstruire l'image |
| « APN présent mais aucun de type default » | seul l'APN MMS est là | ajouter l'APN data, réinitialiser les APN |
| « aucune adresse IPv4 » | session PDP refusée: APN faux, protocole, ou données suspendues | `adb shell logcat -b radio -d \| grep -i -E 'apn\|pdp'` |
| « pas de réponse à 1.1.1.1 » | une IP existe mais rien ne sort | `adb shell dumpsys connectivity \| grep -i mobile` |
| « un nom ne se résout pas » | DNS absent ou DNS privé mal réglé | `getprop net.dns1`, couper le DNS privé |

## 3. Réparer un APN manquant

Si le contrôle 4 échoue et que le téléphone a **déjà** démarré, l'APN ne
reviendra pas tout seul : la base est créée.

Dans l'ordre, du moins cher au plus cher :

1. Réglages > Réseau > SIM > APN > menu > **Réinitialiser les APN**.
2. Vérifier que l'APN de l'opérateur est dans la liste. S'il manque encore,
   l'ajouter à la main avec les valeurs de
   [apns/OPERATORS.md](apns/OPERATORS.md).
3. Reconstruire l'image avec le fichier fusionné (voir
   [README.md](README.md)) et reflasher, ou effacer la base téléphonie en root :
   `rm /data/user_de/0/com.android.providers.telephony/databases/telephony.db*`,
   puis redémarrer.

## 4. Les deux tests que le script ne fait pas

Le script lit l'état. Il ne prouve pas l'usage.

1. **SMS** : envoyer un SMS vers un autre numéro, puis en recevoir un.
   Échec d'envoi : centre de messages (SMSC) absent de la SIM.
   `adb shell dumpsys isms | head -40`
2. **Appel** : appeler un fixe, puis se faire rappeler. Le son doit passer dans
   les deux sens. Échec : `IRadioVoice` non liée, ou route audio d'appel.

En France fin 2026, la 2G est fermée : un appel ne passe que par la 3G ou par la
VoLTE. La 3G est prévue jusqu'en 2028-2029. La VoLTE, elle, n'est pas attendue
sur ce port : voir `docs/NETWORK.md`, section 4.3.

## 5. Si tout échoue dès le contrôle 1

Ce n'est plus un problème de réseau, c'est un problème de radio. Passer à
`hw/ims/test-plan.md`, étape 0 : `adb shell lshal | grep -i radio`. La réponse
décide de toute la suite.

Pour joindre un rapport :

```sh
bash hw/ims/probe.sh -o probe-report
```

Le dossier contient `summary.txt` et tous les `dumpsys`.
