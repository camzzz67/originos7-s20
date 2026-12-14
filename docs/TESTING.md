# Tester le premier démarrage

Guide pour le propriétaire du téléphone. Il ne demande pas d'ordinateur : tout
se fait depuis le S20. Rien n'a encore été flashé. Ce document décrit aussi le
retour arrière, à lire **avant** de flasher.

Si le téléphone ne démarre pas, va directement à la section 5.

## 1. Avant de flasher

### La sauvegarde à faire

À faire dans TWRP, une fois, **avant** le zip de la ROM :

1. TWRP > `Backup`.
2. Cocher `Boot` et `Dtbo`. Rien d'autre.
3. Choisir `Storage` > `Micro SD card` si une carte est présente, sinon
   `Internal Storage`.
4. Glisser pour sauvegarder.

TWRP écrit `boot.emmc.win`, `dtbo.emmc.win` et des fichiers `.info` dans
`TWRP/BACKUPS/<numéro de série>/<date>/`. C'est la copie de secours. Ne pas la
supprimer, ne pas formater la carte SD avant la fin des tests.

Si tu n'as pas encore TWRP : il s'installe avec le pack Odin, et le pack Odin
demande un ordinateur. Fais cette étape avant de continuer.

### Ce qu'il faut avoir sous la main

| Élément | Où | Pourquoi |
|---|---|---|
| `OriginOS7-S20.zip` | Carte SD ou clé USB | La ROM à flasher |
| Sauvegarde TWRP `Boot` + `Dtbo` | Carte SD de préférence | Retour arrière |
| Le pack Odin ArtisanROM | Sur un ordinateur, ou gardé de côté | Réinstaller TWRP si le recovery casse |
| Firmware stock du modèle exact | Sur un ordinateur | Retour complet, la seule méthode garantie |
| Batterie au-dessus de 50 % | — | Un flash coupe l'alimentation |
| Environ 8 Gio libres | Carte SD ou clé USB | Le zip plus la marge de travail |

Sans ordinateur, tu peux flasher et revenir en arrière avec TWRP. Tu ne peux pas
réinstaller TWRP ni revenir au firmware stock. Garde donc le pack Odin et le
firmware stock accessibles depuis un autre appareil.

### Vérifier le SHA256 depuis Android

Les chiffres du zip sortent du build, jamais de la main : ils sont dans
`docs/DOWNLOAD.md` et dans `docs/ZIP.txt`, et `tools/release/verify-zip.sh` les
compare au zip avant de publier.

- Chiffres du build : voir [DOWNLOAD.md](DOWNLOAD.md), écrits par le build.

Deux méthodes, sans PC :

- Dans TWRP : `Advanced` > `Terminal`, puis
  `sha256sum /external_sd/OriginOS7-S20.zip` (ou le chemin de la clé USB)
- Dans Android : une app de calcul de hash depuis le Play Store, ou Termux si
  tu l'as déjà, puis la même commande sur le chemin du fichier.

Si la valeur diffère, ne flashe pas. Télécharge à nouveau le zip. Un zip
incomplet s'installe à moitié et laisse le téléphone sans système.

## 2. Le flash et le premier démarrage

L'ordre compte : **Format Data d'abord, le zip ensuite**. Le formatage efface le
stockage interne, donc le zip doit être sur la carte SD ou sur la clé USB.

1. Copier `OriginOS7-S20.zip` sur la carte SD ou la clé USB.
2. Éteindre le téléphone.
3. Maintenir `Volume Haut` + `Power` jusqu'à l'écran TWRP.
4. `Wipe` > `Format Data` > taper `yes`. Rester dans TWRP, ne pas redémarrer.
5. `Install`, choisir `OriginOS7-S20.zip` sur la carte SD ou la clé USB,
   glisser pour confirmer.
6. Regarder les messages. L'écran affiche le logo ASCII, puis
   `Format Data already done? The boot and dtbo backup starts now.`, puis les
   lignes de `super`, de `boot` et de `dtbo`. La sauvegarde de `boot` et de
   `dtbo` se fait à ce moment, avant toute écriture.
7. Quand le flash est fini : `Reboot` > `System`.

L'ordre des écritures est imposé par l'installateur : `super`, puis `boot`, puis `dtbo`. `super` est écrit d'un seul bloc, table comprise, puis relu. `boot` et `dtbo` suivent, chacun relu et comparé à `images.sha256`.

### Ce qui est normal d'attendre

| Moment | Durée normale | Remarque |
|---|---|---|
| Flash dans TWRP | 10 à 20 minutes | Ne pas verrouiller, ne pas débrancher |
| Écran noir après le reboot | 30 à 60 secondes | Le noyau démarre, l'écran n'est pas encore prêt |
| Logo puis animation | 5 à 15 minutes | Un redémarrage automatique est possible |
| Boucle de logo | à surveiller | Attendre 15 minutes avant de conclure à un échec |

Pendant le premier démarrage : ne pas appuyer sur les boutons sans raison, ne
pas forcer un redémarrage avant 15 minutes, ne pas retirer la carte SD.

Si le téléphone n'affiche rien après 15 minutes, ou boucle sans fin : passer à
la section 4 pour les journaux, puis à la section 5 pour le retour arrière.

Le flash n'écrit que `super`, `boot` et `dtbo`. Il ne touche pas au bootloader,
au recovery ni à `vbmeta`. Le pire cas est une boucle de
démarrage, et TWRP reste utilisable. La liste exacte est dans `FLASH-INFO.txt`
à l'intérieur du zip.

## 3. Contrôles après le premier démarrage

Faire les tests dans cet ordre. Noter le résultat dans le tableau de la
section 6. Une fonction n'est « OK » qu'après un usage réel.

| Ordre | Point | Ce qu'on regarde | Où | Si ça ne marche pas, noter |
|---|---|---|---|---|
| 1 | Réseau mobile | La carte SIM est détectée, les barres de signal bougent, les données montent | `Paramètres` > `À propos` > état SIM, volet de notifications | Opérateur, texte exact de l'erreur, `Paramètres` > `Réseau` > APN |
| 2 | Appels | Un appel sort et un appel entre, le son passe dans les deux sens | App téléphone, appel vers un autre numéro | Erreur d'appel, absence de son, nom de l'opérateur, `logcat` |
| 3 | SMS | Un SMS part et arrive | App Messages | Code d'erreur, nom du centre de messages |
| 4 | VoLTE | L'icône VoLTE apparaît, l'appel reste en 4G | Volet de notifications, `Paramètres` > `Réseau` | Opérateur, option absente ou refusée |
| 5 | Wi-Fi | Le téléphone voit les réseaux, se connecte, charge une page | `Paramètres` > `Wi-Fi` | Bande 2,4 ou 5 GHz, message d'erreur, SSID |
| 6 | Bluetooth | Un casque ou une enceinte s'appaire et s'entend | `Paramètres` > `Bluetooth` | Nom de l'appareil, étape qui échoue |
| 7 | Appareil photo | Une app caméra s'ouvre, l'aperçu s'affiche, une photo se prend | App caméra présente sur le système | App absente, écran noir, message de fermeture |
| 8 | Empreinte | L'enregistrement d'un doigt commence et va au bout | `Paramètres` > `Sécurité` > `Empreinte` | Attendu : échec probable (voir `docs/FINGERPRINT.md`). Noter le message |
| 9 | Lampe torche | La tuile s'allume, la LED éclaire | Volet de notifications | Tuile absente, LED qui ne s'allume pas |
| 10 | Son | Sonnerie, média, haut-parleur et écouteur | `Paramètres` > `Son`, lecture d'une vidéo, appel | Sortie concernée, volume, grésillements |
| 11 | Tactile | Toute la dalle répond, les bords aussi, le multi-touch | Toute l'interface, pincement pour zoomer | Zone morte, coordonnées décalées |
| 12 | 120 Hz | L'option de fréquence existe et s'applique | `Paramètres` > `Affichage` > `Mouvement` | Option absente, retour à 60 Hz, chauffe |
| 13 | USB | Le câble charge, une clé OTG est lue | Chargeur, clé USB OTG | Type de câble, appareil non reconnu |
| 14 | Play Store | L'app est présente et s'ouvre | Tiroir d'applis | Play Store est injecté au build, jamais lancé (voir `docs/GAPPS-MAGISK.md`) |

Après chaque test, noter aussi : heure, ce que tu as touché, et si le téléphone
a redémarré tout seul.

## 4. Récupérer les journaux sans PC

Tous les fichiers vont dans `/sdcard/`, puis sur la carte SD.

### `recovery.log`

C'est le journal du flash. Il est dans TWRP.

1. `Advanced` > `Copy Log`.
2. TWRP écrit `/sdcard/recovery.log`.
3. Pour l'envoyer plus tard : `Mount`, cocher `Micro SD card`, puis dans
   `Advanced` > `Terminal` :
   `cp /sdcard/recovery.log /external_sd/`
   (le chemin de la carte peut être `/sdcard1` ; `ls /` pour le trouver).

### `last_kmsg` ou ramoops

C'est le journal du noyau, celui qui dit pourquoi le démarrage s'arrête.

Dans TWRP > `Advanced` > `Terminal` :

```
cp /proc/last_kmsg /sdcard/last_kmsg.txt
```

Si le fichier n'existe pas :

```
cp /sys/fs/pstore/console-ramoops-0 /sdcard/ramoops.txt
```

Puis copier sur la carte SD comme ci-dessus.

### `logcat`

Il n'existe que si Android démarre. Sans PC, la méthode la plus simple est le
rapport de bug intégré :

1. `Paramètres` > `À propos du téléphone` > toucher `Numéro de build` 7 fois.
2. `Options pour les développeurs` > `Générer un rapport de bug`.
3. Attendre la fin, puis partager le fichier depuis la notification vers un
   mail ou un stockage en ligne.

Le rapport contient `logcat`. Si le téléphone ne démarre pas, `logcat` n'est pas
accessible sans PC : `last_kmsg` et `recovery.log` suffisent pour un premier
diagnostic.

### Envoyer les fichiers

- Si le téléphone démarre : `Fichiers` > sélectionner les fichiers > partager
  vers un mail ou un stockage en ligne.
- S'il ne démarre pas : copier sur la carte SD, puis lire la carte depuis un
  autre appareil et envoyer les fichiers.
- Nommer les fichiers avec la date : `recovery-2026-12-12.log`.

Ne pas joindre une capture d'écran à la place d'un journal : elle ne contient
pas le code d'erreur.

## 5. Retour arrière

À faire dès que le téléphone ne démarre pas, ou pour revenir à l'état d'avant.

1. Éteindre, puis `Volume Haut` + `Power` pour entrer dans TWRP.
2. `Restore`, choisir la sauvegarde du jour, cocher `Boot` et `Dtbo` seulement.
3. Glisser pour restaurer.
4. `Wipe` > `Format Data` > taper `yes`.
5. `Reboot` > `System`.

Si la sauvegarde n'apparaît pas : `Install` > `Install Image`, choisir
`boot.emmc.win`, cible `Boot`. Recommencer avec `dtbo.emmc.win`, cible `Dtbo`.
Puis formater les données et redémarrer.

Le script du zip crée aussi `/sdcard/OriginOS7-backup/boot.img` et
`dtbo.img`, ainsi qu'une copie sur `/external_sd` ou `/usb-otg` quand ces
stockages sont montés. `Install` > `Install Image` marche aussi avec ces deux
fichiers.

Retour complet au firmware stock : ordinateur, Odin, firmware du modèle exact
(AP + BL + CP + CSC). C'est la seule méthode garantie.

### Ce qu'il ne faut surtout pas faire

- Ne pas flasher `boot.emmc.win` sur une autre partition que `Boot`, ni
  `dtbo.emmc.win` ailleurs que sur `Dtbo`.
- Ne pas restaurer une sauvegarde `System` sur les partitions dynamiques de ce
  port.
- Ne pas cocher `Repartition` dans Odin, et ne pas charger de fichier PIT.
- Ne pas flasher le `.tar` du pack Odin dans TWRP, ni un zip de ROM dans Odin.
- Ne pas formater le stockage interne avant d'avoir copié le zip et la
  sauvegarde sur la carte SD.
- Ne pas reverrouiller le bootloader.
- Ne pas flasher un firmware d'un autre modèle.
- Ne pas enchaîner les flashs : lire les journaux d'abord.

## 6. Résultats du premier boot

À remplir après les contrôles. `État` : OK, KO, partiel, ou à faire.

| Fonction | État | Remarque |
|---|---|---|
| Démarrage | | |
| Réseau mobile | | |
| Appels | | |
| SMS | | |
| VoLTE | | |
| Wi-Fi | | |
| Bluetooth | | |
| Appareil photo | | |
| Empreinte | | |
| Lampe torche | | |
| Son | | |
| Tactile | | |
| 120 Hz | | |
| USB | | |
| Play Store | | |
| Autre | | |

## Voir aussi

- Installation et retour arrière : [docs/INSTALL.md](INSTALL.md)
- Limites du port : [docs/ETAT-DES-FONCTIONS.md](ETAT-DES-FONCTIONS.md)
- Root, GApps et Play Integrity : [docs/ROOT-GMS.md](ROOT-GMS.md)
- État des fonctions : [docs/STATUS.md](STATUS.md)
