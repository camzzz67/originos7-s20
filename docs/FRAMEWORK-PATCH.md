# Les deux patchs de jarre : la liste exacte

État au 2026-12-13. Les deux patchs portent sur les jarres du système vivo
OriginOS 7 (PD2609, Android 17, SDK 37) et sur aucun autre fichier. Les
mesures ci-dessous viennent de [BOOT-PATCHES.md](BOOT-PATCHES.md) §4.5 et §4.7,
faites sur l'OTA du 2026-09-19. Les jarres sont patchées et vérifiées hors
téléphone. Les outils sont dans
[`hw/framework-patch/`](../hw/framework-patch/README.md).

## 1. Ce qui change

| # | Fichier | Classe et méthode exactes | Avant | Après |
|---|---|---|---|---|
| 1 | `system/framework/services.jar` | `Lcom/android/server/display/LogicalDisplayMapper;` → `updateLogicalDisplaysLocked()V` | recalcule les écrans logiques | `return-void` à la première instruction |
| 2 | `system/framework/framework.jar` | `Landroid/os/vibrator/PrebakedSegment;` → `getEffectId()I` | renvoie l'identifiant d'effet vivo | `const/4 v0, 0x0` puis `return v0` |

Ce qui ne change pas, et qui est contrôlé : `updateLogicalDisplaysLocked(I)V`
et `updateLogicalDisplaysLocked(IZ)V`. Ces deux surcharges prennent un masque
de différence ; elles restent intactes, octet pour octet.

## 2. Les deux jarres, mesurés

| Fichier | Octets | SHA-256 | Source |
|---|---|---|---|
| `services.jar` | 38 433 461 | `92b124462bc0a177dda7e87ebcb400d2d87f64688b4a0efeb1ca1f48f05cf57a` | BOOT-PATCHES §4.7 |
| `framework.jar` | 55 040 417 | `ed41413d7ec4b8e43bfc9424a451dfc6d8922e4b5a4e35745129224ae600c29a` | BOOT-PATCHES §4.5 |

Les deux sont des zip lisibles par `unzip`, avec des entrées `classes*.dex`.
`services.jar` en a quatre (`classes.dex` à `classes4.dex`). Les fichiers sont
stockés dans une image EROFS où chaque fichier est compressé en lz4hc : il faut
`dump.erofs` (ou `fsck.erofs`) pour les sortir décompressés.

## 3. Pourquoi ces deux cibles

### 3.1 `LogicalDisplayMapper` : cinq noms approchants

La classe contient cinq méthodes dont le nom parle d'affichage :

| # | Nom et signature |
|---|---|
| 1 | `createNewLogicalDisplayLocked(…DisplayDevice;I)…LogicalDisplay;` |
| 2 | `updateLogicalDisplaysLocked(I)V` |
| 3 | `updateLogicalDisplaysLocked(IZ)V` |
| 4 | `updateLogicalDisplays()V` |
| 5 | `updateLogicalDisplaysLocked()V` |

La cible est l'entrée 5, la seule qui ne prend aucun argument. Un patch sur
`(I)V` ou `(IZ)V` couvrirait un autre chemin d'appel. Les outils ne cherchent
donc jamais sur le nom seul : ils prennent le nom **et** la signature `()V`.

### 3.2 `getEffectId` : la bonne classe, et un faux nom

`getEffectId` **n'existe pas** dans `VibratorController`. La chaîne est absente
de `classes.dex`, `classes2.dex` et `classes4.dex` de `services.jar`. L'unique
`getEffectId` de `classes3.dex` appartient à :

- `Landroid/os/vibrator/PrebakedSegment;` → `getEffectId()I` ;
- `Landroid/os/vibrator/ExtPrebakedSegment;`, qui hérite du premier.

`VibratorController.on(JJLandroid/os/vibrator/PrebakedSegment;)J` l'appelle
(`VibratorController.smali`, ligne 900), convertit le résultat en `long` et
l'envoie au HAL. Patcher la méthode couvre les deux appelants mesurés,
`VibratorController.on(…PrebakedSegment)J` et `PerformPrebakedVibratorStep`.
Patcher un seul appelant n'en couvrirait qu'un.

**Le nom `PreakedSegment` est faux.** Il manque le `b` de `Prebaked`. Cette
chaîne n'existe dans aucun DEX des deux jarres : un script qui la cherche ne
trouve rien, et un patch écrit avec ce nom ne s'applique jamais. La seule
orthographe qui existe est `PrebakedSegment`. Le script de ce dossier refuse de
travailler sur une autre classe.

La méthode est `()I`, pas `()J` : l'identifiant est un `int`, converti plus loin
par `int-to-long`.

## 4. Ce qui n'est pas dans le dépôt

**Les deux jarres patchés ne sont pas publiés.** `services.jar` fait 32 MiB et
`framework.jar` 48 MiB (38 433 461 et 55 040 417 octets). Le dépôt garde le
texte : les scripts, les empreintes et ce document. Le build refait les jarres
avec `hw/framework-patch/`, à partir de l'image vivo extraite.

Conséquence pratique : un arbre de build doit lancer les scripts. Un arbre qui
contient les jarres d'origine n'est pas patché, et `04-verify.sh` le dit.

## 5. Les outils

| Fichier | Rôle |
|---|---|
| `01-extract-jars.sh` | sort les deux jarres de `/system/framework` (image EROFS, ou arbre déjà extrait) |
| `02-patch-services.sh` | patch 1 : `return-void` |
| `03-patch-framework.sh` | patch 2 : `const/4 v0, 0x0 ; return v0` |
| `04-verify.sh` | ne modifie rien ; refuse un arbre non patché |
| `selftest.sh` | éprouve la chaîne sur un DEX d'essai de 824 octets, plus un DEX qui ne fait que nommer la classe |
| `lib/dexpatch.py` | lit et réécrit une méthode dans un DEX, sans Java |
| `lib/mkdex.py` | construit le DEX d'essai (selftest seulement) |

`lib/dexpatch.py` n'utilise que la bibliothèque standard de Python 3. Aucun
`baksmali`, aucun `smali`, aucun `java`.

`selftest.sh` éprouve 30 points sur deux jarres d'essai : `01` sur un arbre
extrait, refus d'un arbre non patché, choix du bon DEX, surcharges intactes,
second `--apply` sans effet, `--revert` à l'octet. La dernière ligne est
`SELFTEST: OK - 30 contrôles passés`. Le chemin `dump.erofs` de `01` n'a pas
été lancé : `erofs-utils` n'est pas installé sur la machine de rédaction, et
l'image `system` de 9,8 Go n'y tient pas. Seul le chemin « arbre extrait » a
été éprouvé.

Le patch est écrit sur place : la nouvelle instruction va au début de la
méthode, le reste de la méthode devient `nop`, `insns_size` ne change pas, et
l'en-tête DEX est rescellé (adler32 + SHA-1). Aucun offset du fichier ne bouge ;
c'est ce qui rend le patch vérifiable : la nouvelle instruction en tête et des
`nop` après. Un jarre d'origine échoue donc toujours, un jarre patché passe
toujours.

## 6. La commande du build

```sh
bash hw/framework-patch/01-extract-jars.sh --tree out \
  && bash hw/framework-patch/02-patch-services.sh --tree out --apply \
  && bash hw/framework-patch/03-patch-framework.sh --tree out --apply \
  && bash hw/framework-patch/04-verify.sh --tree out
```

`out` est l'arbre extrait : les jarres sont lus et écrits dans
`out/system/framework/`. Avec une image seule, remplacer la première ligne par
`01-extract-jars.sh --image out/system.img --out out/framework` et passer
`--jar` aux étapes 2 et 3.

### Ce que le script affiche en cas de succès

```
services.jar   <taille> o  sha256 <début>…<fin>  classesN.dex  Lcom/android/server/display/LogicalDisplayMapper;
framework.jar  <taille> o  sha256 <début>…<fin>  classes3.dex  Landroid/os/vibrator/PrebakedSegment;
PATCHÉ   LogicalDisplayMapper.updateLogicalDisplaysLocked()V (classesN.dex)
PATCHÉ   PrebakedSegment.getEffectId()I (classes3.dex)
surcharges: intactes (comparées à la sauvegarde de out/.framework-patch/backup)
FRAMEWORK-PATCH: OK - 2 jarres patchés, prêts pour la reconstruction de l'image.
```

`classes3.dex` est la valeur mesurée pour `framework.jar` (BOOT-PATCHES §4.5).
Pour `services.jar`, le DEX qui **définit** la classe n'a pas été mesuré : le
script l'affiche, il ne le devine pas. Les autres DEX de la jarre peuvent
nommer la classe sans la définir ; ils sont sautés, sur `class_defs` et pas sur
la seule présence de la chaîne.

La dernière ligne engage : `OK` veut dire que les deux méthodes portent le
nouveau corps et que les surcharges n'ont pas bougé. En cas d'échec, la même
ligne dit `NON`, et le script sort avec le code 1.

Codes de sortie : `0` tout est bon, `1` un contrôle a échoué, `2` mauvaise
utilisation ou fichier absent.

## 7. Ce que la vérification prouve, et ce qu'elle ne prouve pas

Prouvé, sur l'octet :

| Point | Comment |
|---|---|
| la méthode visée est la bonne | nom + signature exacte, pas de recherche approximative |
| le corps est écrit | les instructions de tête sont comparées, le reste doit être `nop` |
| le DEX est sain | somme de contrôle et SHA-1 recalculés, DEX relu après écriture |
| le jarre est sain | `unzip -t`, même nombre d'entrées, DEX relu depuis le jarre |
| les surcharges n'ont pas bougé | SHA-256 du `code_item` de `(I)V` et `(IZ)V`, avant/après |
| le retour arrière est exact | `--revert` rend un fichier identique à l'original |

Non prouvé, et qui demande le téléphone :

| Point | Pourquoi |
|---|---|
| que le framework charge le jarre patché | signature, `verity` et `dexopt` décident à l'exécution |
| que `updateLogicalDisplaysLocked()V` est la cause du redémarrage | la méthode existe et le patch s'installe ; l'effet à l'écran reste à mesurer |
| que `getEffectId()I` est la cause de la vibration qui dure | la méthode existe et deux appelants la lisent ; l'effet au doigt reste à mesurer |
| que l'effet générique marche sur le HAL Samsung | dépend de `VibratorInfo` du `vendor` |

## 8. Ce qui reste incertain

| Point | Pourquoi ce n'est pas tranché |
|---|---|
| Le patch suffit-il à stabiliser l'affichage ? | Le symptôme décrit (« redémarrage après l'animation ») vient d'un port publié, pas d'une mesure ici. |
| La vibration après patch | L'effet vivo est perdu : la vibration devient l'effet générique. Reste à voir si le HAL Samsung l'accepte. |
| Repli `VibratorController` | Si l'effet vivo passe par `VibrationEffect$VendorEffect` et non par `PrebakedSegment`, la cible serait `VibratorController.on(JJLandroid/os/VibrationEffect$VendorEffect;)J`, en `return 0` (`long`). Non implémenté : deux writers sur `services.jar` cassent un port. |
| Autre version de l'OTA | Une taille ou une empreinte différente est signalée par `01-extract-jars.sh`. Avec `--strict`, c'est une erreur. Les scripts ne devinent pas. |
| `ExtPrebakedSegment` | Il hérite de `PrebakedSegment` : `getEffectId` patché le couvre. Aucun autre patch n'est nécessaire, et aucun n'est fait. |
