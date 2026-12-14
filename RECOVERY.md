# Restaurer le S20 sans PC — FR / EN / ES

Ce guide se lit sur le téléphone. Il n'utilise que TWRP et les fichiers déjà
présents sur `/sdcard`. Il ne promet pas que le téléphone redémarrera.

---

# FRANÇAIS

## Ce qu'il faut avoir sur le téléphone

- TWRP démarré (Volume haut + Power, puis « Recovery »).
- Le zip de la ROM, sur `/sdcard` ou une carte microSD.
- Les sauvegardes écrites par l'installateur avant sa première écriture :
  `/sdcard/OriginOS7-backup/boot.img` et `/sdcard/OriginOS7-backup/dtbo.img`.

## 1. Regarder avant d'écrire

Ouvre TWRP > Advanced > Terminal, puis tape, dans cet ordre :

```
ls -l /sdcard/OriginOS7-backup/
```

Sortie attendue : deux lignes, `boot.img` et `dtbo.img`, avec des tailles
non nulles.

```
blockdev --getsize64 /dev/block/by-name/super
```

Sortie attendue : `9437184000`.

Si `boot.img` manque, l'installateur n'a jamais tourné : il n'y a rien à
restaurer, et cette sauvegarde ne peut pas être fabriquée après coup.

## 2. Annuler une installation à moitié faite

```
dd if=/sdcard/OriginOS7-backup/boot.img of=/dev/block/by-name/boot bs=1048576
dd if=/sdcard/OriginOS7-backup/dtbo.img of=/dev/block/by-name/dtbo bs=1048576
```

Sortie attendue pour chacune : `copied … bytes` ou `… bytes transferred`.

Vérifie ensuite que le disque porte bien les octets de la sauvegarde :

```
dd if=/dev/block/by-name/boot bs=1048576 2>/dev/null | sha256sum
sha256sum /sdcard/OriginOS7-backup/boot.img
```

Les deux empreintes doivent être **identiques**. Même chose pour `dtbo` en
remplaçant `boot` par `dtbo` dans les deux lignes.

## 3. Rendre la table `super` valide

Le zip : `OriginOS7-restore-super-x1s.zip`, 69 622 octets,
https://gofile.io/d/kGb6kGYi — sha256
`7ea78178791d2817442d6e79d2ec9746275451086cb420b4e860a12f1ea4d03d`, md5 rendu
par GoFile `96c15872f24461fba496eb9ef6a4b465`.

TWRP > Install > choisis ce zip > Swipe to confirm. Il sauvegarde `boot` et
`dtbo` dans `/sdcard/OriginOS7-backup/`, écrit 67 108 864 octets sur `super`,
puis relit ces octets et les compare au sha256.
Sortie attendue : `done: the super table has its five stock partitions, with no
data in them.`

Ce qu'il écrit : la table de l'appareil, cinq partitions aux tailles stock,
chacune en un extent `zero` (aucune donnée, et aucun octet de la ROM précédente
n'est lisible à travers cette table) :

| partition | octets |
|---|---|
| `system` | 7 258 865 664 |
| `system_ext` | 357 175 296 |
| `product` | 391 098 368 |
| `vendor` | 1 072 431 104 |
| `odm` | 540 672 |
| total | 9 080 111 104 (appareil : 9 437 184 000) |

Ces cinq tailles sont celles de la table rom-v1 de l'appareil
(`hw/partitions/device-layout.tsv`), relues dans le zip par
`tools/super/lp-read.py`. Elles ne sont **pas** prouvées comme la table d'usine
Samsung : aucune image d'usine n'est dans ce dépôt.

Ce qu'il ne fait pas : il ne restaure aucun fichier (`system`, `product`,
`vendor` et `odm` sont vides), il n'écrit ni `boot`, ni `dtbo`, ni `vbmeta`, ni
`recovery`, ni bootloader, ni modem, ni EFS, et il ne remet pas dans un état
garanti un téléphone dont une partition a déjà été écrasée : les octets au-delà
des 64 premiers Mio de `super` restent où ils sont, et un `boot`, un `dtbo` ou
un `vendor` déjà écrit n'est pas réparé. Un appareil avec cette table n'a pas de
système : il ne démarre pas Android avant l'installation d'un zip ROM.

Le zip se reconstruit avec `bash tools/restore/build-restore-zip.sh` : Python 3
et `zip` suffisent, `lpmake` n'est plus nécessaire.

## 4. Réinstaller la ROM stock

**Ce n'est pas possible depuis TWRP.** L'OTA vivo est un `payload.bin` de
13 180 678 179 octets, et TWRP ne lit pas ce format. Il faut l'outil vivo, ou
Odin avec le firmware officiel : les deux demandent un PC. Ce guide ne promet
donc pas un retour à la ROM stock sans PC.

## 5. Codes d'erreur de l'installateur

| Code | Ce que ça veut dire, en une phrase |
|---|---|
| 3 | Le téléphone n'est pas un S20 / G981B, ou le zip est illisible ou incomplet. Rien n'a été écrit. |
| 35 | Une partition logique du `super` actuel est plus petite que son image. Rien n'a été écrit. |
| 39 | La sauvegarde de `boot` ou `dtbo` a échoué. Rien n'a été écrit. |
| 41 | Le fichier `images.sha256` n'a pas d'empreinte pour une image. Rien n'a été écrit. |
| 42 | Ce téléphone n'a pas de partition `super`, ou ce n'est pas un disque. Rien n'a été écrit. |
| 43 | La taille de la partition `super` ne peut pas être lue. Rien n'a été écrit. |
| 45 | L'écriture de `super.img` a échoué. `boot` et `dtbo` sont sauvegardés. Relance le zip. |

## 6. Ce que ce guide ne fournit pas

Il n'existe pas d'option `--restore latest` dans ce dépôt. L'outil
`hw/flash/restore.sh` existe, mais il exige `--check` ou `--apply` **et**
`--backup <dossier>`, avec un fichier `sha256.txt` dans ce dossier. Les
sauvegardes de ce zip portent des noms fixes (`boot.img`, `dtbo.img`) et
n'écrivent pas ce manifeste : `hw/flash/restore.sh` ne peut donc pas les
restaurer tel quel. Les commandes `dd` du point 2 sont la voie disponible.

---

# ENGLISH

This guide is read on the phone. It uses TWRP and the files already on
`/sdcard` only. It does not promise that the phone will boot again.

## What you need on the phone

- TWRP running (Volume up + Power, then "Recovery").
- The ROM zip, on `/sdcard` or a microSD card.
- The backups the installer wrote before its first write:
  `/sdcard/OriginOS7-backup/boot.img` and `/sdcard/OriginOS7-backup/dtbo.img`.

## 1. Look before you write

TWRP > Advanced > Terminal, then type, in this order:

```
ls -l /sdcard/OriginOS7-backup/
```

Expected: two lines, `boot.img` and `dtbo.img`, with non-zero sizes.

```
blockdev --getsize64 /dev/block/by-name/super
```

Expected: `9437184000`.

If `boot.img` is missing, the installer never ran: there is nothing to restore,
and that backup cannot be made after the fact.

## 2. Cancel a half-done install

```
dd if=/sdcard/OriginOS7-backup/boot.img of=/dev/block/by-name/boot bs=1048576
dd if=/sdcard/OriginOS7-backup/dtbo.img of=/dev/block/by-name/dtbo bs=1048576
```

Expected for each: `copied … bytes` or `… bytes transferred`.

Then check that the device holds the bytes of the backup:

```
dd if=/dev/block/by-name/boot bs=1048576 2>/dev/null | sha256sum
sha256sum /sdcard/OriginOS7-backup/boot.img
```

The two hashes must be **identical**. Do the same for `dtbo`, replacing `boot`
with `dtbo` in both lines.

## 3. Make the `super` table valid again

The zip: `OriginOS7-restore-super-x1s.zip`, 69 622 bytes,
https://gofile.io/d/kGb6kGYi — sha256
`7ea78178791d2817442d6e79d2ec9746275451086cb420b4e860a12f1ea4d03d`, md5
returned by GoFile `96c15872f24461fba496eb9ef6a4b465`.

TWRP > Install > pick that zip > Swipe to confirm. It backs up `boot` and `dtbo`
into `/sdcard/OriginOS7-backup/`, writes 67 108 864 bytes to `super`, then reads
those bytes back and compares them with the sha256.
Expected: `done: the super table has its five stock partitions, with no data in
them.`

What it writes: the table of the phone, five partitions at their stock sizes,
each one a single `zero` extent (no data, and no byte of the previous ROM can be
read through this table):

| partition | bytes |
|---|---|
| `system` | 7 258 865 664 |
| `system_ext` | 357 175 296 |
| `product` | 391 098 368 |
| `vendor` | 1 072 431 104 |
| `odm` | 540 672 |
| total | 9 080 111 104 (device: 9 437 184 000) |

Those five sizes are the ones of the phone's rom-v1 table
(`hw/partitions/device-layout.tsv`), read back from the zip by
`tools/super/lp-read.py`. They are **not** proven to be Samsung's factory table:
no factory image is in this repository.

What it does not do: it restores no file (`system`, `product`, `vendor` and `odm`
are empty), it writes no `boot`, no `dtbo`, no `vbmeta`, no `recovery`, no
bootloader, no modem, no EFS, and it does not put a phone in a guaranteed state
if a partition was already overwritten: the bytes past the first 64 MiB of
`super` stay where they are, and a `boot`, a `dtbo` or a `vendor` already written
is not repaired. A phone with this table has no system: it does not boot Android
before a ROM zip is installed.

The zip is rebuilt with `bash tools/restore/build-restore-zip.sh`: Python 3 and
`zip` are enough, `lpmake` is no longer needed.

## 4. Reinstall the stock ROM

**This is not possible from TWRP.** The vivo OTA is a `payload.bin` of
13 180 678 179 bytes, and TWRP does not read that format. You need vivo's tool,
or Odin with the official firmware: both need a PC. This guide therefore does
not promise a return to the stock ROM without a PC.

## 5. Installer error codes

| Code | What it means, in one sentence |
|---|---|
| 3 | The phone is not an S20 / G981B, or the zip is unreadable or incomplete. Nothing was written. |
| 35 | A logical partition of the current `super` is smaller than its image. Nothing was written. |
| 39 | The backup of `boot` or `dtbo` failed. Nothing was written. |
| 41 | `images.sha256` has no hash for one image. Nothing was written. |
| 42 | This phone has no `super` partition, or it is not a block device. Nothing was written. |
| 43 | The size of the `super` partition cannot be read. Nothing was written. |
| 45 | The write of `super.img` failed. `boot` and `dtbo` are backed up. Run the zip again. |

## 6. What this guide does not provide

There is no `--restore latest` option in this repository. The tool
`hw/flash/restore.sh` exists, but it requires `--check` or `--apply` **and**
`--backup <folder>`, with a `sha256.txt` file in that folder. The backups of
this zip have fixed names (`boot.img`, `dtbo.img`) and do not write that
manifest, so `hw/flash/restore.sh` cannot restore them as they are. The `dd`
commands of step 2 are the path that exists.

---

# ESPAÑOL

Esta guía se lee en el teléfono. Solo usa TWRP y los archivos que ya están en
`/sdcard`. No promete que el teléfono vuelva a arrancar.

## Lo que hace falta en el teléfono

- TWRP abierto (Volumen arriba + Power, luego «Recovery»).
- El zip de la ROM, en `/sdcard` o en una tarjeta microSD.
- Las copias que el instalador escribió antes de su primera escritura:
  `/sdcard/OriginOS7-backup/boot.img` y `/sdcard/OriginOS7-backup/dtbo.img`.

## 1. Mirar antes de escribir

TWRP > Advanced > Terminal, y escribe, en este orden:

```
ls -l /sdcard/OriginOS7-backup/
```

Salida esperada: dos líneas, `boot.img` y `dtbo.img`, con tamaños distintos de
cero.

```
blockdev --getsize64 /dev/block/by-name/super
```

Salida esperada: `9437184000`.

Si falta `boot.img`, el instalador nunca se ejecutó: no hay nada que restaurar,
y esa copia no se puede fabricar después.

## 2. Cancelar una instalación a medias

```
dd if=/sdcard/OriginOS7-backup/boot.img of=/dev/block/by-name/boot bs=1048576
dd if=/sdcard/OriginOS7-backup/dtbo.img of=/dev/block/by-name/dtbo bs=1048576
```

Salida esperada en cada una: `copied … bytes` o `… bytes transferred`.

Después comprueba que el disco lleva los bytes de la copia:

```
dd if=/dev/block/by-name/boot bs=1048576 2>/dev/null | sha256sum
sha256sum /sdcard/OriginOS7-backup/boot.img
```

Las dos huellas deben ser **idénticas**. Lo mismo para `dtbo`, cambiando `boot`
por `dtbo` en las dos líneas.

## 3. Hacer válida otra vez la tabla `super`

El zip: `OriginOS7-restore-super-x1s.zip`, 69 622 octetos,
https://gofile.io/d/kGb6kGYi — sha256
`7ea78178791d2817442d6e79d2ec9746275451086cb420b4e860a12f1ea4d03d`, md5 que
devuelve GoFile `96c15872f24461fba496eb9ef6a4b465`.

TWRP > Install > eliges ese zip > Swipe to confirm. Hace copia de `boot` y `dtbo`
en `/sdcard/OriginOS7-backup/`, escribe 67 108 864 octetos en `super`, y vuelve
a leer esos octetos y los compara con el sha256.
Salida esperada: `done: the super table has its five stock partitions, with no
data in them.`

Lo que escribe: la tabla del aparato, cinco particiones con los tamaños de
origen, cada una en un extent `zero` (ningún dato, y ningún octeto de la ROM
anterior se puede leer a través de esta tabla):

| partición | octetos |
|---|---|
| `system` | 7 258 865 664 |
| `system_ext` | 357 175 296 |
| `product` | 391 098 368 |
| `vendor` | 1 072 431 104 |
| `odm` | 540 672 |
| total | 9 080 111 104 (aparato: 9 437 184 000) |

Esos cinco tamaños son los de la tabla rom-v1 del aparato
(`hw/partitions/device-layout.tsv`), releída en el zip por
`tools/super/lp-read.py`. **No** están probados como la tabla de fábrica de
Samsung: no hay ninguna imagen de fábrica en este depósito.

Lo que no hace: no restaura ningún archivo (`system`, `product`, `vendor` y `odm`
están vacías), no escribe `boot`, ni `dtbo`, ni `vbmeta`, ni `recovery`, ni
bootloader, ni módem, ni EFS, y no deja en un estado garantizado un teléfono con
una partición ya sobrescrita: los octetos después de los primeros 64 MiB de
`super` se quedan donde están, y un `boot`, un `dtbo` o un `vendor` ya escrito no
se repara. Un aparato con esta tabla no tiene sistema: no arranca Android antes
de instalar un zip de ROM.

El zip se reconstruye con `bash tools/restore/build-restore-zip.sh`: bastan
Python 3 y `zip`, ya no hace falta `lpmake`.

## 4. Reinstalar la ROM de fábrica

**No es posible desde TWRP.** La OTA de vivo es un `payload.bin` de
13 180 678 179 bytes, y TWRP no lee ese formato. Hace falta la herramienta de
vivo, o Odin con el firmware oficial: las dos piden un PC. Esta guía por tanto
no promete volver a la ROM de fábrica sin PC.

## 5. Códigos de error del instalador

| Código | Qué significa, en una frase |
|---|---|
| 3 | El teléfono no es un S20 / G981B, o el zip no se puede leer o está incompleto. No se escribió nada. |
| 35 | Una partición lógica del `super` actual es más pequeña que su imagen. No se escribió nada. |
| 39 | Falló la copia de `boot` o de `dtbo`. No se escribió nada. |
| 41 | `images.sha256` no tiene huella para una imagen. No se escribió nada. |
| 42 | Este teléfono no tiene partición `super`, o no es un dispositivo de bloque. No se escribió nada. |
| 43 | No se puede leer el tamaño de la partición `super`. No se escribió nada. |
| 45 | Falló la escritura de `super.img`. `boot` y `dtbo` están copiados. Vuelve a lanzar el zip. |

## 6. Lo que esta guía no da

No existe la opción `--restore latest` en este repositorio. La herramienta
`hw/flash/restore.sh` existe, pero pide `--check` o `--apply` **y**
`--backup <carpeta>`, con un archivo `sha256.txt` dentro de esa carpeta. Las
copias de este zip tienen nombres fijos (`boot.img`, `dtbo.img`) y no escriben
ese manifiesto, así que `hw/flash/restore.sh` no puede restaurarlas tal cual.
Los comandos `dd` del punto 2 son la vía que existe.
