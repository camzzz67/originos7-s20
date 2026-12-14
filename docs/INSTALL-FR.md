# Installer OriginOS 7 sur ton S20 — la notice

Ce guide est pour toi, sur ton téléphone, dans TWRP. Il ne demande pas
d'ordinateur. Il te dit à chaque étape ce que tu dois voir, et quoi faire si tu
ne le vois pas.

Autres langues : [English](INSTALL.md) · [Español](INSTALL-ES.md).

Deux mots de vocabulaire, utilisés partout ensuite :

- **une partition** : une zone du stockage du téléphone. Chaque zone a un rôle.
- **`super`** : la grande zone qui contient le système. Elle est découpée en
  sous-zones (`system`, `product`, `vendor`…). C'est elle qui a été cassée la
  dernière fois. Toute la section 4 explique comment la remettre.

---

## 0. À lire avant tout : le fichier de la ROM n'est pas disponible aujourd'hui

Le zip de la ROM s'appelle `OriginOS7-S20.zip`. Il n'est **pas** publié sur la
page Releases du dépôt. Vérifié le 13 décembre 2026 : les releases présentes
sont `base-v1.0.0` (`OriginOS7-base-x1s.zip`), `restore-v1.0.0`
(`OriginOS7-restore-super-x1s.zip`), `ci-report`, `content-report` et
`framework-patch-v1` ; aucune ne porte le zip de ROM. Aucune release `rom-v1`
n'existe encore.

Donc :

- Si tu as déjà `OriginOS7-S20.zip` quelque part, et que son empreinte est
  celle de [`DOWNLOAD.md`](DOWNLOAD.md), tu peux continuer.
- Sinon, **arrête-toi ici**. Ne flashe rien, ne formate rien. Ton téléphone
  reste comme il est, sous Evolution X.

---

## 1. Ce qu'il te faut avant de commencer

| Élément | Pourquoi | Ce que ça donne si ça manque |
|---|---|---|
| `OriginOS7-S20.zip`, avec la taille du dernier build (`Taille totale` de [`DOWNLOAD.md`](DOWNLOAD.md)) | la ROM à installer | rien à flasher |
| Son empreinte : la ligne `SHA256` de [`DOWNLOAD.md`](DOWNLOAD.md) | prouve que le fichier est complet | un zip abîmé s'installe à moitié et laisse le téléphone sans système |
| Une carte microSD ou une clé USB | le zip doit vivre là, pas dans le téléphone | le formatage de l'étape 2.4 efface le zip |
| TWRP d'ArtisanROM, déjà installé | c'est l'écran depuis lequel tout se fait | — |
| Batterie au-dessus de 50 % | un flash prend 10 à 20 minutes | un arrêt en plein flash laisse une seule zone écrite |
| Le zip d'Evolution X sur la carte | pour revenir en arrière (section 4) | tu ne peux pas revenir sans ordinateur |
| L'appli Magisk (le fichier `.apk`) sur la carte | pour remettre le root (section 5) | root perdu jusqu'à ce que tu retrouves l'appli |

L'empreinte se vérifie sans ordinateur : TWRP > `Advanced` > `Terminal`, puis
`sha256sum /external_sd/OriginOS7-S20.zip`. Elle doit être exactement la ligne
`SHA256` de `DOWNLOAD.md`. Si elle diffère, ne flashe pas.

### Ce qui sera effacé, et ce qui ne le sera pas

**Effacé :**

- Tout le stockage interne : tes fichiers, tes photos, tes applis, les réglages.
  Tu n'as rien à garder, donc ce n'est pas une perte.
- La zone `boot` (celle qui démarre le téléphone) et la zone `dtbo` (celle qui
  règle l'écran et le tactile). `boot` reçoit le noyau compilé par ce dépôt
  (`kernel/`, empreinte épinglée), `dtbo` celle d'ArtisanROM.
- L'ancienne `super` tout entière : le zip écrit une nouvelle image de
  9 382 658 048 octets par-dessus, table des sous-zones comprise. Les cinq
  sous-zones repartent de zéro : `system`, `system_ext` et `product` reçoivent le
  système vivo, `vendor` et `odm` la couche Samsung.
- Le root existant : la zone `boot` est réécrite, donc Magisk et KernelSU
  sautent (section 5).

**Pas effacé :**

- TWRP. Le zip n'écrit jamais la recovery, donc tu gardes toujours de quoi
  revenir.
- Le bootloader (la première étape du démarrage) et la zone `vbmeta` (celle qui
  vérifie les signatures). C'est pour ça qu'un échec laisse un téléphone qui
  boucle mais qui répond, pas un téléphone mort.
- La carte microSD.
- Le modem et les informations de la carte SIM.

---

## 2. Les étapes dans TWRP, une par une

À chaque étape : ce que tu fais, ce que tu dois voir, et quoi faire sinon.

### 2.1 Copier le zip sur la carte microSD

Tu copies `OriginOS7-S20.zip` sur la carte (ou la clé USB). Ne le laisse pas
dans le stockage interne.

**Tu dois voir** : le fichier sur la carte, quand tu lis la carte depuis un
autre appareil, avec la taille de `DOWNLOAD.md`.

**Si ce n'est pas ça** : recommence la copie. Un fichier coupé en plein milieu
est la première cause d'un flash à moitié fait.

### 2.2 Entrer dans TWRP

Éteins le téléphone. Maintiens `Volume Haut` + `Power` jusqu'à l'écran TWRP.

**Tu dois voir** : le menu TWRP, avec les boutons `Install`, `Wipe`, `Backup`,
`Restore`, `Mount`, `Advanced`, `Reboot`.

**Si ce n'est pas ça** :

- Écran noir : maintiens `Volume Bas` + `Power` 7 secondes pour éteindre,
  puis recommence.
- Écran Samsung qui boucle : maintiens `Volume Haut` + `Power` plus longtemps.
- Écran Odin bleu (`Downloading… Do not turn off target`) : maintiens
  `Volume Bas` + `Power` 7 secondes, puis refais `Volume Haut` + `Power`.

### 2.3 Sauvegarder la zone de démarrage (1 minute, à ne pas sauter)

`Backup` > coche `Boot` et `Dtbo`, rien d'autre > `Storage` > `Micro SD card` >
glisse pour confirmer.

**Tu dois voir** : une ligne de progression, puis `Backup completed`. Les
fichiers `boot.emmc.win` et `dtbo.emmc.win` sont créés dans
`TWRP/BACKUPS/<numéro>/<date>/`.

**Si ce n'est pas ça** : continue quand même. Le zip de la ROM fait sa propre
sauvegarde avant d'écrire. Mais ne formate pas la carte SD avant la fin.

### 2.4 Formater les données

`Wipe` > `Format Data` > tape `yes` > valide.

**Tu dois voir** : plusieurs lignes de formatage qui défilent, puis `Done.`, et
le retour au menu.

**Si tu ne vois pas `Done`** : ne redémarre pas. Refais `Wipe` > `Format Data`.
Un formatage à moitié fait bloque le démarrage pour une raison sans rapport avec
la ROM.

Après cette étape, reste dans TWRP. Ne redémarre pas encore.

### 2.5 Installer le zip

`Install` > choisis `OriginOS7-S20.zip` sur la carte microSD ou la clé USB >
glisse pour confirmer.

**Tu dois voir, dans cet ordre :**

1. Un logo écrit en caractères, puis des lignes de texte qui défilent.
2. Le contrôle du modèle : `SM-G980F` ou `SM-G981B` accepté. Un autre modèle
   arrête tout, sans rien écrire.
3. La phrase `Format Data already done? The boot and dtbo backup starts now.`
   Elle veut dire : la sauvegarde de `boot` et `dtbo` commence maintenant. Elle
   va dans `/sdcard/OriginOS7-backup/`, et aussi sur la carte.
4. Le contrôle de la taille de `super` : `super size check: partition
   9437184000 bytes, image 9382658048 bytes`, puis `writing super.img to …`,
   puis `read back ok: super, 9382658048 bytes` et `done: super written in one
   pass, the five partitions are in its table`.
5. L'ordre écrit est :

   `super`, puis `boot`, puis `dtbo`

   Chacun est relu et comparé à son empreinte : `read back ok: boot, 67108864
   bytes, sha256 …` et `read back ok: dtbo, 8388608 bytes, sha256 …`.
6. Une barre de progression qui avance. Compte 10 à 20 minutes.

Pendant ce temps : ne verrouille pas l'écran, ne débranche rien, n'appuie sur
aucun bouton.

**Si un message d'erreur apparaît** : seul ce qui vient après l'étape en échec
manque. TWRP répond toujours et les sauvegardes sont sur la carte. Le code
affiché et le geste à faire sont dans `docs/QUE-FAIRE-SI-CA-NE-DEMARRE-PAS.md`,
chapitre 11. Passe à la section 3, puis la section 4.

### 2.6 Redémarrer

Quand l'écran affiche `Done` et rend la main au menu TWRP : `Reboot` > `System`.

**Tu dois voir** : l'écran devient noir. C'est normal (section 3).

**Si TWRP demande « No OS installed »** : le zip ne s'est pas installé en
entier. Ne redémarre pas, refais 2.4 puis 2.5, après avoir vérifié l'empreinte.
Si ça recommence, va en section 4.

---

## 3. Le premier démarrage

Les durées ci-dessous sont des estimations, pas des mesures.

| Ce que tu vois | Combien de temps c'est normal |
|---|---|
| Écran noir, rien du tout | 30 à 60 secondes |
| Logo, puis animation | 5 à 15 minutes |
| Le téléphone redémarre une fois tout seul | normal, une fois |
| Logo qui reste sans avancer | attends 15 minutes avant de t'inquiéter |

Ce qui est normal et ne veut pas dire que c'est perdu : l'écran noir du début,
le redémarrage automatique, un logo qui ne bouge pas pendant dix minutes, un
téléphone chaud.

Ce qui est déjà un problème : plus de 30 minutes sur le logo, ou un cycle
« logo → noir → logo » qui ne s'arrête jamais.

Pendant l'attente : ne force pas de redémarrage avant 15 minutes, n'appuie pas
sur les boutons sans raison, ne retire pas la carte SD.

À partir de quand s'inquiéter : après 15 minutes sans changement, tu peux forcer
un redémarrage une fois (`Volume Bas` + `Power` 7 secondes, puis démarrage
normal). Si le logo revient et reste, va en section 4. Tu n'as rien perdu : TWRP
est toujours là.

---

## 4. Sortir d'un blocage, sans ordinateur

Fais les étapes dans cet ordre. Arrête-toi dès que le téléphone redémarre
normalement. Chaque étape dit quand s'arrêter.

### 4.1 Revenir dans TWRP

Maintiens `Volume Bas` + `Power` 7 secondes pour éteindre. Puis `Volume Haut` +
`Power`.

**Tu dois voir** : le menu TWRP.

**Si TWRP apparaît, tu n'as rien perdu.** Tout ce qui suit se répare d'ici.

**Si tu ne vois que l'écran Odin bleu** : `Volume Bas` + `Power` 7 secondes,
puis `Volume Haut` + `Power` tout de suite après. Retente deux fois.

**Si l'écran reste noir même avec `Volume Haut` + `Power` maintenus 20
secondes** : arrête-toi là. Ce cas demande un ordinateur et le firmware stock
de ton modèle. Ne flashe rien au hasard.

### 4.2 Remettre d'abord ta sauvegarde, si tu en as une

`Restore` > choisis la sauvegarde du jour > coche `Boot` et `Dtbo` seulement >
glisse pour restaurer.

**Tu dois voir** : `Restore completed`.

Ça remet la zone de démarrage d'avant. Ça ne remet pas le système : les zones
écrites par la ROM gardent leurs fichiers. Donc si le téléphone ne démarre
toujours pas après ça, ce n'est pas un échec, c'est normal. Continue en 4.4
(Evolution X remettra tout).

Si tu n'as pas de sauvegarde : le zip de la ROM a écrit `boot.img` et
`dtbo.img` dans `/sdcard/OriginOS7-backup/`. Utilise-les avec `Install` >
`Install Image`, cible `Boot` pour l'un, `Dtbo` pour l'autre. Attention : ce
sont les images de la ROM, pas celles d'avant.

**Ne te trompe pas de cible.** `boot.img` va sur `Boot`, `dtbo.img` va sur
`Dtbo`. Une image mise sur la mauvaise zone abîme le démarrage.

### 4.3 Remettre la table de partitions

C'est le cas où la zone `super` est illisible, vide, ou aux mauvaises tailles,
et où le zip de la ROM refuse de s'installer. Le dépôt fournit un fichier pour
ça (`tools/restore/`) : `OriginOS7-restore-super-x1s.zip`, 69 622 octets :
https://gofile.io/d/kGb6kGYi — sha256
`7ea78178791d2817442d6e79d2ec9746275451086cb420b4e860a12f1ea4d03d`.

C'est aussi le chemin de retour quand une installation s'arrête au milieu : ce
fichier remet la table de `super` telle que le téléphone l'avait, avec ses cinq
sous-zones aux tailles d'origine et aucun fichier dedans. Il ne démarre rien par
lui-même : ensuite tu réinstalles le zip de la ROM.

Ces cinq tailles sont celles de rom-v1, la table lue dans ce dépôt. Ce n'est pas
la table d'usine prouvée : pour avoir la vraie, lance `lpdump
/dev/block/by-name/super` dans le terminal TWRP avant de flasher, et garde la
sortie.

TWRP > `Install` > choisis `OriginOS7-restore-super-x1s.zip` > glisse pour
confirmer.

**Tu dois voir** : le contrôle du modèle, puis une ligne qui dit que la
sauvegarde de `boot` et `dtbo` commence, puis l'écriture de `super`, puis une
relecture et une comparaison.

**Après ce fichier, il n'y a plus de système du tout.** La table est là, les
fichiers non : le téléphone ne peut plus démarrer que sur TWRP. C'est voulu, ce
n'est pas une deuxième panne. Ne l'éteins pas en pensant qu'il est mort.

Ce fichier ne répare pas tout :

- Il remet la table de `super` aux cinq tailles d'origine, sans données. Il ne
  remet **pas** la table des partitions du téléphone. Si TWRP ne liste plus
  `boot`, `dtbo` ou `super` dans `Mount`, c'est cette table-là qui est atteinte :
  arrête-toi, il faut un ordinateur, le firmware stock de ton modèle et Odin. Ne
  coche pas « Repartition ».
- Il n'écrit jamais la recovery, le bootloader, le modem ni `vbmeta`.

### 4.4 Réinstaller Evolution X

`Wipe` > `Format Data` > `yes`. Puis `Install` > choisis ton zip d'Evolution X
sur la carte > glisse pour confirmer. Puis `Reboot` > `System`.

**Tu dois voir** : l'installateur d'Evolution X, puis son propre redémarrage et
son logo à lui.

C'est cette étape qui remet un système complet : Evolution X écrit son propre
`boot`, son `dtbo` et sa propre table `super`. C'est pour ça qu'elle vient en
dernier, et qu'elle suffit dans la plupart des cas. (Non vérifié : personne n'a
encore fait ce retour sur ce téléphone. C'est la méthode décrite par le dépôt.)

**Si Evolution X refuse de s'installer** en parlant de partition absente ou de
`super` : reviens en 4.3, puis refais 4.4. L'ordre 4.3 puis 4.4 est le bon dans
ce cas.

**Si Evolution X s'installe mais que le téléphone boucle** : tu es revenu au
point de départ du problème, pas plus loin. Reviens dans TWRP, refais 4.3,
puis 4.4.

### Quand t'arrêter

- TWRP s'ouvre : tu peux tout réparer, continue.
- Evolution X redémarre : c'est fini, tu es revenu à ton téléphone d'avant.
- Rien de tout ça ne marche, ou l'écran reste noir : arrête-toi. Il faut un
  ordinateur, le firmware stock de ton modèle exact et Odin. Ne flashe pas un
  fichier trouvé ailleurs.

---

## 5. Garder le root

### Ce qui est possible, et ce qui ne l'est pas

- **Magisk : oui, mais à refaire à la main.** La zone `boot` est réécrite par
  la ROM, donc le root saute. Il se remet après le premier démarrage réussi.
- **KernelSU-Next et ReSukiSU : oui, si le noyau est compilé pour.** Ce noyau
  est en 4.19, non GKI : le pilote se compile dans l'arbre, avec
  `ROOT_DRIVER=ksunext` ou `ROOT_DRIVER=resukisu`. Le build vérifie que le
  pilote est bien dans le `.config` résolu avant de livrer l'image. Voir
  [ROOT.md](ROOT.md).
- **Les deux ensemble : jamais.** Deux roots se disputent le même terrain. Le
  résultat est un téléphone qui ne démarre pas.
- **Les images root sont publiées avec la release** : `boot-magisk-v31.1.img`
  et, quand le build a la clé du propriétaire, `boot-apatch.img`. Le patch qui
  les produit tourne sur la machine de build, pas sur le téléphone ; les
  applis de gestion (Magisk, APatch, KernelSU-Next, ReSukiSU) sont jointes et
  leur empreinte est vérifiée.

### Où se trouve quoi

- **L'appli Magisk** : c'est une application, donc elle vit dans le stockage
  interne. `Format Data` l'efface. Copie son fichier `.apk` sur la carte SD
  avant de commencer, sinon tu devras la retélécharger.
- **L'appli KernelSU** : même chose, elle disparaît avec le formatage. Et elle
  ne pourra pas reprendre le root sur cette ROM (voir plus haut).
- **Les modules Magisk** (ce que tu aurais installé avant) : perdus avec le
  formatage, à réinstaller un par un après.

### Remettre le root, après un premier démarrage réussi seulement

Ne mélange pas deux problèmes. D'abord la ROM démarre et arrive à l'écran
d'accueil. Ensuite, seulement, le root.

**Le plus court :** flasher l'image publiée (`boot-magisk-v31.1.img` ou
`boot-apatch.img`) sur `Boot`, puis installer l'appli correspondante. Le
paragraphe qui suit est la méthode sans fichier publié.

1. Récupère `boot.img` à l'intérieur de `OriginOS7-S20.zip` (une appli qui
   ouvre les zip suffit, sur le téléphone).
2. Ouvre l'appli Magisk > `Install` > `Select and Patch a File` > choisis
   `boot.img`.
3. Magisk écrit un fichier `magisk_patched-….img`. Copie-le sur la carte SD.
4. Redémarre en TWRP : `Install` > `Install Image` > choisis ce fichier >
   cible **`Boot`** > glisse pour confirmer.
5. `Reboot` > `System`. Le téléphone redémarre normalement, puis Magisk est là.

**Si un redémarrage boucle après ça**, c'est le root, pas la ROM :

1. TWRP : `Install` > `Install Image` > le `boot.img` d'origine (celui du zip
   de la ROM) > cible `Boot`.
2. `Reboot` > `System`. Le téléphone redémarre sans root. Le root se remet plus
   tard, sans rien formater.
3. Ne reflashe pas le zip de la ROM pour ça : ce n'est pas nécessaire et ça
   efface de nouveau tes données.

Ne réutilise jamais un fichier Magisk fait pour une autre version de la ROM.

---

## 6. Ce que la ROM fait, et ce qu'elle ne fait pas encore

Dit franchement, sans détour.

**Ce qui est certain aujourd'hui :**

- Ce n'est pas un système Android complet fait pour ton téléphone : c'est le
  système d'un téléphone vivo posé sur la couche matérielle Samsung
  d'ArtisanROM. C'est ce mélange qui rend le résultat incertain.
- Le Play Store est injecté dans `product` au build, jamais lancé. Il n'est
  pas installable après coup proprement : il doit être mis dans le système
  avant le premier démarrage.
- L'appareil photo, c'est **Open Camera 1.57** : une appli libre (GPLv3), posée
  dans `system/priv-app/OpenCamera`, qui passe par l'API Camera2, donc par le
  HAL caméra du `vendor` Samsung. L'appli caméra vivo n'est ni supprimée ni
  remplacée par cet ajout.
- Le root KernelSU ne prend pas sur cette ROM.
- Il n'y a pas de mise à jour. Une nouvelle version veut dire reflasher.

**Ce qui est probable mais pas prouvé :** l'écran, le tactile, le Wi-Fi, le
Bluetooth, les 120 Hz (en définition normale seulement), l'appareil photo avec
une appli tierce, l'USB.

**Ce qui est difficile, donc peut très bien ne pas marcher :** les appels, les
SMS, la 4G, la VoLTE, l'empreinte digitale, l'écran toujours allumé.

**Ce qui ne marchera pas :** les applis bancaires et certaines applis Google,
qui refusent un téléphone au bootloader déverrouillé. Ce n'est pas un réglage à
corriger, c'est une limite.

En clair : tu essaies une ROM de test, pas un système fini. Garde ton zip
d'Evolution X sur la carte.

---

## 7. Si tu as un ordinateur sous la main : une seule commande

Le dépôt contient un outil qui regarde ton téléphone et écrit **un seul
fichier** qui explique ce qui s'est passé. Il ne flashe rien, ne formate rien,
ne redémarre rien. Il lit seulement.

1. Télécharge le dépôt depuis GitHub (bouton vert `Code` > `Download ZIP`) et
   décompresse-le.
2. Branche le téléphone en USB, avec le débogage USB activé.
3. Ouvre un terminal dans le dossier décompressé et lance :

```sh
cd originos7-s20 && sh tools/diag/diag.sh --wait 900
```

Sous Windows, utilise Git Bash ou WSL, avec `adb` installé.

**Ce que ça donne** : un fichier texte, `runs/diag-<date>.txt`, avec la
conclusion en tête : ce qui a marché, ce qui a échoué, la première cause
probable, et la prochaine action. Le fichier dit aussi si le téléphone a
démarré, s'il est bloqué sur le logo ou s'il est dans TWRP. Il remplace ton
numéro de série, ton IMEI et ton adresse par `[MASQUE]`, donc tu peux le
partager.

`--wait 900` veut dire : attends le téléphone jusqu'à 15 minutes, parce qu'un
téléphone qui boucle perd la connexion quelques secondes à chaque cycle.

Si le rapport n'existe pas alors que la commande s'est terminée, c'est que le
téléphone n'a jamais répondu : lis le message affiché à l'écran, il dit quoi
vérifier.

---

## Ce qui est marqué comme non vérifié dans cette notice

À relire avant de faire confiance à une ligne de ce document :

1. **Le zip de la ROM n'est pas publié et son lien n'a pas été vérifié.**
   Aucune release du dépôt ne porte le zip de ROM aujourd'hui.
2. **Le premier démarrage n'a jamais eu lieu.** Les durées de la section 3 sont
   des estimations.
3. **Le message exact affiché pendant le flash** vient de la documentation du
   dépôt, pas d'une capture sur ce téléphone.
4. **Le retour par Evolution X (section 4.4) n'a jamais été fait sur cet
   appareil.** C'est la méthode décrite par le dépôt, pas un essai.
5. **La remise du root (section 5) n'a jamais été observée sur un téléphone.**
   Les images `boot-magisk-*.img` et `boot-apatch.img` sont produites et
   contrôlées par la machine de build, et les quatre applis de gestion sont
   vérifiées par leur empreinte ; qu'un root prenne la main sur cet appareil
   dépend du noyau, de Knox et de RKP, et se lit dans le journal après le flash.
6. **Les packs de root sont sur la page de la release**, pas dans le zip de la
   ROM : voir [ROOT.md](ROOT.md) pour le fichier exact et le retour arrière.
7. **Les fonctions de la section 6 sont des pronostics du dépôt.** « Probable »
   et « difficile » décrivent ce que disent les fichiers, pas un résultat.
