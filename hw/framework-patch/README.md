# `hw/framework-patch/` — les deux patchs de jarre

Ce dossier sort les deux jarres du `/system/framework` vivo, écrit un patch
dans chacun, et vérifie le résultat. Il ne touche ni `ci/`, ni `hw/boot/`, ni
`hw/vivo/`, ni `.github/workflows/build.yml`.

Le raisonnement, les mesures et les empreintes sont dans
[docs/FRAMEWORK-PATCH.md](../../docs/FRAMEWORK-PATCH.md).

**Les jarres patchés ne sont pas dans le dépôt.** `services.jar` fait 38 Mo et
`framework.jar` 55 Mo. Le build les refait avec ces scripts, à partir de
l'image vivo. Voir §4 du document.

## Les quatre étapes

| Étape | Script | Ce qu'il fait | Annulation |
|---|---|---|---|
| 1 | `01-extract-jars.sh` | sort `services.jar` et `framework.jar` de `/system/framework` (image EROFS, lz4hc par fichier) | `--force` pour refaire |
| 2 | `02-patch-services.sh` | `LogicalDisplayMapper.updateLogicalDisplaysLocked()V` → `return-void` | `--revert` |
| 3 | `03-patch-framework.sh` | `PrebakedSegment.getEffectId()I` → `const/4 v0, 0x0` + `return v0` | `--revert` |
| 4 | `04-verify.sh` | ne modifie rien ; refuse un arbre non patché | — |
| — | `selftest.sh` | éprouve la chaîne sur un DEX d'essai | — |

Chaque script est en simulation par défaut. Il faut `--apply` pour écrire.
`--revert` remet le jarre d'origine, octet pour octet, depuis la sauvegarde.

Les fichiers sont livrés en mode 644 dans le dépôt. Lancer avec
`bash hw/framework-patch/<script>.sh`, pas avec `./<script>.sh`.

## Usage

```sh
# 1. extraire les deux jarres dans l'arbre extrait
bash hw/framework-patch/01-extract-jars.sh --tree out

# ou depuis une image seule
bash hw/framework-patch/01-extract-jars.sh --image out/system.img --out out/framework
# et pour une image prise dans un super.img
bash hw/framework-patch/01-extract-jars.sh --image super.img --offset 1048576 --out jars

# 2. et 3. patcher, puis contrôler
bash hw/framework-patch/02-patch-services.sh --tree out --apply
bash hw/framework-patch/03-patch-framework.sh --tree out --apply
bash hw/framework-patch/04-verify.sh --tree out

# retour arrière
bash hw/framework-patch/03-patch-framework.sh --tree out --revert
bash hw/framework-patch/02-patch-services.sh --tree out --revert

# éprouver les outils, sans aucune jarre de la ROM
bash hw/framework-patch/selftest.sh
```

`--jar <services.jar|framework.jar>` remplace `--tree` quand on travaille sur
un fichier seul.

## La commande du build

```sh
bash hw/framework-patch/01-extract-jars.sh --tree out \
  && bash hw/framework-patch/02-patch-services.sh --tree out --apply \
  && bash hw/framework-patch/03-patch-framework.sh --tree out --apply \
  && bash hw/framework-patch/04-verify.sh --tree out
```

Sortie attendue en cas de succès (la dernière ligne est celle qui engage). Le
numéro de `classes*.dex` vient de la jarre, il n'est pas connu d'avance ;
`classes3.dex` est la valeur mesurée pour `framework.jar` :

```
PATCHÉ   LogicalDisplayMapper.updateLogicalDisplaysLocked()V (classesN.dex)
PATCHÉ   PrebakedSegment.getEffectId()I (classes3.dex)
surcharges: intactes (comparées à la sauvegarde de out/.framework-patch/backup)
FRAMEWORK-PATCH: OK - 2 jarres patchés, prêts pour la reconstruction de l'image.
```

`04-verify.sh` sort avec le code 1 si un des deux jarres n'est pas patché, ou
si une surcharge a bougé. La dernière ligne dit alors `FRAMEWORK-PATCH: NON`.

## Comment le patch est écrit

Le DEX n'est pas décompilé. `lib/dexpatch.py` trouve la classe, puis la
méthode par son nom **et** sa signature exacte, et réécrit ses instructions sur
place :

- la nouvelle suite d'instructions va au début de la méthode ;
- le reste de la méthode devient `nop` (`0x0000`) ;
- `insns_size` ne change pas, donc aucun offset du fichier ne bouge ;
- la somme de contrôle (adler32) et la signature SHA-1 de l'en-tête DEX sont
  recalculées.

Le `nop` de bourrage est aussi la preuve : `04-verify.sh` exige la nouvelle
instruction en tête et des `nop` après. Un jarre d'origine échoue donc toujours.

La chaîne complète, avant que le jarre soit remplacé :

1. le DEX qui contient la classe est trouvé (`classes*.dex`) ;
2. la méthode est choisie sur `nom + signature` ; `(I)V` et `(IZ)V` ne sont
   jamais candidates ;
3. le corps est écrit, les sommes sont refaites, le DEX est relu ;
4. le jarre est reconstruit, passe `unzip -t`, garde son nombre d'entrées ;
5. le DEX est relu **depuis le jarre reconstruit** et revérifié ;
6. les surcharges `(I)V` et `(IZ)V` sont comparées avant/après : si elles ont
   bougé, le patch est refusé ;
7. seulement ensuite le fichier est remplacé, et les deux SHA-256 sont notés.

Aucun outil Java n'est nécessaire : `python3`, `unzip`, `zip`.

## État et annulation

Le dossier d'état est `<tree>/.framework-patch/` (ou `work/framework-patch/`
avec `--jar` seul) :

| Chemin | Contenu |
|---|---|
| `applied.tsv` | une ligne par jarre patché : chemin, cible, SHA-256 avant et après, sauvegarde |
| `backup/` | le jarre d'origine, tel quel |
| `work/` | espace de travail, supprimé à la fin de chaque étape |

`.framework-patch/` est à la racine de l'arbre, pas dans `system/` : le build
d'image ne le voit pas. Ne pas le copier dans le zip.

`--revert` restaure depuis `backup/` et efface la ligne d'état. `02` ne remet
que `services.jar`, `03` ne remet que `framework.jar`.

## Le selftest

`selftest.sh` construit avec `lib/mkdex.py` un vrai DEX 035 de 824 octets :
`LogicalDisplayMapper` avec ses trois surcharges `()V`, `(I)V`, `(IZ)V`, et
`PrebakedSegment` avec `getEffectId()I` et une méthode témoin. Il en fait deux
jarres de trois entrées, applique les patchs, et contrôle 30 points : `01` sur
un arbre extrait (et son `--strict`), refus avant patch, acceptation après,
choix de `classes2.dex`, surcharges intactes, second `--apply` sans effet,
nombre d'entrées, entrée non-DEX intacte, `--revert` identique à l'original.

Chaque jarre d'essai porte aussi un `classes.dex` qui **nomme** la classe sans
la définir (`mkdex.py --refs`). C'est le cas d'une vraie jarre : un seul DEX
définit la classe, les autres ne font que la citer. Le patch doit choisir
`classes2.dex` et laisser ce `classes.dex` intact ; le test le vérifie.

Dernière ligne en cas de succès : `SELFTEST: OK - 30 contrôles passés`.

Ce que le selftest ne couvre pas : le chemin `dump.erofs` / `fsck.erofs` de
`01` (ces outils ne sont pas installés sur la machine qui a écrit les scripts)
et une vraie jarre vivo. `01` a été éprouvé sur un arbre extrait seulement.

## Ce que ces scripts ne font pas

- Ils ne reconstruisent pas l'image. Après, `mkfs.erofs -zlz4hc` comme pour
  tout autre fichier de l'arbre.
- Ils ne prouvent pas que le framework vivo charge le jarre patché :
  signature, `verity`, `dexopt` et le démarrage ne se voient qu'au téléphone.
- Ils ne corrigent pas un jarre d'une autre version de l'OTA en silence : une
  taille ou une empreinte différente est signalée, et `--strict` en fait une
  erreur.
- Ils ne touchent pas aux autres classes : `VibratorController` n'est pas
  modifié, et `getEffectId` n'y existe pas (voir le document).
