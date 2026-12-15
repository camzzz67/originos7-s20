# Restore the S20 without a PC — EN / ES

This guide is read on the phone. It uses TWRP and files already on `/sdcard`
only. It cannot guarantee that the phone boots again.

The same steps appear in
[`docs/QUE-FAIRE-SI-CA-NE-DEMARRE-PAS.md`](docs/QUE-FAIRE-SI-CA-NE-DEMARRE-PAS.md)
chapters 6 to 8. The French version of the table restore is in
[`docs/INSTALL-FR.md`](docs/INSTALL-FR.md) section 4.3.

---

# ENGLISH

## What you need on the phone

- TWRP running (Volume up + Power, then "Recovery").
- The ROM zip on `/sdcard` or a microSD card.
- The backups written by the installer before its first write:
  `/sdcard/OriginOS7-backup/boot.img` and `/sdcard/OriginOS7-backup/dtbo.img`.

## 1. Look before you write

In TWRP, open `Advanced` > `Terminal` and type, in this order:

```
ls -l /sdcard/OriginOS7-backup/
```

Expected: two lines, `boot.img` and `dtbo.img`, with non-zero sizes.

```
blockdev --getsize64 /dev/block/by-name/super
```

Expected: `9437184000`.

If `boot.img` is missing, the installer never ran. There is nothing to restore,
and that backup cannot be made after the fact.

## 2. Cancel a half-done install

```
dd if=/sdcard/OriginOS7-backup/boot.img of=/dev/block/by-name/boot bs=1048576
dd if=/sdcard/OriginOS7-backup/dtbo.img of=/dev/block/by-name/dtbo bs=1048576
```

Expected for each command: `copied … bytes` or `… bytes transferred`.

Then check that the device holds the backup bytes:

```
dd if=/dev/block/by-name/boot bs=1048576 2>/dev/null | sha256sum
sha256sum /sdcard/OriginOS7-backup/boot.img
```

The two hashes must be **identical**. Do the same for `dtbo`, replacing `boot`
with `dtbo` in both lines.

## 3. Make the `super` table valid again

Zip: `OriginOS7-restore-super-x1s.zip`, 69 622 bytes,
https://gofile.io/d/kGb6kGYi. SHA256:
`7ea78178791d2817442d6e79d2ec9746275451086cb420b4e860a12f1ea4d03d`. MD5 returned by
GoFile: `96c15872f24461fba496eb9ef6a4b465`.

In TWRP: `Install` > select the zip > `Swipe to confirm`. It backs up `boot` and
`dtbo` to `/sdcard/OriginOS7-backup/`, writes 67 108 864 bytes to `super`, then
reads those bytes back and compares them with the SHA256. Expected:
`done: the super table has its five stock partitions, with no data in them.`

It writes the table of the phone: five partitions at stock sizes, each a single
`zero` extent. The partitions contain no data, and no byte of the previous ROM
is readable through this table:

| Partition | bytes |
|---|---|
| `system` | 7 258 865 664 |
| `system_ext` | 357 175 296 |
| `product` | 391 098 368 |
| `vendor` | 1 072 431 104 |
| `odm` | 540 672 |
| total | 9 080 111 104 (device: 9 437 184 000) |

These five sizes are those of the phone's rom-v1 table
(`hw/partitions/device-layout.tsv`), read back from the zip by
`tools/super/lp-read.py`. They are **not** proven to be Samsung's factory table:
no factory image is in this repository.

What it does not do: it restores no file (`system`, `product`, `vendor` and
`odm` are empty); it writes no `boot`, `dtbo`, `vbmeta`, `recovery`,
bootloader, modem or EFS. It does not put a phone in a guaranteed state if a
partition was already overwritten: bytes past the first 64 MiB of `super` stay
where they are, and an already written `boot`, `dtbo` or `vendor` is not
repaired. A phone with this table has no system and does not boot Android
before a ROM zip is installed.

Rebuild the zip with `bash tools/restore/build-restore-zip.sh`: Python 3 and
`zip` are enough; `lpmake` is not needed.

## 4. Reinstall the stock ROM

**This is not possible from TWRP.** The vivo OTA is a `payload.bin` of
13 180 678 179 bytes, and TWRP does not read that format. It needs vivo's tool
or Odin with the official firmware; both need a PC. This guide cannot restore
the stock ROM without a PC.

## 5. Installer error codes

| Code | Meaning |
|---|---|
| 3 | The phone is not an S20 / G981B, or the zip is unreadable or incomplete. Nothing was written. |
| 35 | A logical partition of the current `super` is smaller than its image. Nothing was written. |
| 39 | The backup of `boot` or `dtbo` failed. Nothing was written. |
| 41 | `images.sha256` has no hash for one image. Nothing was written. |
| 42 | This phone has no `super` partition, or it is not a block device. Nothing was written. |
| 43 | The size of the `super` partition cannot be read. Nothing was written. |
| 45 | The write of `super.img` failed. `boot` and `dtbo` are backed up. Run the zip again. |

## 6. What this guide does not provide

This repository has no `--restore latest` option. The tool
`hw/flash/restore.sh` exists, but it requires `--check` or `--apply` **and**
`--backup <folder>`, with a `sha256.txt` file in that folder. The backups of
this zip use fixed names (`boot.img`, `dtbo.img`) and do not write that
manifest, so `hw/flash/restore.sh` cannot restore them as they are. The `dd`
commands of step 2 are the available path.

---

# ESPAÑOL

Esta guía se lee en el teléfono. Solo usa TWRP y los archivos que ya están en
`/sdcard`. No garantiza que el teléfono vuelva a arrancar.

Los mismos pasos aparecen en
[`docs/QUE-FAIRE-SI-CA-NE-DEMARRE-PAS.md`](docs/QUE-FAIRE-SI-CA-NE-DEMARRE-PAS.md)
capítulos 6 a 8. La versión francesa de la restauración de la tabla está en
[`docs/INSTALL-FR.md`](docs/INSTALL-FR.md) sección 4.3.

## Lo que hace falta en el teléfono

- TWRP abierto (Volumen arriba + Power, luego «Recovery»).
- El zip de la ROM en `/sdcard` o en una tarjeta microSD.
- Las copias escritas por el instalador antes de su primera escritura:
  `/sdcard/OriginOS7-backup/boot.img` y `/sdcard/OriginOS7-backup/dtbo.img`.

## 1. Mirar antes de escribir

En TWRP, abre `Advanced` > `Terminal` y escribe, en este orden:

```
ls -l /sdcard/OriginOS7-backup/
```

Salida esperada: dos líneas, `boot.img` y `dtbo.img`, con tamaños distintos de
cero.

```
blockdev --getsize64 /dev/block/by-name/super
```

Salida esperada: `9437184000`.

Si falta `boot.img`, el instalador nunca se ejecutó. No hay nada que restaurar,
y esa copia no se puede fabricar después.

## 2. Cancelar una instalación a medias

```
dd if=/sdcard/OriginOS7-backup/boot.img of=/dev/block/by-name/boot bs=1048576
dd if=/sdcard/OriginOS7-backup/dtbo.img of=/dev/block/by-name/dtbo bs=1048576
```

Salida esperada en cada comando: `copied … bytes` o `… bytes transferred`.

Después comprueba que el dispositivo lleva los bytes de la copia:

```
dd if=/dev/block/by-name/boot bs=1048576 2>/dev/null | sha256sum
sha256sum /sdcard/OriginOS7-backup/boot.img
```

Las dos huellas deben ser **idénticas**. Haz lo mismo para `dtbo`, cambiando
`boot` por `dtbo` en las dos líneas.

## 3. Hacer válida otra vez la tabla `super`

Zip: `OriginOS7-restore-super-x1s.zip`, 69 622 octetos,
https://gofile.io/d/kGb6kGYi. SHA256:
`7ea78178791d2817442d6e79d2ec9746275451086cb420b4e860a12f1ea4d03d`. MD5 devuelto por
GoFile: `96c15872f24461fba496eb9ef6a4b465`.

En TWRP: `Install` > eliges ese zip > `Swipe to confirm`. Hace copia de `boot`
y `dtbo` en `/sdcard/OriginOS7-backup/`, escribe 67 108 864 octetos en `super`,
y vuelve a leer esos octetos y los compara con el SHA256. Salida esperada:
`done: the super table has its five stock partitions, with no data in them.`

Escribe la tabla del aparato: cinco particiones con los tamaños de origen, cada
una en un extent `zero`. No contienen datos, y ningún octeto de la ROM anterior
se puede leer a través de esta tabla:

| Partición | octetos |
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
Samsung: no hay ninguna imagen de fábrica en este repositorio.

Lo que no hace: no restaura ningún archivo (`system`, `product`, `vendor` y
`odm` están vacías); no escribe `boot`, `dtbo`, `vbmeta`, `recovery`,
bootloader, módem ni EFS. No deja en estado garantizado un teléfono con una
partición ya sobrescrita: los octetos después de los primeros 64 MiB de `super`
se quedan donde están, y un `boot`, `dtbo` o `vendor` ya escrito no se repara.
Un aparato con esta tabla no tiene sistema: no arranca Android antes de instalar
un zip de ROM.

Reconstruye el zip con `bash tools/restore/build-restore-zip.sh`: bastan Python
3 y `zip`; `lpmake` ya no hace falta.

## 4. Reinstalar la ROM de fábrica

**No es posible desde TWRP.** La OTA de vivo es un `payload.bin` de
13 180 678 179 bytes, y TWRP no lee ese formato. Hace falta la herramienta de
vivo u Odin con el firmware oficial; las dos piden un PC. Esta guía no puede
restaurar la ROM de fábrica sin PC.

## 5. Códigos de error del instalador

| Código | Significado |
|---|---|
| 3 | El teléfono no es un S20 / G981B, o el zip no se puede leer o está incompleto. No se escribió nada. |
| 35 | Una partición lógica del `super` actual es más pequeña que su imagen. No se escribió nada. |
| 39 | Falló la copia de `boot` o de `dtbo`. No se escribió nada. |
| 41 | `images.sha256` no tiene huella para una imagen. No se escribió nada. |
| 42 | Este teléfono no tiene partición `super`, o no es un dispositivo de bloque. No se escribió nada. |
| 43 | No se puede leer el tamaño de la partición `super`. No se escribió nada. |
| 45 | Falló la escritura de `super.img`. `boot` y `dtbo` están copiados. Vuelve a lanzar el zip. |

## 6. Lo que esta guía no da

Este repositorio no tiene la opción `--restore latest`. La herramienta
`hw/flash/restore.sh` existe, pero pide `--check` o `--apply` **y**
`--backup <carpeta>`, con un archivo `sha256.txt` dentro de esa carpeta. Las
copias de este zip tienen nombres fijos (`boot.img`, `dtbo.img`) y no escriben
ese manifiesto, así que `hw/flash/restore.sh` no puede restaurarlas tal cual.
Los comandos `dd` del punto 2 son la vía disponible.
