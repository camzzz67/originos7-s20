# Interface : « À propos », flou, animations et fluidité

État au 2026-12-12. Tout ce qui suit sur
l'appareil est un plan, pas un résultat. Chaque affirmation porte une marque :

- **certain** : lu dans une source, un fichier ou un dump.
- **probable** : découle d'un fait certain, pas vu sur cet appareil.
- **à tester** : demande le téléphone.

Fichiers de travail : [`hw/ui/`](../hw/ui/README.md). Modèle SM-G980F /
SM-G981B, `x1s`, Exynos 990, Mali-G77 MP11, écran 1440x3200.

Ce document ne touche pas à `ci/`. Il dit ce qui doit y être ajouté, et par qui.

---

## 1. Ce qui est appliqué

Trois fichiers portent des lignes actives. Le reste est une procédure.

| Fichier | Lignes actives | Destination | Effet attendu |
|---|---|---|---|
| [`props/10-branding.prop`](../hw/ui/props/10-branding.prop) | 3 | `system/build.prop`, par le motif `patch_prop` de `ci/brand.sh` | nom commercial, processeur |
| [`props/10-anim.prop`](../hw/ui/props/10-anim.prop) | 2 | idem | flou autorisé, algorithme de flou |
| [`rro/settings/`](../hw/ui/rro/settings/README.md) | APK à compiler | `product/overlay/` | libellé « Ported by » |
| [`firstboot.sh`](../hw/ui/firstboot.sh) | réglages à chaud | aucun fichier | nom d'appareil, échelles d'animation |

Deux règles ont commandé ce choix.

1. **Ne pas doubler `ci/brand.sh`.** Il écrit déjà `ro.product.model=S20`,
   `ro.product.device=x1s`, `ro.build.display.id`, `ro.build.flavor` et les clés
   `ro.camzzz.*`. Deux writers pour une clé, et le gagnant dépend de l'ordre du
   build. `10-branding.prop` ne réécrit aucune de ces clés.
2. **Une ligne active seulement si un lecteur est nommé.** Une propriété que
   personne ne lit est une ligne morte qui fait croire que le travail est fait.

Aucune propriété interdite n'est touchée : ni `ro.build.fingerprint`, ni
`ro.build.version.sdk`, ni `ro.product.cpu.abilist*`, ni `ro.hardware`, ni
`ro.board.platform`, ni `ro.product.device`, ni `ro.product.name`, ni
`persist.*`, ni `ro.vivo.*`.

---

## 2. L'écran « À propos », ligne par ligne

L'ordre et la présence des lignes sont dans le code de l'app Paramètres. Un RRO
change le texte d'une ressource, **pas** l'ordre, **pas** l'existence d'une
ligne. C'est la contrainte qui décide de tout ce tableau.

| Ligne cible | Valeur | Source réelle sur ce port | Réglé par | État |
|---|---|---|---|---|
| Model | Galaxy S20 5G | `ro.product.marketname` ; `Build.MODEL` reste `S20` | prop active | à tester |
| Device name | Origin OS 7 | `Settings.Global.DEVICE_NAME`, pas une propriété | `firstboot.sh` | à tester |
| Processor | 2.73 GHz Exynos 990 Octa-core | `Build.SOC_MODEL` + `Build.SOC_MANUFACTURER` | prop active | à tester |
| RAM | 8 Go | `ActivityManager.MemoryInfo`, mesuré | rien | correct d'office |
| Phone storage | taille réelle | `StorageStatsManager`, mesuré | rien | correct d'office |
| Battery capacity | 4000 mAh | jauge à carburant, `BATTERY_PROP_CHARGE_FULL_DESIGN` | rien, ou RRO si c'est une chaîne | à tester |
| Ported by | camzzz - TikTok: flobrg59 | aucune propriété ; le crédit est la valeur de « Build number » | RRO qui renomme la ligne | à compiler |
| Version | Android 17 / OriginOS 7 | `ro.vivo.os.version` (interdit à l'écriture) | déjà posé par vivo | correct d'office |

### 2.1 Pourquoi pas une propriété pour tout

**Certain** côté AOSP : `Build.MODEL`, `Build.SOC_MODEL`, `Build.DISPLAY` et
`Build.SOC_MANUFACTURER` lisent des propriétés. `Settings.Global.DEVICE_NAME`
n'en est pas une : c'est une valeur de la base des réglages, écrite une fois.
La RAM, le stockage et la capacité de batterie sont **mesurés** au démarrage ;
aucune propriété ne les remplace.

**Probable** : l'app Paramètres de vivo lit en plus `ro.product.marketname` pour
la ligne du modèle, comme l'indique
[`docs/BRANDING.md`](BRANDING.md). C'est la seule clé qui donne le nom
commercial sans casser `ro.product.model=S20`, que l'installateur et
`docs/STATUS.md` utilisent.

### 2.2 Le processeur

`ro.soc.manufacturer=Samsung` et
`ro.soc.model=2.73 GHz Exynos 990 Octa-core`. AOSP joint les deux valeurs, donc
la ligne peut afficher `Samsung 2.73 GHz Exynos 990 Octa-core`. Le préfixe est
un défaut d'affichage, pas un défaut de valeur. Si la ligne exacte compte plus
que tout, retirer la ligne `manufacturer` et regarder : beaucoup de builds vivo
affichent `ro.soc.model` seul.

2.73 GHz est le clock réel du cœur Cortex-A76 principal de l'Exynos 990. Ce
n'est pas un chiffre inventé, et ce n'est pas lié à l'overclock du dossier
`kernel/`, qui est un autre sujet.

### 2.3 La capacité de batterie

La jauge du S20 rapporte déjà 4000 mAh. Il n'y a donc rien à falsifier : la
ligne est juste sans propriété. Une propriété inventée pour cette valeur
n'aurait aucun lecteur. Si l'interface vivo affiche un nombre figé écrit dans
une ressource, le RRO peut le remplacer : c'est le seul cas où ce dossier y
touche, et le nom de la ressource se lit avec `probe.sh`.

Vérifier le chiffre réel :

```sh
adb shell dumpsys batterystats | grep -iE "capacity|charge full"
adb shell dumpsys battery
```

### 2.4 Le crédit

« Ported by camzzz - TikTok: flobrg59 » n'a pas de support en propriété. La
ligne existe déjà, sous un autre nom : `ro.build.display.id` vaut
`Origin OS 7 for S20 by camzzz | TikTok: flobrg59` et s'affiche dans la ligne
« Numéro de build ». Le RRO renomme cette ligne en « Ported by ». Le crédit
devient sa propre ligne, à la même place, et rien n'est falsifié.

Si vivo n'autorise pas le remplacement de la ressource (`not overlayable`), le
crédit reste visible dans « Numéro de build ». C'est acceptable, et c'est
mieux qu'un libellé ajouté par une app tierce.

---

## 3. Le flou

### 3.1 La chaîne, en trois étages

| Étage | Rôle | Origine |
|---|---|---|
| 1 | `RenderEngine` de SurfaceFlinger dessine le flou | `system` vivo, chemins AOSP |
| 2 | l'UI demande une zone de flou (`SurfaceControl` et fenêtre) | SystemUI, launcher, recents vivo |
| 3 | le composer Samsung compose l'image finale | `vendor` ArtisanROM |

**Certain** (source AOSP, Android 12 à 17) : SurfaceFlinger lit
`ro.surface_flinger.supports_background_blur` au démarrage et stocke
`mSupportsBlur`. À 0, une demande de flou est ignorée. La valeur par défaut est
0. C'est pour cela que la ligne est active dans `10-anim.prop`.

**Certain** aussi : le flou est calculé par le GPU, dans le `RenderEngine`, pas
par le composer Samsung. Le défaut par défaut est l'algorithme de Kawase, une
version à deux passes, moins chère qu'un gaussien complet. La propriété
`debug.renderengine.blur_algorithm=kawase2` fixe ce choix si le défaut du vendor
est `gaussian`.

### 3.2 Ce qui dépend du vendor Samsung

| Élément | Dépendance | Conséquence si absent |
|---|---|---|
| panneau et modes | table du DDIC, publiée par `hwcomposer.exynos990` | pas de 120 Hz hors FHD |
| composition GPU | le composer doit accepter une couche composée par le GPU | une couche floutée reste en composition client : plus de GPU, plus de courant |
| luminosité, couleurs | `setDisplayBrightness`, `persist.sys.sf.native_mode` | indépendant du flou |

Le flou **ne demande pas** une fonction du composer : il demande un chemin GPU.
Le `vendor` Samsung le fournit. Le prix est une composition client à chaque
image, donc un coût qui ne disparaît pas quand l'écran est statique.

### 3.3 Ce qui dépend du framework vivo

| Élément | Pourquoi c'est vivo | Notre levier |
|---|---|---|
| SurfaceFlinger compilé avec le flou | c'est le binaire vivo | la propriété, rien de plus |
| SystemUI qui demande le flou du panneau | code vivo | aucun, sauf patch smali |
| centre de contrôle et recents | code vivo | aucun |
| réglage « effet de flou » dans Paramètres | service vivo | aucun |

Conséquence honnête : **notre propriété autorise le flou, elle ne le crée pas.**
Si l'UI vivo ne demande aucune zone floue, l'écran ne change pas d'un pixel. Et
la clé vivo qui piloterait son propre effet de flou n'est pas connue : elle
n'est ni dans les dumps publics ni dans ce dépôt. Ne pas en inventer une.

### 3.4 Ce qui ne peut pas marcher

1. **Le flou par les nœuds vivo** (`/sys/lcm/*`, moteur de couleur et de flou
   vivo) : les nœuds du noyau vivo n'existent pas dans le noyau Samsung.
2. **Le flou de One UI** : il est dans le framework Samsung, absent ici.
3. **Un flou ajouté par une app tierce** : c'est une capture d'écran floue, pas
   une composition. Le résultat est figé et coûte plus cher.
4. **Le flou derrière les recents si vivo dessine une image fixe** : aucune
   propriété ne transforme une image fixe en flou vivant.
5. **Le flou dans les apps qui ne le demandent pas** : il n'y a pas de flou
   global, par conception dans Android.

### 3.5 Vérifier que le flou ne détruit pas les performances

Le flou est une passe GPU plein écran par image. À 120 Hz, le budget d'une
image est de 8,3 ms, pas 16,7 ms. Sur un Mali-G77 MP11 de 2020, c'est
exactement le cas où la marge disparaît. Aucun chiffre n'est annoncé ici : il
faut le mesurer, dans cet ordre.

```sh
# A. référence : sans flou
#    commenter ro.surface_flinger.supports_background_blur dans 10-anim.prop,
#    flasher, puis :
bash hw/ui/perf/gfxinfo.sh com.android.systemui A-no-blur-60s 30
bash hw/ui/perf/gfxinfo.sh com.android.settings  A-no-blur-settings 20

# B. flou activé
#    ligne réactivée, flash, puis les mêmes commandes, mêmes gestes :
bash hw/ui/perf/gfxinfo.sh com.android.systemui B-blur-60s 30
bash hw/ui/perf/gfxinfo.sh com.android.settings  B-blur-settings 20

# C. flou et 120 Hz
adb shell settings put system peak_refresh_rate 120.0
adb shell settings put system min_refresh_rate 120.0
bash hw/ui/perf/gfxinfo.sh com.android.systemui C-blur-120s 30
```

Règle de décision, à appliquer telle quelle :

| Mesure | Verdict | Action |
|---|---|---|
| p99 < 33 ms, images lentes < 5 % | le flou tient | garder |
| p99 < 33 ms en 60 Hz, p99 > 50 ms en 120 Hz | le 120 Hz ne tient pas avec le flou | choisir : flou à 60, ou 120 sans flou |
| images lentes > 10 %, ou une image > 100 ms | le flou casse l'UI | désactiver le flou |
| chute de batterie visible et téléphone chaud | le GPU travaille trop | désactiver, ou essayer `ro.sf.blurs_are_expensive=1` |

Mesurer aussi la température et le courant, sinon le résultat n'est pas
comparable :

```sh
adb shell dumpsys thermalservice | grep -iE "temperature|status" | head
adb shell dumpsys battery | grep -iE "level|temperature"
```

---

## 4. Les animations

Le cahier des charges parle de `animation_duration_scale`. **Cette clé n'existe
pas.** Les trois clés réelles sont, et elles sont des réglages, pas des
propriétés :

| Clé (`Settings.Global`) | Ce qu'elle change |
|---|---|
| `window_animation_scale` | ouverture et fermeture des fenêtres |
| `transition_animation_scale` | passage d'une activité à une autre |
| `animator_duration_scale` | animations de vues et d'objets |

Méthode : laisser 1.0 pour le premier démarrage, mesurer, puis passer à 0.75 et
mesurer les mêmes gestes. Une échelle plus basse ne change pas le nombre
d'images par seconde : elle raccourcit l'animation, donc elle réduit la fenêtre
où une saccade peut se voir. C'est de la fluidité perçue, pas mesurée. En
dessous de 0.5, l'interface paraît cassée.

```sh
bash hw/ui/firstboot.sh --scale 0.75 --dry-run   # voir d'abord
bash hw/ui/firstboot.sh --scale 0.75             # appliquer
bash hw/ui/firstboot.sh --scale 1.0              # revenir au stock
```

---

## 5. La fluidité

### 5.1 Ce qui est certain, et déjà en place

- `debug.sf.enable_gl_backpressure` vaut `true` par défaut depuis Android 14 :
  inutile de l'écrire, l'ajouter ne change rien.
- `debug.sf.luma_sampling` et `debug.sf.predict_hwc_composition_strategy` sont
  déjà à leur valeur utile.
- Le dégraissage de `system` retire déjà les apps vivo lourdes
  ([`ci/debloat.txt`](../ci/debloat.txt)). Les services restants sont peu
  nombreux.

### 5.2 zram

zram est un périphérique bloc du **noyau**. Il faut `CONFIG_ZRAM` et un
compresseur dans le noyau d'ArtisanROM, et rien dans l'image système ne
l'active au démarrage. Le script ne promet donc rien : il lit, puis il teste.

```sh
bash hw/ui/perf/zram.sh status     # zram présent ? swap déjà actif ?
bash hw/ui/perf/zram.sh enable     # taille = moitié de la RAM, lz4, jusqu'au reboot
bash hw/ui/perf/zram.sh disable
```

Ce que zram fait vraiment : il échange de la mémoire compressée au lieu de tuer
une app. Il ne rend rien plus rapide ; il déplace le coût vers le CPU. Sur
8 Go, l'intérêt est faible, et le réveil d'une app compressée est visible.
**Ne pas rendre permanent avant une mesure qui montre un gain.** Rendre
permanent demande un service `init` ou un script `post-fs-data`, donc une
décision du chat qui possède `ci/` et `vendor`.

### 5.3 Gestionnaire de mémoire

Ne pas toucher aux propriétés `ro.lmk.*`. Avec 8 Go, le réglage par défaut
d'Android est correct, et un mauvais réglage donne des morts d'app en rafale ou
des réveils lents. Le seul travail utile est de retirer les services qui
consomment, pas de déplacer le seuil.

### 5.4 Services vivo

Ordre de prudence, tiré de [`docs/DEBLOAT.md`](DEBLOAT.md) :

| Élément | Action | Pourquoi |
|---|---|---|
| apps déjà retirées par `ci/debloat.txt` | rien | elles ne sont plus là |
| `com.vivo.pushservice`, `com.vivo.vms` | **bloquer le réseau**, ne pas désactiver | des apps tierces comptent dessus pour le push |
| `com.vivo.easyshare` | garder | transfert de fichiers utilisé par le port |
| compte BBK, gestion d'alimentation, Bluetooth, installateur | garder | démarrage et fonctions de base |
| un service vivo repéré dans `dumpsys cpuinfo` | désactiver **par son nom**, tester, redémarrer | un service désactivé qui logue une erreur coûte plus qu'il n'économise |

```sh
bash hw/ui/perf/vivo-trim.sh audit
bash hw/ui/perf/vivo-trim.sh disable com.vivo.exemple
```

Le script refuse les paquets de la liste « à garder » et ne désactive rien sans
un nom explicite.

### 5.5 Ce qu'on ne peut pas promettre

- **Ce port ne sera pas plus fluide qu'une ROM légère.** Une ROM AOSP allégée
  comme Evolution X n'embarque ni le `system_server` vivo, ni ses services, ni
  ses animations. Ici, le framework est celui d'un téléphone vivo récent posé
  sur un `vendor` Samsung de 2020. Le démarrage à froid sera probablement plus
  lent, et certaines animations vivo seront plus lourdes qu'une animation AOSP.
- **Le flou et le 120 Hz se disputent le GPU.** Activer les deux ensemble est
  le cas le plus cher pour un Mali-G77 MP11, et l'Exynos 990 chauffe : la
  fréquence baisse, et la fluidité baisse avec elle.
- **Rien n'est mesuré ici.** Les seuls chiffres valables seront ceux de
  `perf/gfxinfo.sh` sur ce téléphone.

Ce qui peut être promis : moins de sources de saccade, un flou réglable,
mesures avant/après comparables, et aucune propriété qui casse le démarrage.

---

## 6. Ce qui restera impossible

1. **Ajouter une ligne** dans « À propos » : un RRO ne crée pas de préférence.
   Une ligne peut être renommée, pas ajoutée.
2. **Changer l'ordre** des lignes : il est dans le code de l'app.
3. **Falsifier la RAM ou le stockage** : mesurés, pas déclarés.
4. **Imposer un flou** que l'UI vivo ne demande pas.
5. **Réparer le flou vivo par les nœuds `/sys/lcm/*`** : nœuds du noyau vivo.
6. **Retrouver le flou de One UI** : il est dans le framework Samsung.
7. **Avoir 1440x3200 en 120 Hz** : le mode n'existe pas (voir
   [`docs/DISPLAY.md`](DISPLAY.md) section 6).
8. **Garantir une fluidité supérieure à une ROM AOSP légère.**

---

## 7. Comment mesurer la fluidité sur l'appareil

### 7.1 Préparation

Même téléphone, même build, même luminosité, même taux, **pas en charge**,
10 minutes après le démarrage, aucune app en arrière-plan sauf celle du test.
Noter : build, taux réel, luminosité, température de batterie.

### 7.2 Gestes fixes

Pour que deux runs se comparent, le geste doit être identique. Trois gestes,
chacun 3 fois :

1. tirer le panneau de notifications et le refermer ;
2. ouvrir le centre de contrôle et le fermer ;
3. ouvrir les apps récentes, glisser entre deux apps, revenir.

Utiliser `gfxinfo.sh` sans durée : le script attend la fin du geste, donc le
run s'arrête quand le geste s'arrête.

### 7.3 Commandes

```sh
# latence d'image, résumé et centiles
bash hw/ui/perf/gfxinfo.sh com.android.systemui before
bash hw/ui/perf/gfxinfo.sh com.android.settings  before-settings

# brut, à la main si besoin
adb shell dumpsys gfxinfo com.android.settings reset
# ... gestes ...
adb shell dumpsys gfxinfo com.android.settings framestats > framestats.txt
adb shell dumpsys gfxinfo com.android.settings | grep -iE "Janky|50th|90th|95th|99th"

# taux réel, pas le réglage
adb shell dumpsys SurfaceFlinger | grep -iE "refresh|fps"

# images par seconde d'une couche, quand SF publie la latence
adb shell dumpsys SurfaceFlinger --latency "SurfaceView[com.android.settings]"

# pression mémoire et swap
adb shell cat /proc/pressure/memory
adb shell cat /proc/swaps
```

`dumpsys gfxinfo` mesure le **thread d'UI** d'une app HWUI. Il ne voit pas le
travail du composer, ni une app qui dessine en natif, ni le flou que
SurfaceFlinger calcule pour une autre couche. Pour le flou, la mesure qui
compte est l'écart entre le run A et le run B, à gestes égaux, plus la
température et le courant.

Images par seconde à la main : `adb shell dumpsys SurfaceFlinger --latency`
donne 128 horodatages ; 128 images sur la durée totale donnent le taux moyen.
Un taux moyen de 58 à 60 en 60 Hz est normal ; un taux de 45 sur un geste
court signale des images sautées.

### 7.4 Seuils

| Indicateur | Correct | À corriger |
|---|---|---|
| images lentes (`Janky frames`) | < 5 % | > 10 % |
| p99 | < 33 ms | > 50 ms |
| image la plus lente | < 100 ms | > 150 ms |
| chute de taux pendant un geste | < 5 images | > 15 images |

### 7.5 Tableau à remplir

| Run | Taux | Luminosité | Gestes | p50 | p99 | images lentes | Temp. | Verdict |
|---|---|---|---|---|---|---|---|---|
| A, sans flou, 60 Hz | | | 3x3 | | | | | |
| B, flou, 60 Hz | | | 3x3 | | | | | |
| C, flou, 120 Hz | | | 3x3 | | | | | |
| D, flou + échelles 0.75 | | | 3x3 | | | | | |

Un tableau vide vaut mieux qu'un chiffre inventé.

---

## 8. Ce qu'il faut appliquer dans le build

Section à copier dans le chat qui possède `ci/`. Ce dépôt ne modifie pas `ci/`.

| # | Fichier | Contenu | Destination |
|---|---|---|---|
| 1 | `hw/ui/props/10-branding.prop` | 3 lignes actives | `system/build.prop`, motif `patch_prop` |
| 2 | `hw/ui/props/10-anim.prop` | 2 lignes actives | idem |
| 3 | `hw/ui/rro/settings/` | APK compilé, signé | `product/overlay/`, 0644, root:root |
| 4 | `hw/ui/firstboot.sh` | réglages à chaud | après le premier démarrage |

Ordre conseillé : un run sans rien, le probe, puis une ligne à la fois. Un nom
d'appareil et une propriété dans le même build, et on ne sait plus lequel a
cassé quoi.

---

## 9. Prochaine action concrète

1. Flasher le zip actuel, atteindre le premier démarrage.
2. `bash hw/ui/rro/settings/probe.sh` : lire `01b-package-name.txt`,
   `02b-candidates.txt`, `03-overlayable.txt`, `05-blur.txt`.
   - la ressource « build_number » existe et est *overlayable* : compiler le RRO ;
   - elle n'existe pas : corriger le nom avant de compiler, sinon l'overlay
     s'installe et ne change rien ;
   - `blur` absent de `dumpsys SurfaceFlinger` : le flou n'est pas compilé dans
     le SurfaceFlinger vivo, et aucune propriété n'y changera rien.
3. `bash hw/ui/perf/gfxinfo.sh com.android.systemui A-no-blur 0`, puis activer
   le flou et refaire. C'est la seule réponse valable à « le flou tient-il sur
   un Exynos 990 ».
4. `bash hw/ui/firstboot.sh` pour le nom d'appareil, puis relire « À propos ».
5. Écrire les résultats dans [`docs/STATUS.md`](STATUS.md) et
   [`docs/FEATURES.md`](FEATURES.md). Ce document ne les remplace pas.
