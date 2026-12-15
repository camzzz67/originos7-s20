# Installer OriginOS 7 sur ton S20 — la notice

Cette notice est faite pour ton téléphone, dans TWRP. Elle donne deux chemins :
avec une carte microSD ou une clé USB, et sans carte microSD avec un PC relié en
USB. À chaque étape, elle dit ce que tu dois voir et quoi faire si tu ne le vois
pas.

Autres langues : [English](INSTALL.md) · [Español](INSTALL-ES.md).

- Chiffres du build : voir [DOWNLOAD.md](DOWNLOAD.md), écrits par le build.
- Chiffres du zip publié : [`docs/ZIP.txt`](ZIP.txt) (`size`, `sha256`, `url`,
  `date`).

Quelques mots employés partout :

- **une partition** : une zone du stockage du téléphone. Chaque zone a un rôle.
- **`super`** : la grande zone qui contient le système. Elle est découpée en
  sous-zones (`system`, `system_ext`, `product`, `vendor`, `odm`,
  `vendor_dlkm`). Le zip la remplace en entier.

---

## 0. À lire avant tout : le fichier et l'état du téléphone

Le zip de la ROM s'appelle `OriginOS7-S20.zip`. La release **v4** a été publiée
le 15 décembre 2026 :

- Page de la release :
  <https://github.com/camzzz67/originos7-s20/releases/tag/v4>
- Lien direct (gofile) : <https://gofile.io/d/Al1asg9Z>
- Taille : **7 459 472 349 octets** (6.95 GiB)
- SHA256 : `08ff3bd76917cf9ba0632281da4271fbec96dd0b0ce625bb9a0242cec35283cc`
- MD5 : `d57533ccc507f7793d268d3b59255720`

Le zip dépasse 2 Gio : il n'est donc pas joint à la release GitHub. La page de
la release porte le lien, le SHA256 et le MD5, et huit petits fichiers :
`sha256.txt`, `sizes.txt`, `boot-stock.img`, `boot-magisk-v31.1.img`
(45 051 904 octets) et quatre applis de gestion (`Magisk-v31.1.apk`,
`KernelSU_Next_v3.4.2_33355-release.apk`,
`ReSukiSU_v4.2.0-rc3_35171-arm64-v8a-release.apk`,
`APatch_11307_6ccd02f_HEAD-release-signed.apk`).

Le relevé lisible par machine du zip publié est [`docs/ZIP.txt`](ZIP.txt).
`docs/DOWNLOAD.md` §0b répète les mêmes lignes et est réécrit par le build ; si
une page et `ZIP.txt` diffèrent, `ZIP.txt` fait foi. Ce que contient le zip et
ce qui a été contrôlé est dans [`RELEASE-V4.md`](RELEASE-V4.md).

**Le téléphone part de l'état laissé par les essais : données formatées, TWRP
d'ArtisanROM installé, rien d'autre.** Il n'y a pas de système Android de
secours sur le téléphone, et Evolution X n'y est pas installé.

Avant de flasher :

- Prends `OriginOS7-S20.zip` au lien ci-dessus, ou utilise une copie que tu as
  déjà.
- Vérifie sa taille et son SHA256 contre `ZIP.txt` (ou §0b de `DOWNLOAD.md`).
  Si les valeurs manquent ou diffèrent, **arrête-toi**. Ne flashe rien, ne
  formate rien.

---

## 1. Ce qu'il te faut avant de commencer

| Élément | Pourquoi | Ce que ça donne si ça manque |
|---|---|---|
| `OriginOS7-S20.zip`, avec sa taille et son SHA256 (`ZIP.txt`) | la ROM à installer | rien à flasher |
| Une carte microSD ou une clé USB, **ou** un PC avec un câble USB | le zip doit survivre au `Format Data` | utilise le chemin 2A ou 2B selon ton matériel |
| TWRP d'ArtisanROM, déjà installé | l'écran depuis lequel tout se fait | — |
| Batterie au-dessus de 50 % | un flash prend 10 à 20 minutes | un arrêt en plein flash laisse une seule zone écrite |
| Un PC avec Odin et le firmware d'usine `G981BXXHYB1` (CSC `BOG`) | le retour au système d'usine (section 4.4) | tu ne peux pas revenir au firmware d'usine sans ça |
| L'appli Magisk `.apk` (facultatif) | remettre le root (section 5) | root perdu jusqu'à ce que tu retrouves l'appli |

L'empreinte se vérifie sans ordinateur : TWRP > `Advanced` > `Terminal`.

- Avec une carte : `sha256sum /external_sd/OriginOS7-S20.zip`
- Sans carte, dans le stockage interne : `sha256sum /sdcard/OriginOS7-S20.zip`

Le résultat doit être exactement la ligne `sha256` de `docs/ZIP.txt`. S'il
diffère, ne flashe pas.

### Ce que le zip écrit, et ce qu'il laisse en place

**Effacé ou réécrit :**

- Tout le stockage interne : fichiers, photos, applis et réglages. `Format Data`
  l'efface.
- La partition `super` : le zip écrit `super.img` par-dessus, en une seule
  passe, table comprise. L'image fait **9 382 658 048 octets** et contient
  **six** partitions logiques : `system` (6 886 363 136 octets), `system_ext`
  (351 412 224), `product` (588 525 568), `vendor` (1 072 431 104), `odm`
  (540 672) et `vendor_dlkm` (4 096). La partition `super` fait
  **9 437 184 000 octets** : **52 MiB** (54 525 952 octets) restent libres à la
  fin.
- La partition `boot` : l'image du zip fait **44 994 560 octets**, SHA256
  `a2b42d10a308cd720b14b54949575ddb5e9dd786a05e38f81a873e28bf1e24ff`.
- La partition `dtbo` : l'image du zip fait **8 388 608 octets**, SHA256
  `fe86294dc505eacafa5d5a8d372f7c68853c965ab91a48896e7da2b4f3ac4699`.
- Le root existant : `boot` est réécrite, donc le root disparaît (section 5).

L'ordre d'écriture est : `super`, puis `boot`, puis `dtbo`.

**Pas effacé :**

- TWRP. Le zip n'écrit jamais la recovery : TWRP reste disponible après le
  flash.
- Le bootloader, `vbmeta`, le modem et les informations de la carte SIM.
- Une carte microSD ou une clé USB, si tu en utilises une.
- Le reste de ce qui est sur le PC.

---

## 2. Les étapes dans TWRP

### 2A. Avec une carte microSD ou une clé USB

#### 2A.1 Copier le zip sur la carte

Copie `OriginOS7-S20.zip` sur la carte (ou la clé USB). Ne laisse pas ton seul
exemplaire dans le stockage interne.

**Tu dois voir** : le fichier sur la carte, avec la taille indiquée dans
`ZIP.txt`.

**Si ce n'est pas ça** : recommence la copie. Un fichier coupé en plein milieu
est la première cause d'un flash à moitié fait.

#### 2A.2 Entrer dans TWRP

Éteins le téléphone. Maintiens `Volume Haut` + `Power` jusqu'à l'écran TWRP.

**Tu dois voir** : le menu TWRP avec `Install`, `Wipe`, `Backup`, `Restore`,
`Mount`, `Advanced`, `Reboot`.

**Si ce n'est pas ça** :

- Écran noir : maintiens `Volume Bas` + `Power` 7 secondes pour éteindre, puis
  recommence.
- Écran Samsung qui boucle : maintiens `Volume Haut` + `Power` plus longtemps.
- Écran Odin bleu (`Downloading… Do not turn off target`) : maintiens
  `Volume Bas` + `Power` 7 secondes, puis refais `Volume Haut` + `Power`.

#### 2A.3 Sauvegarder `boot` et `dtbo`

`Backup` > coche `Boot` et `Dtbo`, rien d'autre > `Storage` > `Micro SD card` >
glisse pour confirmer.

**Tu dois voir** : une ligne de progression, puis `Backup completed`. Les
fichiers `boot.emmc.win` et `dtbo.emmc.win` sont dans
`TWRP/BACKUPS/<numéro>/<date>/`.

**Si ce n'est pas ça** : continue. Le zip sauvegarde aussi `boot` et `dtbo`
dans `/sdcard/OriginOS7-backup/`. Ne formate pas la carte avant la fin.

#### 2A.4 Formater les données

`Wipe` > `Format Data` > tape `yes` > valide.

**Tu dois voir** : plusieurs lignes de formatage, puis `Done.`, et le retour au
menu.

**Si tu ne vois pas `Done`** : ne redémarre pas. Refais `Wipe` > `Format Data`.
Un formatage à moitié fait bloque le démarrage pour une raison sans rapport avec
la ROM.

Après cette étape, reste dans TWRP. Ne redémarre pas encore.

#### 2A.5 Installer le zip

`Install` > choisis `OriginOS7-S20.zip` sur la carte microSD ou la clé USB >
glisse pour confirmer.

**Tu dois voir, dans cet ordre :**

1. Un logo écrit en caractères, puis des lignes de texte.
2. Le contrôle du modèle : `SM-G980F` ou `SM-G981B` accepté. Un autre modèle
   arrête tout avant d'écrire quoi que ce soit.
3. `backup of boot and dtbo to /sdcard/OriginOS7-backup`, puis `backup done`.
   C'est la sauvegarde de `boot` et `dtbo` faite par l'installateur. Une copie
   va aussi sur la carte microSD quand il y en a une.
4. `running check-super.sh`, puis le contrôle de taille de `super` :
   `super size check: partition 9437184000 bytes, image 9382658048 bytes`, puis
   `super size check: ok, 52 MiB stay free`.
5. `running install-logical.sh`, puis l'écriture et la relecture de `super.img` :
   `writing super.img to /dev/block/by-name/super`, `read back ok: super,
   9382658048 bytes`. L'image contient les six partitions logiques du tableau de
   la section 1.
6. `writing boot.img (44994560 bytes)`, `writing dtbo.img (8388608 bytes)`, puis
   `read back ok: boot, 44994560 bytes, sha256 …` et `read back ok: dtbo,
   8388608 bytes, sha256 …`.
7. `done: super, boot and dtbo are written and read back`. Compte 10 à 20
   minutes.

La taille de la partition et les empreintes de ton zip exact sont aussi écrites
dans `FLASH-INFO.txt`, à l'intérieur du zip.

Pendant le flash : ne verrouille pas l'écran, ne débranche rien, n'appuie sur
aucun bouton.

**Si un message d'erreur apparaît** : seul ce qui vient après l'étape en échec
manque. TWRP répond et les sauvegardes sont sur la carte. Le code affiché et le
geste à faire sont dans `docs/QUE-FAIRE-SI-CA-NE-DEMARRE-PAS.md`, chapitre 11.
Passe à la section 3, puis à la section 4.

#### 2A.6 Redémarrer

Quand l'écran affiche `Done` et rend la main au menu TWRP : `Reboot` > `System`.

**Tu dois voir** : l'écran devient noir. C'est normal (section 3).

**Si TWRP demande « No OS installed »** : le zip ne s'est pas installé en
entier. Ne démarre pas, refais 2A.4 puis 2A.5 après avoir vérifié l'empreinte.
Si ça recommence, va en section 4.

### 2B. Sans carte microSD : PC et câble USB

Ce chemin donne le même résultat. Il faut un PC, un câble USB de données, et le
transfert USB de TWRP (`Mount` > `Enable MTP`) ou `adb`.

Important : `Format Data` efface le zip du stockage interne. Tu le copies une
première fois pour le vérifier, puis une seconde depuis le PC après le
`Format Data`.

#### 2B.1 Entrer dans TWRP et brancher le PC

Entre dans TWRP comme en 2A.2. Branche le téléphone au PC avec le câble USB.
Dans TWRP, utilise `Mount` > `Enable MTP` pour que le PC voie le stockage
interne du téléphone.

**Tu dois voir** : le stockage interne du téléphone sur le PC.

**Si ce n'est pas ça** : essaie un autre câble ou un autre port USB ; dans TWRP,
vérifie que `Data` et `Internal Storage` sont montés.

#### 2B.2 Copier le zip dans le stockage interne

Copie `OriginOS7-S20.zip` depuis le PC à la racine du stockage interne :
`/sdcard/OriginOS7-S20.zip` (affiché comme stockage interne du téléphone sur le
PC). Avec `adb`, la commande est :

```sh
adb push OriginOS7-S20.zip /sdcard/
```

**Tu dois voir** : `/sdcard/OriginOS7-S20.zip` avec la taille indiquée dans
`ZIP.txt`.

#### 2B.3 Vérifier l'empreinte

TWRP > `Advanced` > `Terminal` :

```sh
sha256sum /sdcard/OriginOS7-S20.zip
```

**Tu dois voir** : le SHA256 de `docs/ZIP.txt`
(`08ff3bd76917cf9ba0632281da4271fbec96dd0b0ce625bb9a0242cec35283cc` pour la v4).
S'il diffère, recopie le fichier.

#### 2B.4 Sauvegarder `boot` et `dtbo`, puis sortir la sauvegarde vers le PC

`Backup` > coche `Boot` et `Dtbo`, rien d'autre > `Storage` > `Internal Storage`
> glisse pour confirmer. (Une clé USB en OTG convient aussi : choisis `USB
OTG`.)

**Tu dois voir** : `Backup completed`, avec `boot.emmc.win` et `dtbo.emmc.win`
dans `TWRP/BACKUPS/<numéro>/<date>/`.

Copie maintenant ce dossier de sauvegarde du téléphone vers le PC en USB avant
l'étape suivante. Avec MTP : copie `TWRP/BACKUPS` du stockage interne vers un
dossier du PC. Avec `adb` :

```sh
adb pull /sdcard/TWRP/BACKUPS
```

`Format Data` efface tout ce qui reste dans le stockage interne, y compris cette
sauvegarde. Une sauvegarde restée sur le téléphone ne survivra pas.

#### 2B.5 Formater les données

`Wipe` > `Format Data` > tape `yes` > valide.

**Tu dois voir** : plusieurs lignes de formatage, puis `Done.`, et le retour au
menu.

Cette étape efface tout le stockage interne, y compris `/sdcard/OriginOS7-S20.zip`
et toute sauvegarde qui y resterait. TWRP lui-même, le bootloader et `vbmeta` ne
sont pas effacés.

Après cette étape, reste dans TWRP. Ne choisis pas `System`.

#### 2B.6 Redémarrer en recovery, puis recopier le zip

`Reboot` > `Recovery` (et non `System`).

**Pourquoi ce redémarrage est nécessaire** : `Format Data` crée un nouveau
système de fichiers pour les données. TWRP doit redémarrer pour monter ce
nouveau `Data` et pour redonner au PC l'accès USB/MTP au stockage interne. Sans
ce redémarrage, le PC ne voit généralement plus le stockage interne, et le zip ne
peut pas être copié.

**Tu dois voir** : le menu TWRP à nouveau.

Ensuite :

1. Branche le câble USB et utilise `Mount` > `Enable MTP`.
2. Recopie `OriginOS7-S20.zip` du PC à la racine du stockage interne :
   `/sdcard/OriginOS7-S20.zip`. Avec `adb` : `adb push OriginOS7-S20.zip
   /sdcard/`.
3. Vérifie à nouveau l'empreinte : `Advanced` > `Terminal`, puis `sha256sum
   /sdcard/OriginOS7-S20.zip`. Elle doit correspondre à `docs/ZIP.txt`.
4. Débranche le câble USB une fois la copie terminée.

#### 2B.7 Installer le zip

`Install` > choisis `OriginOS7-S20.zip` (dans `/sdcard/`) > glisse pour
confirmer.

**Tu dois voir** : les mêmes messages qu'en 2A.5, dans le même ordre :

1. Le logo en caractères et les lignes de texte.
2. Modèle `SM-G980F` ou `SM-G981B` accepté ; un autre modèle arrête tout avant
   d'écrire.
3. `backup of boot and dtbo to /sdcard/OriginOS7-backup`, `backup done`.
4. `running check-super.sh`, puis `super size check: partition 9437184000
   bytes, image 9382658048 bytes`, `super size check: ok, 52 MiB stay free`.
5. `running install-logical.sh`, puis `writing super.img to
   /dev/block/by-name/super`, `read back ok: super, 9382658048 bytes`.
6. `writing boot.img (44994560 bytes)`, `writing dtbo.img (8388608 bytes)`,
   `read back ok: boot, 44994560 bytes, sha256 …`, `read back ok: dtbo,
   8388608 bytes, sha256 …`.
7. `done: super, boot and dtbo are written and read back`. Compte 10 à 20
   minutes.

L'ordre d'écriture est : `super`, puis `boot`, puis `dtbo`.

La sauvegarde de l'installateur reste dans `/sdcard/OriginOS7-backup/`
(`boot.img` et `dtbo.img`). Copie-la vers le PC avant de quitter TWRP si tu en
veux une copie hors du téléphone.

Redémarre ensuite comme en 2A.6 : `Reboot` > `System`.

---

## 3. Le premier démarrage

Les durées ci-dessous sont des ordres de grandeur pour un premier démarrage de
cette taille, pas une garantie pour ce téléphone.

| Ce que tu vois | Combien de temps c'est normal |
|---|---|
| Écran noir, rien du tout | 30 à 60 secondes |
| Logo, puis animation | 5 à 15 minutes |
| Le téléphone redémarre une fois tout seul | normal, une fois |
| Logo qui reste sans avancer | attends 15 minutes avant de t'inquiéter |

Ne force pas de redémarrage avant 15 minutes. N'appuie pas sur les boutons sans
raison. Ne retire pas la carte SD et ne débranche rien pendant le démarrage.

Après 15 minutes sans changement, tu peux forcer un redémarrage une fois
(`Volume Bas` + `Power` 7 secondes, puis démarrage normal). Si le logo revient
et reste, va en section 4. TWRP est toujours là.

---

## 4. Sortir d'un blocage : le retour arrière

Fais les étapes dans cet ordre. Arrête-toi dès que le téléphone démarre
normalement ou qu'il est revenu au système d'usine.

### 4.1 Revenir dans TWRP

Maintiens `Volume Bas` + `Power` 7 secondes pour éteindre. Puis `Volume Haut` +
`Power`.

**Tu dois voir** : le menu TWRP.

**Si tu ne vois que l'écran Odin bleu** : `Volume Bas` + `Power` 7 secondes,
puis `Volume Haut` + `Power` tout de suite après. Retente deux fois.

**Si l'écran reste noir même avec `Volume Haut` + `Power` maintenus 20
secondes** : va en 4.4. Il faut un PC et Odin.

### 4.2 Restaurer `boot` et `dtbo` depuis la sauvegarde TWRP

`Restore` > choisis la sauvegarde du jour > coche `Boot` et `Dtbo` seulement >
glisse pour restaurer.

**Tu dois voir** : `Restore completed`.

Ça remet les zones de démarrage d'avant. Ça ne remet pas le système : la
partition `super` garde les fichiers écrits par la ROM. Restaurer `boot` et
`dtbo` seul n'est pas un retour complet à un système précédent.

Si tu n'as pas de sauvegarde TWRP : TWRP peut restaurer la sauvegarde faite
juste avant le flash (étape 2A.3 ou 2B.4). Le zip de la ROM a aussi écrit
`boot.img` et `dtbo.img` dans `/sdcard/OriginOS7-backup/`. Utilise-les avec
`Install` > `Install Image`, cible `Boot` pour l'un, `Dtbo` pour l'autre.
Attention : ce sont les images de la ROM, pas celles d'avant.

**Ne te trompe pas de cible.** `boot.img` va sur `Boot`, `dtbo.img` va sur
`Dtbo`. Une image mise sur la mauvaise zone abîme le démarrage.

### 4.3 Remettre la table de partitions : `OriginOS7-restore-super-x1s.zip`

C'est le cas où la partition `super` est illisible, vide ou aux mauvaises
tailles, et où le zip de la ROM refuse de s'installer. Le dépôt fournit
`OriginOS7-restore-super-x1s.zip`, 69 622 octets :
<https://gofile.io/d/kGb6kGYi> — SHA256
`7ea78178791d2817442d6e79d2ec9746275451086cb420b4e860a12f1ea4d03d`.

Il remet la table de `super` telle que le dépôt la définit : cinq partitions
logiques aux tailles d'origine, sans aucun fichier dedans. Il ne démarre rien par
lui-même. Ensuite, réinstalle le zip de la ROM, ou utilise 4.4.

TWRP > `Install` > choisis `OriginOS7-restore-super-x1s.zip` > glisse pour
confirmer.

**Tu dois voir** : le contrôle du modèle, puis la sauvegarde de `boot` et
`dtbo`, puis l'écriture de `super` et une relecture.

**Après ce fichier, il n'y a plus de système du tout.** La table est là, les
fichiers non : le téléphone ne peut plus démarrer que sur TWRP. C'est voulu. Ne
l'éteins pas en pensant qu'il est mort.

Ce fichier ne répare pas tout :

- Il ne remet **pas** la table des partitions du téléphone (GPT). Si TWRP ne
  liste plus `boot`, `dtbo` ou `super` dans `Mount`, utilise 4.4. Ne coche pas
  `Repartition` dans Odin sans le fichier PIT exact de ton modèle.
- Il n'écrit jamais la recovery, le bootloader, le modem ni `vbmeta`.

### 4.4 Retour complet : Odin avec le firmware d'usine `G981BXXHYB1` (CSC `BOG`)

Le zip de la ROM n'écrit jamais TWRP : TWRP reste disponible après l'installation
de la ROM. Restaurer la sauvegarde TWRP de `boot` et `dtbo` (4.2) annule les
images de démarrage de la ROM, mais seul Odin avec le firmware d'usine restaure
le système d'usine, la table `super` et la recovery d'usine.

1. Sur un PC Windows, installe les pilotes USB Samsung et ouvre Odin.
2. Télécharge le firmware d'usine exact de ton modèle : **`G981BXXHYB1`**, CSC
   **`BOG`**. Vérifie que le modèle est `SM-G981B` (ou `SM-G980F` si c'est ton
   téléphone) avant de flasher.
3. Décompresse le firmware : tu obtiens `BL`, `AP`, `CP` et `CSC`.
4. Éteins le téléphone. Mode téléchargement : `Volume Bas` + `Power`, puis
   `Volume Haut` quand l'avertissement apparaît.
5. Dans Odin, coche seulement `Auto Reboot` et `F. Reset Time`. Décoche `Nand
   Erase` et `Re-Partition`. Charge `BL`, `AP`, `CP` et `CSC` dans leurs cases.
   Utilise `CSC`, pas `HOME_CSC`, pour un retour propre.
6. Branche le téléphone ; Odin doit afficher une case `ID:COM` bleue. Appuie sur
   `Start`, attends `PASS!`, et ne débranche pas.

Le téléphone redémarre sur le firmware d'usine. Le premier démarrage prend
plusieurs minutes. Flasher le firmware d'usine remplace TWRP par la recovery
d'usine ; pour réinstaller cette ROM ensuite, il faut d'abord remettre TWRP avec
le pack ArtisanROM.

---

## 5. Root (facultatif, après le démarrage de la ROM)

Le zip ne contient aucun root. Ne mélange pas deux méthodes de root.

La release v4 joint `boot-magisk-v31.1.img` (45 051 904 octets, SHA256
`6bd7d705b85e629329bbc0f72f793ca2eaa9f54253b3110b5fe0fe2bf588b4b4`) et
`Magisk-v31.1.apk`. Pour installer Magisk : après un premier démarrage de la
ROM, redémarre en TWRP > `Install` > `Install Image` > `boot-magisk-v31.1.img` >
cible `Boot`, puis installe `Magisk-v31.1.apk`. Tu peux aussi laisser l'appli
Magisk patcher le `boot.img` contenu dans le zip de la ROM et flasher le fichier
patché sur `Boot`.

Les images de root sont liées au build exact de la ROM. Ne réutilise jamais un
fichier fait pour une autre version. Garde une copie du zip de la ROM : son
`boot.img` est le retour arrière. `boot-stock.img` sur la page de la release est
une autre copie de l'image d'origine.

KernelSU-Next et ReSukiSU demandent un noyau compilé avec leur pilote
(`ROOT_DRIVER=ksunext` ou `ROOT_DRIVER=resukisu`) ; les images `boot` publiées
en v4 sont le build sans root et le build Magisk. Voir [ROOT.md](ROOT.md).

---

## 6. Ce qu'est la ROM

- C'est un port : le système vivo X500 sur la couche matérielle Samsung `x1s`
  d'ArtisanROM, pas une version Samsung d'origine.
- Le zip écrit `super.img` (9 382 658 048 octets, six partitions logiques),
  `boot.img` (44 994 560 octets) et `dtbo.img` (8 388 608 octets). Il n'écrit ni
  `vbmeta`, ni le bootloader, ni la recovery, ni le modem, ni EFS.
- L'installateur contrôle le modèle, la taille de `super` avant la première
  écriture, puis relit le SHA256 de `super`, `boot` et `dtbo` après écriture.
- Le Play Store est placé dans `product` au build ; il ne peut pas être ajouté
  proprement après le premier démarrage.
- L'appareil photo est **Open Camera 1.57** dans `system/priv-app/OpenCamera`.
- Il n'y a pas de mise à jour sur place. Une nouvelle version veut dire reflasher.

Le démarrage du système et le fonctionnement des fonctions dépendent du
téléphone ; cette notice ne les garantit pas.

Garde le firmware d'usine `G981BXXHYB1`/`BOG`, Odin et le zip de la ROM à portée
de main. Le retour arrière est la section 4.

---

## 7. Si tu as un ordinateur : une commande de diagnostic

Le dépôt contient un outil qui lit le téléphone et écrit **un seul fichier** qui
explique ce qui s'est passé. Il ne flashe rien, ne formate rien, ne redémarre
rien.

1. Télécharge le dépôt depuis GitHub (bouton vert `Code` > `Download ZIP`) et
   décompresse-le.
2. Branche le téléphone en USB, avec le débogage USB activé.
3. Ouvre un terminal dans le dossier décompressé et lance :

```sh
cd originos7-s20 && sh tools/diag/diag.sh --wait 900
```

Sous Windows, utilise Git Bash ou WSL, avec `adb` installé.

**Ce que tu obtiens** : `runs/diag-<date>.txt`, avec la conclusion en tête : ce
qui a marché, ce qui a échoué, la première cause probable et la prochaine
action. Le fichier remplace ton numéro de série, ton IMEI et ton adresse par
`[MASQUE]`, donc tu peux le partager. `--wait 900` attend le téléphone jusqu'à
15 minutes.

Si le rapport n'existe pas alors que la commande est terminée, le téléphone n'a
jamais répondu : lis le message affiché à l'écran.
