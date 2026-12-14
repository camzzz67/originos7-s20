# `hw/polish/` — quatre défauts réglés avant le premier démarrage

Ce dossier traite les quatre petits défauts connus d'avance du port OriginOS 7
sur le Galaxy S20 (`x1s`, SM-G980F / SM-G981B, Exynos 990). Il ne remplace ni
`hw/boot/`, ni `hw/display/`, ni `hw/ui/` : il complète ce qui y manque, et il
réutilise ce qui y est déjà prouvé.

L'analyse, la décision et les limites sont dans
[docs/POLISH.md](../../docs/POLISH.md). Lis-la avant les scripts.

**Rien ici n'a été testé sur un téléphone.** Rien ici n'est appliqué par le
build actuel : le chat qui possède `ci/` reconstruit l'image.

| # | Défaut | Script | Ce qu'il change | Annulation |
|---|---|---|---|---|
| 1 | la galerie se fige | `01-gallery-algo.sh` | retire `Vivo3rdAlgoService` de l'image | `--revert` |
| 2 | la vibration ne s'arrête pas | `02-vibration.sh` | `getEffectId` renvoie `0` dans `services.jar` | `--revert` |
| 3 | l'heure est sous le poinçon | `03-cutout.sh` | RRO sur `android` : découpe du S20 | `--revert` |
| 4 | luminosité auto générique | `04-brightness.sh` | courbe lux → nits dans `/vendor/etc/displays/` | `--revert` |

Deuxième ligne de table : `02` ne patche pas le DEX lui-même, il pilote
`hw/boot/03-framework-smali.sh`. Deux writers pour `services.jar`, et le port ne
démarre plus.

## Règles

- Simulation par défaut. `--apply` écrit. `--revert` remet l'état d'avant.
- Chaque écriture est enregistrée avec son SHA-256 dans `<arbre>/.polish/`.
- Aucune propriété inventée. Une clé que personne ne lit est une ligne morte.
- `.polish/` est un état de travail : il ne va pas dans l'image.
- Les scripts sont livrés en mode 644. Les lancer avec `bash <script>`, pas `./`.

## Ordre conseillé

Un défaut, un build, un démarrage, un `check-device.sh`, puis le suivant. Deux
défauts dans le même build, et on ne sait plus lequel a cassé quoi.

```sh
bash hw/polish/01-gallery-algo.sh --tree out            # voir
bash hw/polish/01-gallery-algo.sh --tree out --apply    # écrire
bash hw/polish/check/check-device.sh gallery            # après le flash
```

## Contenu

| Chemin | Ce que c'est |
|---|---|
| `lib/polish-kit.sh` | état, empreintes, helpers partagés (sourcé, pas exécuté) |
| `01-gallery-algo.sh` | retrait du service d'algorithmes vivo |
| `02-vibration.sh` | pilote du patch vibration, avec vérification et retour arrière |
| `03-cutout.sh` | construit et installe l'overlay de découpe |
| `04-brightness.sh` | installe la courbe de luminosité automatique |
| `overlay/cutout/` | manifeste et ressources de l'overlay (valeurs S20) |
| `brightness/` | fichier de configuration d'écran, et la table de la courbe |
| `check/check-device.sh` | lectures adb, sans écriture, une par défaut |
| `verify-polish.sh` | empreintes des fichiers, et état d'un arbre |
| `SHA256SUMS` | empreintes des fichiers publiés |

## Ce que l'intégration continue prouve

`.github/workflows/polish-build.yml` compile réellement deux choses, et il
échoue si l'une échoue.

**L'overlay de découpe.** Le job installe le JDK 17, le SDK Android 34 et les
build-tools 34.0.0, puis lance le script livré :

```sh
bash hw/polish/03-cutout.sh --build-only --out out/polish --sdk "$ANDROID_SDK_ROOT"
```

`OriginOS7CutoutOverlay.apk` est compilé, signé, et passé à
`hw/fingerprint/verify/check-overlay.sh --apk … --package
org.originos7.cutout.overlay --resource string/config_mainBuiltInDisplayCutout
--expect "M 0,0 H -12 V 35 H 12 V 0 H 0 Z @dp"`. Les contrôles qui doivent
passer : signature, aucune permission, `targetPackage=android`, `isStatic`,
ressource présente et valeur identique. Une seule ligne `CHECK FAIL` arrête le
run.

**La chaîne de patch vibration.** Le job construit un `services.jar` de test
(`VibratorController.getEffectId()` renvoie 42, par `javac` puis `d8`),
télécharge baksmali et smali 3.0.10, vérifie un aller-retour décompilation →
recompilation, puis :

- `02-vibration.sh --apply` : `PATCHED getEffectId()I` ;
- `02-vibration.sh --check` : `PASS    vibration: getEffectId patched`, et
  `PASS    system/framework/services.jar matches its recorded hash` ;
- la méthode est relue dans le DEX du jarre reconstruit : `const/16 v0, 0x0`
  puis `return v0` ;
- un jarre **sans** la méthode arrête la chaîne avec un message clair : elle ne
devine pas.

Les deux artefacts sont attachés au run. Leur SHA-256 est dans le résumé, et
dans une annotation `Artifact sha256` (lisible sans jeton).

Premier run vert : `#6`, commit `deae2b4`,
<https://github.com/florojidfj/originos7-s20/actions/runs/49035741614>.

Deux défauts trouvés par ce workflow, et écrits ici pour ne pas les rechercher :

1. Les jars baksmali/smali 2.x ne sont plus publiés : la chaîne tourne sur
   3.0.10 (`*-fat.jar`). La syntaxe `d --use-locals` et `a` n'a pas changé.
2. `hw/boot/03-framework-smali.sh` échoue avec un arbre relatif : il écrit
   `( cd "$WORK" && zip -q -X "$WORK/new.jar" … )`, donc après le `cd` le chemin
   ne se résout plus et `zip` répond `Could not create output file`.
   `02-vibration.sh` résout `--tree` et `--jar` avant l'appel. La correction
d'une ligne appartient au chat qui tient `hw/boot/`.

Ce que la CI ne prouve pas : l'APK n'est posé dans aucune image et n'est pas
flashé ; le jarre patché est un jarre de test, pas celui de vivo ; `not
overlayable`, la lecture de la découpe par la barre vivo et l'effet `0` sur le
HAL Samsung demandent le téléphone.

## Vérifier ce qui est publié

```sh
cd hw/polish && bash verify-polish.sh
bash verify-polish.sh --tree out      # l'état écrit dans un arbre extrait
```
