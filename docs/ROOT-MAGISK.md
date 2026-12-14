# Le root Magisk sur OriginOS 7 (S20) — la notice

Ce document dit quoi flasher, dans quel ordre, et comment revenir en arrière
sans ordinateur. Il va avec `hw/magisk/magisk-image.sh` (l'outil qui fabrique
l'image rootée) et `hw/magisk/kernelsu-image.sh` (l'outil qui dit si KernelSU
est possible).

Le patch Magisk a tourné sur la **vraie** `boot.img` du S20, extraite du zip
`OriginOS7-base-x1s.zip` de la release `base-v1.0.0` : aller-retour complet
`--check`, `--apply`, `--revert` sans erreur. Les mesures sont en section 6.

---

## 1. La décision, en une page

| Question | Réponse | Pourquoi |
|---|---|---|
| Magisk ? | Oui, sur le `boot.img` de cette ROM | c'est le même patch que l'application Magisk fait sur le téléphone |
| KernelSU ? | Non | noyau 4.19 non GKI ; le pilote KernelSU doit être compilé dans le noyau ; Knox bloque le module noyau |
| Les deux ? | Jamais | deux roots se disputent SELinux et les modules ; le téléphone ne démarre pas |
| Quand rooter ? | Après le premier démarrage réussi | une seule inconnue à la fois : si ça boucle après le root, on sait que c'est le root |
| Quel fichier flasher ? | l'image `boot-magisk-v31.1.img` | elle contient déjà Magisk ; aucun zip Magisk n'est nécessaire |
| L'APK Magisk ? | on l'installe comme une application | ce n'est pas un fichier à flasher dans TWRP |

Le root ne survit pas à un flash de la ROM : le zip de ROM réécrit `boot`. Il
faut reflasher l'image rootée après chaque nouvelle build, et refaire l'image si
le `boot.img` a changé (l'outil refuse un `boot.img` dont l'empreinte diffère).

---

## 2. Les fichiers à garder sur la carte microSD

Crée un dossier sur la carte, pas dans le stockage interne : `Format Data`
efface le stockage interne, jamais la carte.

```
/external_sd/OriginOS7-root/
    boot-stock.img                  <- LE fichier de retour arrière (obligatoire)
    boot-stock.img.sha256
    boot-magisk-v31.1.img           <- l'image rootée
    boot-magisk-v31.1.img.sha256
    boot-magisk-v31.1.img.manifest  <- dit de quel boot.img vient cette image
    Magisk-v31.1.apk                <- l'application, à installer après le root
```

`boot-stock.img` est une copie exacte du `boot.img` de la ROM, sans root. C'est
lui qui répare une boucle de démarrage. Sans lui, tu peux encore prendre le
`boot.img` à l'intérieur du zip de la ROM, mais tu perds du temps au pire
moment.

Les `.sha256` servent à vérifier les fichiers depuis TWRP :

```
Advanced > Terminal
sha256sum /external_sd/OriginOS7-root/boot-stock.img
cat /external_sd/OriginOS7-root/boot-stock.img.sha256
```

Les deux lignes doivent être identiques. Si elles diffèrent, le fichier est
abîmé : ne le flashe pas.

---

## 3. L'ordre exact dans TWRP

### Étape 0 — la ROM démarre une première fois, sans root

Flashe la ROM, redémarre, et **attends l'écran d'accueil**. Tant que tu n'as pas
vu l'accueil, ne touche pas au root. C'est le point de référence : si le
téléphone ne démarre pas maintenant, le problème est la ROM, pas Magisk.

### Étape 1 — entrer dans TWRP

Éteins le téléphone. Maintiens `Volume Haut` + `Power` jusqu'à l'écran TWRP.

**Tu dois voir** : le menu TWRP (`Install`, `Wipe`, `Backup`, `Restore`,
`Mount`, `Advanced`, `Reboot`).

### Étape 2 — flasher l'image rootée

1. `Install`
2. en bas, appuie sur `Install Image` (le bouton qui bascule du zip à l'image)
3. choisis `boot-magisk-v31.1.img` sur la carte microSD
4. TWRP demande la cible : choisis **`Boot`**
5. glisse pour confirmer

**Ne choisis pas `Recovery`.** Une image de boot écrite sur Recovery détruit
TWRP, et tu n'as plus d'écran pour réparer sans ordinateur. Ne choisis pas
`Dtbo` non plus.

**Tu dois voir** : une progression, puis `done`, puis le retour au menu TWRP.
Aucun autre fichier n'est écrit.

### Étape 3 — redémarrer

`Reboot` > `System`.

**Tu dois voir** : le logo vivo, puis l'écran d'accueil. Le premier démarrage
avec le root peut prendre 1 à 5 minutes. Un redémarrage automatique unique est
possible.

### Étape 4 — installer l'application Magisk

Le root est actif sans l'application, mais rien ne permet de le gérer sans
elle. Installe `Magisk-v31.1.apk` depuis la carte (ouvre-le avec le gestionnaire
de fichiers).

**Tu dois voir** dans Magisk : `Magisk` installé, version `31.1`. Si
l'application propose « install » une deuxième fois, ne le fais pas : le boot
est déjà patché.

### Étape 5 — vérifier

Dans TWRP > `Advanced` > `Terminal`, tu peux déjà voir :

```
magisk -v
```

Sur le système, après l'installation de l'application :

```
adb shell su -c id
```

**Tu dois voir** `uid=0(root)`. Une demande d'autorisation s'affiche dans
l'application Magisk au premier `su`.

---

## 4. Quand ne rien faire

- **Avant le premier démarrage réussi de la ROM.** D'abord la ROM seule.
- **Si le root marche déjà.** Ne reflashe pas l'image une deuxième fois « pour
  être sûr ». Rien à gagner, un risque de plus.
- **Si tu ne sais pas quel fichier est lequel.** Le nom `boot-stock.img` est le
  retour arrière, `boot-magisk-v31.1.img` est le root. Dans le doute, ne flashe
  rien.
- **Ne flashe jamais les deux images dans la même session TWRP.** Une seule
  image par démarrage, puis `Reboot`.
- **Ne flashe pas un zip Magisk en plus de l'image.** L'image est déjà patchée
  et vérifiée. Deux patchs sur le même boot ne servent à rien.
- **N'installe pas KernelSU.** Voir la section 8.

---

## 5. Redémarrage en boucle après le root : revenir sans ordinateur

C'est le cas qui fait peur. Il se répare en trois minutes, sans PC, et **sans
formater les données**. Le root ne touche que la partition `boot` ; le système
et tes fichiers sont intacts.

### 5.1 Éteindre le téléphone

Maintiens `Volume Bas` + `Power` pendant 7 secondes, jusqu'à l'écran noir.

### 5.2 Entrer dans TWRP

Maintiens `Volume Haut` + `Power` jusqu'au menu TWRP.

**Si tu vois l'écran bleu d'Odin** (`Downloading…`) : `Volume Bas` + `Power`
7 secondes, puis tout de suite `Volume Haut` + `Power`.

### 5.3 Remettre le boot d'origine

1. `Install` > `Install Image`
2. choisis `boot-stock.img` sur la carte microSD
3. cible **`Boot`**
4. glisse pour confirmer
5. `Reboot` > `System`

**Tu dois voir** : le téléphone redémarre normalement, sans root. Tes données
sont là. Le root se remet plus tard, quand tu veux.

### 5.4 Si TWRP ne voit pas le fichier

- `Mount` > coche `Micro SD card`, puis recommence.
- Vérifie que le dossier est sur la carte, pas dans le stockage interne.
- Si TWRP ne démarre pas du tout : c'est le seul cas qui demande un PC. Firmware
  stock `SM-G980F` (ou `SM-G981B`) avec Odin, ou reflash du zip de ROM — ce
  dernier formate `/data`, donc en dernier recours.

### 5.5 Ce qu'il ne faut pas faire

- Ne formate pas `/data` pour un problème de root.
- Ne reflashe pas la ROM pour un problème de root.
- Ne flashe pas `dtbo`, `vbmeta` ou un boot d'une autre build : ça transforme
  une boucle bénigne en téléphone qui ne démarre plus.
- Ne verrouille pas le bootloader.

---

## 6. Comment l'image rootée est fabriquée

Sur la machine de build, après `ci/build16.sh` (qui met `boot.img` dans
`work/art/`) :

```sh
# 1. vérifier : en-tête, empreinte d'entrée, APK Magisk officiel
bash hw/magisk/magisk-image.sh --check --boot work/art/boot.img

# 2. patcher : écrit l'image rootée, son empreinte, son manifeste et la copie stock
bash hw/magisk/magisk-image.sh --apply --boot work/art/boot.img --out out

# 3. vérifier l'image produite
bash hw/magisk/magisk-image.sh --check --image out/boot-magisk-v31.1.img
```

`--apply` produit exactement ce que l'application Magisk produit avec
`Install` > `Select and Patch a File` : il prend `boot_patch.sh`,
`util_functions.sh` et les binaires dans l'APK officiel, et il patche l'image.
Ce n'est pas un zip, et il n'y a pas de « magie » : c'est le script de Magisk,
avec `magiskboot`, sur l'image du build.

### Ce que l'outil refuse, et pourquoi

| Contrôle | Refus si |
|---|---|
| magie | les 8 premiers octets ne sont pas `ANDROID!` |
| version d'en-tête | ce n'est pas une image `boot` v0, v1 ou v2 (les images GKI v3/v4 ne sont pas ce téléphone) |
| taille de page | ni 2048 ni 4096 |
| noyau | taille nulle, ou version lisible différente de 4.19 |
| ramdisk | taille nulle : Magisk n'a rien à patcher |
| troncature | l'en-tête annonce plus d'octets que le fichier |
| empreinte d'entrée | le SHA256 n'est pas celui de `hw/magisk/boot.sha256` |
| empreinte de sortie | l'image réécrite n'a pas le SHA256 calculé |
| ramdisk final | `init` n'est pas `magiskinit`, ou `overlay.d/sbin/magisk.xz`, `init-ld.xz`, `.backup/.magisk` manquent |
| noyau final | la taille du noyau a changé |
| partition | l'image dépasse 67 108 864 octets (la taille de `boot`) |

Le fichier `.manifest` note l'empreinte d'entrée, l'empreinte de sortie, la
version du noyau, la version d'en-tête et le fichier stock associé. C'est lui
qui permet à `--revert` de refuser un couple d'images qui ne vont pas ensemble.

### Mesuré sur la vraie image du S20

L'image d'entrée n'est plus factice. `boot.img` a été extrait du zip
`OriginOS7-base-x1s.zip` de la release `base-v1.0.0` (938 658 219 octets,
SHA256 `64328c19…0383f4`) par requêtes HTTP range : seule l'entrée `boot.img` a
été lue et écrite. Son empreinte est
`df86ef85803f3baabf005d69143351b1aa046e8086b79748a0165b06f7f7f243`, identique à
celle de `hw/base/base-images.sha256`. Tous les chiffres ci-dessous viennent de
cette image.

| Caractéristique | Valeur mesurée |
|---|---|
| Taille du fichier | 67 108 864 octets (la partition `boot` entière) |
| En-tête | boot v2, page 2048 |
| Noyau | 43 888 656 octets, ARM64 `Image` non compressé (`ARMd`), 4.19.325-cip119-st3-ArtisanKRNL-v4.0.1 |
| Ramdisk | 693 377 octets, gzip |
| DTB | 340 940 octets |
| `second`, `recovery_dtbo` | 0 octet, 0 octet |
| Nom | `SRPSI19A018KU` |
| Cmdline | `androidboot.hardware=exynos990 loop.max_part=7` |
| Version d'OS | 16.0.0, correctif 2026-05 |
| Marqueurs vus par magiskboot | `SAMSUNG_SEANDROID`, `VBMETA` |

`magisk-image.sh --check --boot boot.img` répond `OK: this image can be
patched. Nothing was written.` : en-tête accepté, page 2048 acceptée, noyau
4.19.325 lu dans le binaire, empreinte d'entrée égale à `boot.sha256`, APK
Magisk v31.1 conforme.

Résultat de `--apply` sur une copie :

| Point | Avant | Après |
|---|---|---|
| Taille du fichier | 67 108 864 | 67 108 864 (0 octet de plus) |
| Ramdisk (gzip) | 693 377 | 749 387 (+56 010) |
| Noyau | 43 888 656 | 43 888 656, identique octet pour octet |
| DTB | 340 940 | 340 940, identique octet pour octet |
| `init` | 1 502 320 octets | `magiskinit`, 184 376 octets |
| SHA1 de l'en-tête | `685d67fd…` | `1600967639…` (recalculé) |
| SHA256 du fichier | `df86ef85…` | `2d15fffe…` |

Le ramdisk patché contient `init` (magiskinit), `overlay.d/sbin/magisk.xz`
(146 424 octets), `overlay.d/sbin/init-ld.xz` (1 536 octets), `.backup/.magisk`,
`.backup/.rmlist` et `.backup/init.xz` (495 060 octets : l'ancien `init`
compressé). Contenu de `.backup/.magisk` :

```
KEEPVERITY=false
KEEPFORCEENCRYPT=false
RECOVERYMODE=false
VENDORBOOT=false
SHA1=66b4d839667e053abf218ef57295bb09dad3f626
```

Le `fstab.exynos990` du ramdisk est inchangé : les deux versions, extraites des
deux ramdisks, sont identiques.

`--revert` sur cette image écrit un `boot-stock.img` de SHA256 `df86ef85…`, et
`cmp` le dit identique octet pour octet à l'image d'origine.

### Ce que le patch n'a pas touché (noyau Samsung)

- **RKP, defex et PROCA : aucun octet changé.** `boot_patch.sh` essaie trois
  modifications binaires dans le noyau. `magiskboot hexpatch` répond `Failed to
  patch` sur les trois motifs : ils ne sont pas dans ce noyau. Le noyau sort
  donc identique, et l'outil affiche `kernel : unchanged`.
- **DTB : aucun octet changé.** `magiskboot dtb dtb patch` affiche `Failed to
  patch` (trois fois) : ce DTB n'a pas d'entrée de fstab à corriger. Le repack
  réussit quand même, et l'outil ne refuse pas.
- **`skip_initramfs` : absent.** La chaîne n'est ni dans le noyau ni dans la
  cmdline. Le noyau lit donc toujours le ramdisk, ce dont `magiskinit` a besoin.
- **`bootconfig` : absent.** Une image v2 n'a pas de section bootconfig, et le
  noyau n'en contient aucune chaîne. Le chemin `bootconfig` de Magisk ne
  s'exerce pas ici.
- **Conséquence à retenir.** Le root ne tient qu'au ramdisk : rien dans le
  noyau n'est modifié, donc rien dans le noyau ne peut expliquer un échec de
  démarrage. En contrepartie, RKP et defex restent actifs. Personne n'a encore
  vu Magisk démarrer sur ce téléphone avec ces protections en place : c'est
  l'inconnue principale, et seul un S20 peut la lever.

### Retour arrière côté build

```sh
bash hw/magisk/magisk-image.sh --revert --image out/boot-magisk-v31.1.img --out out
```

L'outil vérifie que l'image rootée et la copie stock viennent bien l'une de
l'autre, puis écrit `boot-stock.img`. Le fichier est identique octet pour octet
à l'entrée : `cmp` le prouve.

---

## 7. KernelSU : non, et voici pourquoi

`bash hw/magisk/kernelsu-image.sh --check --boot work/art/boot.img` répond
`NOT-POSSIBLE` sur cette ROM :

- le noyau est en **4.19**, non GKI. Le mode LKM de KernelSU demande un noyau
  GKI **5.10 ou plus** ;
- sur un noyau non GKI, le pilote KernelSU doit être **compilé dans le noyau**,
  avec les sources et la chaîne de compilation Samsung. Patcher une image de
  boot finie ne peut pas ajouter ce pilote ;
- Knox et RKP bloquent le chargement d'un module noyau non signé sur ce
  téléphone, ce qui est justement le principe du mode LKM.

Conséquence : Magisk est le seul root possible ici. Si KernelSU est
indispensable, il faut rester sur l'ancien système (Evolution X). Ne flashe
jamais les deux.

L'APK KernelSU reste utile pour lire l'état du noyau. Il ne donne pas le root
sur ce noyau.

---

## 8. Ce qui reste impossible à prouver sans téléphone

1. **Le démarrage lui-même**, avec ou sans root.
2. **Que l'image rootée démarre.** Le patch a été vérifié sur la vraie
   `boot.img` du S20 : en-tête, noyau, ramdisk et DTB réels, `--check`,
   `--apply` et `--revert` sans erreur. Cela prouve le conteneur et le patch,
   pas le boot.
3. **Que `su` donne le root sur ce système vivo.** Le démon Magisk tourne depuis
   le ramdisk ; la couche vivo n'a jamais été testée avec.
4. **Le comportement de Magisk avec RKP et defex actifs.** C'est mesuré : les
   trois modifications binaires du noyau ne s'appliquent pas sur ce noyau, qui
   reste identique octet pour octet. Reste à voir si `magiskinit` prend la main
   sur ce téléphone avec ces protections en place.
5. **Le comportement de TWRP** sur un fichier de 64 MiB sur la carte, et le nom
   exact des menus de cette version de TWRP.
6. **Le premier démarrage après root** : durée, redémarrage automatique,
   éventuel message de l'application Magisk.
7. **Les modules Magisk et Zygisk** : rien n'en dépend, et rien n'est
   nécessaire au root.

Tant que l'image n'est pas flashée sur le téléphone, considère le root comme
« préparé », pas comme « qui marche ».
