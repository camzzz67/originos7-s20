# Tester et flasher depuis l'ordinateur, en USB

Ces outils se lancent depuis l'ordinateur, avec `adb` et le câble USB. Ils ne
demandent rien sur l'écran du téléphone, à part accepter le débogage USB une
fois.

Trois commandes :

- `test-boot` : attend l'appareil, regarde s'il est en système, en recovery ou
  en mode download, ramasse les preuves du démarrage, puis affiche un verdict en
  français avec la cause probable et la prochaine action.
- `flash-pc` : vérifie le zip et son SHA256, affiche un résumé, demande une
  confirmation, pousse le zip sur `/sdcard/`, lance `twrp install` et lit le
  résultat. En cas d'échec, il lance la collecte de diagnostic et affiche le
  verdict.
- `recover-pc` : remet une configuration qui démarre quand un flash a laissé le
  téléphone sans système. Il vérifie le modèle, les partitions, l'espace et les
  empreintes, écrit chaque image, relit la partition, puis redémarre et lance le
  diagnostic.

C'est la version PC de [docs/BOOT-DIAG.md](BOOT-DIAG.md), qui reste la version
TWRP. Les deux outils de test partagent le même fichier de règles
(`tools/pc-test/verdict.rules`), donc le verdict est le même.

Rien n'est envoyé sur Internet. `test-boot` lit et copie. `flash-pc` et
`recover-pc` n'écrivent qu'après une réponse `oui` tapée à la main.

## 1. Les trois étapes du test

### Étape 1 — Vérifier `adb` et l'appareil

Brancher le S20 à l'ordinateur. Ouvrir un terminal dans le dossier
`originos7-s20/tools/pc-test`, puis :

```
adb version
adb devices
```

Attendu : `Android Debug Bridge version 1.0.41` (ou plus récent), puis une ligne
avec le numéro de série du téléphone et l'état `device`.

- Si `adb` n'est pas trouvé : installer les Platform-Tools Android
  (`https://developer.android.com/tools/releases/platform-tools`), ajouter le
  dossier au `PATH`, puis ouvrir un nouveau terminal.
- Si l'état est `unauthorized` : déverrouiller le téléphone et accepter
  « Autoriser le débogage USB ? ». Cocher « Toujours autoriser ».
- Si `adb devices` est vide : vérifier le câble, changer de port, puis
  `adb kill-server`. Sur le téléphone, `Paramètres` > `Options pour les
  développeurs` > `Débogage USB` doit être activé.

### Étape 2 — Lancer le test

Faire cette étape après `Reboot > System` dans TWRP, ou dès que le téléphone est
bloqué et rebranché.

**Windows**, dans un terminal (Invite de commandes ou PowerShell) :

```
cd C:\chemin\vers\originos7-s20\tools\pc-test
test-boot.bat
```

**Linux ou macOS :**

```
cd chemin/vers/originos7-s20/tools/pc-test
sh test-boot.sh
```

Le script attend l'appareil 120 secondes. C'est le temps normal : pendant une
boucle de logo, `adb` répond souvent quelques secondes par cycle.

Options utiles :

| Besoin | Windows | Linux et macOS |
|---|---|---|
| Attendre plus longtemps | `test-boot.bat -Wait 240` | `sh test-boot.sh --wait 240` |
| Deux téléphones branchés | `test-boot.bat -Serial R58M1234` | `sh test-boot.sh --serial R58M1234` |
| Écrire ailleurs | `test-boot.bat -Out D:\diag` | `sh test-boot.sh --out /tmp/diag` |

Le script affiche le mode détecté, la liste des fichiers collectés, puis le
verdict. Compter une à trois minutes : `logcat` et `dumpsys` sont longs.

### Étape 3 — Lire le verdict

Le verdict est affiché à la fin et écrit dans
`tools/pc-test/runs/run-<date>/VERDICT-fr.txt`. Le dossier s'ouvre sur :

| Verdict | Sens | Prochaine action |
|---|---|---|
| `DEMARRE CORRECTEMENT` | `sys.boot_completed=1`, Android a fini de démarrer | Faire les 14 contrôles de [docs/TESTING.md](TESTING.md) et remplir le tableau |
| `PLANTAGE AU DEMARRAGE` | Android n'a pas fini de démarrer ; la cause probable est nommée | Faire l'action de la ligne « Prochaine action » |
| `RECOVERY` | Le téléphone est dans TWRP, Android n'est pas lancé | Lire la cause ; pour revenir : `Restore` Boot + Dtbo, `Format Data`, `Reboot > System` |
| `MODE DOWNLOAD` | Le téléphone est sur l'écran Odin, aucun système ne répond | Voir la section 6 |
| `AUCUNE TRACE` | Aucun journal exploitable | Redémarrer, attendre 60 secondes, relancer ; sinon collecte TWRP |

Chaque constat du bloc `DETAIL` donne quatre choses : le niveau, la cause
probable, les lignes du journal qui la montrent (avec le nom du fichier), et la
prochaine action.

Les niveaux, du plus grave au moins grave :

| Niveau | Sens |
|---|---|
| `BLOQUANT` | Suffit à empêcher le démarrage. À corriger en premier |
| `PROBABLE` | Explique le symptôme dans la plupart des cas. À vérifier |
| `A VERIFIER` | Les fichiers manquent ou ne permettent pas de conclure |
| `INFO` | État lu, sans problème |

## 2. Flasher depuis l'ordinateur

Le flash se fait dans TWRP, mais les commandes se tapent sur l'ordinateur. Le
script vérifie tout avant d'écrire, et il ne fait rien sans un `oui` tapé à la
main.

### Ce qu'il faut avant

1. Le téléphone dans TWRP : `Volume Haut` + `Power`, jusqu'à l'écran TWRP.
2. `OriginOS7-S20.zip` sur l'ordinateur, à côté du script ou dans
   `Téléchargements`. Sinon, passer le chemin avec `--zip`.
3. Le SHA256 annoncé pour ce zip. La valeur par défaut est celle de
   [docs/TESTING.md](TESTING.md) :
   `48314c2209ccaf2589ed8e84330846f6ce283d58bb801a00eeafe5eab5f7a569`.
   Si la version a changé, passer la nouvelle valeur avec `--sha256`.

### La commande exacte

**Windows :**

```
cd C:\chemin\vers\originos7-s20\tools\pc-test
flash-pc.bat
```

**Linux ou macOS :**

```
cd chemin/vers/originos7-s20/tools/pc-test
sh flash-pc.sh
```

Pour vérifier sans rien installer :

```
flash-pc.bat --check-only
sh flash-pc.sh --check-only
```

Options :

| Besoin | Windows | Linux et macOS |
|---|---|---|
| Choisir le zip | `flash-pc.bat -Zip D:\OriginOS7-S20.zip` | `sh flash-pc.sh --zip /chemin/x.zip` |
| Autre empreinte | `flash-pc.bat -Sha256 <hex>` | `sh flash-pc.sh --sha256 <hex>` |
| Deux téléphones | `flash-pc.bat -Serial R58M1234` | `sh flash-pc.sh --serial R58M1234` |
| Vérifier seulement | `flash-pc.bat --check-only` | `sh flash-pc.sh --check-only` |

### Le résumé attendu

Avant toute écriture, le script affiche ce bloc. Les valeurs changent, la forme
non :

```
FLASH DEPUIS LE PC - RESUME
----------------------------------------
Zip            : OriginOS7-S20.zip
Taille         : 7571771584 octets (7.05 Gio)
SHA256 calcule : 48314c2209ccaf2589ed8e84330846f6ce283d58bb801a00eeafe5eab5f7a569
SHA256 annonce : 48314c2209ccaf2589ed8e84330846f6ce283d58bb801a00eeafe5eab5f7a569
Modele         : SM-G980F (device x1s)
TWRP           : 3.7.0_12-1
Partitions     : 68 trouvees
                 boot:present dtbo:present vbmeta:present super:present userdata:present
Espace /sdcard : 9437184 Ko libres (9.00 Gio)
Cible          : /sdcard/OriginOS7-S20.zip

OK   zip present et conforme
OK   empreinte SHA256 identique a celle annoncee
OK   espace suffisant sur /sdcard
OK   partitions attendues presentes
OK   commande twrp disponible
```

Puis la question :

```
Installer ce zip maintenant ? Taper oui pour continuer :
```

Toute autre réponse arrête tout : rien n'est copié, rien n'est installé.

Ensuite le script copie le zip (la progression s'affiche), vérifie la taille sur
le téléphone, lance `twrp install` avec la sortie complète à l'écran, puis
affiche le résultat.

### Ce qu'il faut faire selon le résultat

| Résultat | Sens | Prochaine action |
|---|---|---|
| `INSTALLATION REUSSIE` | `twrp install` a rendu la main avec le code 0 et aucune ligne d'erreur | Répondre `oui` au redémarrage, attendre 60 secondes, puis lancer `test-boot` |
| `ECHEC DE L'INSTALLATION` | Code différent de 0, ou ligne d'erreur (`E3004`, `assert failed`, espace, montage) | Lire les lignes d'erreur affichées. Le diagnostic est déjà lancé et son verdict s'affiche juste après. Envoyer le dossier complet |
| `ECHEC DE LA COPIE` | La taille sur le téléphone ne correspond pas au zip | Rien n'a été installé. Rebrancher le câble et relancer |
| `Verifications en echec` | Empreinte, espace, partition ou commande `twrp` manquante | Rien n'a été copié ni installé. Corriger le point nommé, puis relancer |
| `Mode --check-only` | Toutes les vérifications passent, rien n'est installé | Relancer sans `--check-only` pour flasher |

En cas d'échec, le script lance `test-boot` sur le téléphone encore en TWRP : il
copie `recovery.log`, `last_kmsg`, les partitions, puis affiche le verdict. Le
dossier du flash contient `resume.txt`, `push.log`, `install.log` et
`recovery-tail.txt`.

### Après le flash

1. Répondre `oui` au redémarrage, ou faire `Reboot > System` dans TWRP.
2. Attendre 60 secondes.
3. Lancer `test-boot.bat` ou `sh test-boot.sh` : le verdict dit si le système a
   démarré, et sinon pourquoi.

Ne pas débrancher le câble pendant la copie ou l'installation. Ne pas verrouiller
l'écran du téléphone.

## 3. Revenir en arrière

Quand un flash laisse le téléphone sans système, ce script remet une
configuration qui démarre. Il se lance depuis l'ordinateur, le téléphone en
TWRP, et il n'écrit qu'après un `oui` tapé à la main.

### Trois entrées, une seule à la fois

| Entrée | Ce qu'elle contient | Quand la choisir |
|---|---|---|
| Zip de restauration | un zip TWRP fait pour ce port : `boot`, `dtbo`, `vbmeta`, `super` | en premier choix |
| Zip de la ROM précédente, avec ses images | `EvolutionX.zip` et `boot.img`, `dtbo.img`, `vbmeta.img` | si le zip de restauration n'existe pas |
| Dossier de sauvegarde TWRP | `boot.emmc.win`, `dtbo.emmc.win`, ou leurs morceaux `.win000` | si seule la sauvegarde existe |

Le zip de restauration est la voie la plus robuste. Un seul fichier, une seule
empreinte, un seul `twrp install` : TWRP écrit les partitions dans le bon ordre
et le script n'écrit rien à la main. Les deux autres voies écrivent les images
avec `dd` ; c'est plus direct, mais c'est le script qui choisit la partition,
donc il relit chaque partition et compare l'empreinte.

Un dossier de sauvegarde ne contient en général que `boot` et `dtbo` : il remet
le noyau et le device tree, pas le système. Il ne suffit pas si `super` est
abîmé.

### La commande exacte

**Windows :**

```
cd C:\chemin\vers\originos7-s20\tools\pc-test
recover-pc.bat -RestoreZip D:\restore-x1s.zip -Sha256 <hex>
```

**Linux ou macOS :**

```
cd chemin/vers/originos7-s20/tools/pc-test
sh recover-pc.sh --restore-zip ~/restore-x1s.zip --sha256 <hex>
```

Avec la ROM précédente et ses images :

```
recover-pc.bat -RomZip D:\EvolutionX.zip -Images D:\images -RomSha256 <hex>
sh recover-pc.sh --rom-zip ~/EvolutionX.zip --images ~/images --rom-sha256 <hex>
```

Avec une sauvegarde TWRP :

```
recover-pc.bat -Backup D:\TWRP\BACKUPS\R58M1234\2026-12-01--10-00-00
sh recover-pc.sh --backup ~/TWRP/BACKUPS/R58M1234/2026-12-01--10-00-00
```

L'empreinte est obligatoire pour un zip. Si elle manque, le script refuse et
explique comment l'ajouter : un fichier `restore-x1s.zip.sha256` à côté du zip,
ou l'option `--sha256`.

### Ce qui se passe, étape par étape

1. **Attente de TWRP.** Le script attend `adb` 120 secondes. Il refuse si
   l'appareil répond mais n'est pas dans TWRP.
2. **Lecture du téléphone.** Modèle, version de TWRP, liste des partitions,
   espace libre sur `/sdcard`.
3. **Construction du plan.** Pour chaque image : taille, empreinte, partition
   cible, comparaison avec la taille de la partition. Pour un zip : empreinte
   annoncée contre empreinte calculée.
4. **Vérifications qui arrêtent tout.** Modèle autre que `x1s`, partition
   `boot`, `dtbo`, `vbmeta` ou `super` absente, espace insuffisant, empreinte
   différente, commande `twrp` absente, plan vide. Rien n'est copié.
5. **Résumé et confirmation.** Le script affiche le plan numéroté, puis demande
   `oui`. Toute autre réponse arrête tout.
6. **Écriture.** Pour chaque image : copie dans `/sdcard/recover-pc/`, contrôle
   de la taille, `dd` sur `/dev/block/by-name/<partition>`, puis relecture de la
   partition et comparaison du SHA256. Pour un zip : copie, contrôle de la
   taille, `twrp install` avec la sortie complète à l'écran.
7. **Résultat.** `RESTAURATION REUSSIE` si toutes les écritures sont vérifiées
   et l'installation réussie ; sinon `RESTAURATION INCOMPLETE`, avec les lignes
   `ECHEC`.
8. **Redémarrage et diagnostic.** Le script propose de redémarrer, puis lance
   `test-boot` et dit si le téléphone est revenu.

### Le résumé attendu

```
RETOUR EN ARRIERE - PLAN
----------------------------------------
Entree         : backup
Modele         : SM-G980F (device x1s)
TWRP           : 3.7.0_12-1
Partitions     : 68 trouvees
Espace /sdcard : 9437184 Ko libres (9.00 Gio)
A copier       : 12288 octets (0.00 Gio)

1. ecrire boot <- boot.emmc.win (8192 octets)
   sha256 4f2c...
2. ecrire dtbo <- dtbo.emmc.win (4096 octets)
   sha256 9a1b...

OK   partition boot presente
OK   partition dtbo presente
OK   partition vbmeta presente
OK   partition super presente
```

Puis la question :

```
Restaurer cette configuration maintenant ? Taper oui pour continuer :
```

### Ce qu'il faut faire selon le résultat

| Résultat | Sens | Prochaine action |
|---|---|---|
| `RESTAURATION REUSSIE` | Chaque écriture a été relue et l'empreinte est identique ; l'installation a rendu le code 0 | Répondre `oui` au redémarrage. Le diagnostic s'affiche ensuite |
| `RESTAURATION INCOMPLETE` | Une copie, une écriture ou une installation a échoué | Lire les lignes `ECHEC`. Le diagnostic est déjà lancé. Envoyer le dossier |
| `ECHEC <partition> : dd a rendu le code N` | L'écriture n'a pas abouti | Vérifier que la partition existe et n'est pas montée, puis relancer |
| `la relecture ne donne pas la meme empreinte` | La partition ne contient pas l'image | Ne pas redémarrer. Relancer ; si cela se répète, la partition est probablement abîmée |
| `Verifications en echec` | Modèle, partition, espace ou empreinte | Rien n'a été écrit. Corriger le point nommé, puis relancer |
| `Le telephone est revenu` | `test-boot` a vu `sys.boot_completed=1` | Faire les contrôles de [docs/TESTING.md](TESTING.md) |
| `Le telephone n'est pas revenu` | Le diagnostic a vu TWRP, un plantage ou le mode download | Lire le verdict affiché juste au-dessus |

### Si la table des partitions est touchée

Aucun script TWRP ne peut recréer la table des partitions. Si `boot`, `dtbo`,
`vbmeta` ou `super` manque, le script s'arrête et le dit : il faut Odin et le
firmware stock du SM-G980F (`AP` + `BL` + `CP` + `CSC`). Ne pas cocher
`Repartition` sans le fichier PIT du modèle.

## 4. Ce que la collecte contient

| Mode | Fichiers | Contenu |
|---|---|---|
| Système | `getprop.txt` | `getprop` complet |
| Système | `services.txt` | `service list` et `dumpsys -l` |
| Système | `dumpsys.txt` | `dumpsys` de `activity`, `package`, `window`, `display`, `power`, `mount`, caméra, audio |
| Système | `kernel.txt` | `dmesg`, tampon kernel de `logcat`, `last_kmsg` |
| Système | `selinux.txt` | mode SELinux et refus `avc: denied` du tampon kernel |
| Système | `logcat.txt`, `logcat-crash.txt`, `logcat-events.txt` | `logcat` complet, tampon crash, événements de démarrage |
| Système | `packages.txt` | paquets installés |
| Système | `fingerprint.txt` | `dumpsys fingerprint`, `dumpsys biometric`, propriétés |
| Système | `camera.txt` | `dumpsys media.camera`, propriétés, `/dev/video*` |
| Système | `display.txt` | `dumpsys display`, `wm size`, `wm density`, propriétés de l'écran |
| Recovery | `recovery.txt` | `recovery.log`, `last_log`, `last_install` |
| Recovery | `kernel.txt` | `last_kmsg`, `cmdline`, `pstore` (ramoops) |
| Recovery | `partitions.txt` | arborescence `by-name`, `/proc/partitions`, montages, espace libre |
| Recovery | `pulled/` | copie de `/sdcard/recovery.log`, `last_log` et du dossier `/sdcard/OriginOS7-diag` s'il existe |
| Tous | `meta.txt` | mode, modèle, numéro de série, SELinux, redémarrage, interruption |

Un dossier pèse quelques mégaoctets : chaque fichier est plafonné (4 Mio pour
`logcat`, 2 Mio pour `dumpsys` et `recovery`, moins pour le reste).

Si le téléphone redémarre pendant la collecte, le script attend la reconnexion
60 secondes, écrit `restart: oui` dans `meta.txt` et continue avec ce qu'il a.
Si l'appareil ne revient pas, il écrit `interruption: oui` et analyse quand
même le dossier.

## 5. Relancer l'analyse sans rebrancher

Le dossier reste lisible. Pour réanalyser après avoir changé une règle :

```
powershell -NoProfile -ExecutionPolicy Bypass -File analyze.ps1 -Folder runs\run-20261212-2100
```

```
sh analyze.sh runs/run-20261212-2100
```

Sans argument, les deux analyseurs prennent le dernier dossier de `runs/`, noté
dans `runs/latest.txt`.

## 6. Mode download

Le script le dit clairement : `MODE DOWNLOAD`. L'écran du téléphone montre
l'avertissement bleu `Downloading... Do not turn off target`, et `adb` ne
répond pas ; seule la carte Samsung est visible sur l'USB.

Ce que ça veut dire : le démarrage s'est arrêté avant le noyau, et le bootloader
attend Odin. Ce n'est pas un plantage du système mais un arrêt avant le noyau, ou
une sortie manuelle vers Odin.

Prochaine action :

1. Maintenir `Volume Bas` + `Power` pendant 7 secondes pour quitter le mode
   download.
2. Attendre 60 secondes.
3. Rebrancher le câble et relancer `test-boot.bat` ou `sh test-boot.sh`.

Si l'écran revient au mode download, le bootloader s'arrête avant le noyau.
Reflasher `boot` et `dtbo` du pack ArtisanROM `x1s` avec Odin, puis redémarrer.
Ne pas cocher `Repartition`, ne pas charger de fichier PIT.

## 7. Vérifier l'outil sans téléphone

```
sh selftest.sh
```

Le test construit un faux `adb` et de faux téléphones dans un dossier
temporaire, puis vérifie 91 points : collecte des quatre modes, verdicts,
refus du flash (empreinte, espace, hors TWRP, réponse `non`, copie incomplète),
installation réussie, échec suivi du diagnostic, et `--check-only`. Pour le
retour en arrière : zip, ROM avec images, sauvegarde TWRP, empreinte fausse,
partition absente, mauvais modèle, réponse `non`, et `dd` en échec. Il compare
aussi les verdicts de `analyze.sh` et `analyze.ps1`, et les deux versions du
flash et du retour en arrière, quand PowerShell est présent.
`KEEP=1 sh selftest.sh` garde le dossier de travail pour l'inspecter.

## 8. Si l'outil lui-même échoue

| Symptôme | Cause | Solution |
|---|---|---|
| `adb : commande introuvable` | Platform-Tools absent du `PATH` | Installer les Platform-Tools, ouvrir un nouveau terminal |
| `DEBOGAGE USB NON AUTORISE` | Fenêtre non acceptée sur le téléphone | Déverrouiller, accepter, cocher « Toujours autoriser » |
| `APPAREIL HORS LIGNE` | `adb` a perdu la main sur l'appareil | Débrancher, rebrancher, `adb kill-server`, relancer |
| `AUCUN APPAREIL DETECTE` | Câble, port, ou téléphone en download | Vérifier le câble et le port ; lire la section 6 |
| `Aucune collecte possible dans ce mode` | Mode sideload ou inconnu | Revenir au système depuis TWRP, puis relancer |
| `n'est pas dans TWRP` | Le téléphone a démarré, ou il est en download | `Volume Haut` + `Power` pour entrer dans TWRP, puis relancer |
| `la commande 'twrp' est absente` | Ce recovery n'a pas la ligne de commande | Faire `Install` dans TWRP, puis lancer `test-boot` après le redémarrage |
| `ni sha256sum, ni shasum` | Aucun outil de hachage sur le PC | Installer `coreutils` ou `perl`, ou vérifier l'empreinte à la main |
| Le script reste sur « Attente de l'appareil » | Aucun `adb` pendant la boucle | Attendre 15 minutes, puis entrer dans TWRP et lancer [docs/BOOT-DIAG.md](BOOT-DIAG.md) |
| `Fichier de regles absent` | Scripts séparés de `verdict.rules` | Garder les fichiers de `tools/pc-test/` ensemble |

## 9. Limites

- Le téléphone doit exposer `adb` au moins quelques secondes. Si le système
  n'atteint jamais `adbd`, aucun contrôle depuis un PC n'est possible : c'est la collecte TWRP
  de [docs/BOOT-DIAG.md](BOOT-DIAG.md) qui prend le relais.
- Sans root, `dmesg` et les refus SELinux du noyau peuvent être refusés. Le
  script écrit alors `logcat -b kernel`, qui contient la même chose quand le
  tampon n'est pas encore écrasé.
- Le flash passe par la commande `twrp install`. Si ce TWRP ne l'a pas, le
  script s'arrête avant d'écrire et renvoie vers l'écran `Install`.
- Le script ne vérifie pas la signature du zip, seulement son SHA256. Un zip
  signé par une autre clé mais avec la bonne empreinte serait accepté : c'est
  l'empreinte qui fait foi.
- `recover-pc` ne peut pas recréer la table des partitions. Si `boot`, `dtbo`,
  `vbmeta` ou `super` manque, il s'arrête et renvoie vers Odin et le firmware
  stock.
- `recover-pc` écrit les images avec `dd` et relit la partition. Cette relecture
  demande `sha256sum` dans le recovery ; s'il manque, le script le dit et
  l'écriture n'est pas vérifiée.
- Un dossier de sauvegarde TWRP ne contient en général que `boot` et `dtbo` :
  il ne remet pas le système. Pour `super`, il faut le zip de restauration ou la
  ROM complète.
- Les propriétés de l'écran et des caméras sont lues par `dumpsys` : elles disent
  ce que le framework connaît, pas si la dalle ou le capteur fonctionnent.
  La vérification réelle se fait dans [docs/TESTING.md](TESTING.md).
- Le verdict est une aide, pas une preuve. Un motif peut apparaître pour une
  raison sans rapport avec le blocage. Croiser avec ce que l'écran montre.

## Voir aussi

- Tester le premier démarrage et revenir en arrière : [docs/TESTING.md](TESTING.md)
- Diagnostic sans ordinateur, depuis TWRP : [docs/BOOT-DIAG.md](BOOT-DIAG.md)
- Ce qui est réaliste sur ce port : [docs/FEASIBILITY.md](FEASIBILITY.md)
