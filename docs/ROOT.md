# Root : quatre méthodes, une seule à la fois

Le zip de la ROM ne contient **aucun root**. Le root est un choix, fait après
le flash, avec un fichier séparé. En installer deux sur la même image `boot` ne
donne pas deux fois plus de droits : les deux se disputent la politique SELinux
et les modules, et le téléphone perd le root ou ne redémarre plus.

| Méthode | Où vit le root | Fichier à flasher | Ce que le build produit |
|---|---|---|---|
| Magisk 31.1 | image `boot` patchée | `boot-magisk-v31.1.img` | oui, à chaque build |
| APatch (KernelPatch 0.14.0) | image `boot` patchée | `boot-apatch.img` | oui, quand `APATCH_SUPERKEY` est posé |
| KernelSU-Next 3.4.2 | dans le noyau | `boot.img` du build noyau avec `ROOT_DRIVER=ksunext` | avec `kernel/build-kernel.sh` |
| ReSukiSU 4.2.0-rc3 | dans le noyau | `boot.img` du build noyau avec `ROOT_DRIVER=resukisu` | avec `kernel/build-kernel.sh`, après les hooks manuels |

Les quatre applis de gestion sont téléchargées et vérifiées par
[`hw/root/managers.sh`](../hw/root/managers.sh) : Magisk, KernelSU-Next,
ReSukiSU et APatch. Une image `boot` sans son appli ne sert à rien ; l'appli
sans son image non plus.

## 1. Magisk

```sh
bash hw/root/root-image.sh --root magisk --boot work/art/boot.img --out out/root
```

Le script appelle [`hw/magisk/magisk-image.sh`](../hw/magisk/magisk-image.sh),
qui utilise `boot_patch.sh` de l'APK officiel (31.1, empreinte épinglée). Il
refuse une image dont l'en-tête, la page, le noyau ou le ramdisk ne sont pas
ceux attendus, et il écrit la copie d'origine à côté (`out/boot-stock.img`).

Sur le téléphone : TWRP > `Install` > `Install Image` > `boot-magisk-v31.1.img`
> cible `Boot`, puis installer `Magisk-v31.1.apk`. Garder `boot-stock.img` :
c'est le retour arrière.

## 2. APatch

```sh
APATCH_SUPERKEY=TaCle123 bash hw/root/root-image.sh --root apatch \
    --boot work/art/boot.img --out out/root --download
```

APatch ne touche pas au noyau source : `kptools` démonte l'image `boot`,
injecte KernelPatch dans le noyau, et remonte l'image. Le script vérifie la
taille, la magie `ANDROID!`, et que le noyau a changé. La clé (`--skey`) fait
8 à 63 lettres ou chiffres ; elle est choisie par le propriétaire, passée par
`APATCH_SUPERKEY`, et n'est jamais écrite dans le dépôt.

Sur le téléphone : flasher `boot-apatch.img` sur `Boot`, puis installer
`APatch_*.apk` et saisir la même clé.

## 3. KernelSU-Next

Le pilote vit dans le noyau. Le build le compile :

```sh
ROOT_DRIVER=ksunext bash kernel/build-kernel.sh
```

Le noyau est en 4.19, non GKI. KernelSU-Next le prend en charge par son mode
`CONFIG_KSU_SYSCALL_TABLE_HOOK`, qui écrit lui-même `sys_call_table` et ne
demande aucune retouche des sources ; c'est ce que pose
[`kernel/config/ksu.config`](../kernel/config/ksu.config). Après `olddefconfig`,
[`hw/root/ksu-check.sh`](../hw/root/ksu-check.sh) relit `out/.config` : si le
symbole a disparu, le build s'arrête au lieu de livrer un noyau sans pilote.

Sur le téléphone : flasher le `boot.img` de ce build, puis installer
`KernelSU_Next_v3.4.2_33355-release.apk`.

## 4. ReSukiSU

ReSukiSU (dépôt `Baka-SU/BakaSU`, qui porte encore ce nom dans ses fichiers)
utilise le même format de pilote, mais sans mode « syscall table » : il exige
les cinq points d'accroche manuels.

```sh
ROOT_DRIVER=resukisu bash kernel/build-kernel.sh
```

Le build remplace `drivers/kernelsu` par l'arbre du pilote ReSukiSU, active
[`kernel/config/resukisu.config`](../kernel/config/resukisu.config), et
`hw/root/ksu-check.sh` refuse un noyau où l'un des cinq fichiers
(`fs/exec.c`, `fs/open.c`, `fs/read_write.c`, `fs/stat.c`, `kernel/reboot.c`)
n'appelle pas le pilote. Le Kbuild du pilote fait le même contrôle et arrête la
compilation : le build ne peut pas produire un noyau qui prétend avoir le root
sans l'avoir.

Sur le téléphone : flasher ce `boot.img`, puis installer
`ReSukiSU_v4.2.0-rc3_35171-arm64-v8a-release.apk`.

## 5. Ce qui est vérifié, et ce qui ne l'est pas

Vérifié sans téléphone :

- l'empreinte et la signature des quatre APK et des deux outils KernelPatch
  (`hw/root/root.conf`, lues par `hw/root/root-image.sh --check` et
  `hw/root/managers.sh`) ;
- la production de l'image Magisk, par l'outil qui a son propre autotest
  (`hw/magisk/selftest.sh`) ;
- le refus d'une image `boot` dont l'en-tête, la taille ou le noyau ne
  conviennent pas ;
- la présence de `CONFIG_KSU` dans le `.config` résolu du noyau, et, pour
  ReSukiSU, des cinq points d'accroche.

Non vérifié ici : qu'un root donné prenne la main sur ce téléphone. Cela dépend
du noyau compilé, de Knox et de RKP, et se lit dans le journal après le flash.
Le retour arrière ne dépend d'aucun de ces outils : l'image `boot` d'origine est
sauvegardée par l'installeur du zip dans `/sdcard/OriginOS7-backup/`, et
`out/boot-stock.img` est la copie de l'entrée.

## 6. Choisir

| Besoin | Méthode |
|---|---|
| modules Magisk, Zygisk, le plus documenté | Magisk |
| pas de recompilation du noyau, APatch | APatch |
| root dans le noyau, sans module | KernelSU-Next |
| root dans le noyau, avec les correctifs de ReSukiSU | ReSukiSU |

Les quatre se pilotent avec leur propre appli. Aucune ne s'installe en même
temps qu'une autre.
