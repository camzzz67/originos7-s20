# Diagnostic d'un démarrage depuis l'ordinateur

Un seul script, `tools/diag/diag.sh`, répond à une question : **pourquoi ça
démarre, ou pourquoi ça ne démarre pas ?** Il attend le téléphone, dit dans quel
cas il le trouve, ramasse toutes les preuves en une passe, et écrit **un seul
fichier texte** dont la conclusion est en tête : ce qui a marché, ce qui a
échoué, et la première cause probable.

Il tourne sur un PC avec `adb` et un câble USB. Rien n'est écrit, flashé,
formaté, monté ni redémarré sur le téléphone. Le fichier ne contient aucun
identifiant personnel : ils sont remplacés par `[MASQUE]`.

## 1. La commande

```sh
cd originos7-s20
sh tools/diag/diag.sh --wait 900
```

- Linux et macOS : `sh` suffit, le droit d'exécution n'est pas nécessaire.
- Windows : lancer la même ligne dans **Git Bash**, ou dans WSL. `adb` doit être
  dans le `PATH` (Platform-Tools Android).
- `--wait 900` attend 15 minutes. C'est le temps utile après un flash : le
  premier démarrage peut rester longtemps sur le logo avant que `adb` réponde.

Options :

| Option | Effet |
|---|---|
| `--wait N` | attendre N secondes (défaut : 90) |
| `--out DIR` | écrire ailleurs que `tools/diag/runs/` |
| `--serial N` | choisir un téléphone quand plusieurs sont branchés |
| `--adb CHEMIN` | utiliser un autre binaire `adb` |
| `--dry-run` | montrer ce qui serait collecté, sans contacter le téléphone |

Si le téléphone est en TWRP et que le PC ne voit pas `adb` en mode système,
lancer la même commande : elle détecte le recovery toute seule.

## 2. Les trois cas réels

Le script dit son cas sur la ligne `Cas detecte` et dans la conclusion. Il ne
devine pas : il lit la propriété qui tranche.

| Cas | Comment il le reconnaît | Ce qui change |
|---|---|---|
| `TELEPHONE DEMARRE` | `sys.boot_completed=1` | collecte complète, section 2 remplie, pas de lecture directe |
| `BLOQUE SUR LE LOGO` | `adb` répond, `sys.boot_completed` vide ou `0` | mêmes preuves, plus l'attente de reconnexion (le téléphone perd `adb` à chaque cycle) |
| `EN RECOVERY` | `ro.twrp.boot=1` ou `ro.boot.mode=recovery` | journal du flash, `last_kmsg`, et lecture directe des partitions |

Cinq cas d'arrêt sont aussi nommés, avec leur action : `AUCUN APPAREIL`,
`DEBOGAGE USB NON AUTORISE`, `APPAREIL HORS LIGNE`, `MODE DOWNLOAD`,
`MODE SIDELOAD`.

## 3. Le fichier produit

Un seul fichier : `tools/diag/runs/diag-<date>.txt` (ignoré par Git). Le
`--out` change le dossier. Le script n'écrit aucun autre fichier, et il efface
son dossier de travail à la fin.

Il commence ainsi :

```
ORIGINOS7 - DIAGNOSTIC DE DEMARRAGE
===================================
Cas detecte      : BLOQUE SUR LE LOGO (adb repond, demarrage non termine)
Modele           : SM-G980F (x1s)
Numero de serie  : [MASQUE]

CONCLUSION
----------
Ce qui a marche  : 9 controle(s) sur 11
   OK       proprietes utiles
   OK       super, partitions et montages
   ...
Ce qui a echoue  : 2
   KO       paquets installes : aucune sortie
Premiere cause probable : Verification AVB refusee au demarrage : ...
Niveau                  : BLOQUANT
Preuve                  : section 4 : avb_slot_verify: Error verifying vbmeta ...
Prochaine action        : Reflashe le vbmeta du pack ArtisanROM ...
```

Puis les preuves, dans cet ordre :

| Section | Contenu |
|---|---|
| 1 | propriétés utiles et `getprop` complet |
| 2 | version du système installé : Android, build, empreintes, niveau du `vendor`, API level, VNDK |
| 3 | `super` et les partitions : taille de chaque partition, montages, géométrie liblp |
| 4 | noyau : `uname`, `cmdline`, `dmesg`, tampon kernel de `logcat`, `last_kmsg`, pstore |
| 5 | `logcat`, tampon `system` |
| 6 | `logcat`, tampon `crash`, et les événements de démarrage |
| 7 | mode SELinux et refus `avc: denied` |
| 8 | services qui ont échoué ou qui bouclent |
| 9 | paquets installés |
| 10 | recovery : `recovery.log`, `last_log`, `last_install` (cas recovery) |
| 11 | lecture directe des partitions (cas recovery) |
| annexe | les commandes `adb shell` envoyées, une par ligne |

Chaque section est plafonnée : 2 Mio pour `logcat` et le noyau, 1 Mio pour le
reste.

## 4. Lire la conclusion

Trois lignes suffisent :

1. `Cas detecte` : démarré, logo, recovery.
2. `Premiere cause probable` : la première explication trouvée dans les preuves.
3. `Prochaine action` : la commande ou l'écran à faire ensuite.

`Niveau` reprend les quatre niveaux du reste du dépôt : `BLOQUANT` (suffit à
empêcher le démarrage), `PROBABLE`, `A VERIFIER`, `INFO`.

`Preuve` donne la première ligne du journal qui montre le motif, avec le nom de
la section.

## 5. Le cas TWRP : lecture directe

Quand le téléphone reste en recovery, `tools/diag/partition-read.sh` lit les
partitions **sans écrire** : chaque `dd` va vers le PC, jamais vers le
téléphone. La section 11 montre :

- l'en-tête de `boot` (magie Android, texte du ramdisk) ;
- la recherche des chaînes `androidboot.*`, `init.rc`, `fstab`, `selinux`,
  `verity` dans les 4 premiers Mio de `boot` ;
- l'en-tête de `dtbo` (magie attendue `d7 b7 ab 1e`) ;
- l'en-tête de `vbmeta` (magie `AVB0`) et ses premiers 256 octets ;
- la géométrie liblp de `super` à l'offset 4096 (magie `gDla`) ;
- le journal persistant : `/proc/last_kmsg`, pstore, `/cache/recovery/last_log`,
  `last_install`, `/persist`, la sauvegarde `boot`/`dtbo` sur `/sdcard`.

Il s'utilise aussi seul, depuis le PC, téléphone en TWRP :

```sh
sh tools/diag/partition-read.sh
```

Limite : le ramdisk de `boot` est souvent compressé. La recherche de chaînes
ne trouve alors rien, et le script le dit au lieu de conclure. `last_kmsg` et
`/cache/recovery/last_log` restent les preuves les plus fortes de ce cas.

## 6. Ce qui est masqué

Avant toute écriture, chaque ligne passe par le même filtre. Il remplace par
`[MASQUE]` :

- le numéro de série complet (propriétés, `getprop`, `net.hostname`) ;
- l'IMEI, le MEID et l'ICCID ;
- l'adresse MAC et le SSID Wi-Fi ;
- l'adresse IP et l'adresse e-mail ;
- le numéro de téléphone ;
- l'Android ID ;
- les mots de passe, secrets et jetons lus dans une propriété.

Le nombre de remplacements est affiché à la fin de la collecte. Le numéro de
série n'apparaît nulle part, même tronqué.

## 7. `--dry-run`

```sh
sh tools/diag/diag.sh --dry-run
```

Il n'appelle pas `adb`, ne crée aucun dossier et n'écrit rien. Il affiche les
trois cas, les commandes exactes qui seraient envoyées, la lecture directe du
cas recovery, la liste des données masquées et le chemin du fichier qui serait
écrit. C'est le moyen de vérifier l'outil avant de le donner au propriétaire.

## 8. Test sans téléphone

```sh
cd tools/diag
sh selftest.sh
```

Le test construit un faux `adb` et sept faux téléphones dans un dossier
temporaire : démarré, logo avec refus AVB, logo avec un service en boucle,
recovery avec un flash en échec, recovery avec refus AVB, débogage non autorisé,
aucun appareil. Il vérifie 69 points :

- le cas détecté et la cause nommée pour chacun ;
- le rapport unique et sa conclusion en tête ;
- le masquage : numéro de série, IMEI, e-mail, MAC, IP, téléphone, Android ID ;
- qu'aucune commande envoyée ne peut écrire : pas de `push`, `reboot`, `mkfs`,
  `wipe`, `format`, `dd of=`, `logcat -c`, `rm`, `mkdir` ;
- que `--dry-run` n'appelle pas `adb` et n'écrit rien.

`KEEP=1 sh selftest.sh` garde le dossier de travail.

## 9. Limites

- Le téléphone doit exposer `adb` au moins quelques secondes. Si `adbd` ne
  démarre jamais, le script écrit `AUCUN APPAREIL` : c'est le cas recovery qui
  prend le relais, après `Volume Haut` + `Power`.
- Sans root, `dmesg` peut être refusé dans Android. Le script lit alors
  `logcat -b kernel`, qui contient la même chose quand le tampon n'est pas
  encore écrasé. La section dit ce qui a été refusé.
- La cause probable est une aide, pas une preuve. Un motif peut apparaître pour
  une raison sans rapport avec le blocage : croiser avec ce que l'écran montre.
- La lecture directe ne décompresse pas le ramdisk. Un ramdisk compressé ne
  laisse pas voir ses fichiers d'`init` par recherche de chaînes.
- Le script ne répare rien. Il ne remplace pas `docs/BOOT-DIAG.md` (version TWRP
  sans PC) ni `tools/preflight` (vérification du zip avant flash).

## Voir aussi

- Tester le premier démarrage, retour arrière : [TESTING.md](TESTING.md)
- Diagnostic sans ordinateur : [BOOT-DIAG.md](BOOT-DIAG.md)
- Tester et flasher par USB : [PC-TEST.md](PC-TEST.md)
- Limites du port : [FEASIBILITY.md](FEASIBILITY.md)
