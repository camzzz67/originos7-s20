# Instalar OriginOS 7 en tu S20

Esta guía cubre la instalación en TWRP. Da dos rutas: con tarjeta microSD o lápiz USB, y sin tarjeta microSD con un PC conectado por USB. Cada paso indica lo que tienes que ver y qué hacer si el resultado es distinto.

Otros idiomas: [English](INSTALL.md) · [Français](INSTALL-FR.md).

- Cifras del build: ver [DOWNLOAD.md](DOWNLOAD.md), escritas por el build.
- Cifras del zip publicado: [`docs/ZIP.txt`](ZIP.txt) (`size`, `sha256`, `url`, `date`).

Vocabulario usado en toda la guía:

- **una partición**: una zona del almacenamiento del teléfono. Cada zona tiene una función.
- **`super`**: la zona grande que contiene el sistema. Está dividida en subzonas (`system`, `system_ext`, `product`, `vendor`, `odm`). El zip la sustituye entera.

---

## 0. Antes de todo: el archivo y el estado del teléfono

El zip de la ROM se llama `OriginOS7-S20.zip`. El archivo publicado está en [`docs/ZIP.txt`](ZIP.txt): `size`, `sha256`, `url`, `date`. El zip publicado actual es la **v7**. Lleva el instalador probado del repositorio, y su `FLASH-INFO.txt` empieza por `FORMAT=1` y tiene cinco líneas `PARTITION`. La v6 antigua lleva el instalador antiguo: no flashes la v6 con esta guía. Si `FLASH-INFO.txt` no empieza por `FORMAT=1`, párate.

El zip supera 2 GiB, así que no va adjunto a la release de GitHub. La página de la release lleva el enlace, el SHA256 y el MD5, y archivos pequeños (`sha256.txt`, `sizes.txt`, `boot-stock.img`, `boot-magisk-v31.1.img` y las apps de gestión).

El registro legible por máquina del zip publicado es [`docs/ZIP.txt`](ZIP.txt). `docs/DOWNLOAD.md` §0b repite las mismas líneas y lo reescribe el build. Si una página y `ZIP.txt` difieren, manda `ZIP.txt`. Lo que contiene el zip y lo que se comprobó está en la página de la release y en `FLASH-INFO.txt`.

**El teléfono parte del estado que dejaron las pruebas: datos formateados, TWRP de ArtisanROM instalado y nada más.** No hay un sistema Android de respaldo en el teléfono, y Evolution X no está instalado.

Antes de flashear:

- Consigue `OriginOS7-S20.zip` en el enlace de arriba, o usa una copia que ya tengas.
- Comprueba su tamaño y su SHA256 contra `ZIP.txt` (o §0b de `DOWNLOAD.md`). Si falta un valor o no coincide, **párate**. No flashes nada y no formatees nada.

---

## 1. Lo que necesitas antes de empezar

| Elemento | Uso | Resultado si falta |
|---|---|---|
| `OriginOS7-S20.zip`, con su tamaño y su SHA256 (`ZIP.txt`) | la ROM que se instala | nada que flashear |
| Una tarjeta microSD o un lápiz USB, **o** un PC con cable USB | el zip tiene que sobrevivir al `Format Data` | usa la ruta 2A o 2B según tu material |
| TWRP de ArtisanROM, ya instalado | la pantalla desde la que se hace todo | — |
| Batería por encima del 50 % | un flash tarda de 10 a 20 minutos | un corte a mitad del flash deja una sola zona escrita |
| Un PC con Odin y el firmware de fábrica `G981BXXHYB1` (CSC `BOG`) | la vuelta al sistema de fábrica (sección 4.4) | no puedes volver al firmware de fábrica |
| La app Magisk `.apk` (opcional) | reponer el root (sección 5) | root perdido hasta que recuperes la app |

La huella se comprueba sin ordenador: TWRP > `Advanced` > `Terminal`.

- Con tarjeta: `sha256sum /external_sd/OriginOS7-S20.zip`
- Sin tarjeta, en el almacenamiento interno: `sha256sum /sdcard/OriginOS7-S20.zip`

El resultado tiene que ser exactamente la línea `sha256` de `docs/ZIP.txt`. Si es distinta, no flashes.

### Lo que escribe el zip, y lo que deja en su sitio

**Se borra o se reescribe:**

- Todo el almacenamiento interno: archivos, fotos, apps y ajustes. `Format Data` lo borra.
- La partición `super`: el zip escribe `super.img` encima, de una sola pasada, tabla incluida. La imagen contiene **cinco** particiones lógicas: `system`, `system_ext`, `product`, `vendor` y `odm`, todas en `group_basic`. Los tamaños exactos están en `FLASH-INFO.txt` y `images.sha256`; no uses un tamaño de una guía anterior. La partición `super` mide **9 437 184 000 octetos**, y el máximo del grupo es **9,432,989,696 octetos**.
- La partición `boot`: la imagen del zip se escribe después de `super`; su tamaño y SHA256 están en `FLASH-INFO.txt` y `images.sha256`.
- La partición `dtbo`: la imagen del zip se escribe después de `boot`; su tamaño y SHA256 están en `FLASH-INFO.txt` y `images.sha256`.
- El root actual: `boot` se reescribe, así que el root desaparece (sección 5).

El instalador guarda primero `boot` y `dtbo`, luego escribe `super`, luego `boot`, luego `dtbo`.

**No se borra:**

- TWRP. El zip no escribe la recovery: TWRP sigue disponible después del flash.
- El bootloader, `vbmeta`, el módem y los datos de la tarjeta SIM.
- Una tarjeta microSD o un lápiz USB, si usas uno.
- El resto de lo que hay en el PC.

---

## 2. Los pasos en TWRP

### 2A. Con tarjeta microSD o lápiz USB

#### 2A.1 Copiar el zip a la tarjeta

Copia `OriginOS7-S20.zip` a la tarjeta o al lápiz USB. No dejes tu única copia en el almacenamiento interno.

**Tienes que ver**: el archivo en la tarjeta, con el tamaño indicado en `ZIP.txt`.

**Si no es eso**: repite la copia. Un archivo truncado es la primera causa de un flash incompleto.

#### 2A.2 Entrar en TWRP

Apaga el teléfono. Mantén `Volume Up` + `Power` hasta la pantalla TWRP.

**Tienes que ver**: el menú TWRP con `Install`, `Wipe`, `Backup`, `Restore`, `Mount`, `Advanced`, `Reboot`.

**Si no es eso**:

- Pantalla negra: mantén `Volume Down` + `Power` 7 segundos para apagar y vuelve a empezar.
- Pantalla Samsung en bucle: mantén `Volume Up` + `Power` más tiempo.
- Pantalla Odin azul (`Downloading… Do not turn off target`): mantén `Volume Down` + `Power` 7 segundos y después `Volume Up` + `Power` otra vez.

#### 2A.3 Guardar `boot` y `dtbo`

`Backup` > marca `Boot` y `Dtbo`, nada más > `Storage` > `Micro SD card` > desliza para confirmar.

**Tienes que ver**: una línea de progreso y luego `Backup completed`. Los archivos `boot.emmc.win` y `dtbo.emmc.win` están en `TWRP/BACKUPS/<número>/<fecha>/`.

**Si no es eso**: continúa. El zip también guarda `boot` y `dtbo` en `/sdcard/OriginOS7-backup/`. No formatees la tarjeta antes del final.

#### 2A.4 Formatear los datos

`Wipe` > `Format Data` > escribe `yes` > confirma.

**Tienes que ver**: varias líneas de formateo, luego `Done.`, y la vuelta al menú.

**Si no ves `Done`**: no reinicies. Repite `Wipe` > `Format Data`. Un formateo a medias bloquea el arranque por un motivo que no tiene relación con la ROM.

Después de este paso, quédate en TWRP. No reinicies todavía.

#### 2A.5 Instalar el zip

`Install` > elige `OriginOS7-S20.zip` en la tarjeta microSD o en el lápiz USB > desliza para confirmar.

**Tienes que ver, en este orden:**

1. Un logo escrito en caracteres y luego líneas de texto.
2. La comprobación del modelo: `SM-G980F` o `SM-G981B` aceptado. Otro modelo lo para todo antes de escribir nada.
3. `backup of boot and dtbo to /sdcard/OriginOS7-backup`, y luego `backup done`. Es la copia de `boot` y `dtbo` del instalador. El instalador escribe solo en `/sdcard/OriginOS7-backup`; si `/sdcard` no está montado, usa `/tmp/OriginOS7-backup`. No copia a la tarjeta microSD.
4. `running check-super.sh`, y luego `super size check: partition <real> bytes, image <zip> bytes`, y `super size check: ok, <n> MiB stay free`.
5. `running install-logical.sh`, y luego la escritura y la relectura de `super.img`: `writing super.img to /dev/block/by-name/super`, `read back ok: super, <zip> bytes`. La imagen contiene las cinco particiones lógicas de la tabla de la sección 1.
6. `writing boot.img (<bytes> bytes)`, `writing dtbo.img (<bytes> bytes)`, y luego `read back ok: boot, <bytes> bytes, sha256 …` y `read back ok: dtbo, <bytes> bytes, sha256 …`.
7. `done: super, boot and dtbo are written and read back`. El flash tarda de 10 a 20 minutos.

`FLASH-INFO.txt`, dentro del zip, también da el tamaño de la partición y las huellas de tu zip exacto.

Durante el flash: no bloquees la pantalla, no desconectes nada y no pulses ningún botón.

**Si aparece un mensaje de error**: solo falta lo que viene después del paso que falló. TWRP responde y las copias están en `/sdcard/OriginOS7-backup` (o `/tmp/OriginOS7-backup`). El instalador se niega antes de escribir con los códigos `10`, `11`, `12` (partición `super` demasiado pequeña, ausente o ilegible), `13`, `14`, `15` (FLASH-INFO o tabla no coinciden), `47`, `48`, `49` (las mismas comprobaciones en `install-logical.sh`), `35` (una partición lógica es demasiado pequeña), `36` (falló la escritura de `boot` o `dtbo`) y `39` (falló la copia). El capítulo 11 de `docs/QUE-FAIRE-SI-CA-NE-DEMARRE-PAS.md` da el gesto para el código que se muestra. Pasa a la sección 3, y luego a la sección 4.

#### 2A.6 Reiniciar

Cuando la pantalla muestra `Done` y devuelve el menú TWRP: `Reboot` > `System`.

**Tienes que ver**: la pantalla se pone negra. Es normal (sección 3).

**Si TWRP dice « No OS installed »**: el zip no se instaló entero. No arranques. Repite 2A.4 y 2A.5 después de comprobar la huella. Si vuelve a pasar, ve a la sección 4.

### 2B. Sin tarjeta microSD: PC y cable USB

Esta ruta da el mismo resultado. Necesita un PC, un cable USB de datos y la transferencia USB de TWRP (`Mount` > `Enable MTP`) o `adb`.

Importante: `Format Data` borra el zip del almacenamiento interno. Cópialo una primera vez para comprobarlo, y otra vez desde el PC después del `Format Data`.

#### 2B.1 Entrar en TWRP y conectar el PC

Entra en TWRP como en 2A.2. Conecta el teléfono al PC con el cable USB. En TWRP, usa `Mount` > `Enable MTP` para que el PC vea el almacenamiento interno del teléfono.

**Tienes que ver**: el almacenamiento interno del teléfono en el PC.

**Si no es eso**: prueba otro cable u otro puerto USB. En TWRP, comprueba que `Data` e `Internal Storage` están montados.

#### 2B.2 Copiar el zip al almacenamiento interno

Copia `OriginOS7-S20.zip` del PC a la raíz del almacenamiento interno: `/sdcard/OriginOS7-S20.zip` (se muestra como almacenamiento interno del teléfono en el PC). Con `adb`:

```sh
adb push OriginOS7-S20.zip /sdcard/
```

**Tienes que ver**: `/sdcard/OriginOS7-S20.zip` con el tamaño indicado en `ZIP.txt`.

#### 2B.3 Comprobar la huella

TWRP > `Advanced` > `Terminal`:

```sh
sha256sum /sdcard/OriginOS7-S20.zip
```

**Tienes que ver**: el SHA256 de `docs/ZIP.txt`. Si es distinto, vuelve a copiar el archivo.

#### 2B.4 Guardar `boot` y `dtbo`, y sacar la copia al PC

`Backup` > marca `Boot` y `Dtbo`, nada más > `Storage` > `Internal Storage` > desliza para confirmar. Un lápiz USB en OTG también sirve: elige `USB OTG`.

**Tienes que ver**: `Backup completed`, con `boot.emmc.win` y `dtbo.emmc.win` en `TWRP/BACKUPS/<número>/<fecha>/`.

Copia esa carpeta de copia de seguridad del teléfono al PC por USB antes del paso siguiente. Con MTP, copia `TWRP/BACKUPS` del almacenamiento interno a una carpeta del PC. Con `adb`:

```sh
adb pull /sdcard/TWRP/BACKUPS
```

`Format Data` borra todo lo que quede en el almacenamiento interno, incluida esta copia. Una copia que siga en el teléfono no sobrevive.

#### 2B.5 Formatear los datos

`Wipe` > `Format Data` > escribe `yes` > confirma.

**Tienes que ver**: varias líneas de formateo, luego `Done.`, y la vuelta al menú.

Este paso borra todo el almacenamiento interno, incluido `/sdcard/OriginOS7-S20.zip` y cualquier copia que quede allí. TWRP, el bootloader y `vbmeta` no se borran.

Después de este paso, quédate en TWRP. No elijas `System`.

#### 2B.6 Reiniciar en recovery y volver a copiar el zip

`Reboot` > `Recovery`, no `System`.

**Motivo de este reinicio**: `Format Data` crea un sistema de archivos nuevo para los datos. TWRP tiene que reiniciarse para montar ese nuevo `Data` y para devolver al PC el acceso USB/MTP. Sin este reinicio, el PC normalmente pierde el acceso al almacenamiento interno y el zip no se puede copiar.

**Tienes que ver**: el menú TWRP otra vez.

Después:

1. Conecta el cable USB y usa `Mount` > `Enable MTP`.
2. Copia otra vez `OriginOS7-S20.zip` del PC a la raíz del almacenamiento interno: `/sdcard/OriginOS7-S20.zip`. Con `adb`: `adb push OriginOS7-S20.zip /sdcard/`.
3. Comprueba otra vez la huella: `Advanced` > `Terminal`, luego `sha256sum /sdcard/OriginOS7-S20.zip`. Tiene que coincidir con `docs/ZIP.txt`.
4. Desconecta el cable USB cuando termine la copia.

#### 2B.7 Instalar el zip

`Install` > elige `OriginOS7-S20.zip` en `/sdcard/` > desliza para confirmar.

**Tienes que ver**: los mismos mensajes que en 2A.5, en el mismo orden. El instalador guarda primero `boot` y `dtbo`, luego escribe `super`, luego `boot`, luego `dtbo`.

La copia del instalador queda en `/sdcard/OriginOS7-backup/` (`boot.img` y `dtbo.img`). Cópiala al PC antes de salir de TWRP si quieres una copia fuera del teléfono.

Después reinicia como en 2A.6: `Reboot` > `System`.

---

## 3. El primer arranque

Los tiempos de abajo son rangos normales para un primer arranque de este tamaño. No garantizan nada para este teléfono.

| Lo que ves | Duración normal |
|---|---|
| Pantalla negra, nada | 30 a 60 segundos |
| Logo, y luego animación | 5 a 15 minutos |
| El teléfono se reinicia una vez solo | normal, una vez |
| Logo que se queda sin avanzar | espera 15 minutos antes de actuar |

No fuerces un reinicio antes de 15 minutos. No pulses los botones sin motivo. No saques la tarjeta SD ni desconectes nada mientras el teléfono arranca.

Después de 15 minutos sin cambios, puedes forzar un reinicio una vez (`Volume Down` + `Power` 7 segundos, y luego arranque normal). Si el logo vuelve y se queda, ve a la sección 4. TWRP sigue disponible.

---

## 4. Salir de un bloqueo: la vuelta atrás

Haz los pasos en este orden. Párate en cuanto el teléfono arranque normalmente o vuelva al sistema de fábrica.

### 4.1 Volver a TWRP

Mantén `Volume Down` + `Power` 7 segundos para apagar. Luego mantén `Volume Up` + `Power`.

**Tienes que ver**: el menú TWRP.

**Si solo ves la pantalla Odin azul**: `Volume Down` + `Power` 7 segundos, y luego `Volume Up` + `Power` justo después. Inténtalo dos veces.

**Si la pantalla sigue negra después de mantener `Volume Up` + `Power` 20 segundos**: ve a 4.4. Necesitas un PC y Odin.

### 4.2 Restaurar `boot` y `dtbo` desde la copia de TWRP

`Restore` > elige la copia del día > marca `Boot` y `Dtbo` solamente > desliza para restaurar.

**Tienes que ver**: `Restore completed`.

Eso devuelve las zonas de arranque anteriores. No devuelve el sistema: la partición `super` conserva los archivos escritos por la ROM. Restaurar `boot` y `dtbo` solo no es una vuelta completa a un sistema anterior.

Sin copia de TWRP: TWRP puede restaurar la copia hecha justo antes del flash (paso 2A.3 o 2B.4). El zip de la ROM también escribió `boot.img` y `dtbo.img` en `/sdcard/OriginOS7-backup/`. Úsalos con `Install` > `Install Image`, destino `Boot` para uno y `Dtbo` para el otro. Son las imágenes de la ROM, no las imágenes anteriores.

**No te equivoques de destino.** `boot.img` va a `Boot`; `dtbo.img` va a `Dtbo`. Una imagen puesta en la zona equivocada daña el arranque.

### 4.3 Reponer la tabla de particiones: `OriginOS7-restore-super-x1s.zip`

Usa este archivo cuando la partición `super` es ilegible, está vacía o tiene tamaños incorrectos, o cuando el zip de la ROM se niega a instalarse. El repositorio da `OriginOS7-restore-super-x1s.zip`, 69 622 octetos, en <https://gofile.io/d/kGb6kGYi>, SHA256 `7ea78178791d2817442d6e79d2ec9746275451086cb420b4e860a12f1ea4d03d`.

Repone la tabla de `super` tal como la define el repositorio: cinco particiones lógicas con los tamaños de origen y ningún archivo dentro. No arranca nada por sí mismo. Después, reinstala el zip de la ROM o usa 4.4.

TWRP > `Install` > elige `OriginOS7-restore-super-x1s.zip` > desliza para confirmar.

**Tienes que ver**: la comprobación del modelo, luego la copia de `boot` y `dtbo`, y luego la escritura de `super` y una relectura.

**Después de este archivo, ya no hay sistema ninguno.** La tabla está, los archivos no. El teléfono solo puede arrancar en TWRP. Es a propósito. No lo apagues pensando que está muerto.

Este archivo no lo repara todo:

- **No** repone la tabla de particiones del teléfono (GPT). Si TWRP ya no lista `boot`, `dtbo` o `super` en `Mount`, usa 4.4. No marques `Repartition` en Odin sin el archivo PIT exacto de tu modelo.
- No escribe la recovery, el bootloader, el módem ni `vbmeta`.

### 4.4 Vuelta completa: Odin con el firmware de fábrica `G981BXXHYB1` (CSC `BOG`)

El zip de la ROM no escribe TWRP, así que TWRP sigue disponible después de instalar la ROM. Restaurar la copia de TWRP de `boot` y `dtbo` (4.2) deshace las imágenes de arranque de la ROM. Solo Odin con el firmware de fábrica restaura el sistema de fábrica, la tabla `super` y la recovery de fábrica.

1. En un PC Windows, instala los controladores USB de Samsung y abre Odin.
2. Descarga el firmware de fábrica exacto de tu modelo: **`G981BXXHYB1`**, CSC **`BOG`**. Comprueba que el modelo es `SM-G981B` (o `SM-G980F` si es tu teléfono) antes de flashear.
3. Descomprime el firmware: obtienes `BL`, `AP`, `CP` y `CSC`.
4. Apaga el teléfono. Modo descarga: mantén `Volume Down` + `Power`, y luego pulsa `Volume Up` cuando aparezca el aviso.
5. En Odin, marca solo `Auto Reboot` y `F. Reset Time`. Desmarca `Nand Erase` y `Re-Partition`. Carga `BL`, `AP`, `CP` y `CSC` en sus casillas. Usa `CSC`, no `HOME_CSC`, para una vuelta limpia.
6. Conecta el teléfono. Odin debe mostrar una casilla `ID:COM` azul. Pulsa `Start`, espera a `PASS!` y no desconectes.

El teléfono reinicia con el firmware de fábrica. El primer arranque tarda varios minutos. El firmware de fábrica sustituye TWRP por la recovery de fábrica. Para instalar esta ROM más tarde, primero hay que volver a poner TWRP con el paquete de ArtisanROM.

---

## 5. Root (opcional, después de que la ROM arranque)

El zip no contiene root. No mezcles dos métodos de root.

La página de la release adjunta `boot-magisk-v31.1.img` (45 051 904 octetos) y `Magisk-v31.1.apk`. Para instalar Magisk: después de un primer arranque de la ROM, reinicia en TWRP > `Install` > `Install Image` > `boot-magisk-v31.1.img` > destino `Boot`, y luego instala `Magisk-v31.1.apk`. También puedes dejar que la app Magisk parchee el `boot.img` que va dentro del zip de la ROM y flashear el archivo parcheado en `Boot`.

Las imágenes de root corresponden al build exacto de la ROM. No reutilices un archivo hecho para otra versión. Guarda una copia del zip de la ROM en el teléfono o el PC: su `boot.img` es la vuelta atrás. `boot-stock.img` en la página de la release es otra copia de la imagen original.

KernelSU-Next y ReSukiSU necesitan un kernel compilado con su controlador (`ROOT_DRIVER=ksunext` o `ROOT_DRIVER=resukisu`). Las imágenes `boot` publicadas son el build sin root y el build Magisk. Ver [ROOT.md](ROOT.md).

---

## 6. Qué es la ROM

- Es un port: el sistema vivo X500 sobre la capa de hardware Samsung `x1s` de ArtisanROM, no una versión de Samsung de fábrica.
- El zip escribe `super.img` (cinco particiones lógicas en `group_basic`), `boot.img` y `dtbo.img`. Los tamaños exactos y los SHA256 están en `FLASH-INFO.txt` y `images.sha256`. No escribe `vbmeta`, ni el bootloader, ni la recovery, ni el módem, ni EFS.
- El instalador comprueba el modelo, comprueba el tamaño de `super` antes de la primera escritura y vuelve a leer el SHA256 de `super`, `boot` y `dtbo` después de escribir.
- Play Store se coloca en `product` durante el build. No se puede añadir limpio después del primer arranque.
- La cámara es **Open Camera 1.57** en `system/priv-app/OpenCamera`.
- No hay actualización en el sitio. Una versión nueva requiere volver a flashear.

El arranque del sistema y el funcionamiento de las funciones dependen del teléfono. Esta guía no garantiza ninguno de los dos.

Guarda el firmware de fábrica `G981BXXHYB1`/`BOG`, Odin y el zip de la ROM a mano. La sección 4 da la vuelta atrás.

---

## 7. Si tienes un ordenador: un comando de diagnóstico

El repositorio contiene una herramienta que lee el teléfono y escribe **un solo archivo** que explica lo que pasó. No flashea nada, no formatea nada y no reinicia nada.

1. Descarga el repositorio desde GitHub (botón verde `Code` > `Download ZIP`) y descomprímelo.
2. Conecta el teléfono por USB, con la depuración USB activada.
3. Abre un terminal en la carpeta descomprimida y ejecuta:

```sh
cd originos7-s20 && sh tools/diag/diag.sh --wait 900
```

En Windows, usa Git Bash o WSL con `adb` instalado.

**Resultado**: `runs/diag-<fecha>.txt`, con la conclusión delante: lo que funcionó, lo que falló, la primera causa probable y la próxima acción. El archivo sustituye tu número de serie, tu IMEI y tu dirección por `[MASCARADO]`, así que puedes compartirlo. `--wait 900` espera al teléfono hasta 15 minutos.

Si el informe no existe cuando el comando termina, el teléfono no respondió nunca. Lee el mensaje que sale en pantalla.
