# Banc de test de `assets/install-logical.sh`

Ce banc exécute l'installateur logique **tel quel**, sans téléphone. Il construit
autour de lui un décor : un répertoire racine simulé, un faux `$ZIPFILE`, de faux
périphériques bloc et des outils factices. Il vérifie le code de sortie de chaque
cas et, pour les refus qui arrivent avant la première écriture, que rien n'a été
écrit.

Version anglaise des textes de l'installateur : le script et ses messages sont en
anglais, ce document est en français.

## Lancer le banc

```sh
sh tools/install-test/run.sh        # rend 0 si tous les cas passent
KEEP=1 sh tools/install-test/run.sh # garde le répertoire de travail
CC=gcc sh tools/install-test/run.sh # impose le compilateur C
```

Prérequis : Linux, `sh` (dash), `cc`, `unzip`, `zip`, `sha256sum`, `dd`.
Aucun droit root n'est demandé. Le banc écrit seulement dans un répertoire
temporaire (`mktemp -d`), sauf si `KEEP=1`.

Codes de sortie du banc : `0` tous les cas passent, `1` au moins un cas échoue,
`2` le banc ne peut pas tourner (pas de compilateur, `LD_PRELOAD` bloqué...).

## Le décor

- `fake-root.c` est compilé en `fake-root.so` et chargé par `LD_PRELOAD`. Il
  redirige `/dev/block`, `/external_sd`, `/sdcard`, `/usb-otg` et le journal
  `/tmp/install-logical.log` vers un répertoire racine simulé. Il fait aussi
  passer les fichiers de `/dev/block/mapper/` et `/dev/block/by-name/` pour des
  périphériques bloc (`stat` renvoie `S_IFBLK`), parce qu'un vrai nœud bloc
  demande root et que l'installateur teste `[ -b ... ]`.
- Les cinq « partitions » sont des fichiers réguliers remplis de `O`, donc une
  écriture se voit. Des sentinelles couvrent `mapper/super`, `by-name/super`,
  `by-name/vbmeta`, `by-name/metadata` et `by-name/userdata`.
- `$ZIPFILE` est construit sur place : cinq `.img` avec un contenu reconnaissable
  et un en-tête, plus `images.sha256`.
- Trois outils factices sont placés devant dans `PATH` :
  - `dd` journalise chaque écriture vers un mapper, peut faire échouer une
    écriture (cas 36) ou corrompre une relecture (cas 37), puis appelle le vrai
    `dd` pour le reste ;
  - `blockdev` renvoie la taille du fichier, ou rien du tout (cas 33) ;
  - `mkdir` crée un composant à la fois, parce que `mkdir -p` de coreutils perd
    le répertoire simulé.
  `unzip`, `sha256sum`, `head`, `tee`, `sha256sum` restent les vrais outils.

Le script n'est ni copié ni réécrit : c'est `assets/install-logical.sh` qui
tourne, avec les mêmes chemins absolus qu'à bord.

## Cas couverts

| Cas | Attendu | Ce qui est fait | Vérifié en plus du code |
|---|---|---|---|
| zip absent ou illisible | 40 | `ZIPFILE=` vide, puis un chemin inexistant | — |
| partition logique absente | 30 | `odm` retiré du mapper | aucune écriture, journal sans « starting the writes », aucun `dd` vers un mapper |
| taille de partition illisible | 33 | `blockdev` muet pour `product`, pas de `/sys` | idem |
| image absente du zip | 34 | `product.img` retiré du zip | idem |
| image plus grande que la partition | 35 | image `product` de 200 Kio, partition de 64 Kio | idem |
| empreinte absente | 41 | `images.sha256` sans ligne `product.img` | idem |
| empreinte relue différente | 37 | le `dd` factice change un octet de la relecture de `system` | le journal montre `got` et `want` |
| `dd` en échec | 36 | le `dd` factice échoue sur l'écriture de `vendor` | le journal montre l'échec et `dd` a reçu l'écriture |
| cas heureux | 0 | cinq images, cinq partitions, cinq empreintes | chaque partition contient son image octet pour octet, les queues de `vendor` et `odm` sont à zéro, les sentinelles sont intactes, le journal finit par la ligne de succès |
| lecture statique | — | le script, commentaires retirés | aucun `lpmake`, aucun `by-name/` d'une partition logique, `vbmeta`, `metadata`, `userdata` ; `by-name/super`, `boot` et `dtbo` sont permis |

Un refus « avant écriture » est prouvé de trois façons : les périphériques
factices gardent leur empreinte SHA256, le journal ne contient pas
`starting the writes`, et le journal des écritures de `dd` est vide.

## Résultat au 2026-12-13

Le banc donne **49 vérifications sur 49** et rend **0**. Le cas heureux écrit et
relit les cinq partitions, les queues de `vendor` et `odm` sont à zéro, et les
sentinelles `super`, `vbmeta`, `metadata` et `userdata` restent intactes.

### Historique : le défaut 38, trouvé puis corrigé

La première version du banc a trouvé un vrai défaut. Le cas heureux rendait
**38** : l'installateur zéro les queues de `vendor` et `odm` avec
`dd ... oflag=seek_bytes,notrunc`, or `notrunc` est un drapeau `conv=`, pas un
`oflag`. Les deux `dd` testés refusaient :

- GNU coreutils 9.4 : `invalid output flag: 'notrunc'` ;
- BusyBox 1.35.0 : `invalid argument 'notrunc' to 'oflag'`.

Sur un téléphone, les cinq partitions étaient écrites et relues, puis le script
refusait avec le code 38. L'`updater-script` s'arrêtait alors avec `E1100` avant
d'écrire `boot` et `dtbo`. Le message d'abandon « nothing was written » ne
valait pas pour ce cas.

`main` a corrigé le drapeau dans `0e313f2` (`oflag=seek_bytes conv=notrunc`).
Le banc repasse alors à 49 sur 49 : c'est la preuve que le banc sert à quelque
chose.

### Note sur le banc : le faux négatif `od`

La première relance après la correction a donné un faux échec : « the vendor or
odm tail is not zeroed ». La cause était dans le banc, pas dans l'installateur.
`od` compresse les lignes répétées avec `*`, donc `od -An -tx1` renvoyait
`000…0*` et la vérification voyait un caractère non nul. Le banc utilise
maintenant `od -v -An -tx1`. Ce faux négatif ne change pas ce que le test
vérifie.

## Ce que le banc prouve

- Les refus 30, 33, 34, 35, 41 arrivent avant la première écriture, et le
  journal le montre.
- Aucune écriture ne va vers `super`, `vbmeta`, `metadata` ou `userdata` dans
  les cas joués, y compris le cas heureux (sentinelles intactes).
- Les écritures vont uniquement vers les cinq chemins
  `/dev/block/mapper/<nom>`.
- Le contenu relu correspond à l'image et aux empreintes du zip.
- Un `dd` en échec et une empreinte relue différente sont détectés (36, 37).
- Un zip absent ou sans empreinte est refusé (40, 41).

## Ce que le banc ne prouve pas

- **Le banc ne lance pas TWRP.** Ni TWRP, ni l'`update-binary`, ni edify ne
  sont exécutés ici : le banc rejoue les commandes du script avec ses propres
  outils.
- **`$ZIPFILE` exporté par TWRP non prouvé.** Le banc fixe lui-même la variable.
  Si TWRP l'exporte avec un autre nom ou pas du tout, le banc ne le voit pas.
- **Le `busybox` de TWRP non prouvé.** Le banc utilise `dash` et les outils de
  coreutils de la machine, pas le shell ni les applets de TWRP. Un
  comportement propre à BusyBox (options de `dd`, `blockdev`, `readlink -f`,
  `awk`) peut différer.
- **Le vrai périphérique bloc non prouvé.** Les partitions sont des fichiers
  réguliers maquillés par `LD_PRELOAD`. Le noyau, `dm-verity`, les permissions
  SELinux, les erreurs d'E/S, le `fsync` réel et la géométrie ne sont pas
  exercés.
- **La table `super` réelle n'est pas lue.** Les cinq partitions sont inventées,
  avec des tailles choisies par le banc.
- **Les tailles du cas 35 sont réduites.** Le banc utilise 200 Kio contre
  64 Kio, pas les tailles du zip de 7,8 Go.
- **Le zip de release n'est pas rejoué ici.** Il fait 7,8 Go ;
  `check-release-zip.sh` le lit, plus bas.
- **Le décor peut mentir.** `fake-root.so` est un outil du banc : un défaut dans
  ce shim peut cacher un problème ou en créer un faux.

## La relecture de `super` (code 46)

```sh
sh tools/install-test/super-readback.sh
```

Ce banc découpe le bloc de relecture de `assets/install-logical.sh` et le lance
sur des fichiers : image écrite à l'offset 0 (doit passer), écriture courte
(doit rendre 46), un octet faux (46), cible de la taille de l'image (0). Il
montre aussi l'expression remplacée sur un flux à lectures courtes : `dd …
count=` perd des octets, `head -c` non. 10 contrôles, rend 0 quand tout passe.

## Vérifier le zip de release

```sh
sh tools/install-test/check-release-zip.sh /chemin/vers/OriginOS7-S20.zip
```

Le contrôle est statique, il ne lance rien du zip. Il vérifie :

1. les cinq `.img` ;
2. `images.sha256` avec exactement cinq lignes et une empreinte SHA256 de 64
   caractères par image ;
3. `install-logical.sh` présent, non vide, commençant par `#!/sbin/sh` ;
4. l'`updater-script` qui extrait `install-logical.sh`, le passe en 0755 et
   l'exécute avec `/sbin/sh` ;
5. la somme des cinq images sous 9 437 184 000 octets.

Au 2026-12-13, aucun zip complet n'est publié sur GitHub Releases : les
releases existantes (`ci-report`, `content-report`, `base-v1.0.0`,
`restore-v1.0.0`, `framework-patch-v1`) ne contiennent pas le zip de ROM. La
section Téléchargements du `README.md` ne donne encore aucun lien : elle
renvoie au travail de publication. Ce banc ne télécharge rien.
