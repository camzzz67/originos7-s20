# Les branches : ce qu'elles apportaient, ce qui est fusionné

État au 2026-12-13, dépôt <https://github.com/florojidfj/originos7-s20>.
Chaque chiffre vient de `git rev-list --left-right --count origin/main...<branche>`
et de `git diff --stat`, relancés sur un clone neuf à cette date.

## 1. Inventaire avant la fusion

Onze branches distantes, `main` compris. « déjà dans `main` » veut dire que la
branche est un ancêtre de `main` : tous ses commits y sont.

| Branche | Commits hors `main` | Fichiers ajoutés | Ce qu'elle apporte | Déjà dans `main` |
|---|---|---|---|---|
| `main` | — | — | référence | — |
| `content-report` | 0 | 0 | rapport de contenu poussé sur sa propre branche | oui, ancêtre |
| `run-report` | 1 | 2 | rapport de build du 2026-12-13 00:05 : `reports/download.txt` plus récent, `reports/upload.txt` | non |
| `hw/vivo-services` | 4 | 5 | les 22 services vivo qui ne démarrent pas sur le S20, le script qui les coupe, les deux listes cibles | non |
| `freebuff/647a59ce87f79e346475010c` | 9 | 13 | SELinux : lecture de l'état, patch permissif réversible, collecte des refus, générateur de règles, selftest de 48 contrôles | non |
| `freebuff/f5bd60ec07ca7146960fccf7` | 4 | 11 | GApps et Magisk : injecteur d'arbre, table des paquets, packager de boot, procédure | oui, sauf la doc (voir §3) |
| `freebuff/19bd5e39b81623ea8e03dfbe` | 0 | 0 | une ligne d'audit dans la table du README | oui, ancêtre |
| `freebuff/6691f7f8bb8fe4191958cd19` | 0 | 0 | la ligne de build unique de l'écran, les destinations | oui, ancêtre |
| `freebuff/6aa9cb698ff862278516354e` | 0 | 0 | `CORE.md` dans la table du README | oui, ancêtre |
| `freebuff/d2ffbfba9b6a198e8b880a5a` | 0 | 0 | `NETWORK.md` dans la table du README | oui, ancêtre |
| `freebuff/dc5ec473a4bc44220d2cb8a1` | 0 | 0 | le domaine SELinux `originos_fod` de l'empreinte | oui, ancêtre |

Six de ces branches n'ajoutaient rien : leur pointe est déjà un ancêtre de
`main`. Leur travail a été publié directement sur `main` à l'époque.

## 2. Ce qui a été fusionné

Fusions faites dans cet ordre, une branche à la fois. Après chaque fusion : les
fichiers attendus sont présents, `bash -n` passe sur les 113 scripts `.sh`,
`dash -n` passe sur les 34 scripts en `#!/bin/sh`, et les selftests passent.

| Ordre | Branche | Fusion | Conflit |
|---|---|---|---|
| 1 | `hw/vivo-services` | `8b8e76c` | aucun |
| 2 | `freebuff/647a59ce87f79e346475010c` | `ffde19c` | aucun |
| 3 | `freebuff/f5bd60ec07ca7146960fccf7` | `06df85c` | oui, voir §3 |
| 4 | `run-report` | `31d46a4` | aucun |

Ce qui entre dans `main` :

- `hw/vivo-services` : `docs/VIVO-SERVICES.md` et `hw/vivo/` (4 fichiers) ;
- `freebuff/647a…` : `docs/SEPOLICY.md` et `hw/sepolicy/` (12 fichiers, dont
  `selftest.sh` avec ses 48 contrôles) ;
- `freebuff/f5bd…` : les 4 commits GApps/Magisk, dont `hw/gapps/gapps-inject.sh`
  et `hw/magisk/magisk-boot.sh` ;
- `run-report` : `reports/download.txt` (build du 2026-12-13 00:05) et
  `reports/upload.txt`. La copie de `main` datait du 2026-12-12 20:38 : c'est la
  version la plus récente qui est gardée, l'ancienne reste dans l'historique.

## 3. Le conflit, et comment il a été résolu

Une seule collision réelle : `docs/GAPPS-MAGISK.md`, ajouté des deux côtés
(ajout/ajout). `git merge` refuse de choisir.

- `main` : 723 lignes, avec la section « Décision de place » (budget, profil
  `playstore`, retrait des quatre dossiers IA, clavier `JoviIme`, GCam).
- branche : 610 lignes, sans cette section.

La version de `main` contient donc tout ce que dit celle de la branche, plus
cette section. Résolution : **garder la version de `main`**. Pour que la fusion
reste possible sans conflit, le fichier a d'abord été retiré de la branche
(commit `96374a8`, message « drop the older GApps doc »). La fusion garde alors
le fichier de `main`, et le texte de la branche reste dans son commit `c2dfb7e`.

Les dix autres fichiers de la branche sont identiques octet pour octet à `main`
(même objet Git) : la branche n'apportait aucun autre travail.

Aucune branche n'a écrasé un travail plus récent : c'est la branche la plus
ancienne qui a été écartée, et seulement pour un fichier dont `main` était un
sur-ensemble.

## 4. Ce qui a été supprimé

Après fusion, les dix branches ci-dessous sont supprimées. Il ne reste que
`main`.

```
content-report
run-report
hw/vivo-services
freebuff/19bd5e39b81623ea8e03dfbe
freebuff/647a59ce87f79e346475010c
freebuff/6691f7f8bb8fe4191958cd19
freebuff/6aa9cb698ff862278516354e
freebuff/d2ffbfba9b6a198e8b880a5a
freebuff/dc5ec473a4bc44220d2cb8a1
freebuff/f5bd60ec07ca7146960fccf7
```

Rien n'est perdu : après fusion, chaque branche a sa pointe dans l'historique de
`main`, et son contenu est dans les fichiers de `main`.

## 5. Ce qui reste séparé volontairement

Rien, à cette date. Une seule réserve : `run-report` n'est pas une branche de
travail mais une **sortie de CI**. `.github/workflows/build.yml` la réécrit à
chaque build avec `git push --force origin HEAD:run-report`. Un prochain build
recréera donc cette branche, et c'est normal : elle ne porte aucun travail à
fusionner, seulement le rapport du dernier run.

Les rapports restent sur `run-report` **et** dans les fichiers de `main`
(`reports/download.txt`, `reports/last-run.md`). La copie de `main` est un
instantané ; celle de `run-report` suit le dernier build.

## 6. Incohérences corrigées dans la même passe

| Problème | Correction |
|---|---|
| `docs/VENDOR.md` disait « `docs/VENDOR-LEVEL.md` n'existe pas dans ce dépôt », alors que le fichier est là et que `docs/PREFLIGHT.md` et `tools/preflight/preflight.py` y renvoient (sections 2, 4 et 5) | la phrase est remplacée par un renvoi vers `VENDOR-LEVEL.md`, avec les rôles écrits : `VENDOR-LEVEL.md` = mesures brutes, `VENDOR.md` = comparaison et choix. Les valeurs de mesure restent en place, aucune n'est perdue |
| `hw/ims/carrierconfig/README.md` et `hw/vendor/gaps/README.md` pointaient vers `../../docs/…` depuis un dossier à deux niveaux : lien mort | `../../../docs/…` |
| `docs/HANDOFF.md` listait `ci/build3a.sh` et `ci/build3b.sh`, absents du dépôt, et omettait `ci/build14.sh`, `ci/brand.sh`, `ci/vendorprops.sh`, appelés par le workflow | liste remise sur les fichiers réels, et ordre d'appel du workflow corrigé |
| `README.md` ne listait ni `VENDOR.md`, ni `VIVO-SERVICES.md`, ni `SEPOLICY.md`, ni ce document | quatre lignes ajoutées à la table « Documentation » |

## 7. Contrôles après la dernière fusion

| Contrôle | Résultat |
|---|---|
| `bash -n` sur les scripts `.sh` | 173 fichiers, 0 erreur |
| `dash -n` sur les scripts dont la première ligne est `#!/bin/sh` | 40 fichiers, 0 erreur |
| `python3 -m py_compile` sur les scripts `.py` | 0 erreur |
| liens relatifs des `.md` et `.txt` | 0 lien mort |
| `tools/audit/selftest.sh` | PASS |
| `tools/preflight/selftest.sh` | 16 ok, 0 échec |
| `tools/restore/selftest.sh` | 14 réussites, 0 échec |
| `tools/pc-test/selftest.sh` | 74 réussites, 0 échec |
| `hw/look/selftest.sh` | PASS, 55 contrôles |
| `hw/network/selftest.sh` | 14 ok, 0 échec |
| `hw/display/verify/selftest.sh` | 16 passés, 0 échec |
| `hw/sepolicy/selftest.sh` | PASS, 48 contrôles |
| `hw/base/selftest.sh` et `hw/vendor/selftest.sh` | non exécutés : ils exigent un zip construit (`out/…zip`) absent de ce clone, et sortent 2 avec `usage` |

Les scripts `bash` qui utilisent des tableaux, `[[ ]]` ou `<(…)` ne passent pas
`dash -n` : c'est attendu, ils déclarent `#!/usr/bin/env bash`. Le contrôle
`dash -n` porte donc sur les scripts qui déclarent `#!/bin/sh`.

## 8. Deux fusions de plus, le 2026-12-13 (soir)

`main` a reçu `release-presentation`, puis `test/install-logical`, dans cet
ordre, sans conflit.

| Ordre | Branche | Fusion | Conflit |
|---|---|---|---|
| 5 | `release-presentation` (`e93fc75`) | `315ff21` (fusion de la demande #5) | aucun |
| 6 | `test/install-logical` (`ad6e3aa`) | `ecc2e39` (fusion de la demande #6) | aucun |

- `release-presentation` : `README.md` public en français, `CHANGELOG.md`,
  `CREDITS.md`, `LICENSE`, `DISCLAIMER.md`, `docs/INDEX.md` ;
- `test/install-logical` : `tools/install-test/`, le banc de test de
  l'installateur logique, ses 49 vérifications et son README.

Le `README.md` n'a pas eu de conflit : `git merge` a pris la version de
`release-presentation` sans rien demander. `assets/install-logical.sh` reste
celui de `0e313f2` tel que `test/install-logical` l'avait déjà amené.

Les sections 1 à 4 décrivent l'état du matin. Depuis, le dépôt distant porte
aussi `release-presentation`, `test/install-logical`, `run-report`,
`wip/fingerprint`, `wip/look-autoboot`, `wip/look-module` et une branche
`freebuff/…`. Ces deux dernières fusions sont dans l'historique de `main`.
