# GApps et Magisk sur OriginOS 7 pour S20

Procédure complète pour avoir le Play Store **au premier démarrage** et le root
**après** le premier démarrage réussi, sur SM-G980F / SM-G981B (`x1s`).

Tout ce qui est écrit ici est préparé et mesuré depuis les fichiers. Les scripts
ont été lancés sur une image de boot synthétique et sur le vrai zip
MindTheGapps.

Lire d'abord [ROOT-GMS.md](ROOT-GMS.md) (décision Magisk seul) et
[STATUS.md](STATUS.md) (budget `super`).

## 1. La décision, en une page

| Sujet | Choix | Pourquoi |
|---|---|---|
| GApps | dans l'image `product`, avant le premier boot | `system_server` lit les permissions privilégiées au boot. Une app installée après ne les reçoit jamais |
| Root | Magisk seul, sur le `boot.img` d'ArtisanROM | KernelSU demande un noyau GKI 5.10+ ou un module noyau ; ce noyau est en 4.19 non GKI et Knox bloque le mode LKM |
| Ordre | GApps dans le zip, flash, premier boot réussi, **puis** Magisk | Une seule inconnue à la fois. Si le téléphone ne démarre pas après Magisk, on sait que Magisk est la cause |
| Partition | `product` uniquement | `ci/build7.sh` reconstruit `product.img` avec ses labels ; `system_ext.img` est recopié tel quel depuis l'OTA vivo. Écrire dans `system_ext` sans nouvelle étape `mkfs.erofs` ne changerait rien |
| Version GApps | Android 17, arm64 | `build.prop` du zip : `version=37`, `arch=arm64`. Le script refuse une autre version |

## 2. Ce qui est mesuré

| Élément | Valeur | Source |
|---|---|---|
| Budget `super` du S20 | 9 437 184 000 octets = 9 000 MiB | mesuré (`blockdev`), `BOARD_SUPER_PARTITION_SIZE` ; [PARTITIONS.md](PARTITIONS.md) |
| Partitions du run du 2026-12-13 18:33 | 9 331 261 440 octets = 8 899 MiB | `reports/last-run.md`, section 17 |
| Table de `super.img`, arrondie à 1 Mio | 9 333 374 976 octets = 8 901 MiB | `ci/make-super.sh` ; détail dans [IMAGES.md](IMAGES.md) §8 |
| Marge libre | 99 614 720 octets = 95 MiB | différence entre la partition et la table |
| `product.img` | 587 452 416 octets = 560,2 MiB | `reports/last-run.md`, section 17, run du 2026-12-13 18:33 |
| Partition `product` du téléphone | 391 098 368 octets | `hw/partitions/device-layout.tsv` ; l'image produite la dépasse, voir [IMAGES.md](IMAGES.md) §8 |
| Arbre `product` avant `mkfs` | 503 MiB | section 12 |
| MindTheGapps 17.0.0 arm64 | 544 284 491 octets = 519 MiB | release du 27 novembre 2026 |
| SHA256 du zip | `3e4cbb79d9b5caf74ebbbfaacf2097a59c48ad9432eaeff4c879842fda3bbd75` | `sha256` calculé sur le fichier |
| Charge utile MindTheGapps, `product` | 1 110 861 562 octets = 1 059 MiB | contenu du zip |
| Charge utile MindTheGapps, `system_ext` | 19 970 418 octets = 19 MiB | contenu du zip |
| Charge utile complète | environ 1 078 MiB | somme |

La marge de 95 MiB est la seule qui compte. `ci/make-super.sh` arrondit chaque
partition à 1 Mio et refuse d'écrire une table qui dépasse la partition. Les
chiffres « 336 MiB » des sections suivantes datent du build qui écrivait dans
l'ancienne table : ils sont gardés comme historique du calcul de place, pas
comme marge disponible.

**Conséquence honnête : MindTheGapps complet ne rentre pas.** 1 078 MiB dans
336 MiB de marge : impossible. Il faut choisir un profil. Les tailles ci-dessous
sont celles des fichiers décompressés ; les APK sont déjà compressés, donc
`mkfs.erofs -zlz4hc` ne gagne presque rien dessus. Compter 1:1 est prudent.

| Profil | Contenu | Taille | Marge restante |
|---|---|---|---|
| `playstore` | GMS + Play Store + GSF + permissions/overlays | **244 MiB** | 92 MiB |
| `playstore`, GMS vivo déjà présent | Play Store + GSF + permissions/overlays | **105 MiB** | 231 MiB |
| `core` | ci-dessus + PartnerSetup + deux sync adapters | **251 MiB** | 85 MiB |
| `full` | tout sauf SetupWizard | **1 061 MiB** | **refusé** |

Le dernier scan de build a trouvé dans le `product` vivo :

```
apex/com.google.android.gmssystem.prodvic.apex
app/GoogleCalendarSyncAdapter/GoogleCalendarSyncAdapter.apk
app/GoogleLocationHistory/GoogleLocationHistory.apk
```

Donc le port a peut-être déjà le cœur GMS. Le script le détecte et garde l'apex
existant par défaut : le profil `playstore` tombe alors à **105 MiB**. Ce point
n'est pas vérifié : on ne connaît ni la version de cet apex, ni si le Play Store
de MindTheGapps l'accepte. À contrôler au premier boot (`dumpsys apex`).

## Décision de place

Cette section tranche le budget. Elle remplace le choix « au cas par cas » par
une seule combinaison : le profil `playstore`, six dossiers vivo retirés, GCam
installé, et un clavier gardé. Les tailles d'arbre viennent de
`reports/last-run.md`, section 11. Le facteur arbre → image est mesuré deux fois :
10 604 → 7 315 MiB (0,69) et 10 113 → 6 922 MiB (0,68). On prend **0,68**,
fourchette 0,65 à 0,72.

### Ce que le profil `playstore` installe vraiment

| Fichier | Taille | Obligatoire | Rôle |
|---|---|---|---|
| `priv-app/Phonesky/Phonesky.apk` | 102,0 MiB | oui | l'application Play Store |
| `priv-app/GoogleServicesFramework/GoogleServicesFramework.apk` | 1,1 MiB | oui | compte Google, jetons, GSF |
| `apex/com.google.android.gmssystem.prodvic.apex` | 139,7 MiB | oui, sauf si déjà dans `product` | Play services |
| 4 overlays RRO GMS | 37,7 KiB | non, mais gratuit | réglages GMS |
| permissions, sysconfig, default-permissions, `gapps.rc`, certificat fsverity | 0,06 MiB | oui | allowlist des permissions privilégiées |
| `lib64/libjni_latinimegoogle.so`, dialer support jar et xml | 1,1 MiB | non | seulement pour Gboard et le téléphone Google |

Total : **244,0 MiB** avec l'apex GMS, **105 MiB** si l'apex vivo est gardé.

Pour ouvrir le Play Store, se connecter et installer une application, rien
d'autre n'est nécessaire. `GooglePartnerSetup`, les deux sync adapters,
`Velvet`, `SpeechServicesByGoogle`, `SetupWizard`, `GoogleRestore` et
`Wellbeing` ne servent pas à ce parcours.

**Il manque un clavier.** `ci/build6.sh` retire tout dossier dont le nom contient
`vivo`, `jovi`, `bbk`, `iqoo` ou `vgame`. `priv-app/JoviIme` (171 MiB d'arbre)
n'est donc plus dans l'image. Sans clavier, on ne peut pas taper le mot de passe
Google. Décision : garder `JoviIme` (+116 MiB d'image). Si `system_ext` fournit
déjà un clavier, ce coût disparaît ; le contrôle est `ime list -s` au premier
boot.

### Ce qu'on retire, et ce qu'on ne peut plus retirer

Déjà retirés par `ci/build6.sh` et `ci/build9.sh`, donc **non disponibles** :
`VivoCamera` 540, `VivoThemeRes` 159, `LiveWallpaperBoxRes` 140, `GameCube` 110,
`HiBoard` 92, `BBKAppStore` 92, `VoiceWakeup` 90, `NightPearlUI` 62, et tous les
dossiers `*vivo*`, `*jovi*`, `*bbk*`, `*iqoo*`, `*vgame*`. Le retrait de
`VivoCamera` ne peut pas être compté une deuxième fois.

Retrait retenu (aucun service noyau, uniquement des fonctions IA) :

| Dossier restant | Arbre | Image à 0,68 | Ce qu'il fait |
|---|---|---|---|
| `app/AIService` | 271 MiB | 184 MiB | service IA vivo |
| `app/VisionAid` | 147 MiB | 100 MiB | vision, reconnaissance |
| `app/AIEngine` | 106 MiB | 72 MiB | moteur IA |
| `priv-app/AiAgent` | 82 MiB | 56 MiB | agent vocal |
| **Total** | **606 MiB** | **412 MiB** | fourchette 394 à 436 |

Retrait facultatif, si GCam ou ses configs prennent plus que prévu :
`app/Favorite` 116 MiB (79 image) et `app/GlobalSearch` 79 MiB (54 image),
soit +133 MiB d'image.

On garde `HybridPlatform` (205 MiB) : il héberge des services de mini-apps et
n'est pas prouvé inutile. On garde aussi `PcSuite`, `DeviceAccessory`, `UpSlide`,
`SmartAnswer` et `ConnectCenter` (142 MiB d'arbre) : petits, et liés au matériel.

Doublons : `product` contient déjà `GoogleCalendarSyncAdapter` (3,0 MiB) et
`GoogleLocationHistory` ; on les garde, ils servent au compte Google et pèsent
moins de 5 MiB. `system_ext` est recopié tel quel depuis l'OTA : aucun gain
possible sans le reconstruire, ce qui n'est pas au programme. Aucune mesure des
doublons `system`/`system_ext` n'existe : rien n'est annoncé pour eux.

### Combinaison finale

| Ligne | MiB |
|---|---|
| Marge libre du dernier build | 336 |
| Retrait des quatre dossiers IA | +412 |
| Clavier `JoviIme` gardé | −116 |
| Play Store, apex GMS vivo gardé | −105 |
| GCam `LMC8.4_R15_ruler.apk` (138 425 688 octets, mesuré) | −132 |
| **Solde** | **395** |
| Réserve de sécurité | −48 |
| **Disponible** | **347** |

Fourchette avec le facteur 0,65 à 0,72 : **329 à 371 MiB disponibles**. Si
l'apex GMS manque dans `product`, retirer 140 MiB : il reste **207 MiB**. Si
`system_ext` fournit un clavier, on gagne 116 MiB : **463 MiB**.

Ce qui reste de vivo : lanceur, `Settings`, `SystemUI`, `NewCall`, `Contacts`,
`Mms`, `TeleService`, `ConnBase`, `PackageInstaller`, `SetupWizard` et
`JoviIme`. Ce qui s'ajoute : `Phonesky`, `GoogleServicesFramework`, les overlays
et la configuration, puis GCam dans `product/app/GCam/`.

### Décision

1. Profil `playstore`. Jamais `core`, jamais `full`.
2. Garder l'apex GMS vivo. S'il manque, le build reste dans le budget.
3. Retirer `AIService`, `VisionAid`, `AIEngine` et `AiAgent` dans `ci/build6.sh`,
   avant le `mkfs.erofs`.
4. Garder `JoviIme`, sinon aucun mot de passe Google n'est saisissable.
5. Installer GCam (132 MiB) après le retrait et avant le `mkfs.erofs` de
   `product`.
6. Contrôler au premier boot : `pm list packages | grep -iE 'vending|gsf|gms'`,
   `ime list -s`, `dumpsys apex | grep -i gms`.

La ligne exacte pour le chat du build :

```bash
sudo -E bash hw/gapps/gapps-inject.sh \
  --zip "$W/dl/gapps.zip" \
  --sha256 "$GAPPS_SHA256" \
  --tree "$P" --partition product \
  --profile playstore --free-mib 336 --reserve-mib 48 --apply
```

`--free-mib 336` reste la valeur prudente : elle ignore le gain des retraits.
Le contrôle final de `ci/build12.sh` refuse toujours un `super` trop plein.

## 3. Les paquets Google

### 3.1 Obligatoires pour le Play Store

| Paquet | Module MindTheGapps | Taille | Rôle |
|---|---|---|---|
| `com.google.android.gms` | `apex/com.google.android.gmssystem.prodvic.apex` | 139,7 MiB | Play services. Sans lui le Play Store ne tourne pas |
| `com.android.vending` | `priv-app/Phonesky` | 102,0 MiB | le Play Store lui-même |
| `com.google.android.gsf` | `priv-app/GoogleServicesFramework` | 1,1 MiB | compte Google, GSF |
| permissions, sysconfig, overlays, `gapps.rc`, certificat fsverity | `etc/`, `overlay/` | 1,2 MiB | allowlist des permissions privilégiées, configuration GMS, apex autorisé |

Sans l'allowlist `privapp-permissions-*.xml`, le Play Store peut être installé
mais `system_server` refuse ses permissions `signature|privileged`, et sur une
build `user` il peut s'arrêter au boot. Ce n'est pas une option.

### 3.2 Recommandés pour le compte Google

| Paquet | Module | Taille | Remarque |
|---|---|---|---|
| `com.google.android.partnersetup` | `GooglePartnerSetup` | 1,7 MiB | certains services attendent le partner setup |
| `com.google.android.syncadapters.calendar` | `GoogleCalendarSyncAdapter` | 3,0 MiB | synchronisation, pas d'interface, donc pas de conflit |
| `com.google.android.syncadapters.contacts` | `GoogleContactsSyncAdapter` | 1,4 MiB | idem |

### 3.3 Optionnels, mais hors budget

| Paquet | Module | Taille | Pourquoi non |
|---|---|---|---|
| `com.google.android.googlequicksearchbox` | `Velvet` + `VelvetTitan` | 232 + 378 MiB | à eux seuls plus que la marge |
| `com.google.android.tts` | `SpeechServicesByGoogle` | 71,5 MiB | optionnel |
| `com.google.android.marvin.talkback` | `talkback` | 42,4 MiB | accessibilité |
| `com.google.android.apps.kids.familylinkhelper` | `FamilyLinkParentalControls` | 29,9 MiB | optionnel |
| `com.google.android.apps.restore` | `GoogleRestore` | 27,7 MiB | seulement utile au setup |
| `com.google.android.apps.wellbeing` | `Wellbeing` | 24,5 MiB | optionnel |
| `com.google.android.projection.gearhead` | `AndroidAutoStub` | 3,9 MiB | Android Auto |
| `com.google.android.gm.exchange` | `PrebuiltExchange3Google` | 0,5 MiB | Exchange dans Gmail |
| `com.google.android.feedback` | `GoogleFeedback` | 0,5 MiB | rapports de plantage |
| `com.google.android.setupwizard` | `SetupWizard` | 17,4 MiB | **à ne pas installer**, voir ci-dessous |

Le vrai MindTheGapps ne propose pas de variante « core » : le zip est unique.
Les profils sont donc un filtre du script. NikGapps publie des variantes
(core, basic, omni, stock, full) : le script lit le zip et applique le même
filtre. Les tailles NikGapps ne sont pas mesurées ici ; lancer `--list` sur le
zip téléchargé avant de décider.

### 3.4 Ce qu'il ne faut pas installer

- **`SetupWizard` Google** : le `product` vivo a déjà `priv-app/SetupWizard`.
  Deux assistants de premier démarrage se disputent `HOME` et `BOOT_COMPLETED`.
  Le résultat va du menu de choix au setup en boucle. Garder celui de vivo.
- **Un deuxième `Velvet` ou un deuxième navigateur** : voir les conflits.
- **`GoogleLocationHistory`** s'il est déjà dans le `product` vivo : ne pas
  dupliquer.

### 3.5 Ce qui doit rester signé par Google

Ces fichiers ne se re-signent pas, ne se modifient pas, ne se recompressent pas
différemment :

| Paquet | Pourquoi |
|---|---|
| `com.google.android.gms` (dans l'apex) | signature vérifiée par le Play Store et par les apps Google |
| `com.android.vending` | Play Integrity et mise à jour automatique |
| `com.google.android.gsf` | compte Google |
| `com.google.android.partnersetup` | partage d'UID avec les apps Google |
| les deux sync adapters | ils tournent sous `com.google.uid.shared` ; une autre signature casse le compte |
| les overlays GMS | RRO signés, ciblent les paquets Google |

Règle : **aucun APK Google n'est signé ni modifié par le build.** Une signature
différente casse l'UID partagé `com.google.uid.shared`, les mises à jour Play et
l'attestation. Si un réglage doit changer, c'est un overlay séparé ou une
propriété, pas l'APK.

## 4. Les conflits

### 4.1 Deux copies du même paquet

Le cas réel : `product/apex/com.google.android.gmssystem.prodvic.apex` existe
déjà dans l'OTA vivo, et MindTheGapps apporte un fichier du même nom.

Le script :

- garde l'apex existant par défaut et n'installe que le Play Store, GSF et la
  configuration (`105 MiB`) ;
- avec `--replace-gms`, il sauvegarde l'ancien puis écrit celui de MindTheGapps.

Précaution : `apexd` refuse de faire tourner une version d'APEX plus ancienne
que celle déjà installée. Si l'OTA vivo est plus récent que MindTheGapps, le
remplacement peut échouer au boot. Comparer après le premier démarrage :

```sh
adb shell dumpsys apex | grep -A3 gmssystem
```

Un paquet déjà présent avec le **même APK** est ignoré proprement (le script
compare les SHA256). Un paquet présent avec un **autre build** est gardé, sauf
`--on-conflict replace`, qui sauvegarde l'ancien dossier avant de le remplacer.

Deux dossiers avec le même nom de paquet dans une image ne sont pas valides :
`PackageManager` en choisit un et journalise l'autre. Le script refuse
`--on-conflict keep` dans ce cas.

### 4.2 Deux applications pour le même travail

C'est le cas téléphone, contacts, calendrier, horloge, navigateur. Le script
connaît les dossiers vivo observés dans les rapports de build :

| Rôle | Paquet Google possible | Dossier vivo observé | Effet si les deux sont là |
|---|---|---|---|
| téléphone | `com.google.android.dialer` (`GoogleDialer`) | `priv-app/NewCall`, `Dialer` | deux icônes ; l'appel sortant reste sur le composeur vivo (`config_defaultDialer` non modifié) |
| contacts | `com.google.android.contacts` | `priv-app/Contacts` | deux interfaces ; le fournisseur `com.android.providers.contacts` reste celui de vivo. Une app qui embarque le même `authority` casse la synchro |
| calendrier | `com.google.android.calendar` | `VivoCalendar`, `BBKCalendar` | deux interfaces ; même remarque pour `com.android.providers.calendar` |
| horloge | `com.google.android.deskclock` | `BBKClock`, `DeskClock` | deux icônes, deux alarmes possibles |
| navigateur | `com.android.chrome` | `VivoBrowser` (déjà retiré par `ci/debloat.txt`) | pas de conflit sur ce build |
| SMS | `com.google.android.apps.messaging` | `Mms` | deux apps SMS ; le rôle par défaut reste vivo |

Politique par défaut : **skip**. L'app Google n'est pas installée, l'app vivo
reste. C'est le choix sûr pour deux raisons :

1. le framework vivo garde ses composants par défaut (`config_defaultDialer`,
   `config_defaultSms`, etc.). Installer le composeur Google ne le rend pas
   par défaut, donc on ajoute une icône sans changer le comportement ;
2. les fournisseurs de contacts et de calendrier sont des composants système
   vivo. Une deuxième app qui déclare la même autorité fait échouer l'un des
   deux `ContentProvider`.

`--on-conflict replace` retire le dossier vivo (sauvegardé) et installe l'app
Google. À ne faire qu'après avoir vérifié que le framework ne référence pas le
paquet retiré, et avec un test réel. `--on-conflict keep` accepte les deux, avec
l'avertissement ci-dessus.

Résultat pratique : **le profil par défaut n'installe aucun de ces cinq
conflits.** MindTheGapps ne les contient pas de toute façon ; seul NikGapps
« stock » ou « full » les ajoute. Le Play Store n'en a pas besoin.

### 4.3 Cas du Play Store déjà présent

Si `product/priv-app/Phonesky` existe déjà (build global vivo), le script
compare les APK. Même fichier : rien à faire. Fichier différent : il le garde,
puis le signale. Remplacer un Play Store vivo par celui de MindTheGapps est
possible avec `--on-conflict replace`, mais les deux sont signés Google : la
mise à jour Play prendra le dessus de toute façon.

## 5. Pourquoi `product` et pas `system_ext`

- `ci/build7.sh` débloque `product`, puis reconstruit `out/product.img` avec
  `mkfs.erofs --mount-point=/product --file-contexts=product_file_contexts`.
  Les fichiers ajoutés dans l'arbre avant cette ligne sont dans l'image.
- `ci/build12.sh` prend `system_ext.img` de l'OTA vivo. Ce n'est pas l'arbre
  qui est reconstruit. Écrire dans l'arbre `system_ext` ne changerait donc pas
  le zip.
- MindTheGapps met `GoogleServicesFramework` et `SetupWizard` dans `system_ext`.
  Le script les **déplace dans `product`** : un `priv-app` peut vivre sur
  `product`, et l'allowlist XML est lue depuis `product/etc/permissions`.
- `--partition system_ext` existe, mais il refuse de faire croire que ça marche :
  il avertit qu'il faut une nouvelle étape `mkfs` dans `ci/`. Sans elle, rien
  n'arrive sur le téléphone.

Les labels SELinux viennent de `product_file_contexts` au moment du `mkfs`.
Un APK sous `product/priv-app/...` reçoit la règle générale
`u:object_r:system_file:s0`. Il ne faut pas poser de `chcon` à la main : le
`mkfs` écrase ou ignore, et `fsck.erofs --extract` perd les xattrs. Contrôler en
montant l'image, jamais en l'extrayant.

## 6. Procédure GApps

### 6.1 Télécharger et vérifier

```sh
cd /chemin/vers/originos7-s20
mkdir -p work/dl
curl -fL -o work/dl/gapps.zip \
  https://github.com/MindTheGapps/17.0.0-arm64/releases/download/MindTheGapps-17.0.0-arm64-20261127_104311/MindTheGapps-17.0.0-arm64-20261127_104311.zip
sha256sum work/dl/gapps.zip
# doit afficher :
# 3e4cbb79d9b5caf74ebbbfaacf2097a59c48ad9432eaeff4c879842fda3bbd75
```

Le zip n'est pas dans le dépôt : c'est un fichier Google, il n'est pas
redistribuable. `hw/gapps/known-sha256.txt` ne contient que l'empreinte.

### 6.2 Regarder ce que le zip contient

```sh
bash hw/gapps/gapps-inject.sh --zip work/dl/gapps.zip --list
```

`--list` montre les modules, leur classe et leur taille, et sort sans rien
écrire. Il ne regarde pas l'arbre : les conflits apparaissent à l'étape
suivante. Sans `--sha256`, le script lit l'empreinte dans `known-sha256.txt`
(nom de fichier exact).

### 6.3 Répétition à blanc

```sh
bash hw/gapps/gapps-inject.sh \
  --zip work/dl/gapps.zip \
  --tree work/vivo/root/product \
  --profile playstore \
  --free-mib 336 --reserve-mib 48
```

Le script affiche :

- la version Android du zip et celle de l'arbre (SDK 37 attendu) ;
- la taille à écrire et la marge ;
- chaque fichier et sa destination ;
- l'état des allowlists de permissions ;
- les conflits et les dossiers qu'il retirerait.

Avec `--profile full`, il s'arrête en code 4 et n'écrit rien. C'est voulu.

### 6.4 Écrire

```sh
bash hw/gapps/gapps-inject.sh \
  --zip work/dl/gapps.zip \
  --tree work/vivo/root/product \
  --profile playstore \
  --free-mib 336 --reserve-mib 48 \
  --report reports/gapps.txt \
  --apply
```

Si l'arbre appartient à root (cas du build, extraction par `sudo`), lancer avec
`sudo -E` :

```sh
sudo -E bash hw/gapps/gapps-inject.sh ... --apply
```

Le script relit chaque APK après copie et compare son SHA256 à celui du zip. Un
fichier remplacé est déplacé dans `work/vivo/root/gapps-backup-<date>/`, jamais
supprimé.

### 6.5 Le build reprend

`ci/build7.sh` fait ensuite son `mkfs.erofs` habituel. Rien d'autre à changer
dans le script, mais il faut **appeler l'injection avant la ligne `mkfs.erofs`**.
La liste de courses de la section 10 donne le bloc exact.

### 6.6 Après le flash, vérifier le Play Store

```sh
adb wait-for-device
adb shell getprop sys.boot_completed            # 1
adb shell pm list packages | grep -E 'com.android.vending|com.google.android.gms|com.google.android.gsf'
adb shell dumpsys package com.android.vending | grep -E 'versionName|firstInstallTime'
adb shell cmd package resolve-activity -a android.intent.action.MAIN -c android.intent.category.APP_MARKET
adb shell logcat -d | grep -iE 'privapp|PackageManager|Failed to scan|vending|gms'
```

Attendu : trois paquets, une activité `APP_MARKET` qui pointe sur
`com.android.vending`, aucune ligne `PrivappPermissions` en erreur.

Ouvrir le Play Store, se connecter avec un compte, installer une petite app.
Trois signes d'un problème :

| Symptôme | Cause probable | Piste |
|---|---|---|
| le Play Store se ferme aussitôt | permission privilégiée manquante ou version GMS incompatible | `logcat` autour de `vending`, compléter l'allowlist, envisager `--replace-gms` |
| « Cet appareil n'est pas certifié » | `ro.build.fingerprint` vivo + boot modifié | limite du port, voir Play Integrity |
| le téléphone boucle après le logo | allowlist incomplète avec `ro.control_privapp_permissions=enforce` | restaurer l'image sans GApps, corriger le XML |

## 7. Procédure Magisk

### 7.1 Construire le zip Magisk

Le build doit tourner **après** `ci/build16.sh`, qui met `boot.img` dans
`work/art/`.

```sh
bash hw/magisk/magisk-boot.sh \
  --boot work/art/boot.img \
  --out out
```

Sorties :

```
out/magisk-boot-v31.1.zip
out/magisk-boot-v31.1.zip.sha256
```

Le script :

1. refuse un `boot.img` dont le SHA256 n'est pas celui de
   `hw/magisk/boot.sha256` (valeur mesurée : `df86ef85...f7f243`, 67 108 864
   octets) ;
2. télécharge Magisk v31.1 et vérifie le SHA256 de l'APK ;
3. extrait `boot_patch.sh`, `util_functions.sh`, le `magiskboot` de l'hôte et
   les binaires arm64 (`magisk`, `magiskinit`, `init-ld`) ;
4. applique le patch, puis vérifie que `init` est devenu `magiskinit`, que
   `overlay.d/sbin/magisk.xz`, `overlay.d/sbin/init-ld.xz` et `.backup/.magisk`
   sont dans le ramdisk, et que la taille du noyau n'a pas changé ;
5. fabrique un zip qui contient **uniquement** `boot.img`, `boot.sha256` et
   `META-INF/`. Il vérifie la liste des membres et refuse tout autre fichier.

Le zip ne remplace pas celui de la ROM : c'est un second fichier, flashé plus
tard.

### 7.2 Flasher, après le premier démarrage

1. Démarrer la ROM une première fois, sans Magisk, et vérifier que le téléphone
   arrive à l'écran d'accueil. C'est le point de référence.
2. Redémarrer en TWRP.
3. `Install` > `magisk-boot-v31.1.zip`.
4. Le script TWRP intégré vérifie le modèle (`SM-G980F` / `SM-G981B`), le nom
   `x1s`, le SHA256 de `boot.img`, sauvegarde le boot courant dans
   `/sdcard/OriginOS7-backup/boot-before-magisk.img`, écrit `boot`, puis relit
   la partition et compare le SHA256. Un écart arrête tout avant redémarrage.
5. `Reboot` > `System`.

Vérifier :

```sh
adb shell magisk -v          # v31.1
adb shell su -c id           # uid=0(root)
```

Aucun module, aucun Zygisk, aucune liste de blocage au premier boot. Le root
suffit. Les modules s'ajoutent un par un, après un redémarrage réussi.

### 7.3 Après une mise à jour de la ROM

Le zip de ROM réécrit `boot.img` : Magisk est perdu. Reflasher
`magisk-boot-v31.1.zip` après le premier démarrage de la nouvelle build. Ne pas
réutiliser un zip Magisk fait pour un autre `boot.img` : le hash le refuse, et
c'est volontaire.

## 8. Précautions : ce qui provoque une boucle de démarrage

1. **GApps après le premier boot.** `system_server` a déjà lu les permissions.
   L'app tourne sans ses permissions privilégiées, ou le Play Store se ferme.
   Il faut alors formater `/data` et reflasher l'image. La règle : GApps dans
   l'image, jamais après.
2. **Allowlist de permissions incomplète.** Avec
   `ro.control_privapp_permissions=enforce` (défaut des builds `user`), un
   `priv-app` qui demande une permission `signature|privileged` absente de
   l'allowlist fait échouer `system_server`. Le téléphone reste sur le logo. Ne
   pas « corriger » avec `ro.control_privapp_permissions=disable` : ça masque
   l'erreur, baisse la sécurité et ne rend pas Play Integrity meilleur.
3. **Deux assistants de démarrage.** `SetupWizard` Google + `SetupWizard` vivo
   se disputent le premier écran. Ne pas installer celui de Google.
4. **Deux copies d'un paquet.** Deux dossiers, même `package` : `PackageManager`
   en ignore un et journalise une erreur. Le script refuse, sauf remplacement
   explicite.
5. **Re-signer un APK Google.** Casse `com.google.uid.shared`, les mises à jour
   Play et l'attestation. Ne jamais passer un APK Google dans `apksigner`,
   `zipalign` ou un outil de modification.
6. **Dépasser le budget `super`.** `ci/build12.sh` refuse alors le zip, ou
   `lpmake` échoue. La marge actuelle est de 336 MiB. Le profil `playstore`
   laisse 92 MiB ; garder au moins 52 MiB libres.
7. **Perdre les labels SELinux.** `mkfs.erofs` doit garder
   `--mount-point=/product` et `--file-contexts=product_file_contexts`, avec les
   chemins `/product/...` non réécrits. Vérifier en montant l'image, pas en
   l'extrayant.
8. **Magisk avant le premier boot.** Si le téléphone ne démarre pas, on ne sait
   pas si c'est la ROM, les GApps ou Magisk. Un problème à la fois.
9. **Magisk + KernelSU.** Deux roots se disputent SELinux et les modules. Ne
   jamais installer les deux.
10. **Un boot patché d'une autre build.** Le hash d'entrée est vérifié. Un
    noyau différent ne démarre pas, ou démarre sans écran.
11. **Toucher à `vbmeta` ou reverrouiller le bootloader.** Le port utilise un
    `vbmeta` patché (vérification désactivée). Reverrouiller casse le boot et
    peut effacer les données. Ne pas flasher de `vbmeta` stock.
12. **Effacer `dtbo`.** Le zip Magisk n'écrit que `boot`. `dtbo` reste celui
    d'ArtisanROM. Un `dtbo` incompatible donne un écran noir ou un tactile mort.
13. **Attendre trop peu au premier boot.** Le premier démarrage peut durer
    10 minutes, avec un redémarrage automatique. Le dexopt du Play Store prend
    du temps. Ne pas débrancher.
14. **Play Integrity.** Le bootloader est déverrouillé et le `vbmeta` patché :
    `DEVICE` et `STRONG` ne sont pas atteignables. `BASIC` au mieux. Les applis
    bancaires peuvent refuser. Ce n'est pas un réglage à corriger.

### 8.1 Si ça ne démarre pas

```sh
adb devices
adb shell getprop sys.boot_completed
adb logcat -d > logcat.txt
adb shell "cat /proc/last_kmsg" > last_kmsg.txt 2>/dev/null
adb shell "cat /sys/fs/pstore/console-ramoops-0" > ramoops.txt 2>/dev/null
adb pull /tmp/recovery.log recovery.log
```

Chercher dans le log : `PrivappPermissions`, `Failed to scan`, `Signature
mismatch`, `apex`, `SELinux`, `avc: denied`, `vending`, `gms`.

## 9. Retour arrière

### 9.1 Enlever Magisk

Le zip a sauvegardé le boot d'avant :

```sh
adb shell "dd if=/sdcard/OriginOS7-backup/boot-before-magisk.img of=/dev/block/by-name/boot"
adb reboot
```

Ou, en TWRP : `Install` > `Install Image` > `boot-before-magisk.img` > `Boot`.
Autre solution : extraire `boot.img` du zip de ROM et le flasher de la même
façon. Aucun formatage de données n'est nécessaire pour enlever Magisk.

### 9.2 Enlever les GApps

L'image `product` est reconstruite par le build : le plus simple est de
reflasher le zip de ROM sans GApps. Le flash formate `/data` (le script de ROM
le prévoit). Si le build a gardé une copie de `product.img` d'avant injection,
la restaurer évite le reflash complet :

```sh
adb shell "dd if=/sdcard/product-no-gapps.img of=/dev/block/mapper/product"
```

Cette commande n'est valable que si la taille de l'image correspond exactement
à la partition. En pratique, reflasher le zip est plus sûr.

### 9.3 Retour complet

Firmware stock Android 13 du modèle exact (SM-G980F ou SM-G981B), AP + BL + CP
+ CSC, avec Odin. C'est la seule méthode garantie. Le pack TWRP d'ArtisanROM
(`odin/README.md`) suffit pour revenir à un recovery utilisable, pas pour
restaurer Android.

## 10. Liste de courses pour le chat du build

Rien de ce qui suit n'est dans `ci/` : le chat du build applique.

| # | Fichier | Destination dans le build | Quand |
|---|---|---|---|
| 1 | `hw/gapps/gapps-inject.sh` | appelé depuis `ci/build7.sh` | après le retrait des apps vivo, **avant** `mkfs.erofs` de `product` |
| 2 | zip MindTheGapps 17 arm64 | `work/dl/gapps.zip`, non versionné | téléchargé au début du build, SHA256 imposé |
| 3 | `hw/gapps/known-sha256.txt` | lu par le script | rien à copier |
| 4 | `hw/gapps/packages.tsv` | référence pour la revue | rien à copier |
| 5 | `hw/magisk/magisk-boot.sh` | lancé après `ci/build16.sh` | entrée `work/art/boot.img`, sortie `out/magisk-boot-v31.1.zip` |
| 6 | `hw/magisk/boot.sha256` | lu par le script | mettre à jour si ArtisanROM change |
| 7 | `hw/magisk/zip/update-binary` et `updater-script` | copiés dans le zip Magisk par le script | ne vont **pas** dans le zip de ROM |
| 8 | `out/magisk-boot-v31.1.zip` | artefact séparé (release ou artifact) | après `ci/build16.sh`, jamais dans `OriginOS7-S20.zip` |
| 9 | sonde GApps dans `ci/build13.sh` | ajouter `priv-app/Phonesky/Phonesky.apk` au `check_img` de `product` | après le build de l'image |

### 10.1 Téléchargement (dans `ci/build2.sh` ou au début de `build7.sh`)

```bash
GAPPS_URL="https://github.com/MindTheGapps/17.0.0-arm64/releases/download/MindTheGapps-17.0.0-arm64-20261127_104311/MindTheGapps-17.0.0-arm64-20261127_104311.zip"
GAPPS_SHA256="3e4cbb79d9b5caf74ebbbfaacf2097a59c48ad9432eaeff4c879842fda3bbd75"

if [ ! -s "$W/dl/gapps.zip" ]; then
  curl -fL --retry 2 -o "$W/dl/gapps.zip" "$GAPPS_URL" || bad "telechargement GApps"
fi
GOT=$(sha256sum "$W/dl/gapps.zip" | cut -d' ' -f1)
[ "$GOT" = "$GAPPS_SHA256" ] || bad "SHA256 GApps: $GOT"
```

### 10.2 Injection (dans `ci/build7.sh`, avant le `mkfs.erofs`)

```bash
if [ -s "$W/dl/gapps.zip" ]; then
  sudo -E bash hw/gapps/gapps-inject.sh \
    --zip "$W/dl/gapps.zip" \
    --sha256 "$GAPPS_SHA256" \
    --tree "$P" \
    --partition product \
    --profile playstore \
    --free-mib 336 \
    --reserve-mib 48 \
    --report "$PWD/reports/gapps.txt" \
    --apply \
    || { echo "ECHEC: injection GApps" >> "$R"; exit 1; }
  echo "- GApps injectees, voir reports/gapps.txt" >> "$R"
fi
```

`$P` et `$R` sont déjà définis dans `ci/build7.sh`. L'appel doit être **après**
la boucle qui retire les apps vivo et **avant** :

```bash
sudo mkfs.erofs -zlz4hc --mount-point=/product \
  --file-contexts=/tmp/product_file_contexts.mp "$O/product.img" "$P"
```

Sans `--apply`, le build ne fait qu'un rapport. C'est utile pour un premier run
de contrôle.

### 10.3 Magisk (après `ci/build16.sh`)

```bash
if [ -s "$W/art/boot.img" ]; then
  bash hw/magisk/magisk-boot.sh --boot "$W/art/boot.img" --out "$O" \
    || { echo "ECHEC: zip Magisk" >> "$R"; exit 1; }
  echo "- Magisk: $(ls -l "$O"/magisk-boot-*.zip | awk '{print $5" bytes"}')" >> "$R"
fi
```

Publier `out/magisk-boot-v31.1.zip` et son `.sha256` séparément. Ne pas
l'ajouter dans `OriginOS7-S20.zip` : le zip de ROM ne doit écrire que ce que
`assets/updater-script` décrit, et Magisk se flashe après le premier démarrage.

### 10.4 Contrôle des labels (dans `ci/build13.sh`)

La ligne `check_img` de `product` doit inclure un fichier GApps :

```bash
check_img "$O/product.img" product etc/build.prop etc/selinux/product_file_contexts \
  app/Contacts/Contacts.apk priv-app/Phonesky/Phonesky.apk
```

Attendu : `u:object_r:system_file:s0`. C'est une modification de `ci/`, donc à
faire par le chat du build, avec un run.

## 11. Ce qui ne peut pas marcher, et l'alternative

| Problème | Réalité | Alternative |
|---|---|---|
| MindTheGapps complet | 1 078 MiB pour 336 MiB de marge | profil `playstore` (244 MiB), ou `105 MiB` si le GMS vivo reste |
| Google app, Talkback, TTS, Wellbeing | 500 MiB à eux quatre | les installer depuis le Play Store après le premier boot, dans `/data` |
| Google Dialer / Contacts / Calendar / Clock par défaut | le framework vivo garde ses composants par défaut | garder les apps vivo ; ou remplacer et tester sur l'appareil |
| Play Integrity `DEVICE` / `STRONG` | bootloader déverrouillé, `vbmeta` patché, empreinte vivo | aucune. `BASIC` au mieux |
| Applis bancaires | refusent souvent l'attestation | rien côté ROM |
| Mises à jour OTA | ce port n'a pas d'OTA ; `addon.d` de MindTheGapps est ignoré | reflasher à la main |
| Doute sur le GMS vivo | version et signature inconnues | commencer sans `--replace-gms` ; si le Play Store se ferme, tester `--replace-gms` avec une sauvegarde |

Le point le plus incertain n'est pas la place : c'est la **compatibilité entre
le GMS de l'OTA vivo et le Play Store de MindTheGapps**. Le script permet les
deux chemins, mais seul un boot réel dira lequel marche.

## 12. Fichiers de ce lot

| Fichier | Rôle |
|---|---|
| `hw/gapps/gapps-inject.sh` | injection, dry-run par défaut, hash, budget, conflits |
| `hw/gapps/packages.tsv` | paquets, classes, tailles mesurées |
| `hw/gapps/known-sha256.txt` | empreinte MindTheGapps 17 arm64 |
| `hw/gapps/README.md` | index court |
| `hw/magisk/magisk-boot.sh` | patch du boot, vérification, zip |
| `hw/magisk/boot.sha256` | empreinte attendue du boot ArtisanROM |
| `hw/magisk/zip/update-binary` | script TWRP : contrôle, sauvegarde, écriture, relecture |
| `hw/magisk/zip/updater-script` | fichier de présence |
| `hw/magisk/README.md` | index court |

État : les scripts ont été vérifiés sur le vrai zip MindTheGapps (liste,
tailles, refus de budget, injection dans un arbre factice) et sur une image de
boot synthétique (patch Magisk, contrôle du ramdisk, contenu du zip). L'ordre à
suivre : boot sans GApps, puis GApps, puis Play Store, puis Magisk.
