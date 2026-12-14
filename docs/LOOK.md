# Plan B : le look OriginOS sur une base AOSP qui démarre déjà

État au 2026-12-12. **Rien ici n'a été flashé sur un S20.** Ce plan B ne
remplace pas le port : il donne au propriétaire une ROM qui démarre à coup sûr
et qui ressemble à OriginOS. Chaque affirmation porte une marque :

- **certain** : lu dans une source, un fichier publié ou un schéma AOSP.
- **probable** : découle d'un fait certain, pas vu sur cet appareil.
- **à tester** : demande le téléphone.

Fichiers de travail : [`hw/look/`](../hw/look/README.md). Base visée : celle qui
démarre déjà sur ce téléphone, LineageOS 24.0 (Android 17) ou Evolution X.
Téléphone : SM-G980F / SM-G981B, `x1s`, Exynos 990, écran 1440x3200.

Le **système vivo** (OriginOS 7, celui que le propriétaire veut) a son propre
chemin : §4.0 pour le tableau des clés prouvées, §4.2 pour le flou et son
repli, §4.3 pour le 120 Hz en FHD, et `hw/look/apply-look.sh` pour écrire ces
clés dans un arbre système extrait, avec annulation.

---

## 0. Ce que ce plan B est, et ce qu'il n'est pas

**Ce qu'il est** : un module Magisk, flashable, qui installe un lanceur libre,
pose des images, une police et des sons qui sont à nous, et applique un profil
de réglages. Il ne remplace **aucun** fichier de la base : il n'y a pas de
dossier `system/` dans le zip, donc pas de label SELinux perdu, pas de
`dm-verity` cassé, pas de démarrage en danger.

**Ce qu'il n'est pas** : une copie d'OriginOS. Les icônes, la police
`vivo Sans`, les sons, les fonds d'écran et le lanceur de vivo sont
propriétaires et ne peuvent pas être redistribués. Le résultat est « inspiré
de », pas « identique à ». La section 5 le dit ligne par ligne.

**Le partage des couches, en une image** : ce que la base dessine (barre
d'état, panneau de notifications, écran de verrouillage, récents) reste celui
de la base. Ce que le lanceur dessine (accueil, tiroir d'apps, icône, police
des libellés) devient celui du pack. Ce que le système lit (réglages) est
modifié par clé, avec sauvegarde.

---

## 1. Ce qui donne le look OriginOS, élément par élément

Rappel de ce que fait OriginOS, d'après vivo et la presse (section 8) :
grille d'accueil **4×7**, « 华容网格 » où une icône peut occuper 1×1, 2×1, 1×2
ou 2×2, « atomic components » (des widgets de plusieurs tailles qui se mêlent
aux icônes), icônes colorées à coins arrondis, police `vivo Sans`, flou
progressif des panneaux, animations à ressort, deux modes de centre de
contrôle, notifications empilées, « Origin Island ».

| Élément | Sur OriginOS | Récupérable légalement ? | Récupérable techniquement ? | Notre choix |
|---|---|---|---|---|
| **Lanceur** | lanceur vivo, grille 4×7, composants atomiques | non : APK propriétaire | oui, un lanceur libre peut poser la grille, le dock et les dossiers ; les composants atomiques non | Lawnchair 15 (Apache-2.0) |
| **Icônes** | jeu d'icônes vivo, coins arrondis, couleurs vives | non : ressources vivo | oui pour la **forme** (masque du lanceur) ; non pour le dessin vivo | forme « squircle » du lanceur, sans pack ; le dessin reste celui de chaque app |
| **Polices** | `vivo Sans`, 40+ langues, poids variable | non : police vivo | oui pour les libellés du lanceur ; le reste du système demande `fonts.xml` | Inter (OFL-1.1) pour le lanceur seulement |
| **Sons** | sonneries et notifications vivo | non : audio vivo | oui pour des sons à nous | 4 sons générés par `sounds/gen-tones.py`, MIT |
| **Animations** | animations à ressort, « frame morph » | le moteur est dans le framework vivo | partiellement : trois échelles seulement, pas la courbe | échelles à 0,85 ; la physique reste celle d'AOSP |
| **Flou** | flou progressif des panneaux | le code est celui de vivo | oui si l'image compile le flou (SurfaceFlinger) | sur vivo : la bascule «高级材质», puis `disable_window_blurs=0` et la propriété ; jamais un flou inventé (§4.2) |
| **Barre d'état** | heure et icônes au choix, look vivo | non : SystemUI vivo | non sans patcher le SystemUI de la base | celle de la base ; les réglages propres à la ROM restent à faire à la main |
| **Écran de verrouillage** | horloge déplaçable, « Flip Cards » | non | non sans remplacer le SystemUI | celui de la base, fond d'écran du pack |
| **Écran d'accueil** | fonds d'écran vivo, widgets | non : images vivo | oui pour nos propres fonds | 2 fonds générés pour ce pack |
| **Thème sombre** | jeu de couleurs vivo | les couleurs sont des valeurs, pas des fichiers | oui : bascule système | option `--night yes` du profil |
| **Réglages** | app Paramètres vivo | non : APK vivo | non : une app Paramètres tierce ne peut pas remplacer celle du système | aucune app ; seuls des réglages sont écrits |

### 1.1 Ce qui rend le plus « OriginOS » pour le moins de risque

Dans cet ordre, mesuré en effort et en ressemblance :

1. **La grille de l'accueil.** Une grille 4×7, sans tiroir visible, des
   libellés courts et une police plus géométrique : c'est ce que l'œil voit en
   premier. C'est un réglage du lanceur, donc réversible.
2. **Les icônes à coins arrondis uniformes.** Le masque du lanceur donne la
   forme ; le dessin reste celui de l'app. C'est la moitié du look, sans
   toucher à une ressource de vivo.
3. **Le fond d'écran.** Un dégradé doux avec des couches translucides fait
   plus pour l'impression « OriginOS » que n'importe quel réglage. Les deux
   fonds sont calculés à la taille exacte du panneau, 1440x3200, par
   `wallpapers/gen-wallpapers.py` : rien n'est agrandi, et l'image est à nous.
4. **Le flou des panneaux**, quand la base le fournit déjà.
5. **Les animations.** Un peu plus rapides, jamais plus lentes.

---

## 2. Applications choisies, source et licence

### 2.1 Ce qui est dans le zip

| Élément | Version | Licence | Source | Pourquoi ce choix |
|---|---|---|---|---|
| **Lawnchair** | `v15.0.0-beta3.0` | Apache-2.0 (le `LICENSE.txt` du dépôt : « Copyright (c) 2005-2008, The Android Open Source Project / Copyright (c) 2024, Lawnchair ») | <https://github.com/LawnchairLauncher/lawnchair/releases/tag/v15.0.0-beta3.0> | dérivé de Launcher3, donc le même moteur d'animations que la base ; grille, taille d'icône, forme d'icône, police personnalisée, dossiers, dock |
| **Inter** (variable, `opsz,wght`) | fichier `main` de `google/fonts` | SIL OFL 1.1 | <https://github.com/google/fonts/tree/main/ofl/inter> | grotesque géométrique proche de `vivo Sans` ; licence qui autorise la redistribution |
| **Fonds d'écran** | 2 fichiers PNG, 1440x3200 | MIT (ce dépôt) | `hw/look/wallpapers/gen-wallpapers.py` | aucune image de vivo, donc aucun problème de droit ; dégradé, halos et vignettage calculés |
| **Sons** | 4 WAV (notification, chime, sonnerie, alarme) | MIT (ce dépôt) | `hw/look/sounds/gen-tones.py` | aucune sample tierce : sinus et enveloppe, reproductible |

Le fichier de Lawnchair est le fichier de release, octet pour octet :
`hw/look/sources.tsv` porte son SHA-256 et sa taille, et `fetch-sources.sh`
refuse tout autre fichier. Lawnchair est distribué **non modifié**, avec sa
licence, et son code source est le dépôt ci-dessus au tag nommé.

Inter n'est pas installé comme police système. Il est posé sur la carte SD et
choisi dans les réglages du lanceur. C'est volontaire : remplacer `fonts.xml`
est la façon la plus rapide de rendre une ROM non démarrable, et le gain se
limite aux libellés de l'accueil.

### 2.2 Évalué, puis refusé

| Candidat | Licence | Pourquoi il n'est pas dans le zip |
|---|---|---|
| **Lawnicons** 2.19.0 | Apache-2.0 | autorisé, mais c'est un jeu **monochrome** : il éloigne du look, et pèse 39,5 Mo décompressé pour 19 000 fichiers |
| **Arcticons** / Arcticons Material You | CC BY-SA 4.0 | autorisé avec attribution, mais monochrome aussi |
| **Nova, Smart Launcher, packs d'icônes payants** | propriétaires | aucune redistribution possible |
| **OriginOS Launcher, `vivo Sans`, icônes et sons vivo** | propriétaires | rien n'autorise une copie ; ce plan B n'en contient aucun octet |

Le tableau des licences voyage dans le zip, dans `licenses/`.

---

## 3. Le zip : ce qu'il fait, et comment il se défait

### 3.1 Forme

`out/OriginOS7-look-<version>.zip` est un **module Magisk**. Il se flashe dans
l'app Magisk, pas dans TWRP, parce qu'il n'écrit aucune partition et ne
remplace aucun fichier système : la seule façon d'« installer » est d'être
lancé au démarrage par Magisk, en root.

Contenu :

```
module.prop              nom, version, auteur
customize.sh             les contrôles, au moment de l'installation
service.sh               le travail, après le démarrage
uninstall.sh             le retour arrière
lib/look-lib.sh          les fonctions, en sh POSIX
lib/device-apply.sh      appliquer
lib/device-revert.sh     défaire
lib/settings.tsv         les trois réglages d'animation
apk/Lawnchair.apk        le lanceur, non modifié
apk/apks.tsv             nom de fichier -> nom de paquet
files/wallpapers/*.png   2 fonds
files/fonts/Inter-var.ttf
files/sounds/*.wav       4 sons
licenses/                licences et sources
README-INSTALL.txt       les étapes, dans le zip
```

Il n'y a **ni** `system/`, **ni** `system.prop`, **ni** `post-fs-data.sh`. Le
`selftest` refuse un zip qui en contient un.

### 3.2 Les contrôles, avant toute écriture

| Contrôle | Où | Refus |
|---|---|---|
| architecture arm64 | `customize.sh` | le module n'est pas installé |
| modèle `SM-G980F` / `SM-G981B` | `customize.sh` et `look_check_base` | rien n'est écrit |
| code d'appareil `x1s` | idem | idem |
| **version d'Android** : API 33 à 40 (Android 13 à 17) | `customize.sh` (`$API` de Magisk) et `look_check_base` | idem |
| **base AOSP** : `ro.vivo.os.version` vide | idem | idem, avec le message « c'est le système vivo, le plan B n'est pas nécessaire » |

Après trois refus, `service.sh` écrit `disable` dans le module : il ne réessaie
pas à chaque démarrage. Supprimer ce fichier après une mise à jour de la ROM.

### 3.3 Ce qui est écrit, et où

| Quoi | Où | Écrit par |
|---|---|---|
| Lawnchair | paquet utilisateur `app.lawnchair` | `pm install -r -g --user 0` |
| Lanceur par défaut | `cmd package set-home-activity` | après avoir sauvé l'ancien |
| Fonds d'écran | `/sdcard/OriginOS7-look/wallpapers/` | `cp` |
| Police | `/sdcard/OriginOS7-look/fonts/` | `cp` |
| Sons | `/sdcard/OriginOS7-look/sounds/`, plus `Notifications/`, `Ringtones/`, `Alarms/` | `cp` |
| Échelles d'animation | trois clés `Settings.Global` | `settings put` |

Aucun fichier de la base n'est touché. Un fichier qui existait déjà au même
nom est **gardé** : le script le signale et ne l'écrase pas.

### 3.4 La sauvegarde et le retour arrière

Avant la première écriture, deux sauvegardes :

1. `state/settings.old` : la valeur d'avant pour chaque clé, écrite une seule
   fois. Une deuxième application ne l'écrase pas.
2. `state/home.before` : l'activité d'accueil active avant le changement.

`state/files.placed` liste chaque fichier **créé** par le pack, avec son chemin
complet. Le retour arrière ne supprime que ces chemins, et seulement sous
`/sdcard/OriginOS7-look`, `/sdcard/Notifications`, `/sdcard/Ringtones` ou
`/sdcard/Alarms`.

Retour arrière : app Magisk → Modules → retirer le module → redémarrer.
`uninstall.sh` remet les réglages, remet l'accueil d'avant **avant** de
désinstaller Lawnchair, puis supprime les fichiers. Un paquet qui existait déjà
n'est pas désinstallé.

### 3.5 Le chemin sans Magisk

`profile/look-profile.sh` fait la même chose par adb, sans root :
il pousse l'arbre du module dans `/data/local/tmp/look`, lance les mêmes
`device-apply.sh` / `device-revert.sh`, et garde l'état dans
`/sdcard/OriginOS7-look/state/`. Si la base refuse
`cmd package set-home-activity`, le script le dit et le reste s'applique ; le
lanceur se choisit alors à la main (Paramètres → Applications → Applications
par défaut → Accueil).

---

## 4. Le profil de réglages

### 4.0 Un système vivo, pas une base AOSP

La demande du propriétaire porte sur **OriginOS 7 appliqué par le système
vivo**, pas sur le plan B AOSP des sections 1 à 3. Deux choses changent.

1. **Les clés AOSP restent lues.** vivo ne remplace pas `Settings.Global` ni
   `Settings.System` : ses services s'ajoutent *à côté* des lecteurs AOSP (le
   service `rms` pour le taux, le moteur de matériaux pour le flou). Une clé
   AOSP correcte reste donc un levier réel — sauf quand un vote vivo de
   priorité haute reprend la main (§4.3).
2. **Le menu vivo n'écrit pas toujours ces clés.** La bascule «高级材质»
   (matériau avancé) commande le flou de vivo, et aucune clé publique ne lui
   est connue : elle se touche à la main.

Le tableau des clés, avec la preuve de chacune. « certain » = nom lu dans une
source vivo ou AOSP **et** lecteur identifié ; « supposé » = nom lu, lecteur
non prouvé.

| # | Clé | Où | Valeur sur l'arbre | Valeur voulue | Comment le système la lit | Preuve |
|---|---|---|---|---|---|---|
| 1 | `disable_window_blurs` | `Settings.Global`, `data/system/users/0/settings_global.xml` | `1` ou absente | `0` | le framework des fenêtres refuse le flou des fenêtres à `1` | **certain** : clé AOSP ; **certain** : un outil public l'écrit sur OriginOS 3 à 6 et voit le centre de contrôle devenir plat |
| 2 | `ro.surface_flinger.supports_background_blur` | `system/build.prop` | `0` ou absente | `1` | `SurfaceFlinger`, au démarrage, remplit `mSupportsBlur` ; une demande de flou est ignorée à `0` | **certain** : AOSP, Android 12 à 17 |
| 3 | `debug.renderengine.blur_algorithm` | `system/build.prop` | absente | `kawase2` | le `RenderEngine` de SurfaceFlinger choisit l'algorithme | **certain** pour le nom (AOSP) ; **probable** pour l'effet sur le moteur vivo |
| 4 | `window_animation_scale` | `Settings.Global` | `1.0` | `0.85` | `ValueAnimator` et le gestionnaire de fenêtres multiplient chaque durée | **certain** : AOSP ; **certain** : effet vérifié sur OriginOS 2 à 6 par le même outil public |
| 5 | `transition_animation_scale` | `Settings.Global` | `1.0` | `0.85` | idem, pour le passage d'une activité à une autre | idem |
| 6 | `animator_duration_scale` | `Settings.Global` | `1.0` | `0.85` | idem, pour les animations de vues et d'objets | idem |
| 7 | `peak_refresh_rate` | `Settings.System` | `60.0` ou absente | `120.0` | `DisplayModeDirector` prend le taux maximal autorisé | **certain** : AOSP ; **probable** que `rms` l'accepte (il peut l'écraser, §4.3) |
| 8 | `min_refresh_rate` | `Settings.System` | absente | `120.0` | idem, taux minimal ; égal à `peak` = taux fixe | idem |
| 9 | `persist.vivo.phone.fps_max` | `system/build.prop` (vivo) | `120` dans un dump OriginOS 4 | `120` | lecteur non identifié, probablement `rms` | **supposé** : nom réel (dump `PD2307`, OriginOS 4), lecteur non prouvé → **non écrit** |
| 10 | `persist.vivo.phone.vivo_promotion`, `persist.sys.private_fps` | `system/build.prop` (vivo) | `1`, `144` selon le dump | — | non identifié | **supposé** : noms réels, effet non prouvé → **non écrit** |
| 11 | «高级材质» / «界面质感» | app Paramètres vivo, `设置 > 桌面、锁屏与壁纸 > 界面质感` | selon l'appareil | activé | moteur de matériaux vivo (`android.view.View.setMaterial…`, `VBlurUtils`) | **certain** pour le menu (aide vivo) ; **supposé** pour toute clé → **à la main** |
| 12 | mode performance | — | — | — | aucune clé vivo publique ; `cmd power set-fixed-performance-mode-enabled` est AOSP et non vérifié sur OriginOS | **supposé** → **non écrit** |

Les lignes 1 à 8 sont écrites par
[`hw/look/apply-look.sh`](../hw/look/apply-look.sh) sur un arbre extrait. Les
lignes 9 à 12 sont affichées par `--check` et jamais écrites : un nom plausible
n'est pas une preuve.

### 4.1 Animations — les trois vraies clés

`animation_duration_scale`, que nomment certains guides, **n'existe pas**
(certain, voir [`docs/UI.md`](UI.md) section 4). Les trois clés réelles :

| Clé (`Settings.Global`) | Valeur du pack | Effet |
|---|---|---|
| `window_animation_scale` | 0,85 | ouverture et fermeture des fenêtres |
| `transition_animation_scale` | 0,85 | passage d'une activité à une autre |
| `animator_duration_scale` | 0,85 | animations de vues et d'objets |

0,85 raccourcit l'animation d'environ 15 %. Ce n'est pas la « physique à
ressort » d'OriginOS : cette courbe est dans le framework vivo, et un réglage
ne l'ajoute pas. En dessous de 0,5, l'interface paraît cassée.

**Preuve** : les trois clés sont AOSP. Un outil public sans root les écrit sur
OriginOS 2 à 6 et les marque « vérifié sur appareil » (`originos-toolkit`,
`animation-speed-fast`). Rien dans le système vivo ne les remplace : le menu
vivo d'effets n'expose simplement pas ces trois curseurs.

### 4.2 Flou — la priorité du propriétaire

Trois leviers, et ils ne répondent pas à la même question.

| Levier | Ce qu'il fait | Écrit par |
|---|---|---|
| la bascule vivo «高级材质» | autorise ou coupe le moteur de matériaux de vivo : flou des panneaux, notifications, centre de contrôle, îlot | la main, dans Paramètres |
| `disable_window_blurs=0` (`Settings.Global`) | autorise le flou des fenêtres pour tout le framework | `apply-look.sh`, ou `settings put` |
| `ro.surface_flinger.supports_background_blur=1` | autorise SurfaceFlinger à calculer un flou d'arrière-plan | `apply-look.sh`, dans l'image |

**Ce qui est prouvé.** La propriété est lue par SurfaceFlinger au démarrage ;
la clé globale est une clé AOSP, et un outil public l'utilise sur OriginOS en
constatant la disparition du flou du centre de contrôle. Donc : mettre
`disable_window_blurs` à `0` **rétablit** le flou que vivo dessine ; le mettre
à `1` le coupe.

**Ce qui n'est pas prouvé, et qu'il faut dire franchement.** Le flou de vivo
n'est pas une option d'AOSP : c'est un moteur de matériaux dans son framework
(`android.view.View.setMaterial`, `setMaterialBlurRadius`, `VBlurUtils`,
relevé dans `framework.jar` et `vivo-framework.jar` d'une ROM OriginOS réelle).
Si le SurfaceFlinger de l'image S20 n'a pas le flou compilé, ou si le
compositionneur Samsung refuse la couche composée par le GPU, alors
`disable_window_blurs=0` et la propriété ne changent rien : le panneau reste
opaque, et le moteur de matériaux n'a rien à dessiner. Les symptômes, dans
l'ordre :

1. `dumpsys SurfaceFlinger | grep -i blur` ne montre aucune prise en charge ;
2. le panneau de notifications reste uni, même avec la bascule vivo activée ;
3. le centre de contrôle devient plat quand on met `disable_window_blurs=1`,
   et redevient flou à `0` : dans ce cas le chemin vivo fonctionne, et il n'y a
   rien à réparer.

**Le repli, si le cas 1 ou 2 se produit**, du plus proche au plus propre :

1. **Flou d'overlay AOSP.** À partir d'Android 12, une fenêtre peut demander
   un flou d'arrière-plan (`Window.setBackgroundBlurRadius`). Un SystemUI ou
   une surcouche qui demande ce flou derrière le panneau donne un vrai flou
   vivant *si* SurfaceFlinger sait le calculer. Ce n'est pas le matériau vivo :
   pas de réfraction, pas de teinte, pas de flou progressif. C'est le repli le
   plus proche du rendu attendu.
2. **Voile translucide.** Un fond semi-opaque, sans flou : zéro coût GPU, et
   de loin l'impression reste proche. C'est ce que fait déjà le système quand
   le flou est coupé.
3. **Désactivation propre.** `disable_window_blurs=1`, bascule vivo coupée :
   une interface nette et rapide, plutôt qu'un demi-flou qui coûte des images.
   C'est le choix à faire si le flou tient à 60 Hz mais casse le 120 Hz
   (voir [`docs/UI.md`](UI.md) section 3.5).

Le flou du **lanceur** n'existe plus dans Lawnchair moderne : c'est une
limitation d'Android 13 et après, remontée par le projet lui-même
(issue #6499). Donc : flou dans le panneau de notifications et le centre de
contrôle, rien dans l'accueil.

### 4.3 Taux de rafraîchissement en FHD — deux étages, deux écrivains

Le taux est choisi à l'exécution parmi les modes que le composer Samsung
publie ; une propriété n'ajoute pas un mode (voir
[`docs/DISPLAY.md`](DISPLAY.md) section 2.5). Sur ce panneau, 120 Hz n'existe
qu'en **1080x2400** : le mode du panneau est donc la première moitié du
travail, et il appartient à `hw/display/force/originos-display.sh`.

La seconde moitié est la borne de taux, que `apply-look.sh` écrit :

```sh
bash hw/look/apply-look.sh --apply --tree DIR --refresh 120
#   settings put system peak_refresh_rate 120.0
#   settings put system min_refresh_rate 120.0
```

`peak` = `min` = 120 demande un taux fixe. `--revert` remet les deux valeurs
d'avant, ou les supprime si elles n'existaient pas.

**Le piège vivo.** OriginOS ne se contente pas d'AOSP : un service `rms`
(`com.vivo.rms.IRM`, servi par `vivo-services.jar` dans `system_server`) pose
ses propres votes de taux, avec des priorités. Un vote `rms` de priorité haute
peut ignorer `peak_refresh_rate` une seconde après l'écriture. Deux noms réels
vivent à côté, dans un `build.prop` vivo :

| Propriété | Vue dans | Effet |
|---|---|---|
| `persist.vivo.phone.fps_max` | dump `PD2307` (OriginOS 4), `120` | inconnu avec certitude : probablement la borne que `rms` lit |
| `persist.sys.private_fps` | même dump, `144` | taux privé, réservé à certains jeux |

Ces noms sont **certains**, leur effet ne l'est pas : `apply-look.sh` les
affiche en « supposé » et ne les écrit pas. Une écriture dans un `build.prop`
vivo ne vaut de toute façon qu'après un flash de l'image, pas à chaud.

**Ce qu'il faut vérifier après redémarrage** : `dumpsys SurfaceFlinger | grep -iE "refresh|fps"`
puis un geste. Si le taux retombe à 60, c'est `rms` ; la réponse est le service
de [`hw/display/force/`](../hw/display/force/originos-display.sh), pas un
réglage de plus ici.

### 4.4 Mode performance — pas de clé vivo publique

Recherché, pas trouvé : aucune clé de réglage, aucune propriété, aucun overlay
public ne commande le mode performance d'OriginOS. Le menu existe (batterie,
mode haute performance, Game Cube), la clé qu'il écrit est inconnue. Le seul
levier documenté est AOSP :

```sh
adb shell cmd power set-fixed-performance-mode-enabled true   # vrai
adb shell cmd power set-fixed-performance-mode-enabled false  # retour
```

Un outil public le marque **non vérifié sur OriginOS** : sur beaucoup de
noyaux de constructeur la commande ne fait rien ou répond `Unknown command`.
Elle ne survit pas à un redémarrage. `apply-look.sh` l'affiche en « supposé »
et ne l'écrit pas. Ce n'est pas un réglage d'arbre : c'est une commande à
essayer une fois sur le téléphone, et à abandonner si elle ne mord pas.

### 4.5 Densité — option, pas défaut

```sh
bash hw/look/profile/look-profile.sh --apply --density 560
```

560 dpi donne environ 411 dp de large, donc plus de contenu à l'écran, ce qui
va dans le sens d'une grille 4×7. La densité de l'arbre `x1s` est 640 dpi
(voir [`docs/POLISH.md`](POLISH.md) section 5.6) : ce n'est pas tranché ici et
le défaut du pack est de n'y pas toucher. `--revert` remet la densité physique.

### 4.6 Polices — un fichier, un réglage, à la main

Inter est posé dans `/sdcard/OriginOS7-look/fonts/`. Il se choisit dans
**Réglages de l'accueil → Général → Police** (Lawnchair accepte un fichier
TTF/OTF ; un redémarrage du lanceur est parfois nécessaire). Ce qui change :
les libellés de l'accueil et du tiroir. Ce qui ne change pas : l'interface du
système, qui garde la police de la base.

### 4.7 Thème sombre — option

```sh
bash hw/look/profile/look-profile.sh --apply --night yes
```

`cmd uimode night yes` est une bascule système, réversible. Les couleurs
d'OriginOS ne sont pas reproduites : celles de la base restent (Material You
sur LineageOS 24, ou le jeu fixe d'Evolution X).

### 4.8 L'outil `apply-look.sh` — ce qu'il applique, et comment il s'annule

```sh
bash hw/look/apply-look.sh --check  --tree DIR
bash hw/look/apply-look.sh --apply  --tree DIR [--scale 0.85] [--refresh 120]
bash hw/look/apply-look.sh --revert --tree DIR
```

`DIR` est un arbre système **extrait** : `DIR/system/build.prop` (ou
`system/system`, `vendor`, `product`, `system_ext`, `vendor/default.prop`),
plus `DIR/data/system/users/0/settings_global.xml` et `settings_system.xml`
quand l'extraction contient `/data`.

| Mode | Ce qu'il écrit | Code de sortie |
|---|---|---|
| `--check` | rien ; il compare et affiche clé par clé, avec la preuve | `0` tout est bon, `1` au moins une clé diffère |
| `--apply` | les clés prouvées du tableau §4.0, lignes 1 à 8 | `0` écrit et relu, `1` une écriture a échoué |
| `--revert` | remet chaque fichier à ses octets d'origine depuis la sauvegarde | `0` identique octet pour octet, `1` un fichier ne revient pas |

Refus, avec le code `3` et aucun octet écrit : pas de marqueur vivo
(`ro.vivo.os.version` ou `ro.vivo.os.build.display.id`), appareil autre que
`x1s` / `SM-G980F` / `SM-G981B`, API hors `33..40`, arbre vide. La sauvegarde
est dans `DIR/.originos7-look-state` : elle garde une copie et un SHA-256 par
fichier, une seule fois, et `--revert` la supprime après vérification.

Ce qu'il ne fait pas, volontairement : il n'ajoute aucune clé de la liste
« supposée », il ne touche à aucune propriété `ro.vivo.*`, il ne choisit pas le
mode du panneau et il ne crée pas de fichier qui n'existait pas déjà dans
l'arbre.

La preuve, sans téléphone : `bash hw/look/selftest-apply-look.sh` construit un
arbre d'essai, le laisse passer par `--check`, `--apply`, `--check`, puis
`--revert`, et compare les trois fichiers avec `cmp` à la copie intacte.

---

## 5. Honnête : ce qui ressemble, et ce qui restera différent

### 5.1 Ce qui ressemble vraiment

1. **La forme des icônes et la grille.** Avec la forme « squircle » et une
   grille 4×7 sans tiroir visible, l'accueil d'une base AOSP se lit comme
   « proche d'OriginOS » en une seconde.
2. **La police des libellés.** Inter à la place de Roboto change le ton.
3. **Le fond d'écran.** C'est ce qui donne le plus au premier regard.
4. **La vitesse perçue.** 0,85 sur les trois échelles enlève la lourdeur sans
   casser les animations.
5. **Les sons.** Ils sont à nous, doux, courts, et remplacent les sons AOSP.

### 5.2 Ce qui restera différent, et pourquoi

| Élément | Pourquoi il restera différent |
|---|---|
| Icônes dessinées | le dessin vivo est propriétaire ; seule la forme est reproduite |
| `vivo Sans` | police propriétaire ; Inter en est proche, pas identique |
| Composants atomiques | le lanceur vivo sait fusionner icône et widget dans une grille ; ni Lawnchair ni aucun lanceur libre ne le fait |
| Onglets du centre de contrôle | le SystemUI de la base n'a pas les deux modes vivo |
| Notifications empilées, « Origin Island » | code vivo, dans le SystemUI et le framework |
| Écran de verrouillage | horloge et « Flip Cards » sont dans le SystemUI vivo |
| Animations à ressort | la courbe est dans le framework ; un réglage ne change que la durée |
| Paramètres | l'app Paramètres reste celle de la base, avec ses lignes et son ordre |
| Barre d'état | icônes et heure restent celles de la base ; les options de la ROM ne sont pas écrites ici, leur nom de clé change d'une ROM à l'autre |
| Flou | présent seulement là où la ROM de base le demande déjà |
| Couleurs | Material You, pas la palette fixe d'OriginOS |

Une phrase pour résumer : **le pack change ce que le lanceur dessine et ce que
le système lit, pas ce que le framework dessine.**

---

## 6. Ce qui est prouvé sans téléphone

`bash hw/look/selftest.sh` — 55 contrôles, tous verts au 2026-12-12 :

1. Tous les fichiers shell passent `bash -n` **et** `sh -n` (dash est la
   référence stricte ; la base du téléphone est busybox ash). `gen-tones.py`
   compile.
2. Les quatre WAV sont valides (en-tête RIFF, taille non nulle) et les deux
   fonds sortent en PNG 1440x3200 avec une signature correcte.
3. Le zip se construit deux fois avec le **même SHA-256** (horodatages fixes).
4. Le zip contient les dix membres attendus, **aucun** arbre `system/`,
   **aucun** `system.prop`. C'est la preuve que le module ne monte rien.
5. Sur un faux téléphone (faux `getprop`, `settings`, `pm`, `cmd`) :
   application puis retour arrière, et le résultat est **l'état d'avant** —
   trois réglages remis à 1.0, `app.lawnchair` désinstallé, activité d'accueil
   rendue à `com.android.launcher3/.Launcher`, fichiers créés supprimés.
6. Une deuxième application n'écrase pas la valeur sauvée (pas de perte de
   l'état d'origine après deux démarrages).
7. Un fichier qui existait déjà au même nom **survit** au retour arrière.
8. Les refus marchent : API 30 refusée, appareil `y2s` refusé, base vivo
   refusée, avec le message qui nomme la cause.
9. `customize.sh` refuse API 30 à l'installation (Magisk n'active pas le module) et accepte API 37.
10. `bash hw/look/selftest-apply-look.sh` — 59 contrôles, tous verts : arbre
    d'essai, `--check` qui n'écrit pas un octet, `--apply`, `--check` vert,
    deuxième `--apply` sans différence, `--revert`, puis `cmp` des trois
    fichiers avec la copie intacte, et les refus.

Ce que cela **ne** prouve pas : qu'un téléphone démarre, que `pm install`
réussit sur cette base, que `set-home-activity` est accepté, que le lanceur a
l'air d'OriginOS, que les sons apparaissent dans la liste, que le flou est
actif.

## 7. Ce qui reste à voir sur le téléphone

À faire dans cet ordre, un point à la fois :

1. **Installer le module**, redémarrer, puis
   `bash hw/look/check/check-device.sh`. Lire `01-base.txt` : API, modèle,
   `ro.vivo.os.version` vide.
2. **Le lanceur.** `02-launcher.txt` doit nommer `app.lawnchair` sur la ligne
   `home`. Sinon : Applications par défaut → Accueil.
3. **Les fichiers.** `03-files.txt` : 2 fonds, 1 police, 4 sons, et les
   `origin-*.wav` dans `Notifications/`, `Ringtones/`, `Alarms/`.
4. **Les réglages.** `04-settings.txt` : les trois échelles à 0,85.
5. **Le look.** Dans le lanceur : forme « squircle », grille 4×7, police
   Inter, fond d'écran. Puis regarder l'écran et le dire : c'est la seule
   mesure de ressemblance qui existe.
6. **Les sons.** Paramètres → Son → Son de notification : `origin-notify`.
   Si les fichiers n'apparaissent pas, redémarrer (le scan des médias se fait
   au démarrage).
7. **Le retour arrière.** Retirer le module, redémarrer, relancer
   `check-device.sh` : les réglages d'origine, l'accueil d'origine, les
   fichiers en moins.
8. **Le flou.** `05-blur.txt`. S'il est absent, regarder
   [`docs/UI.md`](UI.md) section 3 avant d'espérer quoi que ce soit.
9. **Le flou, côté système vivo.** Si c'est bien OriginOS qui tourne :
   Paramètres → écran d'accueil, écran de verrouillage et papier peint →
   界面质感 → «高级材质» activé, puis tirer le panneau. Ensuite seulement,
   `settings put global disable_window_blurs 0`. Si le panneau reste uni,
   l'ordre des causes et le repli sont en §4.2.
10. **Le 120 Hz en FHD.** `adb shell wm size` doit dire `1080x2400`, puis
   `dumpsys SurfaceFlinger | grep -iE "refresh|fps"`. Le mode vient de
   [`hw/display/`](../hw/display/README.md), pas d'ici.
11. **L'œil.** Trois choses ne se mesurent pas : le flou du panneau et du
   centre de contrôle ressemble-t-il à celui d'OriginOS, les animations à
   0,85 paraissent-elles vives sans être cassées, et le 120 Hz tient-il sur
   un geste long. Une réponse négative à la troisième renvoie au choix
   flou/120 de [`docs/UI.md`](UI.md) section 3.5.

## 8. Ce qui manque pour que le zip soit bon à flasher

En l'état, le zip **se construit et s'auto-vérifie**, mais il n'est pas prêt
pour un inconnu :

1. **Un vrai test de bout en bout sur ce S20.** Aucun flash n'a eu lieu.
   Priorité : module → redémarrage → `check-device.sh` → retrait → redémarrage.
2. **La confirmation que Magisk est en place** sur la base qui démarre. Le
   dépôt prévoit Magisk ([`docs/GAPPS-MAGISK.md`](GAPPS-MAGISK.md)) ; sans lui,
   c'est le chemin adb, qui demande un PC.
3. **Le nom de l'activité d'accueil de Lawnchair.** Le pack la cherche
   (`cmd package query-activities`), avec
   `app.lawnchair/.LawnchairLauncher` en secours. À confirmer par
   `check-device.sh`.
4. **La réaction de `set-home-activity`** sur LineageOS 24 et sur Evolution X :
   accepté, ou refusé et à faire à la main.
5. **L'apparition des sons** dans le sélecteur, et donc le bon moment de
   rescan des médias.
6. **Le vrai nom des clés de barre d'état** de la ROM choisie, si on veut
   écrire l'heure et les icônes depuis le profil. Elles ne sont pas devinées
   ici.
7. **Une CI** qui lance `fetch-sources.sh --check` et `selftest.sh`. Non
   ajoutée : `ci/` appartient à un autre chat.
8. **Une décision sur le flou** : `apply-look.sh` écrit deux propriétés `ro.*`
   **dans l'image**, à l'extraction, pas à chaud sur l'appareil. La règle de
   [`docs/BRANDING.md`](BRANDING.md) tient toujours pour un réglage posé à
   l'exécution. À trancher après la mesure : le matériau vivo dessine-t-il
   le flou, ou faut-il le repli de §4.2 ?

---

## 9. Sources

1. vivo, guide de conception des icônes OriginOS (grille, forme, exigence de
   simplicité) : <https://developers.vivo.com/hig/bd8c863cce3e44ba9a69d71abafeaf4a>
2. vivo, « 原子组件 » — grille 华容网格 et composants atomiques :
   <https://dev.vivo.com.cn/documentCenter/doc/834>
3. Android Authority, « vivo OriginOS 6 » — police `vivo Sans`, grille 4×7,
   « Flip Cards », « Origin Island » :
   <https://www.androidauthority.com/vivo-originos-6-smoothness-3610193>
4. Smartprix, revue d'OriginOS 6 — flou progressif, couches translucides,
   `vivo Sans` : <https://www.smartprix.com/bytes/originos-6-review-the-upgrade-that-changes-everything-for-vivo>
5. 少数派, « OriginOS 上手体验 » — grille 华容网格, tailles 1×1 à 2×2,
   composants atomiques : <https://sspai.com/post/64967>
6. Lawnchair, documentation « Theming and icons » (packs d'icônes, icônes
   thématiques, police personnalisée, forme d'icône) :
   <https://docs.lawnchair.app/core-features/theming-and-icons>
7. Lawnchair, `LICENSE.txt` (Apache-2.0) et release `v15.0.0-beta3.0` :
   <https://github.com/LawnchairLauncher/lawnchair/releases/tag/v15.0.0-beta3.0>
8. Lawnchair, issue #6499 — le flou du lanceur n'est plus possible depuis
   Android 13 : <https://github.com/LawnchairLauncher/lawnchair/issues/6499>
9. Google Fonts, Inter et sa licence OFL :
   <https://github.com/google/fonts/tree/main/ofl/inter>
10. LineageOS, Changelog 32 — la 24.0 est basée sur Android 17 :
    <https://lineageos.org/Changelog-32>
11. [`docs/UI.md`](UI.md), [`docs/BRANDING.md`](BRANDING.md),
    [`docs/DISPLAY.md`](DISPLAY.md) — flou, propriétés, modes d'écran de ce
    dépôt.
12. `originos-toolkit`, référence des réglages OriginOS par commande, avec
    l'effet de chaque clé et sa plage de versions (`disable_window_blurs`,
    `window_animation_scale`, `peak_refresh_rate`, mode performance) :
    <https://github.com/cameleonnbss/originos-toolkit/blob/main/docs/TWEAKS.md>
13. `vivo-HighRefresh-NoRoot` — le service `rms` (`com.vivo.rms.IRM`,
    `vivo-services.jar`), sa table de transactions et `persist.sys.private_fps` :
    <https://github.com/AndroPlus-org/vivo-HighRefresh-NoRoot>
14. Dump public d'un téléphone vivo sous OriginOS 4 (`PD2307`), `build.prop` :
    `persist.vivo.phone.fps_max=120`, `ro.launcher.blur.appLaunch=0`,
    `ro.vivo.os.build.display.id=OriginOS 4` :
    <https://dumps.tadiphone.dev/dumps/vivo/pd2307/plain/system/system/build.prop>
15. vivo, aide officielle — «渐进模糊» et «高级材质», chemin de la bascule,
    et «界面质感» d'OriginOS 7 (trois textures) :
    <https://www.vivo.com.cn/service/questions/all?categoryId=170&questionId=2038>
16. `LiquidVivo` — noms du moteur de matériaux vivo lus dans `framework.jar`
    et `vivo-framework.jar` (`setMaterial`, `setMaterialBlurRadius`,
    `VBlurUtils`) :
    <https://github.com/Sleep-jay/LiquidVivo>
