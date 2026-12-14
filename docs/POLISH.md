# Polissage : les quatre défauts réglés avant le premier démarrage

État au 2026-12-12. Tout ce qui suit est
un correctif préparé, pas un résultat observé. Chaque affirmation porte une
marque :

- **certain** : lu dans une source, un fichier publié, ou un schéma AOSP.
- **probable** : découle d'un fait certain, pas vu sur cet appareil.
- **à tester** : demande le téléphone.

Fichiers de travail : [`hw/polish/`](../hw/polish/README.md). Ce dossier ne
touche ni à `ci/`, ni à `assets/`, ni à `hw/boot/`. Il **pilote** le kit de
démarrage quand un patch existe déjà dedans, il ne le copie pas.

---

## 1. Le cadre

Quatre règles ont décidé de chaque choix.

1. **Simulation par défaut.** Chaque script lit d'abord, affiche ce qu'il ferait,
   et n'écrit qu'avec `--apply`. `--revert` remet l'état d'avant.
2. **Une trace par écriture.** `<arbre>/.polish/applied.tsv` garde l'action, le
   chemin, le SHA-256 avant, le SHA-256 après, la sauvegarde et les bits de mode.
   `verify-polish.sh --tree` relit ces lignes et dit si l'arbre tient encore.
3. **Pas de propriété inventée.** Une clé dont aucun lecteur n'est nommé est une
   ligne morte. C'est la règle de [`docs/UI.md`](UI.md) et elle s'applique ici.
4. **Un défaut par build.** Deux correctifs dans le même flash, et on ne sait
   plus lequel a cassé quoi.

Le point délicat de ce dossier : `02` ne contient pas de patcheur de DEX. Le
patcheur existe, il est testé, il est dans `hw/boot/03-framework-smali.sh`. Un
deuxième patcheur pour `services.jar` est la façon la plus rapide de rendre un
port non reproductible. `02` ajoute ce qui manquait autour : les préconditions,
la vérification, l'annulation, et l'avertissement sur la portée du `--revert`.

---

## 2. Les quatre défauts, en une table

| # | Défaut | Ce qui change | Où | Vérifier | Annuler | Niveau |
|---|---|---|---|---|---|---|
| 1 | la galerie se fige | retrait du paquet `Vivo3rdAlgoService` | `system/system/app/` (ou `system/app/`) | `check-device.sh gallery` | `01 --revert` | méthode **certaine**, effet **à tester** |
| 2 | la vibration ne s'arrête pas | `VibratorController.getEffectId()` renvoie `0` | `system/framework/services.jar` | `02 --check`, puis `check-device.sh vibration` | `02 --revert` | **probable** |
| 3 | l'heure est sous le poinçon | RRO : `config_mainBuiltInDisplayCutout` du S20 | `<arbre>/product/overlay/` | `check-device.sh cutout` | `03 --revert` | valeurs **certaines**, application **à tester** |
| 4 | luminosité auto générique | courbe lux → nits | `<arbre>/vendor/etc/displays/display_id_4633128672291735937.xml` | `check-device.sh brightness` | `04 --revert` | lecture **certaine**, courbe **provisoire** |

---

## 3. Défaut 1 — le service d'algorithmes qui fige la galerie

### 3.1 La cause

`Vivo3rdAlgoService` (dossier `system/system/app/Vivo3rdAlgoService`, parfois
`system/app/`) lie des bibliothèques d'algorithmes ISP vivo. Elles n'existent pas
sur le S20 : le service échoue, boucle au démarrage, et la galerie attend une
réponse qui n'arrive pas. **Certain** pour la chaîne, vu dans un port publié de
ce système ([1]).

### 3.2 Les méthodes possibles, comparées

| Méthode | Ce qu'elle fait vraiment | Verdict |
|---|---|---|
| **Retirer le dossier de l'image** | le paquet n'existe plus ; `bindService` échoue tout de suite, la galerie retombe sur son chemin sans algo | **choisie** |
| Propriété (`persist.vivo.*`) | il faudrait la clé que lit ce service | **refusée** : aucune clé publique ne la nomme ; l'inventer donne une ligne morte, et le service tourne quand même |
| Overlay RRO | remplace le **texte** d'une ressource | **refusée** : un RRO ne peut pas arrêter un service, ni retirer un composant |
| `pm disable-user --user 0` | désactive après démarrage | **refusée** : l'état vit dans `/data`, pas dans l'image ; le premier démarrage n'est donc pas propre, et le code reste sur le disque |
| APK vide au même nom | le paquet existe, ne fait rien | **refusée** : il faut le signer comme une app système, pour le même résultat qu'un retrait, avec une signature à gérer |

### 3.3 Pourquoi le retrait est la méthode la plus sûre

1. **Aucune clé inventée.** La règle du dépôt est explicite : une propriété
   active doit avoir un lecteur nommé. Ici, il n'y en a pas.
2. **Le retrait est déjà la méthode d'un port publié**, et il est réversible :
   le dossier part dans `.polish/backup/`, `--revert` le remet.
3. **Pas de code résiduel.** Un service désactivé peut être réactivé par une
   mise à jour d'app ou un `pm enable` ; un service absent ne le peut pas.
4. **Échec borné.** Si le retrait n'était pas la cause, la galerie se fige
   encore : on restaure, et on cherche ailleurs. Aucun risque de démarrage.

Deux effets de bord à surveiller au premier démarrage, et ils sont **à tester** :

- un `<uses-library>` ou une permission système peut nommer le paquet. Un
  `PackageManager` peut alors loguer une erreur, sans bloquer le boot. La
  commande de lecture est dans `check-device.sh gallery` :
  `adb logcat -b all | grep -iE 'Vivo3rdAlgo|algo service'`.
- si la galerie vivo exige le service, elle peut afficher un écran vide au lieu
  de basculer. Le retour arrière est alors la bonne réponse, et le défaut est
  ailleurs.

### 3.4 Appliquer, vérifier, annuler

```sh
# voir, sans écrire
bash hw/polish/01-gallery-algo.sh --tree out
bash hw/polish/01-gallery-algo.sh --tree out --list

# écrire (le dossier part dans out/.polish/backup/)
bash hw/polish/01-gallery-algo.sh --tree out --apply

# après le flash : lectures seules
bash hw/polish/check/check-device.sh gallery

# annuler
bash hw/polish/01-gallery-algo.sh --tree out --revert
```

Le script refuse de faire deux fois le même retrait. Si
`hw/boot/02-vivo-services.sh` a déjà retiré le paquet (il est dans sa liste
`targets/vivo-services.tsv`), `01` le détecte par `.boot-kit/applied.tsv`, le
dit, et ne touche à rien. **Un seul état, une seule sauvegarde.**

---

## 4. Défaut 2 — la vibration

### 4.1 La cause

Le framework vivo appelle `com.android.server.vibrator.VibratorController`
`.getEffectId()I` et envoie le résultat au HAL comme identifiant de forme d'onde.
Cette méthode **n'existe pas dans AOSP 17** : c'est un ajout vivo. L'identifiant
est inconnu du HAL Samsung, donc la vibration ne s'arrête pas, ou ne part pas.
**Probable** : le nom de la méthode vient d'une source communautaire, pas d'une
lecture de notre `services.jar`.

### 4.2 Le correctif

`getEffectId` renvoie `0`. Le framework retombe sur l'effet générique, que le HAL
Samsung connaît.

La source propose une autre écriture : insérer `const/4 v3, 0x0` entre l'appel et
`int-to-long` ([1]). Elle est **refusée** ici : le numéro de registre `v3` change
à chaque build et à chaque version de baksmali. Faire renvoyer `0` par la méthode
ne dépend d'aucun numéro.

Le travail réel est fait par `hw/boot/03-framework-smali.sh --target vibration`,
qui a déjà la chaîne de sécurité complète :

1. baksmali décode le DEX, la méthode est choisie ou la liste est affichée ;
2. smali reconstruit le DEX ;
3. le DEX neuf est relu par baksmali : magie `dex\n035`+, `VibratorController`
   présent, instruction présente ;
4. le jarre est reconstruit, `unzip -t` passe, le nombre d'entrées est identique ;
5. la méthode est relue **dans le jarre final**, pas dans le fichier temporaire.

`02-vibration.sh` ajoute : le refus si l'outil ou le jarre manque, la liste des
candidats avant toute écriture, la vérification statique après, et l'annulation.

### 4.3 Vérifier

Sans téléphone (statique), après `--apply` :

```sh
bash hw/polish/02-vibration.sh --tree out --check
```

Cette commande lance `hw/boot/verify-boot-kit.sh` : elle relit le jarre installé,
retrouve `getEffectId`, et confirme que sa première instruction renvoie bien la
valeur constante zéro. Un `FAIL` veut dire que le jarre de l'arbre n'est pas
celui que le kit a écrit.

Avec le téléphone (lecture seule) :

```sh
bash hw/polish/check/check-device.sh vibration
```

Puis trois gestes, résultats attendus dans le rapport : réglage de vibration,
appui long sur l'écran d'accueil, touche du clavier téléphonique. **Un buzz
court, puis le silence.** Un buzz qui ne s'arrête pas, ou aucun buzz, est un
échec.

### 4.4 Annuler

```sh
bash hw/polish/02-vibration.sh --tree out --revert
```

**Attention, et c'est écrit dans la sortie du script** : l'outil restaure le
`services.jar` **d'origine**. Si un patch d'affichage (`LogicalDisplayMapper`)
est enregistré dans le même jarre, il part avec. C'est volontaire : le jarre
d'origine est la seule version cohérente. Un retour arrière partiel sur un DEX
reconstruit n'est pas reproductible.

### 4.5 Ce que ce correctif ne prouve pas

Le script prouve que l'instruction est dans le DEX. Il ne prouve pas que le
framework vivo charge ce jarre : signature, `dm-verity`, `dexopt`, cache de
classes. Il ne prouve pas non plus que `0` suffit pour **ce** HAL. Seuls le
téléphone et `dumpsys vibrator_manager` le disent.

---

## 5. Défaut 3 — la découpe et la barre d'état

### 5.1 La cause

La barre d'état vivo est dessinée pour le poinçon d'un téléphone vivo. Le S20 a
un poinçon **centré en haut** d'un panneau **1440x3200**. La ressource
`config_mainBuiltInDisplayCutout` du `framework-res` vivo décrit donc le mauvais
trou : l'heure et les icônes passent dessous. **Certain** dans le principe,
**à tester** pour l'écart exact.

### 5.2 Les valeurs, et leur source

Elles ne sont pas estimées. Elles viennent de l'arbre de périphérique LineageOS
de **ce modèle exact**, branche Android 17 :

```
android_device_samsung_x1s, lineage-24.0,
rro_overlays/FrameworkResOverlayDevice/res/values/config.xml
```

| Élément | Valeur | Sens |
|---|---|---|
| `config_mainBuiltInDisplayCutout` | `M 0,0 H -12 V 35 H 12 V 0 H 0 Z @dp` | 24 dp de large, 35 dp de haut, origine au **centre du bord haut** |
| `config_fillMainBuiltInDisplayCutout` | `false` | le trou est physique ; le peindre en noir dessinerait un second trou logiciel |
| panneau | 1440x3200 | format natif du S20 |

Origine au centre : c'est pour cela que le trou est centré par construction. Un
`@left` ou un `@right` en fin de chemin déplace l'origine dans un coin, et le
trou se retrouve au bord. Ne pas les ajouter.

Échelle : à 560 dpi, 12 dp valent 42 px et 35 dp valent 122,5 px, soit un trou de
84 px (environ 3,8 mm). À 640 dpi, 96 px (environ 4,3 mm). Le vrai trou du S20
est rond ; le framework n'a besoin que de sa boîte englobante.

### 5.3 Ce qui est construit

`hw/polish/overlay/cutout/` : un overlay statique qui cible `android`.

| Fichier | Contenu |
|---|---|
| `AndroidManifest.xml` | `targetPackage="android"`, `isStatic="true"`, priorité 1 |
| `res/values/config.xml` | les deux ressources du tableau ci-dessus |

Destination : `<arbre>/product/overlay/OriginOS7CutoutOverlay.apk`, mode 0644,
root:root, label SELinux `product_file` (ou `system_ext_file`). Un overlay
statique s'applique au démarrage, sans action de l'utilisateur.

### 5.4 Appliquer

```sh
bash hw/polish/03-cutout.sh --show-values          # afficher, sans écrire
bash hw/polish/03-cutout.sh                         # simulation
bash hw/polish/03-cutout.sh --tree out --apply      # construire + installer
```

Il faut `aapt2`, `zipalign`, `apksigner` et `keytool`, ou un APK déjà construit
passé avec `--apk`. L'APK est signé avec une clé jetable : un overlay statique
n'est pas contrôlé contre la clé de la plateforme.

### 5.5 Vérifier

```sh
bash hw/polish/check/check-device.sh cutout
```

Le rapport donne les trois lignes qui décident :

```sh
adb shell cmd overlay list | grep -i originos7
adb shell dumpsys window displays | grep -i -A6 cutout
adb logcat -b all | grep -iE 'overlay|not overlayable|targetName'
```

| Message | Sens | Quoi faire |
|---|---|---|
| `enabled` dans la liste | overlay lu | regarder la barre : l'heure doit être à côté du trou |
| absent de la liste | fichier au mauvais endroit, ou label perdu | vérifier `product/overlay/`, reconstruire avec les `file_contexts` |
| `not overlayable` | vivo n'ouvre pas la ressource | reste le patch de `framework-res.apk` : autre chantier, hors de ce dossier |
| `targetName` | la cible déclare un groupe nommé | ajouter `android:targetName="<groupe>"` au manifeste |

### 5.6 Ce que cet overlay ne règle pas

- **La barre de statut vivo** est dessinée par `SystemUI`, une autre cible
  d'overlay. Si l'heure reste trop basse ou trop collée, le levier suivant est
  un RRO sur `com.android.systemui` (`status_bar_height`), et il faut d'abord
  lire le nom réel de sa ressource sur l'appareil. **À tester**, pas fait ici :
  empiler deux overlays dans le même build rend le diagnostic impossible.
- **La densité.** L'arbre LineageOS `x1s` associe 640 dpi à 1440x3200, alors que
  [`docs/DISPLAY.md`](DISPLAY.md) calcule 560 dpi pour environ 411 dp. Cet écart
  appartient au chat de l'écran : il n'est pas tranché ici, et le fichier de
  luminosité livré ne touche volontairement pas à `densityMapping`.

### 5.7 Annuler

```sh
bash hw/polish/03-cutout.sh --tree out --revert
```

L'overlay est supprimé **seulement** si son SHA-256 est encore celui qui a été
écrit. Un fichier modifié par quelqu'un d'autre n'est pas supprimé.

---

## 6. Défaut 4 — la luminosité automatique

### 6.1 La réponse à la question posée

**Oui, il existe un fichier que le système lit directement, et il ne demande pas
le framework Samsung.**

Le service d'affichage AOSP lit une configuration par écran :

```
/vendor/etc/displays/display_id_<identifiant physique>.xml
```

lecteur : `com.android.server.display.DisplayDeviceConfig`.
L'identifiant du S20 est `4633128672291735937` : l'arbre LineageOS `x1s`
publie un fichier **de ce nom exact** (il n'y contient que le mapping de
densité). Ce n'est donc pas un nom inventé.

Les balises de la courbe sont celles du schéma AOSP
`services/core/xsd/display-device-config/display-device-config.xsd` (**certain**) :

```xml
<autoBrightness enable="true">
  <brighteningLightDebounceMillis>2000</brighteningLightDebounceMillis>
  <darkeningLightDebounceMillis>1000</darkeningLightDebounceMillis>
  <displayBrightnessMapping>
    <displayBrightnessPoint><lux>50</lux><nits>22</nits></displayBrightnessPoint>
  </displayBrightnessMapping>
</autoBrightness>
```

`lux` est un entier positif, `nits` un décimal, les points doivent être croissants
en lux. `displayBrightnessMapping` est le nom de balise des versions Android 12 à
17. La branche `main` d'AOSP la plus récente introduit un autre nom,
`luxToBrightnessMapping` ; si le journal d'un build ne lit pas notre bloc, c'est
la première chose à essayer, et la forme est :

```xml
<autoBrightness enable="true">
  <luxToBrightnessMapping>
    <map><point><first>50</first><second>22</second></point></map>
  </luxToBrightnessMapping>
</autoBrightness>
```

### 6.2 Ce qui est livré

| Fichier | Contenu |
|---|---|
| `hw/polish/brightness/display_id_4633128672291735937.xml` | 21 points, 0 → 200 000 lux, 2 → 1200 nits, plus les deux délais d'anti-clignotement |
| `hw/polish/brightness/curve.tsv` | la même table, éditable, avec la provenance et la procédure de calibration |

Le fichier **ne porte pas** de `densityMapping`. Si l'arbre du build en a déjà
un, `04 --apply` le garde et remplace seulement le bloc `autoBrightness`. Un
deuxième écrivain pour la densité ferait annuler un correctif par l'autre.

### 6.3 Ce qui est provisoire, et pourquoi

La lecture du fichier est **certaine** (schéma AOSP, identifiant de l'arbre
`x1s`). La **courbe** ne l'est pas : elle n'est pas mesurée.

Ce qui ancre la courbe :

- 2 nits : plancher lisible d'un écran AMOLED ;
- 400 nits : maximum manuel approximatif du panneau en blanc plein ;
- 1200 nits : pic publié par Samsung pour ce panneau, en haute luminosité ;
- la forme (raide entre 400 et 1200 lux) vient des échelles habituelles, pas
  d'une mesure ici.

Ce qui n'est pas fait, et qui doit l'être :

```sh
# après le flash : le service a-t-il lu le fichier ?
adb shell dumpsys display | grep -iE 'mDisplayBrightnessMapping|nits|autoBrightness'
adb logcat -b all | grep -iE 'DisplayDeviceConfig|display config'
```

`error while reading/parsing display config file` veut dire que le fichier est
rejeté et que `config.xml` reprend la main : la courbe n'a aucun effet, et le
démarrage n'est pas en danger. `04 --revert` remet l'état d'avant.

Calibration, si la courbe est lue mais mal réglée : éditer `curve.tsv`, réappliquer
sur un arbre neuf. La procédure détaillée est en tête du fichier `curve.tsv`.

### 6.4 Plan B, si le fichier est ignoré

Une **RRO sur `framework-res`** avec les tableaux AOSP
(`config_autoBrightnessLevels`, `config_autoBrightnessDisplayValuesNits`,
`config_screenBrightnessNits`). C'est ce que font les constructeurs quand ils
n'utilisent pas la configuration par écran. Cela demande que vivo marque ces
ressources *overlayable*, et c'est un autre overlay, donc un autre build.

Ce qui ne marchera pas, et qui est déjà écrit dans [`docs/DISPLAY.md`](DISPLAY.md) :
`SemDisplaySolutionManager` et la courbe One UI sont dans le framework Samsung,
absent ici. Aucun nœud `/sys/lcm/*` n'existe sur ce noyau.

### 6.5 Annuler

```sh
bash hw/polish/04-brightness.sh --tree out --revert
```

Si le kit avait remplacé un fichier, la sauvegarde revient. S'il l'avait créé,
le fichier est supprimé. Un fichier modifié depuis n'est pas touché.

---

## 7. Empreintes

`hw/polish/SHA256SUMS` couvre chaque fichier livré par ce travail.

```sh
cd hw/polish && bash verify-polish.sh      # relit SHA256SUMS
bash verify-polish.sh --tree out           # relit l'état écrit dans un arbre
```

Ce que cela prouve : les fichiers sont ceux qui ont été hachés, et un arbre
contient encore ce que le kit y a mis. Ce que cela ne prouve pas : qu'un
téléphone démarre, ni qu'un défaut est corrigé à l'écran.

---

## 8. Ce qui est prouvé sans téléphone, et ce qui reste incertain

### Prouvé sans téléphone

1. **La liste des correctifs ne touche pas les zones d'un autre chat** : aucune
   écriture dans `ci/`, `assets/`, `hw/boot/`.
2. **Les scripts sont en simulation par défaut**, écrivent avec `--apply`,
   annulent avec `--revert`, et enregistrent chaque écriture avec son SHA-256.
3. **Le retrait de `Vivo3rdAlgoService` est la méthode d'un port publié** de ce
   système, et il est réversible.
4. **Les balises de la courbe de luminosité existent** dans le schéma AOSP
   `display-device-config.xsd`, et le nom de fichier est celui que l'arbre du
   même modèle publie.
5. **Les valeurs de découpe sont celles de l'arbre Android 17 du même modèle**,
   pas une estimation.
6. **Le patch vibration conserve la chaîne de vérification du kit** : le DEX neuf
   est relu, la méthode est retrouvée dans le jarre final, le jarre passe
   `unzip -t` avec le même nombre d'entrées.
7. **Les empreintes des fichiers publiés sont vérifiables** et le sont dans la
   section 7.

### Incertain, et qui demande le téléphone

1. **La galerie cesse-t-elle de se figer** après le retrait ? Si un
   `<uses-library>` nomme le paquet, une erreur de `PackageManager` apparaîtra
   au démarrage. Échec borné, mais à constater.
2. **`getEffectId` existe-t-il sous ce nom** dans le `services.jar` vivo ? Le
   script s'arrête proprement s'il ne le trouve pas ; il ne devine pas.
3. **Le jarre patché est-il chargé** par le framework vivo (signature, verity,
   `dexopt`) ? Rien ne le dit sans flasher.
4. **`0` suffit-il pour le HAL Samsung** ? À constater au doigt, puis dans
   `dumpsys vibrator_manager`.
5. **Vivo ouvre-t-il `config_mainBuiltInDisplayCutout` à un overlay ?** Si non,
   `logcat` dira `not overlayable`, et il faudra patcher `framework-res.apk`.
6. **La barre vivo lit-elle la découpe du framework**, ou ses propres dimensions
   dans `SystemUI` ? Si elle lit les siennes, l'overlay seul ne suffira pas.
7. **La courbe est-elle lue**, et avec quel nom de balise, sur Android 17 ?
   `dumpsys display` et `logcat` répondent ; le plan B est décrit.
8. **La courbe elle-même** reste provisoire jusqu'à une mesure de lux et de
   nits sur ce panneau.
9. **La densité** (560 ou 640 dpi) n'est pas tranchée ici, et n'est pas touchée.
10. **Aucun démarrage n'a eu lieu.** Aucun de ces quatre correctifs n'est prouvé
    par un écran allumé.

---

## 9. Sources

1. AndGeek, « 深度解析：OriginOS 6 移植中的常见缺陷修复与底层优化指南 »,
   2026-07-16 : retrait de `Vivo3rdAlgoService`, `LogicalDisplayMapper` en
   `return-void`, `VibratorController.getEffectId` et `const/4 v3, 0x0`.
   <https://andgeek.jizhiku.net/archives/338>
2. LineageOS, arbre de périphérique du Galaxy S20, branche Android 17 :
   `android_device_samsung_x1s`, `lineage-24.0`,
   `rro_overlays/FrameworkResOverlayDevice/res/values/config.xml` (découpe),
   `configs/display/display_id_4633128672291735937.xml` (identifiant d'écran).
3. AOSP, `services/core/xsd/display-device-config/display-device-config.xsd` :
   schéma de la configuration par écran, balises `autoBrightness`,
   `displayBrightnessMapping`, `displayBrightnessPoint`, `lux`, `nits`.
4. AOSP, `services/core/java/com/android/server/display/DisplayDeviceConfig.java` :
   chemin `/vendor/etc/displays/`, lecture du mapping, retour à `config.xml` en
   cas d'erreur.
5. [`docs/DISPLAY.md`](DISPLAY.md) : chaîne d'affichage, ce que le `vendor`
   Samsung décide, ce qui reste cassé.
6. [`docs/BOOT-PATCHES.md`](BOOT-PATCHES.md) : le patch vibration, sa chaîne de
   contrôle et ce qu'elle ne prouve pas.
