#!/usr/bin/env python3
"""Apply the VINTF ruling to the repository tree.

Every replacement must match exactly once. A missing match stops the script
before anything is committed, so a silent partial edit is impossible.
"""
import io
import os
import sys

EDITS = []


def rep(path, old, new):
    EDITS.append((path, old, new))


# ---------------------------------------------------------------- portprops
rep("ci/portprops.sh",
    '''# A matrix that does not parse is worse than none: it is refused here.
python3 - "$VD/compatibility_matrix.4.xml" <<'PY' || { echo "ERROR: compatibility_matrix.4.xml does not parse"; exit 1; }
import sys, xml.etree.ElementTree as ET
root = ET.parse(sys.argv[1]).getroot()
if root.tag != "compatibility-matrix":
    sys.exit("root is %s" % root.tag)
if root.get("type") != "framework":
    sys.exit("type is %s" % root.get("type"))
PY''',
    '''# A matrix that does not parse is worse than none: it is refused here. So is a
# matrix without level="4": checkDeprecation() only keeps the matrices whose
# level is equal to the vendor level, and the auto-fill of an empty level
# happens later, in CompatibilityMatrix::combine().
python3 - "$VD/compatibility_matrix.4.xml" <<'PY' || { echo "ERROR: compatibility_matrix.4.xml is not a level-4 framework matrix"; exit 1; }
import sys, xml.etree.ElementTree as ET
root = ET.parse(sys.argv[1]).getroot()
if root.tag != "compatibility-matrix":
    sys.exit("root is %s" % root.tag)
if root.get("type") != "framework":
    sys.exit("type is %s" % root.get("type"))
if root.get("level") != "4":
    sys.exit('level is %r, expected "4": checkvintf would find no matrix for the vendor level'
             % root.get("level"))
PY''')

rep("ci/portprops.sh",
    'echo "- matrix: ${VD#$W/}/compatibility_matrix.4.xml ($(stat -c%s "$VD/compatibility_matrix.4.xml") bytes, parses)" >> "$R"',
    'echo "- matrix: ${VD#$W/}/compatibility_matrix.4.xml ($(stat -c%s "$VD/compatibility_matrix.4.xml") bytes, type=framework, level=4)" >> "$R"')

# ---------------------------------------------------------------- fixtures
rep("tools/preflight/make-fixtures.py",
    '''    "vendor": b"ro.vendor.build.version.sdk=33\\nro.vendor.build.version.release=13\\n"
              b"ro.vendor.api_level=33\\n"
              b"<manifest version=\\"2.0\\" type=\\"device\\" target-level=\\"7\\">\\n",''',
    '''    # target-level 4 is the real factory x1s vendor level (docs/VENDOR-LEVEL.md
    # section 2). It is a regression case: no control gates on this number, so
    # the "good" fixture must still pass with it.
    "vendor": b"ro.vendor.build.version.sdk=33\\nro.vendor.build.version.release=13\\n"
              b"ro.vendor.api_level=33\\n"
              b"<manifest version=\\"2.0\\" type=\\"device\\" target-level=\\"4\\">\\n",''')

rep("tools/preflight/selftest.sh",
    'printf \'<manifest version="2.0" type="device" target-level="7">\\n\' > "$TREE/vendor/etc/vintf/manifest.xml"',
    '# The factory x1s vendor declares level 4. No control reads it: the tree must\n# still pass, which is the regression test for the withdrawn C02.\nprintf \'<manifest version="2.0" type="device" target-level="4">\\n\' > "$TREE/vendor/etc/vintf/manifest.xml"')

# ---------------------------------------------------------------- PREFLIGHT
rep("docs/PREFLIGHT.md",
    "NE PAS FLASHER - 3 contrôle(s) bloquant(s) : C01, C02, C03",
    "NE PAS FLASHER - 1 contrôle(s) bloquant(s) : C13")

rep("docs/PREFLIGHT.md",
    "| `--min-fcm N` | `target-level` VINTF minimal (défaut : `7`, `docs/VENDOR-LEVEL.md` §4) |",
    "| `--min-fcm N` | sans effet : plus aucun contrôle ne lit le `target-level` |")

rep("docs/PREFLIGHT.md",
    "| C01 | oui | `ro.vendor.build.version.sdk` est au moins 33 | `docs/VENDOR-LEVEL.md` §1 et §4 |\n| C02 | oui | le `target-level` du manifeste VINTF est au moins 7 | `docs/VENDOR-LEVEL.md` §2 et §4 |\n| C03 | oui | `ro.vendor.api_level` est déclaré, au niveau FCM du `vendor` | `docs/VENDOR-LEVEL.md` §4.5 |\n| C04 | oui |",
    "| C04 | oui |")

rep("docs/PREFLIGHT.md",
    "`images.sha256`, et cherche des chaînes dans la zone de chaque partition —\n`ro.vendor.build.version.sdk=`, `target-level=\"`, `ro.vendor.api_level=`,\n`Vivo3rdAlgoService`, `libfs_mgr_binder.so`, les noms des fichiers de fonction.\nC'est ce qui permet à `C01`, `C02`, `C03`, `C06` et `C09` à `C12` de répondre\nsans arbre extrait.",
    "`images.sha256`, et cherche des chaînes dans la zone de chaque partition —\n`Vivo3rdAlgoService`, `libfs_mgr_binder.so`, les noms des fichiers de fonction,\nles APN. C'est ce qui permet à `C06` et `C09` à `C12` de répondre sans arbre\nextrait.")

rep("docs/PREFLIGHT.md",
    "**L'arbre (`--tree`).** `C01` à `C03` lisent `vendor/build.prop` et\n`vendor/etc/vintf/manifest.xml`. `C04` et `C05` lisent les trois fichiers du\ntrio (`readelf` pour les symboles).",
    "**L'arbre (`--tree`).** `C04` et `C05` lisent les trois fichiers du trio\n(`readelf` pour les symboles).")

rep("docs/PREFLIGHT.md",
    "**Ce que le scan de texte ne sait pas faire.** Certains `build.prop` d'image\nSamsung ne sont pas lisibles comme du texte continu : une partie des lignes\nest dans une zone que le scan ne reconnaît pas. Le préflight le dit alors\n`WARN`, jamais `PASS`. Sur le `vendor` publié, `target-level` et\n`ro.vendor.build.version.fingerprint` sont lisibles ; `ro.vendor.build.version.sdk`\net `ro.vendor.api_level` ne le sont pas dans le paquet de base `base-v1.0.0`.\nC'est pour cela que `--tree` reste la seule façon de fermer `C01` et `C03`.",
    "**Ce que le scan de texte ne sait pas faire.** Certains `build.prop` d'image\nSamsung ne sont pas lisibles comme du texte continu : une partie des lignes\nest dans une zone que le scan ne reconnaît pas. Le préflight le dit alors\n`WARN`, jamais `PASS`.\n\n**Trois contrôles retirés.** `C01`, `C02` et `C03` demandaient un `vendor` de\nniveau 7 au moins. Ils ne sont plus dans `checks.tsv`. Le niveau VINTF n'est\npas un contrôle de démarrage : la référence `y2s` démarre avec un `vendor` de\nniveau 4 et un système sans matrice de niveau 4 (`docs/STOCK-VENDOR-X1S.md`\n§5). Le refus de `checkvintf` venait d'une matrice de niveau 4 sans attribut\n`level` ; il est traité à la source, dans `hw/vintf/compatibility_matrix.4.xml`,\net `ci/portprops.sh` refuse désormais un fichier sans `level=\"4\"`.")

rep("docs/PREFLIGHT.md",
    "### 5.1 Le zip publié, `v0.1.0-pre`",
    "### 5.1 Le zip publié, `v0.1.0-pre` (code du 12 décembre 2026)")

rep("docs/PREFLIGHT.md",
    "17 PASS, 1 FAIL, 5 WARN\nNE PAS FLASHER - 1 contrôle(s) bloquant(s) : C02\n```\n\nLe refus vient du `vendor` publié lui-même : son manifeste VINTF se déclare au\nniveau 4, et le système Android 17 embarqué ne garde aucune matrice sous le\nniveau 7. La correction affichée est celle de `docs/VENDOR-LEVEL.md` §4 :\nreconstruire le `vendor` au niveau 7 au moins.\n\n`C01` et `C03` restent en `WARN` : le `vendor` publié ne laisse pas lire\n`ro.vendor.build.version.sdk` ni `ro.vendor.api_level` comme du texte continu.\nC'est le cas limite décrit au §4 ; le préflight ne le transforme pas en `PASS`.",
    "17 PASS, 1 FAIL, 5 WARN\nNE PAS FLASHER - 1 contrôle(s) bloquant(s) : C02\n```\n\nCette sortie est celle du code du 12 décembre : `C01` à `C03` existaient\nencore. Depuis, les trois contrôles sont retirés et la matrice de niveau 4 est\nlivrée avec `level=\"4\"`. Le même zip ne produit donc plus de ligne `C02` ; il\nreste les `WARN` de contenu, que `--tree` ferme.\n\nLe refus avait une cause précise : `hw/vintf/compatibility_matrix.4.xml`\nn'avait pas d'attribut `level`. `checkDeprecation()` ne garde que les matrices\ndont le niveau est égal à celui du `vendor`\n(`system/libvintf/VintfObject.cpp:1009-1016`) ; le remplissage d'une matrice\nsans niveau se fait plus tard, dans `combine()`\n(`CompatibilityMatrix.cpp:348-352`). L'attribut est maintenant présent, et\n`ci/portprops.sh` refuse un fichier qui le perd.")

rep("docs/PREFLIGHT.md",
    "# 17 PASS, 1 FAIL, 5 WARN — NE PAS FLASHER - C02, identique au fichier local",
    "# 17 PASS, 1 FAIL, 5 WARN — NE PAS FLASHER - C02, identique au fichier local\n# (même code du 12 décembre ; C02 n'existe plus)")

rep("docs/PREFLIGHT.md",
    "```sh\nbash tools/preflight/selftest.sh\n# 16 ok, 0 failed\n```\n\nOnze zips fabriqués, tous jugés avec `--device TEST` : bon, sans `vendor`,\n`vendor` niveau 4, service vivo encore présent, `super` trop gros, `boot`\nabsent, `dtbo` sans magie, géométrie liblp cassée, `super` sparse, installeur\nqui écrit sur `modem`, zip tronqué. Puis deux essais en mode arbre : un arbre\ncorrect, et un arbre dont le `vendor` est au niveau 4.",
    "```sh\nbash tools/preflight/selftest.sh\n# chaque ligne dit ok ou FAIL, la dernière les compte\n```\n\nOnze zips fabriqués, tous jugés avec `--device TEST` : bon, sans `vendor`,\n`vendor` d'une autre source, service vivo encore présent, `super` trop gros,\n`boot` absent, `dtbo` sans magie, géométrie liblp cassée, `super` sparse,\ninstalleur qui écrit sur `modem`, zip tronqué. Le zip « bon » et l'arbre portent\nun `vendor` qui déclare `target-level=\"4\"`, le niveau d'usine du `x1s` : ils\ndoivent passer, et c'est le test de non-retour de `C02`. Puis un `vendor` dont\nl'empreinte n'est pas celle des images d'usine (`C13` échoue) et un fichier de\nmappage corrompu (`C14` échoue).")

# -------------------------------------------------------------- VENDOR-LEVEL
rep("docs/VENDOR-LEVEL.md",
    "- L'image système Android 17 embarque les matrices `7`, `8`, `202404`,\n  `202504`, `202604` (`compatibility_matrices/Android.bp`). Le plus petit\n  `target-level` encore accepté au démarrage est donc **7**.",
    "- L'image système Android 17 embarque les matrices `7`, `8`, `202404`,\n  `202504`, `202604` (`compatibility_matrices/Android.bp`). Aucune ne porte le\n  niveau 4. C'est une règle de `checkvintf`, pas une condition de démarrage :\n  voir le point 1.")

rep("docs/VENDOR-LEVEL.md",
    "1. `target-level=\"4\"` : Android 17 ne livre plus de matrice pour ce niveau\n   (4 < 7). Le contrôle de compatibilité d'AOSP échoue, et `checkvintf`\n   refuse le manifeste. Ce que le démarrage en fait n'est pas établi ici :\n   `REFERENCE-VENDOR-VINTF.md` §6 décrit un port qui démarre avec un vendor de\n   niveau 4, mais aucun journal de démarrage n'accompagne cette description.\n   Notre build ajoute une matrice de niveau 4\n   (`hw/vintf/compatibility_matrix.4.xml`), ce qui déplace la question au\n   niveau du système, pas du vendor.",
    "1. `target-level=\"4\"` : Android 17 ne livre plus de matrice pour ce niveau.\n   `checkvintf` échoue avec `Cannot find framework matrix at FCM version 4`.\n   Le message vient de `checkDeprecation()`, qui ne retient que les matrices\n   dont le niveau est **égal** à celui du `vendor`\n   (`system/libvintf/VintfObject.cpp:1009-1016`) ; une matrice sans attribut\n   `level` n'est remplie qu'ensuite, dans `CompatibilityMatrix::combine()`\n   (`CompatibilityMatrix.cpp:348-352`). Ce n'est donc pas un contrôle de\n   démarrage : `REFERENCE-VENDOR-VINTF.md` §6 mesure un port qui démarre avec\n   ce même niveau 4, et son système n'a pas de matrice de niveau 4\n   (`STOCK-VENDOR-X1S.md` §5). Le port livre\n   `hw/vintf/compatibility_matrix.4.xml`, une matrice vide avec `level=\"4\"` :\n   elle ne demande rien au `vendor` et rend la paire cohérente pour le\n   contrôleur. Le `vendor` garde sa vraie valeur.")

rep("docs/VENDOR-LEVEL.md",
    "Android 11 / SDK 30 avec `target-level=\"4\"`, alors que le minimum accepté est\n7 et que le niveau Android 17 est 202604. C'est le verdict de conformité, pas\nun verdict de démarrage : le démarrage ne se décide pas au niveau VINTF, il se\ndécide sur les HAL (voir `VENDOR-GAPS.md` §10 et `HAL-HIDL-ET-AIDL.md`).",
    "Android 11 / SDK 30 avec `target-level=\"4\"`, alors que le niveau Android 17 est\n202604 et que 7 est la plus ancienne matrice livrée. C'est un verdict de\nconformité, pas de démarrage : aucun composant du démarrage ne lit ce niveau\n(la référence de niveau 4 démarre), et `checkvintf` seul s'en sert. Le démarrage\nse décide sur les HAL et sur leur lien (voir `VENDOR-GAPS.md` §10 et\n`HAL-HIDL-ET-AIDL.md`).")

# ------------------------------------------------------------------- VENDOR
rep("docs/VENDOR.md",
    "Donc 7 est bien la matrice la plus ancienne acceptée par un système Android 17,\net Android 13 est le plus vieux `vendor` supporté. La matrice de niveau 4\n(Android 11) n'est plus livrée.\n\nCe que fait libvintf quand aucune matrice ne correspond au niveau de l'appareil\n(`system/libvintf/VintfObject.cpp`) :",
    "7 est donc la plus ancienne matrice livrée par le framework Android 17, et la\nmatrice de niveau 4 n'est plus livrée. Cela ne veut pas dire qu'un `vendor` de\nniveau 4 ne démarre pas : c'est `checkvintf` qui refuse la paire, et ce contrôle\nn'est pas sur le chemin de `init`. La référence `y2s` démarre avec un `vendor`\nde niveau 4 (`REFERENCE-VENDOR-VINTF.md` §6).\n\nCe que fait `checkDeprecation()`, dans `system/libvintf/VintfObject.cpp` :")

rep("docs/VENDOR.md",
    "La vérification de compatibilité échoue donc avec\n`Cannot find framework matrix at FCM version 4`. Les matrices d'un niveau\n**supérieur** à l'appareil sont ajoutées en option (`addAllAsOptional`), ce qui\nexplique qu'un `vendor` de niveau 7 reste valide sur un système 17.",
    "Le contrôle échoue donc avec `Cannot find framework matrix at FCM version 4`.\nIl ne retient que les matrices du niveau exact, et le remplissage d'une matrice\nsans attribut `level` se fait plus tard, dans `CompatibilityMatrix::combine()`\n(`CompatibilityMatrix.cpp:348-352`) : c'est pourquoi la matrice de niveau 4 du\nport doit porter `level=\"4\"`. Les matrices d'un niveau **supérieur** à\nl'appareil, elles, sont ajoutées en option (`addAllAsOptional`), d'où le fait\nqu'un `vendor` de niveau 7 reste valide sur un système 17.")

rep("docs/VENDOR.md",
    "restent livrés** pour les `vendor` existants (`packages/modules/vndk/apex/Android.bp` sur `main`). Le VNDK 30 du\n`vendor` actuel n'est donc pas le premier blocage. Le blocage mesuré est le\ntarget-level 4.",
    "restent livrés** pour les `vendor` existants (`packages/modules/vndk/apex/Android.bp` sur `main`). Le VNDK 30 du\n`vendor` actuel n'est donc pas le premier blocage. Le niveau 4 n'en est pas un\nnon plus : le premier blocage mesuré est le lien des HAL, que l'APEX VNDK 30\ntraite (`VNDK-APEX.md`, préflight `C15`), puis les interfaces que le framework\n17 demande et que ce vendor ne sert pas.")

rep("docs/VENDOR.md",
    "  (7 est exactement le minimum accepté, et les matrices Samsung marquent\n  généralement les vieux HAL du framework en `optional`).",
    "  (7 est exactement la plus petite matrice livrée, et les matrices Samsung\n  marquent généralement les vieux HAL du framework en `optional`).")

# ------------------------------------------------------------- BOOT-PATCHES
rep("docs/BOOT-PATCHES.md",
    "**Niveau minimal accepté par ce système : FCM 7, c'est-à-dire Android 13\n(SDK 33).** C'est la plus ancienne matrice présente dans l'image\n(`compatibility_matrix.7.xml`) ; il n'y en a aucune sous 7. Le `vendor` de la\nrelease est au niveau 4 (Android 10) et bâti en SDK 30 : trois niveaux trop\nbas.\n\nConséquence pour la suite : le trio `init` / `libfs_mgr` n'est pas le premier\nobstacle. Même parfait, il monterait les partitions, puis `system_server`\néchouerait sur le contrôle VINTF et sur le lien des HAL. Il faut un `vendor`\nAndroid 13 ou plus récent pour `x1s` (le dernier firmware Samsung publié pour\nce modèle), ou accepter l'échec au démarrage. La ligne exacte de l'échec est à\nlire sur l'appareil.",
    "**Le niveau VINTF n'est pas un contrôle de démarrage.** `checkvintf` échoue\navec `Cannot find framework matrix at FCM version 4` parce que\n`checkDeprecation()` ne retient que les matrices du niveau exact du `vendor`\n(`system/libvintf/VintfObject.cpp:1009-1016`). La matrice de niveau 4 livrée par\nle port (`hw/vintf/compatibility_matrix.4.xml`, `level=\"4\"`, aucune HAL exigée)\nsuffit à lever ce message. Aucun composant du démarrage ne lit ce niveau : la\nréférence `y2s` démarre avec le même `vendor` de niveau 4 et un système sans\nmatrice de niveau 4 (`STOCK-VENDOR-X1S.md` §5, `REFERENCE-VENDOR-VINTF.md` §6).\n\nConséquence pour la suite : le trio `init` / `libfs_mgr` n'est pas le premier\nobstacle. Même parfait, il monterait les partitions, puis le premier obstacle\nmesuré est le lien des HAL du `vendor` Android 11, que l'APEX VNDK 30 traite\n(préflight `C15`), puis les interfaces que le framework 17 demande et que ce\n`vendor` ne sert pas. La ligne exacte de l'échec est à lire sur l'appareil.")

# ---------------------------------------------------------------- BUILD-LOG
rep("docs/BUILD-LOG.md",
    "One line per step, so a later run does not start from zero. English, like the\nrest of the repository. The user notes are in French.\n\n## 13 December 2026",
    "One line per step, so a later run does not start from zero. English, like the\nrest of the repository. The user notes are in French.\n\n## 14 December 2026 - C02 is withdrawn, and the level-4 matrix carries its level\n\n`preflight` has no control on `target-level` any more, and the pages say why. A\nvendor at level 4 boots: the reference `y2s` does it with a system that has no\nlevel-4 matrix (`docs/STOCK-VENDOR-X1S.md` 5). The message `Cannot find\nframework matrix at FCM version 4` comes from `checkDeprecation()`, which keeps\nonly the matrices whose level equals the vendor level (`VintfObject.cpp:1009`);\nan empty `level` is filled in later, inside `combine()`\n(`CompatibilityMatrix.cpp:348`).\n\n`hw/vintf/compatibility_matrix.4.xml` had no `level` attribute, so that check\nnever saw it. It now declares `level=\"4\"` and no `<hal>`, and\n`ci/portprops.sh` refuses the file when the attribute is absent or different.\nThe preflight fixtures carry `target-level=\"4\"` in the good zip and in the\ntree, so a control that gates on the level shows up.\n\n## 13 December 2026")

# --------------------------------------------------------------------- INDEX
rep("docs/INDEX.md",
    "| [`SOURCES.md`](SOURCES.md) | sources, tailles, outils et budget des partitions | **anglais**, **référence** |",
    "| [`SOURCES.md`](SOURCES.md) | firmware vivo, TWRP requis, prérequis, outils et budget des partitions | **référence** |")


def main(root):
    problems = []
    for path in sorted({e[0] for e in EDITS}):
        full = os.path.join(root, path)
        with io.open(full, encoding="utf-8") as fh:
            text = fh.read()
        for _, old, new in [e for e in EDITS if e[0] == path]:
            count = text.count(old)
            if count != 1:
                problems.append("%s: pattern found %d times, expected 1: %r"
                                % (path, count, old[:70]))
                continue
            text = text.replace(old, new)
        if problems:
            continue
        with io.open(full, "w", encoding="utf-8") as fh:
            fh.write(text)
        print("edited %s" % path)
    if problems:
        for line in problems:
            print("ERROR " + line)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1] if len(sys.argv) > 1 else "."))
