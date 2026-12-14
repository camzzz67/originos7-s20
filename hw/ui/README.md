# `hw/ui/` — écran « À propos », flou et fluidité

Fichiers pour le rendu de l'interface : branding de l'écran « À propos »,
flou du panneau de notifications, du centre de contrôle et des applications
récentes, animations, et mesure de la fluidité.

L'analyse complète est dans [docs/UI.md](../../docs/UI.md). Lis-la avant les
fichiers : elle sépare ce qui vient d'une propriété, ce qui vient d'une
ressource, ce qui vient du `vendor` Samsung, et ce qui ne peut pas marcher.

**Rien ici n'est testé sur un téléphone.** Rien ici n'est appliqué par le build
actuel : le chat qui possède `ci/` doit copier les fichiers dans l'image. Les
règles sont celles de `hw/display/` et `hw/fingerprint/` : aucune propriété
activée avant que la sonde montre que quelque chose la lit.

## Contenu

| Chemin | Ce que c'est | Prêt à l'emploi |
|---|---|---|
| `props/10-branding.prop` | modèle affiché, processeur, marché. Nom d'appareil et crédit : voir le fichier | oui, 3 lignes actives |
| `props/10-anim.prop` | flou SurfaceFlinger, algorithme de flou, échelles d'animation | oui, 2 lignes actives |
| `rro/settings/` | RRO pour l'app Paramètres : manifeste, valeurs, `build.sh`, `inject.sh`, `probe.sh` | à compiler, noms de ressources à confirmer |
| `firstboot.sh` | nom d'appareil, échelles d'animation, bornes de taux, appliqués après le premier démarrage | oui, avec adb |
| `perf/gfxinfo.sh` | mesure avant/après : images, latence, saccades | oui, avec un appareil |
| `perf/zram.sh` | état et activation de zram, avec refus si le noyau ne la fournit pas | oui, root |
| `perf/vivo-trim.sh` | audit des services vivo qui prennent le CPU, désactivation nommée | oui, lecture seule par défaut |

## Le partage des couches, en une image

```
champ d'une propriété   ->  build.prop        ->  ce que lit le framework (Build.java)
libellé d'une ligne     ->  ressource string  ->  RRO sur l'app Paramètres
nom d'appareil          ->  Settings.Global   ->  réglage à chaud, pas une propriété
flou                    ->  SurfaceFlinger + l'UI vivo qui demande le flou
taux de rafraîchissement->  mode du composer Samsung, choisi à l'exécution
```

## Câblage (pour qui possède `ci/`)

1. **Propriétés.** Ajoute les lignes actives de `props/10-branding.prop` et de
   `props/10-anim.prop` au fichier que le build patche déjà. `ci/brand.sh`
   montre le motif : `patch_prop` écrit une clé dans `system/build.prop`,
   `system/system/build.prop` ou `system/etc/build.prop`.
   Ne réécris aucune clé que `ci/brand.sh` possède déjà.
2. **RRO.** Compile avec `rro/settings/build.sh`, puis `rro/settings/inject.sh
   --tree <arbre product> --apply`. L'overlay statique s'applique au démarrage.
3. **Réglages à chaud.** `firstboot.sh` après le premier démarrage complet.

## Ce que ce dossier ne fait pas

- Il ne touche pas à `ci/` et ne reconstruit pas le zip.
- Il ne patche pas le framework vivo : pas de smali, pas de `services.jar`.
- Il ne promet pas de mesure : les chiffres viennent de `perf/gfxinfo.sh` sur
  l'appareil, pas de ce dossier.

## Trois premières commandes

```sh
adb shell getprop | grep -E 'marketname|soc\.|surface_flinger.supports_background_blur'
adb shell settings get global device_name
bash hw/ui/perf/gfxinfo.sh com.android.settings settings-before
```
