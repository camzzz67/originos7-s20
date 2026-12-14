# Télécharger OriginOS 7 pour S20

## 0. Le lien unique

**<https://florojidfj.github.io/originos7-s20/>**

C'est le seul lien à envoyer au propriétaire. Il ouvre une page en français
avec la ROM, le zip de restauration `super`, le pack Odin, la notice
d'installation et l'état honnête du projet.

**La seule chose à faire soi-même pour ce lien :** dans *Settings* > *Pages* >
*Build and deployment* > *Source*, choisir **GitHub Actions**, une seule fois.
Sans cela, le workflow `Pages` s'arrête à `Configure Pages` et l'adresse répond
404.

## 0b. Les chiffres du dernier zip compilé

Ces trois lignes sont réécrites par `tools/release/update-docs.sh` à chaque
compilation : elles disent le zip que le build vient de produire, pas une
promesse.

- Link : <https://gofile.io/d/J36CGU9v>
- Taille totale : 9 458 174 874 octets (8.81 GiB)
- SHA256 : `4ad34409d057b3f302016be686719fcf51c91b9416fa305423f515409fadf654`

Ce que ce zip contient, ce qui a été contrôlé et ce qui ne l'a pas été :
[RELEASE-V2.md](RELEASE-V2.md).

## 1. Ce qu'il y a à télécharger

| Fichier | Rôle | Où |
|---|---|---|
| `OriginOS7-S20.zip` | la ROM, **un seul fichier** | le lien direct de la page de la release |
| `sha256.txt` | l'empreinte du zip et de chaque fichier de la release | la release |
| `OriginOS7-look-<version>.zip` | le pack look, module Magisk optionnel | la release |
| `boot-magisk-*.img` | l'image `boot` rootée par Magisk | la release |
| `boot-apatch.img` | l'image `boot` rootée par APatch, si le build a la clé | la release |
| `Magisk-*.apk`, `KernelSU_Next_*.apk`, `ReSukiSU_*.apk`, `APatch_*.apk` | les applis de gestion des quatre roots | la release |
| pack Odin (ArtisanROM Aether) | `vbmeta` déverrouillée, TWRP | voir `odin/README.md` |
| `OriginOS7-super-restore.zip` | remet une table `super` vide | la release |

**Aucun fichier n'est découpé.** Il n'y a ni `.part00`, ni commande `cat`, ni
étape d'assemblage. Un zip de plus de 2 Gio n'est pas un fichier de release
GitHub : il est servi par un lien direct, et `publish-release.sh` refuse de le
découper.

## 2. Vérifier le zip

Le zip fait plus de 2 Gio : une empreinte SHA256 est le seul contrôle complet.

Sur un PC Linux ou macOS, dans le dossier du fichier :

```sh
sha256sum OriginOS7-S20.zip
```

Windows PowerShell :

```powershell
Get-FileHash .\OriginOS7-S20.zip -Algorithm SHA256 | Format-List
```

Compare la valeur avec la ligne `OriginOS7-S20.zip` de `sha256.txt`, et avec la
ligne `- SHA256 :` ci-dessus. Les deux doivent être identiques.

Sur le téléphone, TWRP a `sha256sum` dans son terminal :

```sh
sha256sum /sdcard/OriginOS7-S20.zip
```

## 3. Les autres fichiers

`sha256.txt` suit le format de `sha256sum`. Pour vérifier un fichier :

```sh
sha256sum -c sha256.txt --ignore-missing
```

Le pack Odin ne vient pas de ce dépôt : il vient de la release ArtisanROM, et
son empreinte est lue dans `odin/sha256.txt`. Voir `odin/README.md` et
`docs/INSTALL.md`.

## 4. Le root

La ROM n'embarque aucun root. Quatre méthodes sont décrites dans
[ROOT.md](ROOT.md), avec le fichier exact à flasher et le retour arrière.
Aucune ne s'installe en même temps qu'une autre.
