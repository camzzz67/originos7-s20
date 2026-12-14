# Que faire si ça ne démarre pas

Cette page sert quand le téléphone ne démarre pas après le flash. Elle explique
quoi regarder, quoi faire dans TWRP, comment remettre le noyau d'avant, et
comment revenir au Samsung d'usine avec Odin.

Elle ne demande pas d'ordinateur pour le retour arrière par TWRP. Le retour au
stock complet, lui, demande un PC Windows avec Odin.

> **Important.** Ne formate rien avant d'avoir copié le journal. Un formatage
> efface les preuves et les photos. Le journal est la première chose à sauver.

> **Avant le flash.** L'installeur sauvegarde `boot` et `dtbo` au début du
> flash. Tu peux aussi faire `Backup` > `Boot` et `Dtbo` dans TWRP. Vérifie
> que le dossier `OriginOS7-backup` est aussi sur la carte SD après le flash.
> Copie tes photos : un `Format Data` les efface. Si ton TWRP propose
> `Backup` > `EFS`, fais aussi cette sauvegarde sur la carte SD.

## 1. Les mots de la page

| Mot | Ce que c'est, simplement |
|---|---|
| `boot` | Le petit programme qui démarre le téléphone : le noyau. |
| `dtbo` | La description du matériel (écran, tactile) qui va avec le noyau. |
| Bootloader | Le programme qui démarre avant Android et qui donne le mode download. |
| `BL`, `AP`, `CP` | Les fichiers du firmware : bootloader, système, radio. |
| `ro.boot.em.model` | Le nom interne du modèle : `sm80` = SM-G980F, `sm81` = SM-G981B. |
| `vbmeta` | Le fichier qui vérifie la signature des images de démarrage. |
| `adb` | Un outil USB pour parler au téléphone depuis un PC. |
| exFAT, FAT32 | Deux formats de carte SD. TWRP lit souvent FAT32 ; exFAT dépend de la version. |
| `super` | Le grand conteneur qui garde les partitions du système. |
| `system` | Android lui-même : les applications et le framework. |
| `vendor`, `odm` | Les pilotes et les fichiers du matériel Samsung. |
| `product`, `system_ext` | Des morceaux du système, fournis avec la ROM. |
| TWRP | Le menu de secours (le « recovery »). |
| Odin | Le programme Samsung sous Windows qui réinstalle le téléphone. |
| Mode download | L'écran spécial qui parle à Odin. |
| `EFS` | La partition qui contient l'IMEI et l'identité réseau. |
| `persist` | Les réglages d'usine des capteurs, du Wi-Fi, de la radio. |
| `metadata` | Les données de chiffrement et de mise à jour. |
| `sha256` | Une empreinte digitale de fichier. Deux fichiers identiques ont la même empreinte. |
| `Nand Erase` | Une case d'Odin qui efface **toute** la mémoire, y compris l'IMEI. |
| `PIT` | Le plan de la table des partitions. Un mauvais PIT peut bloquer le téléphone. |
| `CSC` | Le fichier Odin qui remet le téléphone à zéro (il efface `/data`). |
| `HOME_CSC` | Le même fichier, mais il garde `/data`. |
| Format Data | Efface toutes les données internes : photos, applications, réglages. |

## 2. Ce que tu vois, et le premier geste

| Ce que tu vois | Ce que ça veut dire | Premier geste |
|---|---|---|
| Écran noir, aucune vibration, le PC ne voit rien | Le téléphone ne démarre pas du tout. | Forcer un redémarrage, puis essayer TWRP. |
| Logo Samsung ou logo vivo qui boucle | Le noyau démarre, mais le système ne finit pas. | Attendre 10 minutes, puis forcer TWRP. |
| TWRP s'ouvre puis redémarre tout seul | Le recovery ou le noyau est instable. | Réessayer TWRP, puis copier le journal. |
| Rien du tout, même pas de charge | Batterie vide ou panne matérielle. | Charger 30 minutes, changer de câble, puis centre de service Samsung. |
| Écran noir, mais le PC voit le téléphone | Le système tourne peut-être, l'écran ne s'allume pas. | Lire le journal avec `adb`. |
| Écran « Download mode » | Le bootloader vit. | Passer par Odin. |

Un premier démarrage peut être long. Attends **10 minutes** avant de conclure.
Le téléphone peut aussi redémarrer une fois tout seul : c'est normal. S'il
redémarre plusieurs fois, ou s'il boucle après 15 minutes, agis.

## 3. Cas 1 : écran noir, aucune vibration

1. Branche le chargeur d'origine. Attends 30 minutes. La batterie est peut-être
   trop vide pour démarrer.
2. Débranche. Maintiens `Volume Bas` + `Power` pendant 10 secondes. Le
   téléphone doit vibrer ou s'éteindre. C'est un reset forcé.
3. Maintiens `Volume Haut` + `Power`. Dès que le logo apparaît, relâche
   `Power` mais garde `Volume Haut`. Tu dois arriver dans TWRP.
4. Si TWRP s'ouvre : **ne formate rien**. Va au chapitre 6 pour copier le
   journal. Ensuite, va au chapitre 7 pour remettre `boot` et `dtbo`.
5. Si TWRP ne s'ouvre pas : essaie le mode download.
   - Éteins le téléphone.
   - Maintiens `Volume Bas` + `Power`.
   - Quand l'avertissement apparaît, appuie sur `Volume Haut`.
   - Branche le câble USB. Si Odin voit le téléphone, va au chapitre 8.
6. Si le mode download ne s'ouvre pas non plus : change de câble et de port
   USB, recharge 30 minutes, réessaie. Si rien ne change, c'est le centre de
   service Samsung. N'ouvre pas le téléphone : la batterie n'est pas faite
   pour être retirée sans outil.

### Écran noir, mais le PC voit le téléphone

1. Sur le PC, tape `adb devices`. La ligne doit finir par `device`.
2. Si le script est sur le téléphone :
   `adb shell sh /sdcard/premier-demarrage.sh`.
3. Récupère le journal :
   `adb pull /sdcard/ORIGINOS7-JOURNAL-<date>.txt .`.
4. Si `adb` ne voit rien, applique le cas 1.

## 4. Cas 2 : logo qui boucle

Le logo Samsung ou le logo vivo revient sans fin. Le noyau démarre, mais le
système ne va pas au bout.

1. Attends 10 minutes. Note si le logo change, si l'écran devient noir, ou si
   le téléphone redémarre.
2. Maintiens `Volume Haut` + `Power` pendant 10 secondes. Relâche `Power` dès
   le logo, garde `Volume Haut`. TWRP devrait s'ouvrir.
3. Si TWRP s'ouvre : **ne formate rien**. Copie le journal (chapitre 6).
4. Si le flash vient d'être fait, remets `boot` et `dtbo` (chapitre 7). Cela
   remet le noyau d'avant. Si le téléphone démarre, le problème était le noyau
   ou le `dtbo`.
5. Si le logo boucle encore après le retour de `boot` et `dtbo`, le problème
   est dans `system`, `vendor`, `odm`, `product` ou `system_ext`. Ces partitions
   ne sont pas dans la sauvegarde. Il faut le stock complet (chapitre 8).

## 5. Cas 3 : TWRP s'ouvre puis redémarre

1. Réessaie 2 ou 3 fois. Maintiens `Volume Haut` **avant** d'appuyer sur
   `Power`, puis relâche `Power` dès le logo.
2. Si TWRP reste ouvert assez longtemps, va tout de suite dans
   `Advanced` > `Terminal`. Tape :

```
cp /tmp/recovery.log /external_sd/recovery.log
```

   Si `/external_sd` n'existe pas, tape :

```
cp /tmp/recovery.log /sdcard/recovery.log
```

3. Monte la carte SD (chapitre 6.1), puis copie le fichier sur la carte.
4. Si TWRP redémarre à chaque fois, le recovery ou le `boot` est abîmé. Le
   retour au stock par Odin est la solution (chapitre 8).

## 6. Le journal : où il est, comment le copier

Le journal dit ce qui a échoué. Copie-le **avant** tout formatage.

### 6.1 Monter la carte SD dans TWRP

1. Dans TWRP, touche `Mount`.
2. Coche `Micro SD card`. Coche aussi `Internal Storage` si tu veux lire la
   mémoire interne.
3. Reviens au menu. Dans `Advanced` > `Terminal`, tape :

```
ls /external_sd
```

Si la carte est montée, tu vois son contenu. Sinon :

```
mkdir -p /external_sd
mount /external_sd
```

Si cela échoue, cherche le nom de la carte :

```
cat /proc/partitions
```

Tu verras une ligne avec une taille proche de celle de ta carte, par exemple
`mmcblk1` ou `sdcard`. Essaie :

```
mount -t vfat /dev/block/mmcblk1p1 /external_sd
```

Si la carte est en exFAT :

```
mount -t exfat /dev/block/mmcblk1p1 /external_sd
```

Si le chemin est différent, remplace `mmcblk1p1` par celui que tu vois dans
`/proc/partitions`. Pour une clé USB, le chemin est souvent `/dev/block/sda1`
et le dossier `/usb-otg`.

### 6.2 Les fichiers à envoyer

- Journal du premier démarrage :
  `/external_sd/ORIGINOS7-JOURNAL-<date>.txt` (ou `/sdcard`, ou `/tmp` si la
  carte SD n'est pas montée).
- Journal du flash :
  `/sdcard/OriginOS7-diag/ORIGINOS7-DIAG.txt`, ou
  `/external_sd/ORIGINOS7-DIAG.txt` si tu as donné ce dossier au script.
- Journal de TWRP :
  `Advanced` > `Copy Log` écrit `/sdcard/recovery.log`.
- Si les scripts ne sont pas là :
  `Advanced` > `Terminal`, puis :

```
cp /proc/last_kmsg /external_sd/last_kmsg.txt
cp /tmp/recovery.log /external_sd/recovery.log
```

Envoie le fichier tel quel. Ne fais pas une photo de l'écran : une photo ne
contient pas le texte exact de l'erreur.

## 7. Remettre le noyau d'avant (`boot` et `dtbo`)

### 7.1 Ce que fait ce retour, et ce qu'il ne fait pas

**D'abord, une question.** Le téléphone montait-il déjà `system` avant le
flash ? Si le journal montre `Failed to mount /system` ou
`unidentified incompatible feature`, le problème est dans `system`, pas dans
`boot`. Remettre `boot` et `dtbo` ne le réparera pas. Dans ce cas, va
directement au stock (chapitre 8) ou restaure une sauvegarde de `system`
faite avant.

L'installeur sauvegarde `boot` et `dtbo` **avant** d'écrire. Ici, le `boot`
d'origine est celui d'ArtisanROM :

```
df86ef85803f3baabf005d69143351b1aa046e8086b79748a0165b06f7f7f243
```

Le retour remet ces deux partitions. Il **ne remet pas** `system`, `vendor`,
`odm`, `product` ou `system_ext`. Les commandes `dd` n'effacent pas tes
données. Il ne répare pas la table `super`.

Si le téléphone ne démarre toujours pas après ce retour, le problème est dans
les partitions du système. Tu peux d'abord essayer `Format Data` (section 7.6),
qui efface `/data`. Si cela ne suffit pas, il faut le stock complet
(chapitre 8).

### 7.2 Où est la sauvegarde

L'installeur écrit :

```
/sdcard/OriginOS7-backup/boot.img
/sdcard/OriginOS7-backup/dtbo.img
```

Et, si la carte SD ou la clé USB était montée :

```
/external_sd/OriginOS7-backup/boot.img
/external_sd/OriginOS7-backup/dtbo.img
/usb-otg/OriginOS7-backup/boot.img
/usb-otg/OriginOS7-backup/dtbo.img
```

La copie sur la carte SD est la plus sûre : un `Format Data` efface `/sdcard`.
Vérifie qu'elle existe :

```
ls -l /external_sd/OriginOS7-backup
```

Si elle manque, copie-la depuis la mémoire interne :

```
mkdir -p /external_sd/OriginOS7-backup
cp /sdcard/OriginOS7-backup/boot.img /external_sd/OriginOS7-backup/
cp /sdcard/OriginOS7-backup/dtbo.img /external_sd/OriginOS7-backup/
sync
```

### 7.3 Vérifier la sauvegarde avant de l'écrire

Dans `Advanced` > `Terminal` :

```
sha256sum /external_sd/OriginOS7-backup/boot.img
sha256sum /external_sd/OriginOS7-backup/dtbo.img
```

Tu dois voir le hash du boot :

```
df86ef85803f3baabf005d69143351b1aa046e8086b79748a0165b06f7f7f243  /external_sd/OriginOS7-backup/boot.img
```

Pour le `dtbo`, la release donne :

```
fe86294dc505eacafa5d5a8d372f7c68853c965ab91a48896e7da2b4f3ac4699  /external_sd/OriginOS7-backup/dtbo.img
```

Si le hash de `boot.img` n'est pas `df86...`, **ne l'écris pas** : la
sauvegarde n'est pas le boot Artisan attendu. Note le hash et demande avant de
continuer. Si le hash du `dtbo` n'est pas `fe86...`, ce n'est pas forcément une
erreur : c'est peut-être le `dtbo` d'origine de ton téléphone. Garde ce hash
pour le comparer après l'écriture.

### 7.4 Restaurer avec les boutons de TWRP

1. Vérifie le journal. Si tu vois `Failed to mount /system` ou
   `unidentified incompatible feature`, arrête : ce retour ne suffit pas.
   Le problème est dans `system` ; va au chapitre 8.
2. Menu principal > `Install`.
3. En bas à droite, touche `Install Image`. Si le bouton n'est pas visible,
   fais défiler la liste ou touche l'icône de dossier.
4. Choisis `Micro SD card` > `OriginOS7-backup` > `boot.img`. Si la
   sauvegarde est dans la mémoire interne, choisis `Internal Storage`.
5. TWRP demande la cible. Choisis `Boot`.
6. Glisse le curseur `Swipe to confirm Flash`.
7. Recommence : `Install` > `Install Image` > `Micro SD card` >
   `OriginOS7-backup` > `dtbo.img` > cible `Dtbo` (parfois `DTBO`) > glisse.

La suite est à la section 7.6 : `Reboot` > `System`.

Si `Install Image` n'existe pas dans ton TWRP, utilise les commandes de la
section 7.5.

### 7.5 Restaurer sans bouton, avec le terminal

Dans `Advanced` > `Terminal` :

```
dd if=/external_sd/OriginOS7-backup/boot.img of=/dev/block/by-name/boot bs=1M
dd if=/external_sd/OriginOS7-backup/dtbo.img of=/dev/block/by-name/dtbo bs=1M
sync
```

Puis vérifie ce qui est réellement écrit :

```
dd if=/dev/block/by-name/boot bs=1M count=64 2>/dev/null | sha256sum
dd if=/dev/block/by-name/dtbo bs=1M count=8 2>/dev/null | sha256sum
```

Le hash du `boot` doit être `df86...`. Le hash du `dtbo` doit être le même que
celui de ta sauvegarde (`fe86...` si ton `dtbo` d'origine était celui de la
release). Si l'un des deux est différent, ne redémarre pas : réessaie une fois.
Si le hash est encore différent, la partition ou le fichier est abîmé ; passe
au stock (chapitre 8).

Si `/dev/block/by-name/boot` n'existe pas, tape `ls -l /dev/block/by-name` et
remplace le chemin par celui qui est affiché.

Si le terminal n'est pas disponible, tu peux utiliser un PC Windows avec adb :
branche le téléphone dans TWRP, ouvre une invite de commandes, tape
`adb devices`, puis `adb shell`, et lance les mêmes commandes `dd`.

### 7.6 Après le retour

1. `Reboot` > `System`.
2. Attends 10 minutes. Le premier démarrage peut être long.
3. Si le téléphone démarre : le noyau était le problème. Ne reflashe pas
   tout de suite ; note ce qui a été flashé et envoie le journal.
4. Si le téléphone ne démarre pas : le noyau n'était pas la cause. Le problème
   est dans les partitions du système. Avant le stock, tu peux essayer
   `Wipe` > `Format Data` > tape `yes` > glisse. **Cela efface `/data`** :
   photos, applications, réglages. Copie d'abord le journal et les photos sur
   la carte SD. Ne formate pas `EFS`, `persist` ou `metadata` à la main.
5. Après `Format Data`, `Reboot` > `System`. Si le téléphone démarre, arrête.
6. S'il ne démarre toujours pas, il faut le stock complet (chapitre 8).

## 8. Revenir au Samsung d'usine avec Odin

### 8.1 Quand c'est nécessaire

- TWRP ne démarre plus.
- Le téléphone boucle encore après le retour de `boot` et `dtbo`.
- La table `super` est abîmée.
- Tu veux un téléphone propre, comme à la sortie du magasin.

### 8.2 Ce que le stock efface

| Élément | Effacé ? | Remarque |
|---|---|---|
| `/data` : photos, applications, comptes, réglages | **Oui**, avec `CSC` | Sauvegarde tes photos avant si tu peux. |
| `system`, `vendor`, `odm`, `product`, `system_ext` | **Oui**, remplacés par le stock | Le téléphone revient en Samsung. |
| La table `super` | **Oui**, remplacée par celle du stock | Les partitions logiques redeviennent celles de Samsung. |
| `EFS` (IMEI, réseau) | **Non**, si `Nand Erase` est décoché | Ne jamais cocher `Nand Erase`. |
| `persist` (calibration) | **Non**, si `Nand Erase` est décoché | Ne jamais formater. |
| `metadata` | Reconstruit au premier démarrage stock | Ne pas le formater à la main. |
| Carte SD | Non | Retire la carte avant, par sécurité. |

`CSC` efface `/data`. `HOME_CSC` garde `/data`. Pour une remise à zéro
complète, prends `CSC`.

### 8.3 L'ordre dans Odin

1. Sur le PC Windows, installe les pilotes USB Samsung et ouvre Odin
   (version 3.14 ou plus récente, compatible avec le S20).
2. Trouve le modèle exact. Dans TWRP : `Advanced` > `Terminal`, tape
   `getprop ro.boot.em.model`. Sur Android : `adb shell getprop
   ro.boot.em.model`.
   - `sm80` : SM-G980F (S20 4G).
   - `sm81` : SM-G981B (S20 5G).
   Si la valeur n'est ni `sm80` ni `sm81`, arrête et demande : ne devine pas
   le modèle.
3. Télécharge le firmware **exact** de ce modèle, Android 13. Prends la
   région d'origine si possible. Ne prends pas un firmware d'un autre modèle.
4. Décompresse le firmware. Tu obtiens des fichiers `BL`, `AP`, `CP` et `CSC`.
5. Éteins le téléphone. Mode download : `Volume Bas` + `Power`, puis
   `Volume Haut` quand l'avertissement apparaît. Si l'écran ne vient pas,
   maintiens `Volume Bas` + `Volume Haut`, puis branche le câble USB.
6. Odin doit afficher une case bleue `ID:COM`.
7. Dans Odin, onglet `Options` : coche seulement `Auto Reboot` et
   `F. Reset Time`. **Décoche tout le reste.**
8. Charge les fichiers :
   - `BL` dans la case `BL` ;
   - `AP` dans la case `AP` (c'est le plus gros, il prend du temps) ;
   - `CP` dans la case `CP` ;
   - `CSC` dans la case `CSC` (pas `HOME_CSC` pour une remise à zéro).
9. Vérifie que les quatre cases sont remplies. Touche `Start`.
10. Attends `PASS!`. Ne débranche pas, ne ferme pas Odin.
11. Le téléphone redémarre. Le premier démarrage dure 5 à 10 minutes.
12. Vérifie l'IMEI : compose `*#06#`. S'il est vide, va au centre de service
    Samsung.

### 8.4 Ce qui ne doit jamais être coché

- **`Nand Erase` / `Nand Erase All`** : jamais. Cette case efface toute la
  mémoire, y compris `EFS`. `EFS` contient l'IMEI et la calibration réseau.
  Sans sauvegarde, le téléphone ne se connecte plus au réseau. Aucun réglage
  ne le répare à la maison.
- **`Re-Partition`** : jamais sans le fichier `PIT` exact de ton modèle. Un
  mauvais `PIT` peut rendre la table de partitions illisible. Ne coche cette
  case que si un guide officiel te donne le `PIT` de ton `SM-G980F` ou
  `SM-G981B`.
- Ne flashe jamais un firmware d'un autre modèle. Odin peut refuser, ou pire.
- Ne débranche pas pendant `Start`. Une coupure peut laisser le téléphone à
  moitié flashé.

### 8.5 Après le stock

Le téléphone est de nouveau Samsung. Ne touche pas au verrouillage du
bootloader : laisse-le comme il est. Le `vbmeta` stock a la vérification
active : c'est normal pour un téléphone stock.

Si tu veux reflasher le port OriginOS plus tard, il faudra remettre le pack
ArtisanROM (TWRP + `vbmeta` désactivé, 9 936 octets) avec Odin, puis installer
la ROM par TWRP. Ne le fais pas avant d'avoir vérifié que le téléphone démarre
en stock.

## 9. La règle en trois lignes

1. **Avant de flasher** : sauvegarde `boot` et `dtbo` sur la carte SD.
   L'installeur le fait ; vérifie le dossier `OriginOS7-backup`.
2. **Ne formate jamais** `EFS`, `persist` ni `metadata`, et ne coche jamais
   `Nand Erase` dans Odin.
3. **Si ça échoue** : le journal est dans
   `/external_sd/ORIGINOS7-JOURNAL-<date>.txt` ou dans
   `/sdcard/OriginOS7-diag/ORIGINOS7-DIAG.txt`. Envoie-le avant de formater.

## 10. Limites de cette page

- Les menus de TWRP changent selon la version. Les noms `Install Image`,
  `Micro SD card` et `Advanced` > `Terminal` sont les plus courants, mais
  peuvent être placés autrement.
- Le chemin de la carte SD peut être `/external_sd`, `/sdcard1` ou
  `/usb-otg`. Utilise `ls /` et `cat /proc/partitions` pour le trouver.
- Les hash `df86...` et `fe86...` viennent de la release `base-v1.0.0`. La
  sauvegarde présente sur ton téléphone n'a pas été lue ici.
- Odin et le firmware dépendent de ton modèle exact et de ta région. Prends le
  firmware du `SM-G980F` ou du `SM-G981B`, rien d'autre.
- Cette page n'a pas été testée sur un vrai S20. Les commandes sont standard,
  mais vérifie chaque hash avant de redémarrer.

## 11. Les codes d'erreur du flash

Il y a deux sources. `assets/updater-script` écrit les cinq codes `E` ci-dessous.
`assets/install-logical.sh` écrit les codes internes 30 à 41 ; les outils de
diagnostic les affichent de `E1030` à `E1041`
(`tools/boot-diag/premier-demarrage.sh`).

Le journal de l'installateur logique est `/tmp/install-logical.log`. Celui de
TWRP est `/sdcard/recovery.log`, ou `/external_sd/recovery.log` après
`Advanced` > `Copy Log`.

### 11.1 Les cinq codes de l'`updater-script`

| Code | Sens | Geste |
|---|---|---|
| `E3004` | Le modèle ou le device n'est ni `SM-G980F`, ni `SM-G981B`, ni `x1s`. | Rien n'a été écrit. Vérifie le modèle (chapitre 8.3). |
| `E5001`, `E5002` | La sauvegarde de `boot` ou de `dtbo` a échoué. | Rien n'a été écrit. Vérifie `/sdcard`, puis recommence. |
| `E1100` | L'installateur logique a refusé ou n'a pas fini. | Lis `/tmp/install-logical.log` et la section 11.2. La table `super` n'a pas été touchée. |
| `E1001` | L'écriture de `boot` ou de `dtbo` a échoué. | Les cinq partitions sont déjà écrites. Reflashe `boot` et `dtbo` (chapitre 7). |

### 11.2 Les codes internes 30 à 41

Chaque code est aussi écrit en clair dans `/tmp/install-logical.log`, sous la
forme `REFUSED code NN`.

| Code | Cause | Geste |
|---|---|---|
| 30 | Une partition logique manque dans la table `super`. | La table n'est pas celle attendue. Remets la base ou le stock (chapitre 8). |
| 31 | Le périphérique `dm` trouvé ne porte pas le nom attendu. | Même cause que 30. Ne force rien à la main. |
| 32 | Le chemin résolu n'est pas un périphérique bloc. | Même cause que 30. |
| 33 | La taille de la partition est illisible. | Même cause que 30. |
| 34 | Une image manque dans le zip, ou elle est vide. | Le zip est incomplet. Refais-le depuis la source et compare son SHA256. |
| 35 | L'image est plus grande que sa partition. | Mauvais zip ou mauvaise table `super`. Remets la base ou le stock (chapitre 8). |
| 36 | `dd` a échoué pendant l'écriture. | Erreur d'écriture. Recommence une fois, puis passe au stock (chapitre 8). |
| 37 | L'empreinte relue diffère de celle du build. | L'écriture est corrompue. Recommence une fois, puis passe au stock (chapitre 8). |
| 38 | La remise à zéro de la queue de `vendor` ou `odm` a échoué. | Les cinq partitions sont écrites, `boot` et `dtbo` ne le sont pas. Recommence, puis passe au stock. |
| 39 | La sauvegarde de `boot` et `dtbo` a échoué. | Rien n'a été écrit. Vérifie `/sdcard`, ou la carte SD. |
| 40 | `$ZIPFILE` n'est pas défini ou lisible. | Lance le zip par `Install` dans TWRP, pas le script seul. |
| 41 | `images.sha256` n'a pas de ligne pour cette image. | Le zip est incomplet. Refais-le depuis la source et compare son SHA256. |

Les codes 30 à 35 et 39 à 41 arrivent avant la première écriture. Les codes 36
à 38 arrivent après : dans ces trois cas, regarde le journal pour voir quelles
partitions sont déjà écrites.
