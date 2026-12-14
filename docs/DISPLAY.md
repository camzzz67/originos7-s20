# Écran : 120 Hz, luminosité, couleurs, AOD et réveil

État au 2026-12-12. Tout ce qui suit sur l'appareil est un plan, pas un
résultat.

Ce document répond à cinq questions : ce qui décide du taux de rafraîchissement,
comment régler luminosité, couleurs et échelle, pourquoi l'AOD est séparé en deux
services, ce qui dépend du `vendor` pour le réveil et la proximité, et ce qui
reste cassé. Chaque affirmation porte une marque :

- **certain** : lu dans une source, un fichier ou un dump.
- **probable** : découle d'un fait certain, pas vu sur cet appareil.
- **à tester** : demande le téléphone.

Fichiers de travail : [`hw/display/`](../hw/display/README.md).

---

## 1. La chaîne d'affichage dans ce port

Cinq étages. Les trois premiers sont Samsung, les deux derniers vivo.

| Étage | Composant | Origine | Rôle |
|---|---|---|---|
| 1 | panneau + DDIC | matériel | sa table de modes fixe ce qui existe physiquement |
| 2 | `hwcomposer.exynos990`, `libexynosdisplay.so` | `vendor` ArtisanROM | publie la liste des modes, applique le mode, règle le rétroéclairage |
| 3 | `/vendor/bin/hw/…composer…`, `manifest.xml` | `vendor` ArtisanROM | déclare le composer (HIDL `android.hardware.graphics.composer`) |
| 4 | `SurfaceFlinger`, `DisplayManager`, `DisplayModeDirector` | `system` vivo | choisit un mode dans la liste, compose l'image |
| 5 | app Paramètres, `rms`, `SystemUI` | `system` vivo | boutons et votes de l'utilisateur |

La règle qui commande tout le reste : **l'étage 4 ne peut choisir qu'un mode de
l'étage 2.** Une propriété, une ressource ou un réglage ne crée pas un mode. Si
le mode 1080x2400@120 n'est pas dans la liste du composer, aucun réglage ne
l'ajoute.

Le corollaire est plus utile encore : si l'étage 4 est vivo et l'étage 2 Samsung,
le pont se fait par l'interface **AOSP** `IComposer`, pas par une interface vivo.
Cette interface est standard. C'est pour cela que l'écran a une chance sérieuse,
à la différence de l'empreinte ou de l'app caméra.

---

## 2. Le 120 Hz

### 2.1 Ce que décide le `vendor` Samsung

Trois faits, dans cet ordre d'autorité.

**a. La table du panneau.** Le panneau du SM-G980F est un **Samsung S6E3HAB
« hubble1 »**, identifiant panneau `81 01 03` (variante d'oscillateur
96,5 MHz). Sa table VRR ne liste le 120 Hz, en région d'horloge haute vitesse
(HS), **qu'en 1080x2400 et en 720x1600**. En 1440x3200 les modes les plus
rapides sont **60, 52 et 48 NS** (vitesse normale).

Sources, dans l'ordre d'autorité :

1. **Noyau vendor Samsung** : la table est dans
   `drivers/video/fbdev/exynos/panel/s6e3hab/s6e3hab_hubble1_a3_s0_panel.h`.
   Le nom du fichier, l'identifiant panneau et la variante d'oscillateur ont été
   relevés sur un SM-G980F réel par le projet *Jesvi* (portage iOS, dossier
   `docs/devices/x1slte/display.md`, 2026-11), qui a aussi mesuré le 120 Hz à
   l'écran en 1080x2400 et en 720x1600. **Certain.**
2. **Samsung** l'écrit publiquement : « 120 Hz n'est pas disponible en WQHD+,
   le taux retombe à 60 Hz ». **Certain.**
3. Nos propres dumps n'existent pas encore : rien n'a été lu sur *notre*
   appareil. La table ci-dessous est donc la table attendue, pas la nôtre. Le
   script [`verify/display-verify.sh`](../hw/display/verify/display-verify.sh)
   la remplace par la vraie en une commande.

Conséquence à retenir : sur ce panneau, **120 Hz n'est pas un réglage de taux,
c'est un changement de résolution**. Les deux vont ensemble ou pas du tout.

**b. La liste des modes du composer.** Relevé par `dumpsys display` sur un S20
sous One UI (2020-03), dix modes. Ce sont les dix modes de la table du panneau,
dans l'ordre du driver :

| id | taille | taux | type |
|---|---|---|---|
| 1 | 1440x3200 | 60 | NS |
| 2 | 1440x3200 | 48 | NS |
| 3 | 1080x2400 | 120 | HS |
| 4 | 1080x2400 | 96 | HS |
| 5 | 1080x2400 | 60 | NS |
| 6 | 1080x2400 | 48 | NS |
| 7 | 720x1600 | 120 | HS |
| 8 | 720x1600 | 96 | HS |
| 9 | 720x1600 | 60 | NS |
| 10 | 720x1600 | 48 | NS |

**Probable** pour notre build : les identifiants sont attribués par le HWC
Samsung, pas par Android, et peuvent différer. Le script
[`display-probe.sh`](../hw/display/probe/display-probe.sh) et
[`verify/display-verify.sh`](../hw/display/verify/display-verify.sh) relèvent la
vraie liste. La table de référence, avec une colonne source par ligne, est
[`configs/modes.tsv`](../hw/display/configs/modes.tsv) : elle est remplie, plus
un gabarit.

**c. Le fichier `floating_feature.xml`.** Les clés
`SEC_FLOATING_FEATURE_LCD_CONFIG_HFR_*` décrivent le HFR, mais **leur lecteur est
le framework Samsung** (`SemFloatingFeature`). Il est absent de cette ROM : les
modifier ne change rien. Détail et valeurs :
[`configs/floating_feature.md`](../hw/display/configs/floating_feature.md).

### 2.2 Ce que décide le framework vivo

Deux couches, et elles se disputent la priorité.

**a. AOSP `DisplayModeDirector`.** Il collecte des *votes* : taux minimal et
maximal demandés par les apps, réglage utilisateur, mode préféré, puis choisit un
mode de la liste du composer. Les clés utiles :

| Clé | Type | Effet |
|---|---|---|
| `peak_refresh_rate` | `Settings.System`, flottant | taux maximal autorisé |
| `min_refresh_rate` | `Settings.System`, flottant | taux minimal ; égal à `peak` = taux fixe |
| `match_content_frame_rate` | politique SF | adaptation au contenu (vidéo 24/48) |

**Certain** (clés AOSP, `Settings.java`, présentes jusqu'à Android 17).

**b. Le service `rms` de vivo.** OriginOS ne se contente pas d'AOSP : un service
de taux de rafraîchissement tourne dans `system_server`
(`com.vivo.services.rrm.RefreshRateAdjuster`, dans `vivo-services.jar`), alimenté
par `com.vivo.rms.common.RefreshRateRequester` par binder. Il pose ses propres
votes, avec des priorités et des « config bits » (par exemple le bit qui coupe la
gradation DC). **Probable** : le nom et le chemin viennent d'un outillage
communautaire sur OriginOS, pas d'une lecture de notre image X500.

Conséquence pratique, et c'est le piège de ce port : **un vote `rms` de priorité
haute peut ignorer `peak_refresh_rate`.** Le réglage AOSP peut être accepté par
le framework et écrasé une seconde plus tard par vivo. C'est pour cela que le
plan de test demande un redémarrage puis une relecture, pas seulement un
`settings put`.

### 2.3 Forcer le 120 Hz : par propriété, par réglage, par le bas

Par ordre d'autorité réelle. Les trois premières lignes sont à essayer dans cet
ordre.

| Moyen | Commande | Portée | Risque |
|---|---|---|---|
| mode préféré (AOSP) | `cmd display set-user-preferred-display-mode 1080 2400 120` | choisi pour la session, perdu au redémarrage | faible, réversible |
| bornes de taux | `settings put system peak_refresh_rate 120.0` + `min_refresh_rate 120.0` | persistant, mais un vote vivo peut l'emporter | faible |
| SurfaceFlinger | `service call SurfaceFlinger 1035 i32 3` | force le mode 3 | **moyen** : après cet appel, SurfaceFlinger ignore les demandes de DisplayManager jusqu'au redémarrage |
| noyau (root) | `echo <index> > /sys/class/panel_drv/panel_drv_0/display_mode` | direct, hors framework | **élevé** : mauvais index = écran noir, à revalider à chaque build |
| propriété de build | voir ci-dessous | au démarrage | faible, une seule valeur |

**Ce qu'une propriété peut faire, et ce qu'elle ne peut pas.** Aucune propriété
Samsung ne met le panneau à 120 Hz : le mode se choisit à l'exécution. Une
propriété de build peut seulement changer ce que le framework *propose* :

- `ro.surface_flinger.enable_frame_rate_override=true` : autorise une app à
  demander un taux par `Surface.setFrameRate`. **Certain** dans AOSP. Sur
  Android 12+ la fonction est déjà active par défaut : la ligne n'ajoute rien.
- `persist.vivo.phone.fps_max` : clé réellement présente dans un `build.prop`
  vivo (dump Funtouch 12 : `fps_max=60`, `fps_default=1`, `screen_size=60`).
  **Certain** pour le nom, **non vérifié** pour l'effet sur OriginOS 7 : c'est le
  meilleur candidat côté vivo, pas une garantie. Les valeurs du dump viennent
  d'un téléphone MTK d'entrée de gamme : ne pas les recopier.
- `config_defaultPeakRefreshRate` : une **ressource** de `framework-res.apk`, pas
  une propriété. `120` y est la bonne valeur, à condition de pouvoir remplacer la
  ressource (RRO si vivo la marque *overlayable*, sinon patch de l'APK).
  Voir [`configs/framework-res.md`](../hw/display/configs/framework-res.md).

**Le plus honnête :** le chemin qui a une chance de tenir est
`peak/min_refresh_rate` à 120 plus un mode 1080x2400 choisi, et une vérification
après redémarrage. Si `rms` reprend la main, il faut patcher le framework vivo —
du smali sur un jar signé, à refaire à chaque build. Ce n'est pas dans ce dossier.

### 2.4 Ce qui casse si le framework vivo ne parle pas au HAL Samsung

Cinq pannes distinctes, avec leur symptôme. C'est la liste à garder sous la main
pendant le premier démarrage.

| Panne | Cause | Symptôme | Où le voir |
|---|---|---|---|
| liste de modes vide | composer non déclaré, VINTF, SELinux | écran noir après le logo, ou 60 Hz unique | `01-modes.txt`, `10-hal.txt` |
| mode demandé inexistant | IDs Samsung différents de ceux écrits dans un script | `setActiveConfig` échoue, taux inchangé | `01c-dumpsys-display.txt` |
| votes vivo sur des config bits absents | `rms` attend des modes que l'Exynos 990 n'annonce pas | taux bloqué à 60, messages d'erreur répétés | `11-errors.txt` |
| bascule HS/NS instable | le panneau change de région d'horloge | scintillement, neige, écran figé jusqu'au verrouillage | test visuel |
| AOD en 60 NS | AOD force la région AID/60 | retour à 60 Hz après chaque AOD | test visuel + `08-aod-doze.txt` |

Deux points de méthode :

1. Un écran qui s'allume à 60 Hz ne prouve pas que le 120 Hz est cassé. Il
   prouve que le framework n'a pas demandé le mode. La liste des modes tranche.
2. Un seul changement par build. Un mode et une densité
   ensemble, et on ne sait plus lequel a cassé l'affichage.

### 2.5 Forcer la résolution FHD : la seule voie vers 120 Hz

Sur ce modèle le 120 Hz n'existe qu'en FHD (1080x2400) ou en HD+ (720x1600). Il
faut donc deux choses, et il ne faut pas les confondre :

1. **Le mode du panneau** : `cmd display set-user-preferred-display-mode 1080 2400 120`,
   ou le mode par identifiant via le HWC. C'est ce qui change la résolution réelle
   et active le 120 Hz.
2. **La taille de rendu** : `wm size 1080x2400`. Ce n'est pas la même chose :
   `wm size` change la taille logique du rendu, pas le mode du panneau, et
   n'active aucun taux. Il sert si le framework vivo compose en 1440 alors que le
   panneau est en 1080, ce qui donne une image redimensionnée et un tactile
   légèrement décalé.

Puis la densité, sinon l'interface est trop grande ou trop petite :
1080 px de large demandent 420 dpi pour environ 411 dp. Voir §3.4.

### 2.6 Forcer le FHD 120 Hz au démarrage : le service

Quatre fichiers dans [`hw/display/force/`](../hw/display/force/), un service
lancé par init après `sys.boot_completed`.

| Fichier | Destination | Rôle |
|---|---|---|
| `force/originos-display.rc` | `/product/etc/init/` | déclare le service `originos-display`, `oneshot`, `disabled`, démarré par `on property:sys.boot_completed=1` |
| `force/originos-display.sh` | `/product/bin/` | le script : lit les modes, applique, surveille, retombe à 60 Hz si besoin |
| `force/sepolicy/originos_display.te` | politique vendor, **pas dans l'image** | domaine `originos_display` du service ; sans lui, init refuse le `seclabel`. Où le brancher : §8.2 |
| `force/file_contexts.add` | `file_contexts` du produit | les deux lignes d'étiquette `product_file` des fichiers ci-dessus |
| `force/install.sh` | — | installe les deux premiers avec mode et propriétaire exacts, vérifie, et imprime le récapitulatif de l'image |

**Ce que fait le script, dans l'ordre.**

1. Il lit la liste des modes que le composer publie (`dumpsys display`). C'est
   la seule vérité : ni propriété ni réglage n'ajoutent un mode.
2. Si `1080x2400` à 120 Hz n'y est pas, il s'arrête et laisse 60 Hz. Statut
   `no_120_mode`. Inutile d'insister : le problème est côté `vendor`.
3. Sinon il applique : `peak_refresh_rate` et `min_refresh_rate` à `120.0`, puis
   le mode préféré AOSP (`set-user-preferred-display-mode 1080 2400 120`, avec
   repli sur l'identifiant du mode). Il relit le mode actif. L'identifiant est
   **lu** dans la liste, jamais codé en dur : le HWC l'attribue.
4. Il surveille 90 s, un contrôle toutes les 5 s. C'est la partie qui répond au
   service `rms` de vivo : si le taux retombe, chaque dérive est journalisée et
   réappliquée, 8 fois au maximum.
5. Si le mode n'est **jamais** accepté, ou si les 8 écritures sont épuisées, il
   revient à 60 Hz (`clear-user-preferred-display-mode`, bornes à `60.0`) et
   s'arrête. Statut `fallback_60`. Mieux vaut un écran à 60 Hz qu'une boucle de
   bascule ou un mode à moitié appliqué.

**Idempotent.** Chaque étape relit l'état avant d'agir. Une deuxième exécution
écrit les mêmes valeurs, voit le bon mode déjà actif et ne change rien. Un
verrou dans `/data/local/tmp/originos-display/running` empêche deux instances.
Le script sort `0` sur tous les chemins : une panne ici ne doit jamais bloquer
le démarrage.

**Journalisation.** `adb logcat -s OriginDisplay` et
`/data/local/tmp/originos-display/display.log`. L'état final est dans
`/data/local/tmp/originos-display/state.txt` et dans les propriétés :

| Propriété | Valeur |
|---|---|
| `persist.sys.originos_display.status` | `ok`, `fallback_60`, `no_120_mode`, `disabled`, `skipped` |
| `persist.sys.originos_display.actions` | nombre d'écritures de mode pendant ce démarrage |
| `persist.sys.originos_display.enable` | `0` = interrupteur d'arrêt, vide = actif |

**Pourquoi un service et pas deux lignes dans le `.rc`.** Le mode se choisit par
le framework (`cmd display`, `settings put`), donc il faut un shell. Et il faut
une boucle avec délai pour voir une reprise en main par `rms` : `write` et
`setprop` dans un `.rc` ne savent pas attendre 5 s et redécider.

**Ce que ce mécanisme ne peut pas faire.** Il ne patch pas le framework vivo. Si
`rms` rejette le mode à chaque cycle, le résultat est un journal qui dit
combien de fois il a fallu réappliquer, et un écran qui reste à 120 Hz grâce aux
réappliques. Un `rms` qui gagne après la fin des 90 s de surveillance n'est pas
couvert : c'est ce que le test `--reboot` du vérificateur mesure, et ce qui
décidera s'il faut un second passage plus tard, ou un patch de framework.

### 2.7 Vérifier en une commande

```sh
bash hw/display/verify/display-verify.sh          # état maintenant
bash hw/display/verify/display-verify.sh --reboot # + est-ce que ça tient
```

Il répond aux quatre questions de la demande, dans cet ordre :

1. **modes disponibles** : la table du composer, l'identifiant du mode cible
   marqué `<- FHD 120 Hz, the target`, et le mode actif marqué `(active)` ;
2. **mode courant** : identifiant, taille, taux annoncé, plus le nœud noyau
   `/sys/class/panel_drv/panel_drv_0/display_mode` s'il existe ;
3. **fréquence réelle mesurée** : SurfaceFlinger garde les 128 derniers
   horodatages de présentation de chaque couche. Le script en lit trois séries à
   une seconde d'intervalle et prend la **médiane de l'intervalle entre deux
   images présentées**. 8,33 ms = 120 Hz, 16,67 ms = 60 Hz. Ce n'est pas la
   valeur annoncée par le framework : c'est la cadence réelle des images
   présentées. Le script affiche les deux, et dit laquelle il a mesurée ;
4. **tenue après redémarrage** : `--reboot` enregistre l'état, redémarre,
   attend la fin de la boucle de surveillance du service (jusqu'à 120 s), remesure
   et compare. Il imprime `HELD` ou `NOT HELD` et sort `5` si le mode a lâché.

Options : `--no-input` (le script n'envoie aucun geste : par défaut il peut faire
un petit balayage si l'écran est resté immobile, pour avoir des images fraîches),
`--out DIR` (dossier de sortie, `display-report/` par défaut). Codes de sortie :
`0` rapport produit, `2` pas d'`adb`, `3` pas d'appareil, `4` pas de mesure
avant/après redémarrage, `5` le mode n'a pas tenu.

**Preuve sans téléphone** : `bash hw/display/verify/selftest.sh` place un faux
`adb` et vérifie les six cas (120 Hz, 60 Hz, aucun mode 120, tenue après
redémarrage, perte après redémarrage, retour arrière). Il prouve l'analyse des
dumps, l'arithmétique de la mesure et la logique du verdict. Il ne prouve rien
sur le panneau : les horodatages sont synthétiques.

### 2.8 Retour arrière

```sh
bash hw/display/verify/rollback.sh            # annule le forçage, garde les fichiers
bash hw/display/verify/rollback.sh --remove   # supprime aussi les deux fichiers d'installation
```

Il fait trois choses, dans cet ordre : `persist.sys.originos_display.enable=0`
(le service ne fera plus rien), `clear-user-preferred-display-mode` (le
framework revient à son choix par défaut), `peak_refresh_rate` et
`min_refresh_rate` à `60.0`. Après un redémarrage, l'appareil est dans l'état de
démarrage d'origine : WQHD+ 60 Hz, mode 1.

`--remove` supprime `/product/etc/init/originos-display.rc` et
`/product/bin/originos-display.sh`. Cela demande root sur le téléphone ; le
script s'arrête et le dit si `id -u` n'est pas `0`.

Ce qu'il ne touche pas, volontairement : l'image `vendor`, le nœud noyau du
panneau, la densité et `wm size`. Le mode a été choisi par le framework ;
effacer le choix suffit. Aucun état n'est modifié hors de portée d'un
redémarrage.

### 2.9 Ce qui est prouvé sans téléphone

| Affirmation | Preuve |
|---|---|
| la liste des modes du S20 | table du noyau vendor `s6e3hab_hubble1_a3_s0_panel.h` + `dumpsys display` d'un S20 stock |
| le service démarre, applique, surveille, retombe | relu à la main ; syntaxe vérifiée (`sh -n`), **jamais exécuté** |
| le vérificateur lit les modes et mesure le taux | `verify/selftest.sh`, 6 cas, faux `adb` |
| le retour arrière remet 60 Hz | `verify/selftest.sh`, cas 6 |
| l'installation dans l'arbre produit, modes et propriétaires | `force/install.sh --apply` sur un arbre vide, en uid 0 |

Tout le reste demande l'appareil : que le composer publie bien `fps=120` en
1080x2400 sur *ce* build, que `rms` n'écrase pas le mode, que l'écran ne
scintille pas au changement de région d'horloge, et que la mesure sur
SurfaceFlinger donne 120 sur du matériel réel.

---

## 3. Luminosité, mode sombre, couleurs, échelle

### 3.1 Luminosité

| Élément | Chemin | État |
|---|---|---|
| rétroéclairage | `/sys/class/backlight/panel0-backlight/brightness` (nom **probable**, relevé par le script) | `vendor` Samsung |
| plage | même dossier, `max_brightness` | à relever |
| luminosité demandée par le framework | `IComposer::setDisplayBrightness` (HIDL 2.4) | interface AOSP, donc pont possible |
| luminosité manuelle | `Settings.System.screen_brightness` (0..255 en AOSP) | `system` vivo |
| mode auto | `Settings.System.screen_brightness_mode` | `system` vivo |
| capteur de lumière | HAL capteurs Samsung (`sensors.sensorhub.so` sur `x1s`) | `vendor` Samsung |
| courbe auto | code AOSP, plus la courbe Samsung côté One UI | Samsung perdu |

Ce qui marche : le curseur manuel, si le composer Samsung accepte
`setDisplayBrightness` de SurfaceFlinger. **Probable.**

Ce qui est perdu : la courbe de luminosité automatique de One UI. Samsung la
calcule dans son framework (`SemDisplaySolutionManager`), absent ici. AOSP a une
courbe générique, souvent trop sombre la nuit et trop lente. La ressource
`config_automatic_brightness_available` doit être à `true` pour que le mode auto
soit proposé ; sinon le curseur reste seul.

Une propriété ne règle pas cela. Une valeur fausse de plage (`config_screenBrightnessSettingMinimum`
et `Maximum`) donne un curseur qui ne change rien sur le dernier tiers : c'est le
symptôme à reconnaître.

### 3.2 Mode sombre

AOSP : `UiModeManager`, `Settings.Secure.ui_night_mode`, plus le forçage par app
(`force_dark`). Rien de vendor. **Probable** que cela fonctionne : le mode sombre
est du framework et des thèmes, pas du HAL. Les deux risques sont visuels : les
apps vivo qui supposent leur propre thème, et un flash blanc à la rotation si le
`config_...` de transition est mal réglé.

Test : `adb shell cmd uimode night yes`, puis `no`.

### 3.3 Couleurs

Trois moteurs différents, qui ne se parlent pas :

| Moteur | Qui | Chemin | Ici |
|---|---|---|---|
| mode couleur SurfaceFlinger | AOSP | `IComposer::setColorMode`, `persist.sys.sf.native_mode` | **probable** : le composer Samsung gère *native / srgb / dci-p3* |
| mDNIE | Samsung | `/sys/class/mdnie/mdnie/` (`mode`, `color_temperature`, `scenario`) | présent dans le `vendor` ; personne ne l'écrit sans le framework Samsung |
| moteur vivo | vivo | `/sys/lcm/colour_gamut` et `ColorTemperatureController` (nœuds du noyau vivo, famille Qualcomm) | **absent** : le noyau est celui d'ArtisanROM |

Conséquence, à écrire noir sur blanc : **les curseurs de température de couleur
et de mode d'écran de vivo ne feront probablement rien.** Ils écrivent dans des
nœuds `/sys/lcm/*` qui n'existent pas sur ce noyau. Le mode AOSP reste
utilisable ; les profils Samsung (« Vif », « Naturel ») sont dans le framework
Samsung et sont perdus.

Le seul réglage couleur proprement portable est le mode SF. Il se choisit par
`persist.sys.sf.native_mode` (déjà posé par le `vendor`, **certain** dans le
`vendor.prop` exynos990 de LineageOS : valeur 2). Ne pas le doubler dans
`system/build.prop`.

### 3.4 Échelle : densité, taille d'affichage, découpe

| Réglage | Clé ou commande | Valeur S20 |
|---|---|---|
| densité de démarrage | `ro.sf.lcd_density` | 560 en 1440, 420 en 1080, 280 en 720 (**calcul**, cible 411 dp) |
| densité à chaud | `wm density` | même valeur |
| taille de rendu | `wm size` | 1440x3200 ou 1080x2400 |
| découpe (punch hole) | `config_mainBuiltInDisplayCutout` | chemin du S20, **à lire dans le firmware stock** |
| hauteur de barre d'état | `config_statusBarHeight` | liée à la découpe |

La densité vivo du X500 appartient à un autre panneau : la garder donne une
interface trop grande ou trop petite. Le calcul est simple :
`dp = px × 160 / dpi`. Pour 411 dp de large, 1080 px demandent 420 dpi.

**Règle de méthode** : changer la densité seule, dans un build, et vérifier
`wm density` après le démarrage. Une densité fausse ne bloque pas le boot mais
masque tous les autres défauts.

La découpe est le défaut visuel le plus visible d'un port : la barre d'état de
vivo est dessinée pour un autre trou, donc l'heure passe sous le poinçon. La
valeur correcte se lit dans le `framework-res.apk` du firmware S20 stock
(`aapt2 dump resources`), pas dans ce dépôt. Ne pas inventer un chemin.

---

## 4. L'écran toujours affiché (AOD)

### 4.1 Pourquoi deux services séparés

L'AOD n'est pas une app : c'est un **état d'écran**. Il faut trois choses
ensemble : le panneau en veille partielle, le tactile qui reste éveillé sur une
zone, et une couche qui dessine l'heure. Samsung et vivo les répartissent
différemment, et aucun des deux jeux n'est complet ici.

| Rôle | Samsung (One UI) | vivo (OriginOS) | Présent ici ? |
|---|---|---|---|
| app / dessin | `com.samsung.android.app.aodservice` | `com.vivo.nightpearl` | aucun |
| arbitrage système | `AODManagerService` dans `services.jar` Samsung | service vivo + `rms` dans `vivo-services.jar` | aucun (le `services.jar` est celui de vivo) |
| état d'écran | `Display.STATE_DOZE` via `PowerManager` | idem, plus nœuds noyau | AOSP, si `config_dozeComponent` existe |
| tactile en AOD | commandes TSP `aod_enable`, `set_aod_rect` sur `/sys/class/sec/tsp/cmd` | nœuds `/sys/lcm/*` | Samsung, `vendor` |
| panneau | région AOD du DDIC Samsung, 60 Hz/AID | `qcom,smart-aod-support` (devicetree vivo) | Samsung |
| clés de réglage | `aod_mode`, `aod_tap_to_show_mode` (`Settings.System`) | `vivo_keyguard_aod_type` (`Settings.Secure`) | aucune |

Les deux services sont séparés parce que chacun suppose **son** framework et
**son** noyau : Samsung suppose `AODManagerService` et le TSP Samsung, vivo
suppose le noyau vivo et ses nœuds `/sys/lcm`. Le port a le framework vivo et le
noyau Samsung : chaque moitié manque de l'autre.

### 4.2 Les quatre pistes, avec leurs chances

| Piste | Ce qu'il faut | Chance | Coût |
|---|---|---|---|
| **A. AOSP Doze** | `config_dozeComponent` (SystemUI `DozeService`), `doze_always_on`, panneau qui tient `STATE_DOZE` | **moyenne** | réglage + peut-être une RRO |
| **B. service Samsung réutilisé** | `com.samsung.android.app.aodservice` + `AODManagerService` + permissions de signature Samsung | **nulle** | — |
| **C. app tierce** | `SYSTEM_ALERT_WINDOW`, `KEEP_SCREEN_ON`, luminosité de fenêtre minimale | **élevée, mais mauvaise** | une app à préinstaller |
| **D. contournement par propriétés / `sysfs`** | `echo aod_enable,1 > /sys/class/sec/tsp/cmd` seul | **faible** | root |

**A. AOSP Doze.** C'est la seule piste propre. AOSP sait faire : écran verrouillé,
`WAKEFULNESS_DOZE`, `Display.STATE_DOZE`, `setDozeOverrideFromDreamManager` pour la
luminosité, et une ressource `config_dozeComponent` qui désigne le composant.
LineageOS le fait tourner sur du matériel Samsung en activant l'AOD par overlay,
avec un avertissement explicite : seulement si le panneau est économe en
`DOZE`/`DOZE_SUSPEND`. **Certain** pour AOSP et pour l'avertissement LineageOS,
**probable** pour le S20 (un outil communautaire sur `x1s` décrit un basculement
AOD fonctionnel sous AOSP, avec le scintillement comme défaut principal).

Deux conditions à vérifier sur l'image, avant d'y croire :

1. `config_dozeComponent` est-il encore renseigné dans le `framework-res` vivo ?
   Si vivo a remplacé SystemUI et retiré `DozeService`, la piste est fermée.
2. Le composer Samsung accepte-t-il de passer le panneau en `STATE_DOZE` sans le
   `AODManagerService` Samsung ? Le seul moyen de le savoir est de l'essayer.

**B. Service Samsung.** Non. L'app AOD Samsung est signée plateforme Samsung,
elle demande `AODManagerService` dans `services.jar` (qui est vivo), ses
fournisseurs de cadrans et des permissions de signature. On ne falsifie pas la
signature, et on ne remplace pas `services.jar` d'un système vivo. C'est le même
verdict que pour l'app caméra Samsung.

**C. App tierce.** « Always On AMOLED », « AOA » et équivalents fonctionnent sur
n'importe quelle ROM : une fenêtre plein écran, noir, avec une luminosité de
fenêtre au minimum, et un `WakeLock`. **Certain** pour le mécanisme. Mais ce
n'est pas du doze : l'écran reste allumé, le SoC ne dort pas. La consommation
réelle est de l'ordre de 1 %/h, parfois 3 à 7 %/h selon les rapports, contre
environ 0,6 %/h pour l'AOD natif Samsung. Sur un téléphone de démonstration,
c'est acceptable ; sur un téléphone de tous les jours, non.

**D. Propriétés et `sysfs`.** Écrire `aod_enable,1` dans le TSP met le
contrôleur tactile en mode AOD. Cela ne met pas le panneau en veille partielle et
ne dessine rien : sans `PowerManager`, l'écran reste noir ou s'éteint
complètement. Aucune propriété AOD n'a été trouvée dans les dumps vivo
(`persist.sys.aod*` : absent). La piste ne marche pas seule.

### 4.3 Réponse claire

- **Sans le framework Samsung, une seule piste peut donner un vrai AOD : la
  piste A (AOSP Doze).** Chance moyenne. Elle ne dépend d'aucun code Samsung
  au-dessus du `vendor`, et le `vendor` fournit déjà le panneau et le TSP.
- **La piste C marche presque sûrement, mais ce n'est pas un AOD** : c'est une
  veilleuse. À réserver à une démo.
- **La piste B est impossible**, la piste D ne suffit pas.
- À écrire dans `docs/FEATURES.md` seulement après un test : l'état actuel
  « difficile » est correct.

---

## 5. Double tap, réveil à la levée, proximité

Le partage est net : le **geste** est dans le `vendor`, le **réglage** est dans
le système. C'est la bonne nouvelle de cette section.

| Fonction | Côté `vendor` (Samsung) | Côté système (vivo) | Pont AOSP | Chance |
|---|---|---|---|---|
| double tap pour réveiller | commande TSP `aot_enable,1` sur `/sys/class/sec/tsp/cmd`, écrite par le power HAL | `Settings.Secure.DOUBLE_TAP_TO_WAKE`, page Paramètres | `nativeSetPowerMode(DOUBLE_TAP_TO_WAKE)` | **bonne** |
| réveil à la levée | `Sensor.TYPE_PICK_UP_GESTURE` (25) du sensor hub Samsung | `doze_pulse_on_pick_up`, `config_dozePulsePickup` | `SensorManager`, chemin doze AOSP | **moyenne** |
| proximité en appel | `TYPE_PROXIMITY` (sensor hub et `sensors.grip.so`) | app Téléphone vivo | `PROXIMITY_SCREEN_OFF_WAKE_LOCK` | **moyenne à bonne** |

**Double tap.** AOSP route le réglage ainsi :
`Settings.Secure.DOUBLE_TAP_TO_WAKE` (gardé par `config_supportDoubleTapWake`)
→ `PowerManagerService.nativeSetPowerMode` → power HAL `setFeature`.
Sur Samsung, le power HAL écrit `aot_enable,1` ou `aot_enable,0` dans le TSP.
**Certain** : c'est exactement ce que fait un commit LineageOS pour un autre
Samsung. Donc si le power HAL d'ArtisanROM est présent et que le framework vivo
appelle `nativeSetPowerMode`, le double tap marche **sans une ligne de framework
Samsung**. Les deux inconnues : la valeur de `config_supportDoubleTapWake` dans
le `framework-res` vivo, et l'existence d'une page de réglage. Si la page manque,
la commande `settings put secure double_tap_to_wake 1` reste un test valable.

Attention : vivo range ce geste dans « Smart Motion », et son service lit des
propriétés vivo (`persist.vivo.motion_raise2wake=enable` vu dans un dump). Ce
service écrira dans des nœuds vivo absents ici. Le geste peut donc marcher par
AOSP et **pas** par l'écran vivo. Ne pas conclure du menu au matériel.

**Réveil à la levée.** AOSP utilise `Sensor.TYPE_PICK_UP_GESTURE`, un capteur de
mouvement, pas la proximité. La ressource `config_dozePulsePickup` et la clé
`doze_pulse_on_pick_up` l'activent. Le point à vérifier est que le HAL capteurs
Samsung expose bien ce type : sur `x1s`, LineageOS a remplacé l'ancienne app
`SamsungDoze` par l'implémentation AOSP « qui utilise le capteur de levée »,
donc le capteur existe côté `vendor`. **Probable.** Le risque est côté système :
si vivo a retiré la page doze AOSP, il n'y a pas d'interrupteur.

**Proximité.** Ce n'est pas un service d'affichage : l'app Téléphone prend un
`PROXIMITY_SCREEN_OFF_WAKE_LOCK`, `PowerManagerService` transmet,
`DisplayPowerController` éteint l'écran. **Certain.** Deux façons de casser :
l'app Téléphone vivo interroge une extension capteur vivo au lieu de
`SensorManager` (non vérifié, mais plausible), ou aucun capteur de proximité
n'est exposé (alors `isWakeLockLevelSupported` répond faux et l'écran reste
allumé). Sur `x1s` le HAL capteurs est `sensors.sensorhub.so` / `sensors.grip.so`,
pas `sensors.exynos990.so` : c'est le premier nom à chercher dans le rapport.

---

## 6. Ce qui restera cassé

À écrire noir sur blanc, pour ne pas le découvrir après le flash.

1. **1440x3200 en 120 Hz : impossible.** La table VRR du panneau S6E3HAB
   « hubble1 » ne liste le 120 Hz (HS) qu'en 1080x2400 et 720x1600 ; en
   1440x3200 les modes les plus rapides sont 60, 52 et 48 NS. **Certain**, table
   du noyau `vendor`. Aucune propriété, aucune ressource, aucun réglage
   n'ajoute un mode : le composer ne publie que ce que le driver annonce. Le
   choix est FHD 120 Hz ou WQHD 60 Hz, jamais les deux. Le forcer serait un
   travail de noyau (nouvelle table de panneau, nouveau PPS DSC), pas de ROM.
2. **Les réglages d'écran de vivo (température de couleur, modes, gradation DC)
   ne feront probablement rien.** Ils écrivent dans `/sys/lcm/*`, des nœuds du
   noyau vivo.
3. **Les profils couleur Samsung sont perdus.** mDNIE reste présent mais personne
   ne l'écrit sans le framework Samsung.
4. **La courbe de luminosité automatique sera générique**, pas celle de One UI.
5. **L'AOD n'a qu'une chance sur deux de marcher**, et il scintille souvent sur
   ce panneau (bascule HS/NS). S'il marche, il peut forcer le 60 Hz.
6. **La découpe et la barre d'état seront fausses** tant que la ressource n'est
   pas remplacée : l'heure sous le poinçon est le symptôme.
7. **Le double tap dépend d'un réglage que vivo n'a peut-être pas dans son menu.**
   La propriété peut marcher, le bouton peut manquer.
8. **Rien de tout cela n'est mesuré sur un téléphone.**

---

## 7. Plan de test, résumé

Le script fait les lectures ; la checklist dit quoi regarder.

```sh
bash hw/display/probe/display-probe.sh display-cold

# 1. le point go / no-go : la liste des modes
grep -E "fps=|mSupportedModes" display-cold/01-modes.txt

# 2. le mode actif et le taux réel
grep -iE "activeMode|refresh|fps" display-cold/02-framerate.txt

# 3. le HAL est-il le Samsung, et est-il déclaré ?
grep -iE "composer|graphics" display-cold/10-hal.txt
```

Puis, dans l'ordre : 60 Hz stable, densité, luminosité, mode sombre, 120 Hz,
AOD, double tap, levée, proximité. Détail et valeurs attendues :
[`hw/display/probe/display-checklist.md`](../hw/display/probe/display-checklist.md).

---

## 8. Ce qu'il faut appliquer dans le build

Section à copier dans le chat du build. Rien de tout cela n'est dans `ci/`
aujourd'hui, et ce dépôt ne touche pas `ci/`.

| # | Fichier | Contenu | Destination |
|---|---|---|---|
| 1 | [`props/10-display-port.prop`](../hw/display/props/10-display-port.prop) | propriétés écran, aucune active | ajouté par le motif `patch_prop` de `ci/brand.sh` |
| 2 | [`configs/framework-res.md`](../hw/display/configs/framework-res.md) | liste des ressources à régler | RRO ou patch `framework-res.apk`, **après** le premier démarrage |
| 3 | [`configs/modes.tsv`](../hw/display/configs/modes.tsv) | table des modes à remplir | documentation, après le probe |
| 4 | [`configs/floating_feature.md`](../hw/display/configs/floating_feature.md) | clés HFR Samsung | **documentation seule**, rien à appliquer |
| 5 | `probe/display-probe.sh` + `display-checklist.md` | diagnostic | sur le PC, avec adb |
| 6 | [`force/originos-display.rc`](../hw/display/force/originos-display.rc) + `force/originos-display.sh` | service de forçage FHD 120 Hz au démarrage | copié par `force/install.sh`, plus les entrées `file_contexts` |
| 7 | [`force/sepolicy/originos_display.te`](../hw/display/force/sepolicy/originos_display.te) | domaine du service | politique `vendor`, **pas dans l'image** (§8.2) |
| 8 | [`verify/display-verify.sh`](../hw/display/verify/display-verify.sh) + `rollback.sh` | vérification et retour arrière | sur le PC, aucun fichier dans l'image |

### 8.1 La ligne unique pour le chat du build

Une ligne, une fois, après l'extraction de l'arbre produit et avant
l'emballage :

```sh
sh hw/display/force/install.sh "$W/vivo/root" --apply
```

`$W/vivo/root` est l'arbre de `ci/brand.sh` : il contient `product/`, `system/`,
`vendor/`. Sans `--apply`, la commande ne fait que décrire ce qu'elle ferait.

| Source dans ce dépôt | Destination dans l'image | Mode | Propriétaire | Étiquette SELinux |
|---|---|---|---|---|
| `hw/display/force/originos-display.rc` | `product/etc/init/originos-display.rc` | `0644` | `root:root` | `u:object_r:product_file:s0` |
| `hw/display/force/originos-display.sh` | `product/bin/originos-display.sh` | `0755` | `root:root` | `u:object_r:product_file:s0` |
| `hw/display/force/file_contexts.add` | deux lignes à fusionner dans les `file_contexts` du produit | — | — | — |
| `hw/display/force/sepolicy/originos_display.te` | **hors image** : politique `vendor`, §8.2 | — | — | — |

`install.sh` vérifie après copie (`stat -c '%a %u:%g'`) et affiche `FAIL` si un
mode ou un propriétaire est faux. Un `.rc` en `0600`, ou un script sans le bit
exécutable, est un service qui ne démarre pas.

### 8.2 La politique SELinux, et pourquoi elle ne va pas dans l'image

Le domaine `originos_display` doit exister dans la politique **compilée**. Un
`.te` copié dans une image ne fait rien : `vendor/etc/selinux/precompiled_sepolicy`
est un fichier binaire, on ne peut pas y ajouter une règle.

Trois étapes, dans l'arbre de build qui produit l'image `vendor` :

```sh
# 1. la règle va dans la source de la politique vendor du device tree
cp hw/display/force/sepolicy/originos_display.te \
   device/samsung/exynos990/sepolicy/originos_display.te

# 2. la ligne exacte à avoir dans device/samsung/exynos990/BoardConfig.mk
BOARD_VENDOR_SEPOLICY_DIRS += device/samsung/exynos990/sepolicy

# 3. recompiler, puis réemballer vendor
m vendor_sepolicy
```

Si ton device tree nomme ce dossier autrement, mets le fichier dans le dossier
déjà listé dans `BOARD_VENDOR_SEPOLICY_DIRS`. N'ajoute pas un second dossier de
politique.

**Sans ces trois étapes** : le téléphone démarre normalement, le service
s'arrête sur `cannot setexeccon` (`dmesg`, et `logcat -s OriginDisplay`), et
l'écran reste à 60 Hz. La logique du script reste vérifiable avant la politique,
dans le domaine `shell`, qui est exactement ce qu'`adb shell` peut faire :

```sh
adb shell sh /product/bin/originos-display.sh
```

Ordre conseillé : un run sans le service, puis le vérificateur, puis le service
seul, puis une seule ligne à la fois. Ne pas flasher le service et un changement
de densité ensemble : on ne saurait plus lequel a cassé l'écran.

---

## 9. Prochaine action concrète

1. Flasher le zip avec le service installé (`force/install.sh "$TREE" --apply`),
   et atteindre le premier démarrage.
2. `bash hw/display/verify/display-verify.sh`. Un seul écran, quatre réponses.
   - section 1 sans mode `1080x2400 @ 120` : le problème est HWC, VINTF ou
     SELinux. Lire `probe/10-hal.txt` et `11-errors.txt`. Ne toucher à rien
     d'autre.
   - section 3 sous 110 Hz alors que la section 2 annonce 120 : le framework
     demande 120, le panneau ne suit pas. Problème de changement de région
     d'horloge, donc côté `vendor`.
3. `bash hw/display/verify/display-verify.sh --reboot`. C'est le test qui compte
   pour la demande : le mode doit tenir après un redémarrage, avec `HELD` en
   sortie et le statut `ok` du service.
4. Remplir `configs/modes.tsv` (colonnes `seen_in_dump` et `chosen_ok`) avec les
   vrais identifiants et la vraie mesure. Remplacer la mention « Probable » de
   `docs/DISPLAY.md` §2.1 par la mesure.
5. Si le statut est `fallback_60` avec un mode pourtant publié, le responsable
   est `rms` : lire le journal du service (nombre de réappliques), puis décider
   entre un second passage plus tardif et un patch de framework. Le second
   passage est un réglage ; le patch est un autre chantier.
6. Seulement ensuite, l'AOD : vérifier `config_dozeComponent`, puis
   `doze_always_on=1`, puis verrouiller l'écran. Si l'écran s'éteint
   complètement, la piste A est morte et il reste la veilleuse.
7. Mettre à jour `docs/FEATURES.md` et `docs/STATUS.md` avec les résultats réels.
   Ce document ne les remplace pas.
