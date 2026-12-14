# Fausses entrées de la vérification

Ces fichiers donnent aux autotests l'entrée qu'un clone ne contient pas :
un arbre système, une archive, une image de démarrage, un faux `adb`.
Ils ne remplacent jamais un vrai téléphone ou un vrai zip : ils prouvent la
logique des scripts, pas que le S20 démarre.

## Le marqueur

Chaque faux arbre et chaque fausse archive porte un fichier `FIXTURE-MARKER`
(ou `META-INF/FIXTURE-MARKER.txt` dans un zip). Un script réel qui reçoit ce
marqueur refuse de travailler, sauf dans le cas prévu :

- la vérification (`tools/verify/all.sh`) exporte `ORIGINOS_FIXTURE=1`, et
  seulement en mode lecture (`--check`, `--dry-run`, `--list`) ;
- un `--apply` sur un arbre marqué est toujours refusé ;
- l'installeur de `hw/base` et `hw/vendor` exige en plus `FIXTURE_OK=1`, que
  seul `hw/*/selftest.sh` exporte, parce que ce test écrit dans un faux
  `/dev/block` de son propre dossier temporaire.

Le faux `adb` refuse de répondre sans `ORIGINOS_FIXTURE=1`.

## Contenu

| Fichier | Rôle |
|---|---|
| `lib.sh` | fonctions communes des cas (`fx_ok`, `fx_has`, `fx_rc`, `fx_end`) |
| `bin/adb` | faux `adb` : un S20 branché, `sys.boot_completed=1` |
| `make-base-zip.sh` | zip de test pour `hw/base/selftest.sh` : 4 images de quelques Kio |
| `make-vendor-zip.sh` | zip de test pour `hw/vendor/selftest.sh` : `vendor.img` seul |
| `make-gapps-zip.sh` | zip GApps de test (Phonesky, GmsCore, allowlist) |
| `make-rom-zip.sh` | zip de ROM de test pour `tools/release/publish-release.sh --dry-run` |
| `make-trees.sh` | arbres de test : product (GCam, GApps), système vivo, vendor SELinux, polish, look |

Les cas qui branchent ces entrées sont dans `tools/verify/cases/`. Un cas est
un script qui construit l'entrée dans `$VERIFY_TMP`, lance le vrai test avec
les bons arguments, et vérifie son résultat. `tools/verify/all.sh` le lance à
la place de l'appel nu, avec le même délai et le même contrôle de `git status`.
