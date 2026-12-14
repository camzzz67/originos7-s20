# hw/network — données mobiles au premier démarrage

Objectif de ce dossier : que la data mobile marche **dès le premier démarrage
réussi**, sans réglage à la main. Le reste du sujet radio est dans
[`../ims/`](../ims/README.md).

Ce qui est écrit ici vient d'un fichier APN public (LineageOS) et du code AOSP.
`selftest.sh` contrôle les deux scripts hors téléphone, avec un faux `adb` ;
l'ordre des contrôles sur l'appareil est dans `FIRST-BOOT.md`.

Lire d'abord :
[`docs/NETWORK.md`](../../docs/NETWORK.md) (le pourquoi) et
[`FIRST-BOOT.md`](FIRST-BOOT.md) (l'ordre des contrôles sur le téléphone).

## Contenu

| Chemin | Ce que c'est | Prêt |
|---|---|---|
| `apns/apns-fr.xml` | 20 APN français, data et MMS, une source par bloc | oui |
| `apns/OPERATORS.md` | tableau des valeurs exactes, sources, ce qui est dérivé | oui |
| `apns/build-apns-conf.sh` | fusionne le fragment dans l'`apns-conf.xml` de l'arbre, contrôle, sauvegarde | oui |
| `check-data.sh` | six contrôles en une commande, cause et action à chaque échec | oui |
| `FIRST-BOOT.md` | document court : ordre des vérifications, symptôme par symptôme | oui |
| `selftest.sh` | contrôle les deux scripts sans téléphone (faux `adb`) | oui |

## Les trois commandes

```sh
# 1. mettre les APN dans l'arbre extrait, avant de construire l'image
bash hw/network/apns/build-apns-conf.sh \
  --base out/product/etc/apns-conf.xml --apply
bash hw/network/apns/build-apns-conf.sh --check out/product/etc/apns-conf.xml

# 2. après le premier démarrage, l'état des données
bash hw/network/check-data.sh --wifi-off

# 3. se prouver que les scripts font ce qu'ils disent (sans téléphone)
bash hw/network/selftest.sh
```

`build-apns-conf.sh` sans `--apply` ne modifie rien. Il retire les blocs dont le
nom commence par `FR-`, insère les 20 blocs du fragment et laisse tout le reste
intact : le fichier vivo contient des APN de roaming qu'un remplacement
aveugle supprimerait. Il refuse d'écrire si un bloc étranger change.

## Ce qui doit être câblé par `ci/`

Ce dossier ne touche pas à `ci/`. Pour que les APN soient réellement dans
l'image, le build doit lancer la fusion sur le `apns-conf.xml` extrait, avant de
reconstruire `product` :

```sh
bash hw/network/apns/build-apns-conf.sh \
  --base "$TREE/product/etc/apns-conf.xml" --apply
```

Si le paquet n'a pas de `product/etc/apns-conf.xml`, chercher
`system/etc/apns-conf.xml`. Le chemin lu au premier démarrage est décidé par
`TelephonyProvider` à la compilation de l'image : un fichier présent aux deux
endroits est sans risque, un fichier présent nulle part est inutile.

Rien d'autre n'est à câbler. `check-data.sh` s'utilise après le flash, pas dans
le build.

## Ce qui est prouvé sans téléphone

| Preuve | Comment |
|---|---|
| Les 20 blocs APN sont du XML valide et sans doublon | `build-apns-conf.sh` parse le fragment et vérifie les clés (mcc, mnc, apn, type) |
| La fusion garde les blocs étrangers | `selftest.sh` part d'un fichier qui contient un bloc de roaming et vérifie qu'il est encore là |
| La fusion est idempotente | les blocs `FR-` sont retirés avant ajout ; `--check` retrouve 20 blocs sur 20 |
| Chaque échec de `check-data.sh` nomme une cause et une action | `selftest.sh` simule six pannes et vérifie le texte |
| Les codes de sortie sont justes | 0 tout passe, 1 un contrôle échoue, 2 erreur d'usage |

Ce qui n'est **pas** prouvé : que le framework vivo lit ce fichier, que le modem
Samsung accepte la session, que le réseau répond. Cela demande le téléphone.

## Ce qui manque encore, et qui n'est pas dans ce dossier

| Manque | Où c'est décrit |
|---|---|
| Liaison de l'`ImsService` au framework vivo (`config_ims_mmtel_package`) | `docs/NETWORK.md` §0.1, `hw/boot/04-radio-ims.sh` |
| Pile IMS utilisable : VoLTE, VoWiFi | `docs/NETWORK.md` §4.2 et §4.3 |
| `sehradiomanager` compilé (icônes 5G/LTE+, état IMS) | `hw/ims/compat/README.md` |
| Preuve que le framework vivo garde le client radio HIDL | `hw/ims/test-plan.md` étape 0 |

## Règles

- Ne pas écrire « les données marchent » avant `check-data.sh` à 6/6 **et** un
  SMS envoyé, reçu, et un appel avec son dans les deux sens.
- Ne pas remplacer l'`apns-conf.xml` de vivo par le fragment seul : le roaming
  disparaît.
- Ne pas ajouter d'APN MMS dont le proxy n'est pas sourcé. Un proxy mort échoue
  sans message.
