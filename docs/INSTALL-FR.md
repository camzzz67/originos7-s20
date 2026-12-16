# Installer OriginOS 7 sur ton S20

Cette notice couvre l'installation dans TWRP. Elle donne deux chemins : avec une carte microSD ou une clé USB, et sans carte microSD avec un PC relié en USB. Chaque étape indique ce que tu dois voir et quoi faire si le résultat diffère.

Autres langues : [English](INSTALL.md) · [Español](INSTALL-ES.md).

- Chiffres du build : voir [DOWNLOAD.md](DOWNLOAD.md), écrits par le build.
- Chiffres du zip publié : [`docs/ZIP.txt`](ZIP.txt) (`size`, `sha256`, `url`, `date`).

Quelques mots employés partout :

- **une partition** : une zone du stockage du téléphone. Chaque zone a un rôle.
- **`super`** : la grande zone qui contient le système. Elle est divisée en sous-zones (`system`, `system_ext`, `product`, `vendor`, `odm`). Le zip la remplace en entier.

---

## 0. À lire avant tout : le fichier et l'état du téléphone

Le zip de la ROM s'appelle `OriginOS7-S20.zip`. Le fichier publié est décrit dans [`docs/ZIP.txt`](ZIP.txt) : `size`, `sha256`, `url`, `date`. Le zip publié actuel est la **v7**. Il contient l'installateur testé du dépôt, et son `FLASH-INFO.txt` commence par `FORMAT=1` et liste cinq lignes `PARTITION`. L'ancienne v6 contient l'ancien installateur : ne flashe pas la v6 avec cette notice. Si `FLASH-INFO.txt` ne commence pas par `FORMAT=1`, arrête-toi.

Le zip dépasse 2 Gio : il n'est donc pas joint à la release GitHub. La page de la release porte le lien, le SHA256 et le MD5, et de petits fichiers (`sha256.txt`, `sizes.txt`, `boot-stock.img`, `boot-magisk-v31.1.img` et les applis de gestion).

Le relevé lisible par machine du zip publié est [`docs/ZIP.txt`](ZIP.txt). `docs/DOWNLOAD.md` §0b répète les mêmes lignes et est réécrit par le build. Si une page et `ZIP.txt` diffèrent, `ZIP.txt` fait foi. Ce que contient le zip et ce qui a été contrôlé est sur la page de la release et dans `FLASH-INFO.txt`.

**Le téléphone part de l'état laissé par les essais : données formatées, TWRP d'ArtisanROM installé, rien d'autre.** Il n'y a pas de système Android de secours sur le téléphone, et Evolution X n'y est pas installé.

Avant de flasher :

- Prends `OriginOS7-S20.zip` au lien ci-dessus, ou utilise une copie que tu as déjà.
- Vérifie sa taille et son SHA256 contre `ZIP.txt` (ou §0b de `DOWNLOAD.md`). Si une valeur manque ou diffère, **arrête-toi**. Ne flashe rien et ne formate rien.

---

## 1. Ce qu'il te faut avant de commencer

| Élément | Rôle | Résultat s'il manque |
|---|---|---|
| `OriginOS7-S20.zip`, avec sa taille et son SHA256 (`ZIP.txt`) | la ROM à installer | rien à flasher |
| Une carte microSD ou une clé USB, **ou** un PC avec un câble USB | le zip doit survivre au `Format Data` | utilise le chemin 2A ou 2B selon ton matériel |
| TWRP d'ArtisanROM, déjà installé | l'écran depuis lequel tout se fait | — |
| Batterie au-dessus de 50 % | un flash prend 10 à 20 minutes | un arrêt en plein flash laisse une seule zone écrite |
| Un PC avec Odin et le firmware d'usine `G981BXXHYB1` (CSC `BOG`) | le retour au système d'usine (section 4.4) | aucun retour au firmware d'usine |
| L'appli Magisk `.apk` (facultatif) | remettre le root (section 5) | root perdu jusqu'à ce que tu retrouves l'appli |

L'empreinte se vérifie sans ordinateur : TWRP > `Advanced` > `Terminal`.

- Avec une carte : `sha256sum /external_sd/OriginOS7-S20.zip`
- Sans carte, dans le stockage interne : `sha256sum /sdcard/OriginOS7-S20.zip`

Le résultat doit être exactement la ligne `sha256` de `docs/ZIP.txt`. S'il diffère, ne flashe pas.

### Ce que le zip écrit, et ce qu'il laisse en place

**Effacé ou réécrit :**

- Tout le stockage interne : fichiers, photos, applis et réglages. `Format Data` l'efface.
- La partition `super` : le zip écrit `super.img` par-dessus, en une seule passe, table comprise. L'image contient **cinq** partitions logiques : `system`, `system_ext`, `product`, `vendor` et `odm`, toutes dans `group_basic`. Les tailles exactes sont dans `FLASH-INFO.txt` et `images.sha256` ; n'utilise pas une taille d'une ancienne notice. La partition `super` fait **9 437 184 000 octets**, et le maximum du groupe est **9,432,989,696 octets**.
- La partition `boot` : l'image du zip est écrite après `super` ; sa taille et son SHA256 sont dans `FLASH-INFO.txt` et `images.sha256`.
- La partition `dtbo` : l'image du zip est écrite après `boot` ; sa taille et son SHA256 sont dans `FLASH-INFO.txt` et `images.sha256`.
- Le root existant : `boot` est réécrite, donc le root disparaît (section 5).

L'installateur sauvegarde d'abord `boot` et `dtbo`, puis écrit `super`, puis `boot`, puis `dtbo`.

**Pas effacé :**

- TWRP. Le zip n'écrit jamais la recovery : TWRP reste disponible après le flash.
- Le bootloader, `vbmeta`, le modem et les informations de la carte SIM.
- Une carte microSD ou une clé USB, si tu en utilises une.
- Le reste de ce qui est sur le PC.

---

## 2. Les étapes dans TWRP

### 2A. Avec une carte microSD ou une clé USB

#### 2A.1 Copier le zip sur la carte

Copie `OriginOS7-S20.zip` sur la carte ou la clé USB. Ne laisse pas ton seul exemplaire dans le stockage interne.

**Tu dois voir** : le fichier sur la carte, avec la taille indiquée dans `ZIP.txt`.

**Si ce n'est pas ça** : recommence la copie. Un fichier tronqué est la première cause d'un flash incomplet.

#### 2A.2 Entrer dans TWRP

Éteins le téléphone. Maintiens `Volume Haut` + `Power` jusqu'à l'écran TWRP.

**Tu dois voir** : le menu TWRP avec `Install`, `Wipe`, `Backup`, `Restore`, `Mount`, `Advanced`, `Reboot`.

**Si ce n'est pas ça** :

- Écran noir : maintiens `Volume Bas` + `Power` 7 secondes pour éteindre, puis recommence.
- Écran Samsung qui boucle : maintiens `Volume Haut` + `Power` plus longtemps.
- Écran Odin bleu (`Downloading… Do not turn off target`) : maintiens `Volume Bas` + `Power` 7 secondes, puis refais `Volume Haut` + `Power`.

#### 2A.3 Sauvegarder `boot` et `dtbo`

`Backup` > coche `Boot` et `Dtbo`, rien d'autre > `Storage` > `Micro SD card` > glisse pour confirmer.

**Tu dois voir** : une ligne de progression, puis `Backup completed`. Les fichiers `boot.emmc.win` et `dtbo.emmc.win` sont dans `TWRP/BACKUPS/<numéro>/<date>/`.

**Si ce n'est pas ça** : continue. Le zip sauvegarde aussi `boot` et `dtbo` dans `/sdcard/OriginOS7-backup/`. Ne formate pas la carte avant la fin.

#### 2A.4 Formater les données

`Wipe` > `Format Data` > tape `yes` > valide.

**Tu dois voir** : plusieurs lignes de formatage, puis `Done.`, et le retour au menu.

**Si tu ne vois pas `Done`** : ne redémarre pas. Refais `Wipe` > `Format Data`. Un formatage à moitié fait bloque le démarrage pour une raison sans rapport avec la ROM.

Après cette étape, reste dans TWRP. Ne redémarre pas encore.

#### 2A.5 Installer le zip

`Install` > choisis `OriginOS7-S20.zip` sur la carte microSD ou la clé USB > glisse pour confirmer.

**Tu dois voir, dans cet ordre :**

1. Un logo écrit en caractères, puis des lignes de texte.
2. Le contrôle du modèle : `SM-G980F` ou `SM-G981B` accepté. Un autre modèle arrête tout avant d'écrire quoi que ce soit.
3. `backup of boot and dtbo to /sdcard/OriginOS7-backup`, puis `backup done`. C'est la sauvegarde de `boot` et `dtbo` faite par l'installateur. L'installateur écrit seulement dans `/sdcard/OriginOS7-backup` ; si `/sdcard` n'est pas monté, il utilise `/tmp/OriginOS7-backup`. Il ne copie pas sur la carte microSD.
4. `running check-super.sh`, puis `super size check: partition <réelle> bytes, image <zip> bytes`, puis `super size check: ok, <n> MiB stay free`.
5. `running install-logical.sh`, puis l'écriture et la relecture de `super.img` : `writing super.img to /dev/block/by-name/super`, `read back ok: super, <zip> bytes`. L'image contient les cinq partitions logiques du tableau de la section 1.
6. `writing boot.img (<octets> bytes)`, `writing dtbo.img (<octets> bytes)`, puis `read back ok: boot, <octets> bytes, sha256 …` et `read back ok: dtbo, <octets> bytes, sha256 …`.
7. `done: super, boot and dtbo are written and read back`. Le flash prend 10 à 20 minutes.

`FLASH-INFO.txt`, à l'intérieur du zip, donne aussi la taille de la partition et les empreintes de ton zip exact.

Pendant le flash : ne verrouille pas l'écran, ne débranche rien et n'appuie sur aucun bouton.

**Si un message d'erreur apparaît** : seul ce qui suit l'étape en échec manque. TWRP répond et les sauvegardes sont dans `/sdcard/OriginOS7-backup` (ou `/tmp/OriginOS7-backup`). L'installateur refuse avant toute écriture avec les codes `10`, `11`, `12` (partition `super` trop petite, absente ou illisible), `13`, `14`, `15` (FLASH-INFO ou table non conforme), `47`, `48`, `49` (les mêmes contrôles dans `install-logical.sh`), `35` (une partition logique est trop petite), `36` (écriture de `boot` ou `dtbo` échouée) et `39` (sauvegarde échouée). Le chapitre 11 de `docs/QUE-FAIRE-SI-CA-NE-DEMARRE-PAS.md` donne le geste pour le code affiché. Passe à la section 3, puis à la section 4.

#### 2A.6 Redémarrer

Quand l'écran affiche `Done` et rend la main au menu TWRP : `Reboot` > `System`.

**Tu dois voir** : l'écran devient noir. C'est normal (section 3).

**Si TWRP demande « No OS installed »** : le zip ne s'est pas installé en entier. Ne démarre pas. Refais 2A.4 puis 2A.5 après avoir vérifié l'empreinte. Si ça recommence, va en section 4.

### 2B. Sans carte microSD : PC et câble USB

Ce chemin donne le même résultat. Il faut un PC, un câble USB de données et le transfert USB de TWRP (`Mount` > `Enable MTP`) ou `adb`.

Important : `Format Data` efface le zip du stockage interne. Copie-le une première fois pour le vérifier, puis une seconde depuis le PC après le `Format Data`.

#### 2B.1 Entrer dans TWRP et brancher le PC

Entre dans TWRP comme en 2A.2. Branche le téléphone au PC avec le câble USB. Dans TWRP, utilise `Mount` > `Enable MTP` pour que le PC voie le stockage interne du téléphone.

**Tu dois voir** : le stockage interne du téléphone sur le PC.

**Si ce n'est pas ça** : essaie un autre câble ou port USB. Dans TWRP, vérifie que `Data` et `Internal Storage` sont montés.

#### 2B.2 Copier le zip dans le stockage interne

Copie `OriginOS7-S20.zip` depuis le PC à la racine du stockage interne : `/sdcard/OriginOS7-S20.zip` (affiché comme stockage interne du téléphone sur le PC). Avec `adb` :

```sh
adb push OriginOS7-S20.zip /sdcard/
```

**Tu dois voir** : `/sdcard/OriginOS7-S20.zip` avec la taille indiquée dans `ZIP.txt`.

#### 2B.3 Vérifier l'empreinte

TWRP > `Advanced` > `Terminal` :

```sh
sha256sum /sdcard/OriginOS7-S20.zip
```

**Tu dois voir** : le SHA256 de `docs/ZIP.txt`. S'il diffère, recopie le fichier.

#### 2B.4 Sauvegarder `boot` et `dtbo`, puis sortir la sauvegarde vers le PC

`Backup` > coche `Boot` et `Dtbo`, rien d'autre > `Storage` > `Internal Storage` > glisse pour confirmer. Une clé USB en OTG convient aussi : choisis `USB OTG`.

**Tu dois voir** : `Backup completed`, avec `boot.emmc.win` et `dtbo.emmc.win` dans `TWRP/BACKUPS/<numéro>/<date>/`.

Copie ce dossier de sauvegarde du téléphone vers le PC en USB avant l'étape suivante. Avec MTP, copie `TWRP/BACKUPS` du stockage interne vers un dossier du PC. Avec `adb` :

```sh
adb pull /sdcard/TWRP/BACKUPS
```

`Format Data` efface tout ce qui reste dans le stockage interne, y compris cette sauvegarde. Une sauvegarde restée sur le téléphone ne survit pas.

#### 2B.5 Formater les données

`Wipe` > `Format Data` > tape `yes` > valide.

**Tu dois voir** : plusieurs lignes de formatage, puis `Done.`, et le retour au menu.

Cette étape efface tout le stockage interne, y compris `/sdcard/OriginOS7-S20.zip` et toute sauvegarde qui y reste. TWRP, le bootloader et `vbmeta` ne sont pas effacés.

Après cette étape, reste dans TWRP. Ne choisis pas `System`.

#### 2B.6 Redémarrer en recovery, puis recopier le zip

`Reboot` > `Recovery`, et non `System`.

**Raison de ce redémarrage** : `Format Data` crée un nouveau système de fichiers pour les données. TWRP doit redémarrer pour monter ce nouveau `Data` et pour rétablir l'accès USB/MTP du PC. Sans ce redémarrage, le PC perd généralement l'accès au stockage interne et le zip ne peut pas être copié.

**Tu dois voir** : le menu TWRP à nouveau.

Ensuite :

1. Branche le câble USB et utilise `Mount` > `Enable MTP`.
2. Recopie `OriginOS7-S20.zip` du PC à la racine du stockage interne : `/sdcard/OriginOS7-S20.zip`. Avec `adb` : `adb push OriginOS7-S20.zip /sdcard/`.
3. Vérifie à nouveau l'empreinte : `Advanced` > `Terminal`, puis `sha256sum /sdcard/OriginOS7-S20.zip`. Elle doit correspondre à `docs/ZIP.txt`.
4. Débranche le câble USB une fois la copie terminée.

#### 2B.7 Installer le zip

`Install` > choisis `OriginOS7-S20.zip` dans `/sdcard/` > glisse pour confirmer.

**Tu dois voir** : les mêmes messages qu'en 2A.5, dans le même ordre. L'installateur sauvegarde d'abord `boot` et `dtbo`, puis écrit `super`, puis `boot`, puis `dtbo`.

La sauvegarde de l'installateur reste dans `/sdcard/OriginOS7-backup/` (`boot.img` et `dtbo.img`). Copie-la vers le PC avant de quitter TWRP pour en garder une copie hors du téléphone.

Redémarre ensuite comme en 2A.6 : `Reboot` > `System`.

---

## 3. Le premier démarrage

Les durées ci-dessous sont des plages normales pour un premier démarrage de cette taille. Elles ne garantissent rien pour ce téléphone.

| Ce que tu vois | Durée normale |
|---|---|
| Écran noir, rien du tout | 30 à 60 secondes |
| Logo, puis animation | 5 à 15 minutes |
| Le téléphone redémarre une fois tout seul | normal, une fois |
| Logo qui reste sans avancer | attends 15 minutes avant d'agir |

Ne force pas de redémarrage avant 15 minutes. N'appuie pas sur les boutons sans raison. Ne retire pas la carte SD et ne débranche rien pendant le démarrage.

Après 15 minutes sans changement, tu peux forcer un redémarrage une fois (`Volume Bas` + `Power` 7 secondes, puis démarrage normal). Si le logo revient et reste, va en section 4. TWRP est toujours disponible.

---

## 4. Sortir d'un blocage : le retour arrière

Fais les étapes dans cet ordre. Arrête-toi dès que le téléphone démarre normalement ou revient au système d'usine.

### 4.1 Revenir dans TWRP

Maintiens `Volume Bas` + `Power` 7 secondes pour éteindre. Puis maintiens `Volume Haut` + `Power`.

**Tu dois voir** : le menu TWRP.

**Si tu ne vois que l'écran Odin bleu** : `Volume Bas` + `Power` 7 secondes, puis `Volume Haut` + `Power` tout de suite après. Retente deux fois.

**Si l'écran reste noir après avoir maintenu `Volume Haut` + `Power` 20 secondes** : va en 4.4. Il faut un PC et Odin.

### 4.2 Restaurer `boot` et `dtbo` depuis la sauvegarde TWRP

`Restore` > choisis la sauvegarde du jour > coche `Boot` et `Dtbo` seulement > glisse pour restaurer.

**Tu dois voir** : `Restore completed`.

Ça remet les zones de démarrage précédentes. Ça ne remet pas le système : la partition `super` garde les fichiers écrits par la ROM. Restaurer `boot` et `dtbo` seul ne rend pas le système précédent.

Sans sauvegarde TWRP : TWRP peut restaurer la sauvegarde faite juste avant le flash (étape 2A.3 ou 2B.4). Le zip de la ROM a aussi écrit `boot.img` et `dtbo.img` dans `/sdcard/OriginOS7-backup/`. Utilise-les avec `Install` > `Install Image`, cible `Boot` pour l'autre et `Dtbo` pour l'autre. Ce sont les images de la ROM, pas les images précédentes.

**Ne te trompe pas de cible.** `boot.img` va sur `Boot`, `dtbo.img` va sur `Dtbo`. Une image mise sur la mauvaise zone abîme le démarrage.

### 4.3 Remettre la table de partitions : `OriginOS7-restore-super-x1s.zip`

Utilise ce fichier quand la partition `super` est illisible, vide ou aux mauvaises tailles, ou quand le zip de la ROM refuse de s'installer. Le dépôt fournit `OriginOS7-restore-super-x1s.zip`, 69 622 octets, à <https://gofile.io/d/kGb6kGYi>, SHA256 `7ea78178791d2817442d6e79d2ec9746275451086cb420b4e860a12f1ea4d03d`.

Il remet la table de `super` telle que le dépôt la définit : cinq partitions logiques aux tailles d'origine, sans aucun fichier dedans. Il ne démarre rien par lui-même. Ensuite, réinstalle le zip de la ROM ou utilise 4.4.

TWRP > `Install` > choisis `OriginOS7-restore-super-x1s.zip` > glisse pour confirmer.

**Tu dois voir** : le contrôle du modèle, puis la sauvegarde de `boot` et `dtbo`, puis l'écriture de `super` et une relecture.

**Après ce fichier, il n'y a plus de système du tout.** La table existe, les fichiers non. Le téléphone ne peut démarrer que sur TWRP. C'est voulu. Ne l'éteins pas en pensant qu'il est mort.

Ce fichier ne répare pas tout :

- Il ne remet **pas** la table des partitions du téléphone (GPT). Si TWRP ne liste plus `boot`, `dtbo` ou `super` dans `Mount`, utilise 4.4. Ne coche pas `Repartition` dans Odin sans le fichier PIT exact de ton modèle.
- Il n'écrit jamais la recovery, le bootloader, le modem ni `vbmeta`.

### 4.4 Retour complet : Odin avec le firmware d'usine `G981BXXHYB1` (CSC `BOG`)

Le zip de la ROM n'écrit jamais TWRP, donc TWRP reste disponible après l'installation. Restaurer la sauvegarde TWRP de `boot` et `dtbo` (4.2) annule les images de démarrage de la ROM. Seul Odin avec le firmware d'usine restaure le système d'usine, la table `super` et la recovery d'usine.

1. Sur un PC Windows, installe les pilotes USB Samsung et ouvre Odin.
2. Télécharge le firmware d'usine exact de ton modèle : **`G981BXXHYB1`**, CSC **`BOG`**. Vérifie que le modèle est `SM-G981B` (ou `SM-G980F` si c'est ton téléphone) avant de flasher.
3. Décompresse le firmware : tu obtiens `BL`, `AP`, `CP` et `CSC`.
4. Éteins le téléphone. Mode téléchargement : maintiens `Volume Bas` + `Power`, puis appuie sur `Volume Haut` quand l'avertissement apparaît.
5. Dans Odin, coche seulement `Auto Reboot` et `F. Reset Time`. Décoche `Nand Erase` et `Re-Partition`. Charge `BL`, `AP`, `CP` et `CSC` dans leurs cases. Utilise `CSC`, pas `HOME_CSC`, pour un retour propre.
6. Branche le téléphone. Odin doit afficher une case `ID:COM` bleue. Appuie sur `Start`, attends `PASS!` et ne débranche pas.

Le téléphone redémarre sur le firmware d'usine. Le premier démarrage prend plusieurs minutes. Le firmware d'usine remplace TWRP par la recovery d'usine. Pour réinstaller cette ROM, remets TWRP avec le pack ArtisanROM avant.

---

## 5. Root (facultatif, après le démarrage de la ROM)

Le zip ne contient aucun root. Ne mélange pas deux méthodes de root.

La page de la release joint `boot-magisk-v31.1.img` (45 051 904 octets) et `Magisk-v31.1.apk`. Pour installer Magisk : après un premier démarrage de la ROM, redémarre en TWRP > `Install` > `Install Image` > `boot-magisk-v31.1.img` > cible `Boot`, puis installe `Magisk-v31.1.apk`. Tu peux aussi laisser l'appli Magisk patcher le `boot.img` contenu dans le zip de la ROM et flasher le fichier patché sur `Boot`.

Les images de root correspondent au build exact de la ROM. Ne réutilise pas un fichier fait pour une autre version. Garde une copie du zip de la ROM sur le téléphone ou le PC : son `boot.img` est le retour arrière. `boot-stock.img` sur la page de la release est une autre copie de l'image d'origine.

KernelSU-Next et ReSukiSU demandent un noyau compilé avec leur pilote (`ROOT_DRIVER=ksunext` ou `ROOT_DRIVER=resukisu`). Les images `boot` publiées sont le build sans root et le build Magisk. Voir [ROOT.md](ROOT.md).

---

## 6. Ce qu'est la ROM

- C'est un port : le système vivo X500 sur la couche matérielle Samsung `x1s` d'ArtisanROM, pas une version Samsung d'origine.
- Le zip écrit `super.img` (cinq partitions logiques dans `group_basic`), `boot.img` et `dtbo.img`. Les tailles exactes et les SHA256 sont dans `FLASH-INFO.txt` et `images.sha256`. Il n'écrit ni `vbmeta`, ni le bootloader, ni la recovery, ni le modem, ni EFS.
- L'installateur contrôle le modèle, contrôle la taille de `super` avant la première écriture, puis relit le SHA256 de `super`, `boot` et `dtbo` après écriture.
- Le Play Store est placé dans `product` au build. Il ne peut pas être ajouté proprement après le premier démarrage.
- L'appareil photo est **Open Camera 1.57** dans `system/priv-app/OpenCamera`.
- Il n'y a pas de mise à jour sur place. Une nouvelle version demande un nouveau flash.

Le démarrage du système et le fonctionnement des fonctions dépendent du téléphone. Cette notice ne garantit ni l'un ni l'autre.

Garde le firmware d'usine `G981BXXHYB1`/`BOG`, Odin et le zip de la ROM à portée de main. La section 4 donne le retour arrière.

---

## 7. Si tu as un ordinateur : une commande de diagnostic

Le dépôt contient un outil qui lit le téléphone et écrit **un seul fichier** qui explique ce qui s'est passé. Il ne flashe rien, ne formate rien et ne redémarre rien.

1. Télécharge le dépôt depuis GitHub (bouton vert `Code` > `Download ZIP`) et décompresse-le.
2. Branche le téléphone en USB, avec le débogage USB activé.
3. Ouvre un terminal dans le dossier décompressé et lance :

```sh
cd originos7-s20 && sh tools/diag/diag.sh --wait 900
```

Sous Windows, utilise Git Bash ou WSL avec `adb` installé.

**Résultat** : `runs/diag-<date>.txt`, avec la conclusion en tête : ce qui a marché, ce qui a échoué, la première cause probable et la prochaine action. Le fichier remplace ton numéro de série, ton IMEI et ton adresse par `[MASQUE]`, donc tu peux le partager. `--wait 900` attend le téléphone jusqu'à 15 minutes.

Si le rapport n'existe pas quand la commande se termine, le téléphone n'a jamais répondu. Lis le message affiché à l'écran.
