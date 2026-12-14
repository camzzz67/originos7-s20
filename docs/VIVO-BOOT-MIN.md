# Le minimum vital du premier démarrage

État au 2026-12-13. But : savoir **quels morceaux du système vivo doivent être
là pour que la chaîne de démarrage passe**, et lesquels peuvent manquer. Aucun
S20 n'a démarré une image reconstruite : ce document sépare ce qui est **lu**
dans un fichier de ce qui est **déduit** du comportement d'`init`.

Outils et listes : [`hw/vivo/boot-min/`](../hw/vivo/boot-min/). Les coupures
déjà appliquées sont dans
[`hw/vivo/targets/services-off.tsv`](../hw/vivo/targets/services-off.tsv) et
[`packages-off.tsv`](../hw/vivo/targets/packages-off.tsv). Le raisonnement
service par service est dans [VIVO-SERVICES.md](VIVO-SERVICES.md).

## 0. Ce qui a été lu, et la limite

| Source | Ce qu'elle donne |
|---|---|
| `docs/VIVO-SERVICES.md` | le nom du service, sa classe, sa condition de démarrage, tirés des 22 `.rc` de l'OTA |
| `docs/BOOT-PATCHES.md` §4.8 | `vendor` Android 11 sous `system` Android 17, `checkvintf` refusé |
| `docs/SEPOLICY.md` | `init` en `enforcing`, deux modes de panne de politique |
| `hw/vivo/targets/*.tsv` | les 22 `.rc` et 11 paquets déjà coupés |
| `hw/boot/targets/vivo-services.tsv` | un seul paquet, `Vivo3rdAlgoService` |
| `ci/build4.sh`, `ci/debloat.txt`, `ci/build6.sh` | les coupures que le build fait lui-même |
| `hw/vivo/neutralize-boot-services.sh` | comment une coupure s'applique : renommage `.rc` → `.rc.off` |

**La limite, dite d'emblée :** les 22 fichiers `.rc` ne sont pas dans ce dépôt.
Ce qui suit sur leur contenu vient de `docs/VIVO-SERVICES.md`, écrit après
lecture de l'OTA du 2026-09-19. Une ligne de `.rc` citée par ce document est
marquée **prouvé** ; tout le reste est marqué **supposé**. Le jour où l'arbre
extrait est sous la main, `hw/vivo/boot-min/audit.sh --tree …` relit les vraies
lignes.

## 1. Qui démarre chaque service, qui l'appelle, et est-ce que ça bloque

Ce qui décide du démarrage, dans `init` :

| Mécanisme | Ce qu'il fait | Bloque la chaîne ? |
|---|---|---|
| `class core` / `class main` / `class hal` | `init` lance tous les services de la classe à `on boot` | non, l'appel n'attend pas |
| `disabled` + `on property:… start X` | le service démarre seulement si la propriété arrive | non |
| aucune ligne `class` | aucun `class_start` ne le prend | non |
| `onrestart class_restart <classe>` | quand ce service meurt, `init` relance **toute** la classe | oui, indirectement : la classe tourne en boucle |
| `oneshot` | `init` ne le relance pas | non |
| `critical` | `init` redémarre le téléphone si le service meurt | oui, totalement |
| `exec` / `exec_start` dans un `on` | `init` exécute et **attend la fin** | oui, la file d'actions s'arrête |

Le contenu `critical` ou `exec` des 22 `.rc` n'est **pas** connu : il n'est pas
dans les documents. C'est la seule inconnue qui puisse transformer un service
bavard en blocage dur.

| # | `.rc` | Service | Démarreur (lu) | Appelant connu | Évidence | Verdict |
|---|---|---|---|---|---|---|
| 1 | `aisealhostservice.rc` | `aisealhostservice` | `on property:sys.boot_completed=1`, avec `service.aiseal.enable=1` | aucun : il **s'enregistre** en AIDL `aiseal_host` | prouvé | sûr |
| 2 | `customcenter.rc` | `customcenter` | `disabled` | `ctl.start` du framework vivo, jamais observé | prouvé | sûr |
| 3 | `hidservice.rc` | `hidservice` | `disabled` | idem | prouvé | sûr |
| 4 | `virtual_camera.hal.rc` | `virtual_camera` | `disabled` | idem | prouvé | sûr |
| 5 | `roundphone.rc` | `roundphone` | `disabled` | idem | prouvé | sûr |
| 6 | `anywherecontrol.rc` | `anywherecontrol` | `disabled`, `class main` | idem | prouvé | sûr |
| 7 | `blank_screen.rc` | `blank_screen` | aucune ligne `class` | `ctl.start blank_screen` | prouvé | sûr |
| 8 | `vivonrtservice.rc` | `vivo_nrt_service` | `class core`, gate `persist.vivo.nrtservice=true` | personne | supposé | sûr |
| 9 | `misctrl.rc` | `misctrl` | `class core`, `oneshot`, `root` | personne | supposé | sûr |
| 10 | `dcdiming.rc` | `dcdiming` | `on property:init.svc.surfaceflinger=running` | attend `surfaceflinger` | prouvé | sûr |
| 11 | `vspflinger.rc` | `vspflinger` | `class main`, sans propriété | inconnu ; peut servir une HAL d'affichage vivo | supposé | risqué |
| 12 | `vspr.rc` | `vsp_service` | `class main`, gate `persist.vivo.vspservice=1` | inconnu, même question | supposé | risqué |
| 13 | `vivosymphonyservice.rc` | `vendor.vivosymphonyservice` | `class main`, `u:r:artd:s0` | personne | supposé | sûr |
| 14 | `vivoperfservice.rc` | `vendor.vivoperfservice` | `class main` | framework via `IVPerf`, appel qui échoue proprement | supposé | sûr |
| 15 | `vivocameraserver.rc` | `vivocameraserver` | `class main`, `onrestart class_restart cameraWatchdog` | framework via `android.frameworks.vivocameraservice` (déclarée au VINTF) | prouvé + supposé | risqué |
| 16 | `mediavivocodec.rc` | `media.vivocodec` | `class main` | framework via la liste de codecs | supposé | risqué |
| 17 | `vendor.vivo.hardware.camera.cameralog@1.0-service.rc` | `hal_cameralog_default` | `class main` | personne, HAL déclarée au VINTF | prouvé | sûr |
| 18 | `vendor.vivo.hardware.nativecamera.provider@1.0-service.rc` | `hal_nativecamera_default` | gate `persist.sys.nativecamera=1` | personne | prouvé | sûr |
| 19 | `vendor.factory.hardware.vivoatcmd-service.rc` | `vivoatcmd-hal-1` | `class hal` | personne, HAL de production | supposé | sûr |
| 20 | `bbk_atrace.rc` | `bbk_atrace` | `class main` | personne | prouvé | sûr |
| 21 | `netboosterd.rc` | `netboosterd` | `class main` | `netd` est un autre service AOSP : non | supposé | sûr |
| 22 | `catselog.rc` | `catselog` | gate `persist.vendor.vivo.catselog=start` | personne | supposé | sûr |

Deux lignes de cette table portent tout le raisonnement :

- **#10 `dcdiming` : le sens de la dépendance est mesuré.** Son `.rc` se
déclenche sur `init.svc.surfaceflinger=running`. C'est `dcdiming` qui attend
`surfaceflinger`, jamais l'inverse. Le couper ne retarde donc pas l'affichage,
et le garder ne l'aide pas.
- **#1 `aisealhostservice` : il démarre après `sys.boot_completed=1`.** Il ne
peut pas bloquer la chaîne : à l'instant où il démarre, la chaîne a déjà
réussi. Son danger est ailleurs, et il est réel (voir §3).

## 2. Les trois listes

### 2.1 Coupure sûre — 18 services, 9 paquets

| Élément | Évidence | Pourquoi c'est sûr |
|---|---|---|
| `aisealhostservice`, `customcenter`, `hidservice`, `virtual_camera` | prouvé | démarrés `disabled` ou après `boot_completed`. Les quatre enregistrent en AIDL un nom que le manifeste VINTF ne déclare pas : les laisser actifs est le vrai danger. |
| `roundphone`, `anywherecontrol`, `blank_screen` | prouvé | `disabled` ou sans `class` : aucun `class_start` ne les prend. |
| `vivo_nrt_service`, `misctrl` | supposé | `class core`, noyau vivo absent. Même en boucle, `class_start` n'attend pas. |
| `dcdiming` | prouvé | attends `surfaceflinger`, n'est attendu par rien. |
| `vivosymphonyservice`, `vivoperfservice`, `catselog`, `netboosterd`, `bbk_atrace` | supposé | lisent des nœuds, HAL ou journaux vivo absents. Un processus qui ne fait pas d'`exec` ne sert aucune HAL. |
| `hal_cameralog_default`, `hal_nativecamera_default`, `vivoatcmd-hal-1` | prouvé | HAL déclarées au VINTF, sans bibliothèque sur ce `vendor` : l'`exec` échoue, `init` continue. `init` n'attend jamais une HAL déclarée. |
| `VivoBrowser`, `Vivo3rdAlgoService`, `VivoUnionApk`, `VivoGptAgent`, `vivogamespace`, `vivoPay`, `vivoDemoVideo`, `Goodix9916_thp_RawCheck`, `Goodix9916_thp_SensorCheck` | prouvé (3) / supposé (6) | aucun `.rc`, aucun appel au démarrage. `Vivo3rdAlgoService` est même prouvé nuisible : il boucle et fige la galerie (port publié). |

### 2.2 Coupure risquée — 4 services, 2 paquets

| Élément | Évidence | Risque précis | Ce qu'il faut pour trancher |
|---|---|---|---|
| `vspflinger` | supposé | Le `services.jar` de l'image appelle des HAL d'affichage vivo, dont `IVivoDispColorAdapter`. Qui les implémente n'est pas établi. Si `vspflinger` en est une, son absence est une attente Binder jamais satisfaite : **écran noir sans erreur claire**. | `adb shell lshal \| grep -i disp` et `grep -a IVivoDispColorAdapter` dans les binaires de `system/bin` |
| `vsp_service` (`vspr.rc`) | supposé | Même question, côté rendu. | idem |
| `vivocameraserver` | prouvé + supposé | Son `onrestart` relance la classe `cameraWatchdog` : il est nuisible **présent**. Absent, si le framework attend `android.frameworks.vivocameraservice`, l'énumération caméra échoue — la chaîne n'est pas bloquée pour autant. | `dumpsys media.camera` après boot |
| `media.vivocodec` | supposé | Le premier `MediaCodec` créé peut attendre un service qui n'existe plus. | `logcat -b media` |
| `IqooPowerSaving` | supposé | 8,9 Mio. Si le `PowerManagerService` vivo lie son service d'économie d'énergie, la panne se déplace vers la gestion d'alimentation. | `pm list packages -d`, mode économie |
| `com.vivo.quickpay` | supposé | 643 Kio : le gain est nul. `vivoPay` et le compte BBK le citent. | `logcat \| grep quickpay` |

Aucune de ces six lignes ne demande une nouvelle coupure. Elles demandent un
test, ou un retour en arrière si le premier démarrage échoue.

### 2.3 Coupure à ne pas faire — 1 service, 8 paquets

| Élément | Évidence | Pourquoi |
|---|---|---|
| `vdfs.rc` (`vdfs`) | prouvé | Système de fichiers distribué vivo : c'est le transport du partage gardé. |
| `VivoShare` (`com.vivo.easyshare`), `VivoEasyShare` | prouvé / supposé | Le partage que le propriétaire garde. |
| `JoviIme` | prouvé | Clavier système. Sans lui, **aucun mot de passe ne s'écrit au premier démarrage**. |
| `BBKAppStore` | prouvé | La boutique gardée. |
| `BBKCloud` | prouvé | Le cloud gardé. |
| `VivoThemeRes`, `VivoThemes` | prouvé / supposé | Les thèmes gardés. |
| `VivoMusic` | prouvé | La musique gardée. |

`audit.sh` sort en **erreur** si l'un de ces neuf éléments manque, ou s'il
apparaît dans une liste de coupure.

## 3. `system_server` et l'affichage : la réponse

**Question :** est-ce qu'un des 22 services coupés est attendu par
`system_server` ou par la couche graphique au démarrage ?

**Réponse en trois parties, dans l'ordre de la certitude.**

1. **Aucun des 22 n'est dans le chemin critique d'`init`, d'après ce qui est
   lu.** Aucun n'est `servicemanager`, `vold`, `keystore2`, `surfaceflinger`,
   `zygote`, `apexd`, `installd`, `netd`, `lmkd`, `logd` ou `hwservicemanager`
   (`docs/VIVO-SERVICES.md` §5). `init` lance une classe et passe à la suite :
   il n'attend pas les services `core`, `main` ni `hal`.
2. **La seule dépendance croisée prouvée va dans le bon sens.** `dcdiming`
   attend `surfaceflinger` (`init.svc.surfaceflinger=running`). Rien de lu ne
   montre `surfaceflinger` ou `system_server` attendant `dcdiming`.
3. **L'attente Binder reste possible, et elle n'est pas dans les `.rc`.** Le
   `services.jar` de l'image appelle neuf HAL vivo (`IVPerf`, `IVcode`,
   `IBSPService`, `IVlight`, `IBbktsAidl`, `IPogoKeyboard`, `IVMediaMetrics`,
   `IVivoDispColorAdapter`, `IOmnipotentService`, `docs/VIVO-SERVICES.md` §4).
   Un appel `getService` qui ne trouve rien rend `null` : le framework
   journalise et continue. **Ce n'est pas ce cas qui donne l'écran noir.** Le
   cas qui tue, c'est l'inverse : un service **présent** qui s'enregistre sous
   un nom non déclaré. `addService` répond alors `LOG(FATAL)`, `servicemanager`
   meurt, et tout ce qui lui parle meurt avec lui — `system_server`, et
   l'affichage. Les quatre services dans ce cas (`aisealhostservice`,
   `customcenter`, `hidservice`, `virtual_camera`) sont tous déjà coupés.

**Donc :** la liste des 22 coupures **retire** le risque d'écran noir dû à
`addService` ; elle n'en crée pas un par attente Binder, sauf pour
`vspflinger` / `vsp_service` si l'une des deux porte une HAL d'affichage vivo.
Ce dernier point ne se tranche pas sans les binaires ou le téléphone.

Ce qui reste **non prouvé** : personne n'a vu `servicemanager` mourir sur cet
appareil, et `framework.jar` n'a pas été lu (la liste des HAL appelées peut être
incomplète).

## 4. Le risque principal pour le premier démarrage

Deux risques, et le plus probable n'est pas celui de la liste `.rc`.

1. **Le build coupe des paquets que le propriétaire garde, et il le fait avant
   la liste qui les protège.** `ci/build.yml` lance `ci/build4.sh` puis
   `ci/build6.sh`. `build4.sh` lit `ci/debloat.txt` (26 noms, sans liste KEEP)
   et supprime `VivoMusic`, `VivoThemes`, `VivoEasyShare`, `BBKCloud`,
   `VivoAppStore`. `build6.sh` a une liste KEEP qui protège exactement ces
   noms, mais il tourne **après** : le mal est fait. `docs/DEBLOAT.md` signale
   déjà l'écart ; ce document ajoute la ligne exacte. Conséquence pour le
   premier démarrage : pas de musique, pas de transport de partage, pas de
   cloud. Pas d'écran noir, mais une image qui n'est pas celle demandée.
   `JoviIme` échappe à `debloat.txt` et n'est protégé que par le KEEP de
   `build6.sh`.
2. **`vspflinger` / `vsp_service` coupés, et l'affichage vivo qui les attend.**
   C'est le seul chemin qui donne un écran noir sans message. Il demande une
   mesure (`lshal`, `logcat -b all`), pas une supposition.

**Le risque de blocage dur resterait `init` lui-même** : `checkvintf` refuse un
`vendor` de niveau 4 sous des matrices de niveau 7, et la politique SELinux doit
se compiler (`docs/BOOT-PATCHES.md` §4.8, `docs/SEPOLICY.md` §3). Aucun `.rc`
coupé ne change ces deux points.

## 5. L'outil : `hw/vivo/boot-min/audit.sh`

Sur un arbre extrait, il dit, pour chaque service et chaque paquet de
`targets/boot-min.tsv` : l'élément est-il là, coupé ou absent ; son nom
apparaît-il dans un `.rc`, dans un binaire, dans un manifeste VINTF ; la
coupure est-elle permise par son verdict.

```sh
# l'arbre complet, tel que le build le laisse
bash hw/vivo/boot-min/audit.sh --tree work/x

# seulement les erreurs, les avertissements et les compteurs
bash hw/vivo/boot-min/audit.sh --tree work/x --summary

# sans scan des binaires : plus rapide, moins de références
bash hw/vivo/boot-min/audit.sh --tree work/x --no-binaries

# la partition system seule, celle que donne dump.erofs
bash hw/vivo/boot-min/audit.sh --tree work/x/system
```

| Code | Sens |
|---|---|
| 0 | pas d'erreur : les neuf « à ne pas couper » sont en place, aucune coupure interdite |
| 1 | une coupure interdite est appliquée, un élément « à ne pas couper » manque, ou il figure dans une liste de coupure |
| 2 | mauvaise option, liste absente, vide ou sans entrée `never` |
| 3 | aucun `etc/init` lisible : l'arbre n'est pas un système, rien n'est audité |

Ce qu'il fait, dans l'ordre : une passe `grep -laF` sur les `.rc`, **une seule**
passe sur les binaires avec tous les motifs à la fois (puis attribution), une
lecture du manifeste VINTF. Il ne scanne pas `framework/` : un `.jar` est
compressé, une chaîne n'y est pas visible sans le décompresser. Il n'écrit rien
dans l'arbre et ne demande ni `root` ni réseau.

**Aucun faux vert :** un arbre sans `etc/init`, un `etc/init` sans `.rc`, une
liste vide et une liste sans entrée `never` répondent tous en erreur. Une
absence est une erreur pour un élément « à ne pas couper », pas une réussite.

## 6. Le test : `hw/vivo/boot-min/check-audit.sh`

Le test construit ses propres arbres dans un dossier temporaire, à partir de la
liste elle-même, donc il ne peut pas dériver d'elle. Il vérifie **34 points** :

| Arbre de test | Ce qui est vérifié |
|---|---|
| arbre complet | code 0, verdict vert, 42 entrées lues, 9 `never`, avertissement sur `vspflinger` |
| mêmes fichiers | référence lue dans `system/bin/vspflinger` ; `vspflinger` non déclaré au VINTF |
| arbre complet | l'audit **n'écrit rien** : empreinte de l'arbre identique avant et après |
| manifeste de test | la branche « déclaré au VINTF » est lue (chemin de code, pas une affirmation sur vivo) |
| `--no-binaries` | code 0, le scan est dit non fait, aucun binaire cité |
| `vdfs.rc` renommé `.rc.off` | code 1, l'erreur nomme `vdfs.rc`, le `.rc` appelant est cité |
| `JoviIme` retiré | code 1, l'absence est une erreur, pas un vert |
| liste qui veut couper `VivoBrowser` | code 1, la liste fautive est nommée |
| sans `etc/init`, `etc/init` sans `.rc` | code 3, et l'outil dit qu'aucun vert n'est donné |
| option inconnue, sans `--tree`, liste absente, liste vide, liste sans `never` | code 2 |
| `--tree` sur la partition `system` seule | code 0 |
| paquet déplacé en `system_ext/app` | l'outil le trouve encore |

```sh
bash hw/vivo/boot-min/check-audit.sh
# 34 point(s) ok, 0 echec(s)
# VERDICT: PASS - ces arbres sont des arbres de test, pas l image vivo
```

Le test s'appelle `check-audit.sh` et non `*test*` ou `selftest.sh` : ainsi
`tools/verify/all.sh` ne le prend pas, et le build en cours sur `main` n'est pas
touché.

**Un essai qui compte.** Sur un arbre de test où l'on retire `VivoMusic`,
`BBKCloud` et `VivoEasyShare` — ce que `ci/build4.sh` fait aujourd'hui —,
l'outil répond **code 1** et nomme les trois :

```
ERREUR  system/app/BBKCloud -> BBKCloud
        raison : coupure interdite appliquee (absent)
ERREUR  system/app/VivoMusic -> VivoMusic
ERREUR  system/app/VivoEasyShare -> VivoEasyShare
VERDICT: ERREUR - une coupure interdite est presente dans cet arbre.
```

C'est l'outil qui a raison, et le build qui a tort. Il ne corrige rien :
`ci/` n'est pas modifié ici, et `docs/DEBLOAT.md` dit déjà quoi changer.

## 7. Ce qui reste indécidable sans téléphone

| Point | Pourquoi | Comment le lever |
|---|---|---|
| `vspflinger` / `vsp_service` portent-ils une HAL d'affichage vivo ? | il faut les binaires, ou `lshal` sur l'appareil | `adb shell lshal \| grep -i -E 'vsp\|disp'` |
| un `.rc` coupé a-t-il `critical` ou `exec` ? | ces lignes ne sont pas dans les documents | `grep -E 'critical\|exec' /system/etc/init/*.rc` |
| `servicemanager` meurt-il sur `addService` ici ? | vu sur un autre port, pas sur celui-ci | `logcat -b all \| grep -E 'addService\|not declared'` |
| la chaîne atteint-elle `sys.boot_completed=1` ? | aucun zip n'a démarré | `adb shell getprop sys.boot_completed` |
| le clavier est-il là au premier démarrage ? | dépend du build, pas de la liste `.rc` | `pm list packages \| grep -i ime` |
| la liste des HAL appelées est-elle complète ? | `framework.jar` n'a pas été lu | extraire le jarre et refaire la recherche |
| le gain de temps réel des 22 coupures | non mesuré : aucune comparaison de deux démarrages | deux boots, `logcat -b events \| grep boot_progress` |

Le point le plus important de cette table est le dernier : **couper 22 services
dont six ne démarrent jamais tout seuls** (`disabled`, aucune `class`, ou
`boot_completed`) ne fait pas gagner grand-chose à lui seul. Ce qui protège le
premier démarrage, c'est de ne pas laisser un service s'enregistrer sous un nom
non déclaré, et de ne pas faire attendre l'affichage par une HAL absente. Le
reste est du bruit dans le journal.
