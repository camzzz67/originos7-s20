# Vérifier : une commande prouve que le dépôt fonctionne encore

`tools/verify/all.sh` lance tous les autotests du dépôt, un par un, sans
téléphone et sans réseau. Il découvre les tests lui-même : il n'y a pas de
liste à tenir à jour, donc une fusion ne peut pas casser la liste.

Une seule ligne compte à la fin :

```
essais    : 38
OK        : 28
échecs    : 0
non-exéc. : 10
```

Code de sortie : `0` le lancement a eu lieu (lire le résumé), `1` en mode
`--strict` et au moins un contrôle échoue, `2` mauvais appel, `3` aucun contrôle
trouvé.

---

## 1. Lancer

```sh
sh tools/verify/all.sh                  # tout lancer, code 0 même en cas d'échec
sh tools/verify/all.sh --strict         # code 1 dès qu'un contrôle échoue : c'est ce que lance la CI
sh tools/verify/all.sh --list           # montrer ce qui serait lancé, ne rien lancer
sh tools/verify/all.sh --timeout 300    # 300 s par contrôle (défaut 180 ; VERIFY_TIMEOUT fait pareil)
```

Il faut `sh`, `bash`, `git`, et les outils que les contrôles du dépôt utilisent
(`unzip`, `zip`, `python3`, `sha256sum`). Rien n'est installé, rien n'est
téléchargé. `--list` n'exécute aucun contrôle.

Le script est en `/bin/sh` : `sh tools/verify/all.sh` et
`bash tools/verify/all.sh` donnent le même résultat.

---

## 2. Ce qu'il découvre

| Règle | Exemple |
|---|---|
| tout fichier nommé `selftest.sh`, lancé sans argument | `tools/audit/selftest.sh` |
| tout autre `*.sh` dont le nom contient `test`, lancé sans argument | `tools/pc-test/test-boot.sh` |
| tout `*.sh` qui analyse l'option `--dry-run`, lancé avec `--dry-run` | `tools/diag/diag.sh` |
| tout `*.sh` qui analyse l'option `--check` et pas `--dry-run`, lancé avec `--check` | `hw/sepolicy/02-vendor-permissive.sh` |

Un test qui a besoin d'une entrée a un **cas** dans `tools/verify/cases/` :
le nom du fichier est le chemin du test avec `/` écrit `_`. Le cas construit
une fausse entrée dans le dossier temporaire, lance le vrai test avec les bons
arguments, et vérifie ce que le test a répondu. `--list` marque ces tests
`+faux`. Les cas et les fausses entrées sont dans `tools/verify/`, qui n'est
jamais découvert comme test.

Seuls les fichiers **suivis par git** sont vus (`git ls-files`) : une copie
trainant dans `out/` ou `work/` n'est pas un test. Un nouveau test doit donc
être ajouté au dépôt pour être lancé.

L'option est reconnue sur sa ligne d'analyse (`--check)` dans un `case`), pas
dans un commentaire : `kernel/build-kernel.sh`, qui ne fait que citer
`git apply --check`, n'est pas pris pour un autotest.

L'interpréteur suit la première ligne du fichier : `bash` si elle contient
`bash`, `sh` sinon. Le dépôt livre les scripts sans le bit exécutable, ce
n'est donc pas un problème.

---

## 3. Lire la sortie

Une ligne par test, puis le résumé.

| Marque | Sens | Compte comme |
|---|---|---|
| `OK` | code de sortie 0 | réussi |
| `ÉCHEC` | code non nul, délai dépassé, ou fichiers laissés dans l'arbre | échec |
| `NON-EX` | le test demande une entrée ou un outil que cette machine n'a pas | non exécutable, jamais un échec |

Un `ÉCHEC` affiche la dernière ligne de faute du journal (`FAIL`, `ECHEC`,
`error`, sinon la dernière ligne écrite). Le détail complet reste dans le
dossier temporaire, supprimé à la sortie, donc la ligne affichée est ce qu'il
faut lire.

Les cas `NON-EX` :

- **outil absent** : la sortie dit `adb not found`, `java not found`,
  `… introuvable` pour un outil que le dépôt utilise. Sur une machine sans
  `adb`, les tests qui parlent au téléphone ne peuvent pas tourner ; ce n'est
  pas une preuve que le code est faux ;
- **entrée absente** : le test veut un zip construit, un arbre monté, ou le
  cache des sources, et il le dit (`usage:`, `--tree is required`,
  `no zip`, `MISSING …`). Le clone n'a pas ces fichiers : ils se construisent
  (`ci/build12.sh`) et ne sont pas versionnés. Les tests de la liste du §6.3
  ne sont plus dans ce cas : `tools/verify/cases/` leur fournit une fausse
  entrée. Les dix tests du §6.4 y sont encore, et leur cas reste à écrire ;
- **argument attendu** : le test sort en code 2 sans rien lancer.

`--check` et `--dry-run` sont des modes de contrôle : quand ils réclament un
argument, le mot `FAIL` qu'ils affichent ne transforme pas le cas en échec.

---

## 4. Les garde-fous

**Rien n'est écrit hors du dossier temporaire.** Chaque test tourne avec un
`TMPDIR` et un `HOME` neufs, dans `$(mktemp -d)`, effacé à la sortie (même en
cas d'erreur, `trap 0 1 2 15`).

**Un test ne doit pas laisser de trace dans l'arbre.** Le script prend
`git status --porcelain` avant le premier test, puis après chaque test. Si la
liste change, le test est en `ÉCHEC` et les trois premières lignes fautives
sont affichées :

```
ÉCHEC  hw/b/write-test.sh   0s  le test a laissé des fichiers modifiés dans l'arbre :  M hw/a/selftest.sh
```

La référence est reprise après l'échec, pour que le test suivant ne soit pas
accusé à son tour. Si l'arbre était déjà modifié au départ, le script le dit
en tête et mesure quand même chaque test par rapport à cet état.

**Chaque test a un délai maximal.** `timeout` est utilisé s'il est présent,
sinon le script installe son propre garde-fou. Un dépassement est un `ÉCHEC`
(`délai de 180s dépassé`).

---

## 5. La tâche GitHub Actions

`.github/workflows/verify.yml` est séparée de `build.yml`, qui n'est pas
modifiée. Elle ne construit rien et ne publie rien.

- déclencheurs : chaque poussée sur `main`, chaque demande de fusion ;
- commande : `bash tools/verify/all.sh --strict` ;
- `pipefail` est armé : le code de sortie du script est celui de la tâche ;
- la sortie est gardée dans l'artefact `verify-run` (7 jours) ;
- `concurrency` annule un lancement précédent sur la même référence.

`ubuntu-latest` a `bash`, `git`, `python3`, `unzip`, `zip`, `sha256sum`. Il n'a
ni `adb`, ni `java`, ni `smali` : les tests qui en ont besoin tournent sur les
fausses entrées de `tools/verify/fixtures/`, jamais sur un téléphone.

---

## 6. Résultat réel du lancement sur `main` (2026-12-13)

Commande : `bash tools/verify/all.sh --strict`, sur un clone de `main`, sans
`adb`, sans `java`, sans réseau. Durée : environ 2 minutes, dont 53 s pour
`hw/look/selftest.sh`, 50 s pour `hw/display/verify/selftest.sh` et 8 s pour
`hw/framework-patch/selftest.sh`.

```
essais    : 38
OK        : 28
échecs    : 0
non-exéc. : 10
```

D'autres tests sont arrivés sur `main` depuis ce décompte (`hw/flash/`,
`hw/magisk/`, `hw/sepolicy/install-mapping.sh`, `hw/sepolicy/precompiled.sh`,
`hw/look/apply-look.sh`) : le total est 38. Dix demandent encore une entrée,
voir §6.4.

### 6.1 Les tests qui tournent sur le dépôt tel quel

| Test | Ce qu'il prouve |
|---|---|
| `tools/audit/selftest.sh` | l'analyseur de zip accepte un zip sûr et refuse un zip dangereux |
| `tools/diag/selftest.sh` | les 7 faux téléphones, la rédaction, la conclusion, l'absence d'écriture |
| `tools/pc-test/selftest.sh` | 74 contrôles des outils PC sur faux `adb` |
| `tools/preflight/selftest.sh` | 11 zips fabriqués, chaque contrôle se déclenche quand il doit |
| `tools/restore/selftest.sh` | l'installeur de restauration sur faux `/dev/block` |
| `tools/diag/diag.sh --dry-run` | le mode brouillon n'appelle pas `adb` et n'écrit rien |
| `hw/look/selftest.sh` | `bash -n`/`dash -n`, WAV, zip reproductible, application et retour arrière sur faux appareil |
| `hw/network/selftest.sh` | les six verdicts de `check-data.sh` et la fusion des APN |
| `hw/display/verify/selftest.sh` | la lecture du 120 Hz, le verdict, le retour arrière |
| `hw/sepolicy/selftest.sh` | 48 contrôles sur les arbres SELinux de `fixtures/` |

Quatre autotests sont arrivés depuis et passent aussi :
`hw/flash/selftest.sh`, `hw/framework-patch/selftest.sh`,
`hw/look/selftest-apply-look.sh` et `hw/magisk/selftest.sh`. Ils ne sont pas
décrits dans ce tableau.

### 6.2 Le test `build-apns-conf.sh` : corrigé

L'ancien défaut : `build-apns-conf.sh --check` sans fichier sortait en code 1
avec une sortie vide. Deux causes : `shift 2` sur un seul argument faisait
sortir `bash` en 1 avant tout message, et `BASE` vide partait dans `python3`.

Le script nomme maintenant ce qui manque :

```
erreur: --check demande le fichier apns-conf.xml a examiner
usage: hw/network/apns/build-apns-conf.sh --check <apns-conf.xml>
```

et sort en code 2 (erreur d'appel). `--base` sans fichier, `--standalone` sans
sortie et `--out` sans chemin disent la même chose. Le comportement de
`--apply` ne change pas : la fusion et l'écriture sont les mêmes.

Le cas `tools/verify/cases/hw_network_apns_build-apns-conf.sh` vérifie les
trois choses : le message clair sans argument (code 2), la liste des APN
manquants sur un fichier sans bloc `FR-` (code 1, `manquants:`), et le fait que
`--base` sans `--apply` n'écrit rien (le sha256 du fichier ne change pas).

### 6.3 Les 13 tests qui étaient non exécutables

Ces treize tests tournent maintenant sur une fausse entrée de
`tools/verify/fixtures/`, par un cas de `tools/verify/cases/` : c'est la
vérification qui fournit l'entrée, pas le script qui s'assouplit. Dix autres
tests demandent encore une entrée : voir §6.4.

| Test | Fausse entrée | Ce que le cas vérifie |
|---|---|---|
| `hw/base/selftest.sh` | `make-base-zip.sh` : zip de 2,1 Mio, mêmes membres et manifestes que le vrai, images remplies d'un octet | les quatre refus, la bonne installation sur faux `/dev/block`, l'audit du zip ; puis que l'installeur refuse le même zip sans `FIXTURE_OK=1` |
| `hw/vendor/selftest.sh` | `make-vendor-zip.sh` : `vendor.img` de 1 Mio, pas d'`odm.img` | les refus, la bonne installation, `odm` laissé seul, l'audit ; puis le refus sans `FIXTURE_OK=1` |
| `hw/camera/gcam/install.sh --dry-run` | `make-trees.sh gcam-product` | le plan complet, « nothing written », et le refus du même arbre par une exécution réelle |
| `hw/gapps/gapps-inject.sh --dry-run` | `make-gapps-zip.sh` + `make-trees.sh gapps-product` | le hash du zip, le plan Phonesky et GmsCore, l'allowlist trouvée, « nothing was written », un mauvais SHA256 refusé (code 3), l'arbre marqué refusé |
| `hw/magisk/magisk-boot.sh --dry-run` | une image de 1 Mio et son sha256 | « expected : match », « nothing written », un mauvais hash refusé (code 3, « Wrong kernel = no boot ») |
| `hw/polish/02-vibration.sh --check` | `make-trees.sh polish-rom` | le contrôle délègue à `verify-boot-kit.sh`, qui refuse un arbre sans `.boot-kit/applied.tsv` (code 1) ; rien n'est écrit ; l'arbre marqué est refusé |
| `hw/sepolicy/02-vendor-permissive.sh --check` | `make-trees.sh sepolicy-vendor` | le domaine du CIL trouvé, `(typepermissive …)` annoncé, rien d'écrit ; un domaine non déclaré est refusé (code 3) ; l'arbre marqué est refusé |
| `hw/vivo/neutralize-boot-services.sh --check` | `make-trees.sh vivo-system` | `build.prop` vivo reconnu, service actif et fichier déjà neutralisé comptés, rien d'écrit ; un arbre non vivo est refusé (code 3) |
| `hw/look/fetch-sources.sh --check` | un cache vide, puis un cache aux mauvaises tailles | `--list` lit les deux lignes épinglées ; `--check` refuse `MISSING lawnchair`, `MISSING inter`, puis les mauvaises tailles (`SIZE`, `RESULT: REFUS`) |
| `tools/release/publish-release.sh --dry-run` | `make-rom-zip.sh` : `super/boot/dtbo.img` factices, annonce passée en argument | `verify-zip.sh` passe, le zip reste d'un seul file, `sha256.txt` porte le vrai hash, le brouillon n'est pas créé ; le zip marqué est refusé hors du dry run |
| `hw/look/profile/look-profile.sh --check` | `fixtures/bin/adb` | l'appareil, l'API, le launcher, la densité et les réglages sont lus ; le mode dit qu'il n'écrit rien et n'a envoyé aucun `settings put` |
| `hw/ui/firstboot.sh --dry-run` | `fixtures/bin/adb` | l'appareil est lu, les trois `would run` sont imprimés, et le faux `adb` n'a reçu aucun `settings put` |
| `tools/pc-test/test-boot.sh` | `fixtures/bin/adb` | mode `systeme`, collecte des fichiers, `meta.txt` avec `sys.boot_completed: 1`, verdict `DEMARRE CORRECTEMENT` écrit par `analyze.sh` |

Ce que ces cas ne prouvent pas, et qui reste hors de portée d'un clone : un
démarrage réel, une image de firmware réelle, le patch Magisk lui-même, le
téléchargement des sources du look pack, et le chemin vert de
`02-vibration.sh --check` (il demande `baksmali`/`java` et un `services.jar`
déjà patché). Le cas vérifie le refus, pas le patch.

### 6.4 Les 10 tests encore non exécutables

Ces tests ne sont pas dans les treize du §6.3 : ils demandent une entrée ou un
argument que ce clone n'a pas, et plusieurs ne doivent pas être modifiés ici.

| Test | Raison |
|---|---|
| `hw/flash/restore.sh --check` | `--root … test only: prefix in front of /dev/block` |
| `hw/flash/write-partitions.sh --check` | même option `--root` obligatoire |
| `hw/framework-patch/01-extract-jars.sh --check` | `ERREUR: --tree ou --image est obligatoire` |
| `hw/framework-patch/02-patch-services.sh --check` | `ERREUR: --tree ou --jar est obligatoire` |
| `hw/framework-patch/03-patch-framework.sh --check` | `ERREUR: --tree ou --jar est obligatoire` |
| `hw/look/apply-look.sh --check` | `error: --tree DIR is required` |
| `hw/magisk/kernelsu-image.sh --check` | argument attendu, rien n'a été lancé (code 2) |
| `hw/magisk/magisk-image.sh --check` | argument attendu, rien n'a été lancé (code 2) |
| `hw/sepolicy/install-mapping.sh --check` | argument attendu, rien n'a été lancé (code 2) |
| `hw/sepolicy/precompiled.sh --check` | argument attendu, rien n'a été lancé (code 2) |

Pour les rendre exécutables il faut un cas qui fabrique l'entrée, comme ceux
du §6.3 : un faux `/dev/block`, un `services.jar` et un `framework.jar` de
test, un arbre de look. Sans `java`/`baksmali`, le contrôle du DEX resterait
`UNKNOWN` : un faux vert serait pire que ce `NON-EX`, donc rien n'est simulé
ici.

---

## 7. Ce que cette commande ne prouve pas

1. **Rien ici ne se lance sur un téléphone.** Tous les contrôles tournent sur des faux `adb`,
   des faux `/dev/block` et des arbres fabriqués. Un `PASS` dit que la logique
   est celle écrite, pas que le S20 démarre.
2. **Le zip publié n'est pas jugé.** Les tests qui lisent un zip veulent un zip
   construit localement ; `tools/preflight/selftest.sh` et
   `tools/audit/selftest.sh` jugent des zips fabriqués exprès.
3. **Les fausses entrées ne sont pas le vrai produit.** Un arbre marqué
   `FIXTURE-MARKER` n'a ni firmware, ni ROM, ni téléphone. Les scripts réels le
   refusent hors de la vérification, et un `--apply` sur un arbre marqué est
   toujours refusé. Voir `tools/verify/fixtures/README.md`.
4. **Un test qui ne fait rien passe.** Un script qui sort 0 sans rien vérifier
   compte comme `OK`. La liste du §6.1 et le tableau du §6.3 nomment ce que
   chacun vérifie vraiment.
5. **Le mode `--check` ne vaut que pour les scripts qui le déclarent.** Un
   script de contrôle nommé `check-*.sh` sans option `--check` n'est pas
   découvert (`hw/network/check-data.sh`, par exemple : il lit un téléphone).
6. **Un cas peut se tromper.** Le cas est un test du test : il vérifie la
   sortie, pas la vérité du résultat sur un appareil. Un cas faux vert est
   possible ; le §6.3 dit ce que chaque cas vérifie pour qu'on puisse le lire.

---

## 8. Fichiers

| Fichier | Rôle |
|---|---|
| `tools/verify/all.sh` | découverte, lancement, délai, contrôle `git status`, résumé |
| `tools/verify/cases/` | un cas par test qui a besoin d'une entrée : construit l'entrée, lance le vrai test, vérifie sa sortie |
| `tools/verify/fixtures/` | fausses entrées : arbres, zips, image de boot, faux `adb`, marqueur `FIXTURE-MARKER` |
| `.github/workflows/verify.yml` | la tâche `verify`, séparée du build |
| `docs/VERIFY.md` | ce document |
