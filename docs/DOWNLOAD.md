# Télécharger OriginOS 7 pour S20

## 0. Le lien unique

Le dépôt est <https://github.com/camzzz67/originos7-s20>. Aucune release ne
porte le zip de ROM, et GitHub Pages n'est pas activé : il n'y a pas encore de
lien unique à envoyer au propriétaire. Les releases du dépôt portent la base
(`base-v1.0.0`), la table `super` (`restore-v1.0.0`), le noyau (`kernel-boot`)
et les rapports de CI (`ci-report`), pas la ROM. L'ancienne adresse
`florojidfj.github.io` et l'ancien dépôt `florojidfj` répondent 404 (vérifié le
2026-12-14). Le zip publié est sur gofile, voir le paragraphe 0b.

Dans *Settings* > *Pages* > *Source*, choisir **GitHub Actions** active le site
`site/` du dépôt, une seule fois.

## 0b. Les chiffres du dernier zip compilé

Ces quatre lignes sont réécrites par `tools/release/update-docs.sh` à chaque
compilation : elles disent le zip que le build vient de produire, pas une
promesse.

- Link : <https://gofile.io/d/L7BmcX4S>
- Taille totale : 7 459 471 036 octets (6.95 GiB)
- SHA256 : `68f08e2df380d9497f41a894a533e65007edb96a5277f3c16a9e56ae2021eee5`
- MD5 : `a5e5a0dfaa785c3603971845c696a817`

Ce que ce zip contient, ce qui a été contrôlé et ce qui ne l'a pas été :
[RELEASE-V5.md](RELEASE-V5.md). Le zip de la release v4 ne s'installe pas :
[DEFECT-V4-INSTALLER.md](DEFECT-V4-INSTALLER.md).

## 0c. L'archive Odin de `boot`

`kernel/odin-tar.sh` écrit un tar d'un seul membre, `boot.img`, pour la case
**AP** d'Odin. Il refuse une image plus grande que la partition `boot` et
contrôle l'en-tête Android avant d'écrire l'archive.

- Fichier : `boot-x1s-fit.tar`
- Taille : 45 004 800 octets
- SHA256 du tar : `36cc44c7cec0e161738eb99d241e151848e6b31e24b4b07b0b47fc281c87a191`
- Membre : `boot.img`, 44 994 560 octets, `3521f615…`

Le pack complet `out/odin-pack.tar` (les trois images dans un seul tar) n'a pas
été reconstruit : il demande 9 436 041 216 octets et il en restait 3 520 360 448,
soit 5 915 680 768 octets de moins. C'est un tar simple de `super.img`,
`boot.img` et `dtbo.img` : les trois fichiers sont dans le zip ci-dessus.

## 1. Ce qu'il y a à télécharger

| Fichier | Rôle | Où |
|---|---|---|
| `OriginOS7-S20.zip` | la ROM, **un seul fichier** | le lien direct de la page de la release |
| `sha256.txt` | l'empreinte du zip et de chaque fichier de la release | la release |
| `boot-x1s-fit.tar` | l'image `boot` épinglée, pour la case AP d'Odin | voir 0c |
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
