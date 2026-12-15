# hw/root — les quatre roots, un seul à la fois

Le zip de la ROM n'embarque aucun root. Ce dossier produit, pour chaque
méthode, le fichier à flasher et vérifie l'appli qui la pilote.

| Fichier | Rôle |
|---|---|
| `root.conf` | les empreintes épinglées : quatre APK, `kptools-linux`, `kpimg-android` |
| `root-image.sh` | `--root magisk` ou `--root apatch` : une image `boot` rootée, plus la copie d'origine |
| `managers.sh` | vérifie ou télécharge les quatre applis de gestion |
| `ksu-check.sh` | relit le `.config` du noyau : le pilote demandé y est-il vraiment ? |

Appelés par :

- `ci/root.sh` (étape 21 du build) : construit les images et vérifie les applis ;
- `kernel/build-kernel.sh` (`ROOT_DRIVER=ksunext|resukisu`) : active le pilote,
  puis appelle `ksu-check.sh` sur le `.config` résolu.

La documentation pour le propriétaire est `docs/ROOT.md` : quel fichier
flasher, dans quel ordre, et comment revenir en arrière.

## Ce que ces scripts refusent

- une image `boot` dont l'en-tête `ANDROID!`, la taille de page, le noyau ou le
  ramdisk ne sont pas ceux de l'arbre (`hw/magisk` fait ce contrôle) ;
- une image dont l'empreinte SHA256 n'est pas celle du boot du ROM, `kernel/boot-pinned.txt` (ou `hw/magisk/boot.sha256` hors dépôt) ;
- `--root kernelsu` ou `--root resukisu` : ces deux roots vivent dans le noyau,
  pas dans l'image `boot`. Le script le dit et renvoie vers
  `kernel/build-kernel.sh` (sortie 3) ;
- une clé APatch absente, trop courte ou avec un caractère hors `[A-Za-z0-9]` ;
- un `.config` qui n'a pas `CONFIG_KSU=y`, ou dont le mode ne correspond pas au
  pilote demandé (mode `SYSCALL_TABLE_HOOK` pour KernelSU-Next, `MANUAL_HOOK`
  et les cinq `ksu_handle_` pour ReSukiSU).

## Essayer sans téléphone

```sh
bash hw/root/root-image.sh --check          # les quatre empreintes et les outils
bash hw/root/managers.sh                    # les APK déjà présents dans out/root
bash hw/root/ksu-check.sh --flavor ksunext --config chemin/vers/.config
```

`--check` ne télécharge rien : il lit `root.conf` et vérifie que les fichiers
cités existent et que leurs empreintes correspondent.

## Ce qui n'est pas prouvé ici

Qu'un root donné prenne la main sur un Galaxy S20. Cela dépend du noyau
compilé, de Knox et de RKP. Ce dossier prouve les octets, les empreintes et la
présence du pilote dans la configuration ; il ne prouve pas l'exécution sur
l'appareil, et aucun document de ce dépôt ne le prétend.
