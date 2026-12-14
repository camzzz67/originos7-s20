# `hw/ui/rro/settings/` — RRO pour l'écran « À propos »

Un overlay statique pour l'app Paramètres. Il règle les deux seules lignes que
l'écran « À propos » ne peut pas prendre dans une propriété :

| Ligne voulue | Ce que fait l'overlay | Limite |
|---|---|---|
| `Ported by` | renomme la ligne « Numéro de build » | la valeur reste `ro.build.display.id`, qui porte déjà `Origin OS 7 for S20 by camzzz \| TikTok: flobrg59` |
| capacité batterie fixe | remplace une chaîne, si la valeur est une chaîne | ne marche pas si l'app lit la jauge |

Un RRO remplace le **texte** d'une ressource. Il n'ajoute pas de ligne, ne lit
pas la jauge et ne touche pas au code.

## Compiler

```sh
cd hw/ui/rro/settings
./build.sh                                  # cible com.android.settings
./build.sh --target com.vivo.settings       # si probe.sh montre un autre nom
```

Si `aapt2` n'est pas dans le `PATH` :

```sh
./build.sh --sdk "$ANDROID_HOME"
./build.sh --sdk /opt/android-sdk/build-tools/35.0.0
```

Sortie : `out/OriginOS7SettingsOverlay.apk`. Clé jetable, aucun contrôle de
signature n'est fait pour un overlay statique.

Si `./build.sh` répond « permission denied », le bit exécutable a été perdu au
commit : `bash build.sh`, ou `chmod +x build.sh inject.sh probe.sh`.

## Injecter

```sh
./inject.sh --tree /chemin/vers/product --apply
# ou, si l'arbre est celui de system_ext :
./inject.sh --tree /chemin/vers/system_ext --dest system_ext --apply
```

Sans `--apply`, rien n'est écrit. Le fichier va dans `<tree>/overlay/`, mode
0644, root:root, puis l'image se reconstruit dans `ci/` (ce dossier n'y touche
pas).

## Vérifier

```sh
bash probe.sh                     # tout lire avant de changer un nom
adb shell cmd overlay list | grep -i originos7
adb logcat -b all | grep -iE 'overlay|not overlayable|targetName'
```

| Message | Sens | Quoi faire |
|---|---|---|
| `enabled` dans la liste | overlay lu | ouvrir « À propos », regarder la ligne |
| absent de la liste | fichier au mauvais endroit, ou label SELinux perdu | vérifier `overlay/` et le contexte |
| `not overlayable` | vivo n'autorise pas la ressource | patcher l'APK : autre chantier, hors de ce dossier |
| `targetName` | le target déclare un groupe nommé | ajouter `android:targetName="<groupe>"` au manifeste |

## Avant de changer un nom de ressource

Les noms de `res/values/strings.xml` sont des noms AOSP. Un nom qui n'existe
pas dans l'APK cible est ignoré sans erreur : l'overlay s'installe et l'écran
ne change pas. C'est pour cela que `probe.sh` lit d'abord la vraie table.

Ordre : `probe.sh` → corriger les noms → `build.sh` → `inject.sh --apply` →
démarrage → `cmd overlay list` → « À propos ».
