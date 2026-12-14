# Instalar OriginOS 7 en tu S20 — la guía

Esta guía es para ti, en tu teléfono, dentro de TWRP. No necesita ordenador. Te
dice en cada paso lo que tienes que ver, y qué hacer si no lo ves.

Versiones en otros idiomas: [docs/INSTALL.md](INSTALL.md) (English) y
[docs/INSTALL-FR.md](INSTALL-FR.md) (français).

Dos palabras de vocabulario, usadas en todo lo que sigue:

- **una partición**: una zona del almacenamiento del teléfono. Cada zona tiene
  una función.
- **`super`**: la zona grande que contiene el sistema. Está dividida en
  subzonas (`system`, `product`, `vendor`…). Es la que se rompió la última vez.
  Toda la sección 4 explica cómo reponerla.

---

## 0. Antes de todo: el archivo de la ROM no está disponible hoy

El zip de la ROM se llama `OriginOS7-S20.zip`. **No** está publicado en la
página Releases del repositorio. Comprobado el 13 de diciembre de 2026: las
releases presentes son `base-v1.0.0` (`OriginOS7-base-x1s.zip`),
`restore-v1.0.0` (`OriginOS7-restore-super-x1s.zip`), `ci-report`,
`content-report` y `framework-patch-v1`; ninguna lleva el zip de ROM. Todavía no
existe ninguna release `rom-v1`.

Entonces:

- Si ya tienes `OriginOS7-S20.zip` en algún sitio, y su huella es la de
  [`DOWNLOAD.md`](DOWNLOAD.md), puedes continuar.
- Si no, **párate aquí**. No flashes nada, no formatees nada. Tu teléfono se
  queda como está, con Evolution X.

---

## 1. Lo que necesitas antes de empezar

| Elemento | Para qué | Qué pasa si falta |
|---|---|---|
| `OriginOS7-S20.zip`, con el tamaño del último build (`Taille totale` de [`DOWNLOAD.md`](DOWNLOAD.md)) | la ROM que se instala | nada que flashear |
| Su huella: la línea `SHA256` de [`DOWNLOAD.md`](DOWNLOAD.md) | demuestra que el archivo está completo | un zip dañado se instala a medias y deja el teléfono sin sistema |
| Una tarjeta microSD o un lápiz USB | el zip tiene que estar ahí, no en el teléfono | el formateo del paso 2.4 borra el zip |
| TWRP de ArtisanROM, ya instalado | es la pantalla desde la que se hace todo | — |
| Batería por encima del 50 % | un flash tarda de 10 a 20 minutos | un corte en mitad del flash deja una sola zona escrita |
| El zip de Evolution X en la tarjeta | para volver atrás (sección 4) | no puedes volver sin ordenador |
| `OriginOS7-restore-super-x1s.zip` | reponer la tabla de `super` si está rota (sección 4.3) | si `super` no se puede leer, el zip de la ROM se niega a instalarse |
| La app Magisk (el archivo `.apk`) en la tarjeta | para reponer el root (sección 5) | root perdido hasta que recuperes la app |

La huella se comprueba sin ordenador: TWRP > `Advanced` > `Terminal`, y luego
`sha256sum /external_sd/OriginOS7-S20.zip`. Tiene que ser exactamente la línea
`SHA256` de `DOWNLOAD.md`. Si es distinta, no flashes.

### Lo que se borra, y lo que no se borra

**Se borra:**

- Todo el almacenamiento interno: tus archivos, tus fotos, tus apps, los
  ajustes. No tienes nada que guardar, así que no es una pérdida.
- La zona `boot` (la que arranca el teléfono) y la zona `dtbo` (la que ajusta
  la pantalla y el táctil). `boot` recibe el kernel compilado por este
  repositorio (`kernel/`, huella fijada), `dtbo` la de ArtisanROM.
- La zona `super` entera: el zip escribe ahí 9 382 658 048 octetos de una sola
  vez, tabla de particiones incluida. Tres subzonas reciben el sistema vivo,
  dos reciben la capa Samsung.
- También se reescriben `boot` (67 108 864 octetos) y `dtbo` (8 388 608
  octetos). El orden es fijo: `super`, luego `boot`, luego `dtbo`.
- El root actual: la zona `boot` se reescribe, así que Magisk y KernelSU
  desaparecen (sección 5).

**No se borra:**

- TWRP. El zip nunca escribe la recovery, así que siempre te queda con qué
  volver.
- El bootloader (la primera etapa del arranque) y la zona `vbmeta` (la que
  verifica las firmas). Por eso un fallo deja un teléfono que se queda en el
  logo pero que responde, no un teléfono muerto.
- La tarjeta microSD.
- El módem y los datos de la tarjeta SIM.

---

## 2. Los pasos en TWRP, uno por uno

En cada paso: lo que haces, lo que tienes que ver, y qué hacer si no es eso.

### 2.1 Copiar el zip a la tarjeta microSD

Copias `OriginOS7-S20.zip` a la tarjeta (o al lápiz USB). No lo dejes en el
almacenamiento interno.

**Tienes que ver**: el archivo en la tarjeta, cuando lees la tarjeta desde otro
aparato, con el tamaño de `DOWNLOAD.md`.

**Si no es eso**: repite la copia. Un archivo cortado a mitad es la primera
causa de un flash a medias.

### 2.2 Entrar en TWRP

Apaga el teléfono. Mantén `Volume Up` + `Power` hasta la pantalla TWRP.

**Tienes que ver**: el menú TWRP, con los botones `Install`, `Wipe`, `Backup`,
`Restore`, `Mount`, `Advanced`, `Reboot`.

**Si no es eso**:

- Pantalla negra: mantén `Volume Down` + `Power` 7 segundos para apagar, y
  vuelve a empezar.
- Pantalla Samsung en bucle: mantén `Volume Up` + `Power` más tiempo.
- Pantalla Odin azul (`Downloading… Do not turn off target`): mantén
  `Volume Down` + `Power` 7 segundos, y después `Volume Up` + `Power` otra vez.

### 2.3 Guardar la zona de arranque (1 minuto, no lo saltes)

`Backup` > marca `Boot` y `Dtbo`, nada más > `Storage` > `Micro SD card` >
desliza para confirmar.

**Tienes que ver**: una línea de progreso, y luego `Backup completed`. Los
archivos `boot.emmc.win` y `dtbo.emmc.win` se crean en
`TWRP/BACKUPS/<número>/<fecha>/`.

**Si no es eso**: sigue igualmente. El zip de la ROM hace su propia copia antes
de escribir. Pero no formatees la tarjeta SD antes del final.

### 2.4 Formatear los datos

`Wipe` > `Format Data` > escribe `yes` > confirma.

**Tienes que ver**: varias líneas de formateo, y luego `Done.`, y la vuelta al
menú.

**Si no ves `Done`**: no reinicies. Repite `Wipe` > `Format Data`. Un formateo a
medias bloquea el arranque por un motivo que no tiene relación con la ROM.

Después de este paso, quédate en TWRP. No reinicies todavía.

### 2.5 Instalar el zip

`Install` > elige `OriginOS7-S20.zip` en la tarjeta microSD o en el lápiz USB >
desliza para confirmar.

**Tienes que ver, en este orden:**

1. Un logo escrito en caracteres, y luego líneas de texto.
2. La comprobación del modelo: `SM-G980F` o `SM-G981B` aceptado. Otro modelo
   lo para todo, sin escribir nada.
3. `backup of boot and dtbo to /sdcard/OriginOS7-backup`, y luego `backup
   done`. Significa: la copia de `boot` y `dtbo` ya está hecha.
4. `running check-super.sh`, y luego `super size check: ... ok, 52 MiB stay
   free`. Es el tamaño real de la partición comparado con la imagen.
5. `writing super.img to /dev/block/by-name/super`, y después `read back ok:
   super, 9382658048 bytes`. La tabla de las cinco particiones va dentro de
   ese archivo.
6. `writing boot.img (67108864 bytes)`, `read back ok: boot`, y lo mismo con
   `dtbo.img` (8 388 608 octetos).
7. `done: super, boot and dtbo are written and read back`. Una barra de
   progreso avanza durante el paso 5. Cuenta de 10 a 20 minutos.

Mientras tanto: no bloquees la pantalla, no desconectes nada, no pulses ningún
botón.

**Si aparece un mensaje de error**: solo falta lo que viene después del paso
que falló. TWRP sigue respondiendo y las copias están en la tarjeta. El código
que se muestra y el gesto que hay que hacer están en
`docs/QUE-FAIRE-SI-CA-NE-DEMARRE-PAS.md`, capítulo 11. Pasa a la sección 3, y
luego a la sección 4.

### 2.6 Reiniciar

Cuando la pantalla muestra `Done` y devuelve el control al menú TWRP: `Reboot` >
`System`.

**Tienes que ver**: la pantalla se pone negra. Es normal (sección 3).

**Si TWRP dice « No OS installed »**: el zip no se instaló entero. No reinicies,
repite 2.4 y luego 2.5, después de comprobar la huella. Si vuelve a pasar, ve a
la sección 4.

---

## 3. El primer arranque

Los tiempos de abajo son los del instalador y los de Android: el zip escribe
`super` entero (tabla incluida), luego `boot`, luego `dtbo`. No toca `vbmeta`,
ni el bootloader, ni la recovery, ni el módem, ni el EFS.

| Lo que ves | Cuánto tiempo es normal |
|---|---|
| Pantalla negra, nada | 30 a 60 segundos |
| Logo, y luego animación | 5 a 15 minutos |
| El teléfono se reinicia una vez solo | normal, una vez |
| Logo que se queda sin avanzar | espera 15 minutos antes de preocuparte |

Lo que es normal y no significa que esté perdido: la pantalla negra del
principio, el reinicio automático, un logo que no se mueve durante diez
minutos, un teléfono caliente.

Lo que ya es un problema: más de 30 minutos en el logo, o un ciclo
«logo → negro → logo» que no se para nunca.

Mientras esperas: no fuerces un reinicio antes de 15 minutos, no pulses los
botones sin motivo, no saques la tarjeta SD.

Cuándo preocuparte: después de 15 minutos sin cambios, puedes forzar un reinicio
una vez (`Volume Down` + `Power` 7 segundos, y luego arranque normal). Si el
logo vuelve y se queda, ve a la sección 4. No has perdido nada: TWRP sigue ahí.

---

## 4. Salir de un bloqueo, sin ordenador

Haz los pasos en este orden. Párate en cuanto el teléfono arranque normalmente.
Cada paso dice cuándo parar.

### 4.1 Volver a TWRP

Mantén `Volume Down` + `Power` 7 segundos para apagar. Y luego `Volume Up` +
`Power`.

**Tienes que ver**: el menú TWRP.

**Si aparece TWRP, no has perdido nada.** Todo lo que sigue se repara desde ahí.

**Si solo ves la pantalla Odin azul**: `Volume Down` + `Power` 7 segundos, y
luego `Volume Up` + `Power` justo después. Inténtalo dos veces.

**Si la pantalla sigue negra incluso con `Volume Up` + `Power` mantenidos 20
segundos**: párate ahí. Este caso necesita un ordenador y el firmware stock de
tu modelo. No flashes nada al azar.

### 4.2 Reponer primero tu copia, si tienes una

`Restore` > elige la copia del día > marca `Boot` y `Dtbo` solamente > desliza
para restaurar.

**Tienes que ver**: `Restore completed`.

Eso devuelve la zona de arranque de antes. No devuelve el sistema: las zonas
escritas por la ROM conservan sus archivos. Así que si el teléfono sigue sin
arrancar después, no es un fallo del paso, es lo esperado. Continúa en 4.4
(el zip de una ROM lo repone todo).

Si no tienes copia: el zip de la ROM escribió `boot.img` y `dtbo.img` en
`/sdcard/OriginOS7-backup/`. Úsalos con `Install` > `Install Image`, destino
`Boot` para uno, `Dtbo` para el otro. Ojo: son las imágenes de la ROM, no las de
antes.

**No te equivoques de destino.** `boot.img` va a `Boot`, `dtbo.img` va a
`Dtbo`. Una imagen puesta en la zona equivocada daña el arranque.

### 4.3 Reponer la tabla de particiones

Es el caso en que la zona `super` es ilegible, o su tabla tiene tamaños que no
cuadran, y un zip de ROM se niega a instalarse. El repositorio da un archivo
para eso (`tools/restore/`): `OriginOS7-restore-super-x1s.zip`, 69 622 octetos,
en https://gofile.io/d/kGb6kGYi — sha256
`7ea78178791d2817442d6e79d2ec9746275451086cb420b4e860a12f1ea4d03d`.

TWRP > `Install` > elige `OriginOS7-restore-super-x1s.zip` > desliza para
confirmar.

**Tienes que ver**: la comprobación del modelo, luego `backup of boot and dtbo`,
`writing the super table`, y por último `done: the super table has its five
stock partitions, with no data in them.`

El zip pone la tabla del aparato: cinco particiones con los tamaños de origen y
ningún dato dentro (`system`, `system_ext`, `product`, `vendor`, `odm`). Esa
tabla es la de rom-v1 del repositorio; **no está probada como la tabla de
fábrica de Samsung**. La tabla cierta es la que lee `lpdump` en tu teléfono
antes del flash.

**Después de este archivo, ya no hay sistema ninguno.** El teléfono solo puede
arrancar en TWRP. Es a propósito, no es una segunda avería. No lo apagues
pensando que está muerto.

Este archivo no lo repara todo:

- Repara la tabla de `super`. **No** repara la tabla de particiones del
  teléfono. Si TWRP ya no lista `boot`, `dtbo` o `super` en `Mount`, es esa
  tabla la que está afectada: párate, hacen falta un ordenador, el firmware
  stock de tu modelo y Odin. No marques « Repartition ».
- Nunca escribe la recovery, el bootloader, el módem ni `vbmeta`.

### 4.4 Reinstalar una ROM

`Wipe` > `Format Data` > `yes`. Y luego `Install` > elige `OriginOS7-S20.zip`
para volver a esta ROM, o tu zip de Evolution X para volver a la anterior >
desliza para confirmar. Y luego `Reboot` > `System`.

**Tienes que ver**: el instalador del zip que elegiste, y luego su reinicio y su
logo.

Es este paso el que devuelve un sistema completo: el zip que elijas escribe su
propio `super`, su `boot` y su `dtbo`. Por eso va el último.

**Si el zip se niega a instalarse** hablando de una partición que falta o de
`super`: vuelve a 4.3, y luego repite 4.4. El orden 4.3 y luego 4.4 es el
bueno en ese caso.

**Si el zip se instala pero el teléfono se queda en el logo**: has vuelto al
punto de partida del problema, no más lejos. Vuelve a TWRP, repite 4.3, y luego
4.4.

### Cuándo parar

- TWRP abre: puedes repararlo todo, continúa.
- El sistema arranca: está hecho, has vuelto a un teléfono que arranca.
- Nada de eso funciona, o la pantalla sigue negra: párate. Hacen falta un
  ordenador, el firmware stock de tu modelo exacto y Odin. No flashes un
  archivo encontrado en otro sitio.

---

## 5. Conservar el root

### Lo que es posible, y lo que no

- **Magisk: sí, pero hay que rehacerlo a mano.** La zona `boot` la reescribe la
  ROM, así que el root desaparece. Se repone después de un primer arranque
  correcto.
- **KernelSU-Next y ReSukiSU: sí, si el kernel se compila para eso.** Este
  kernel es 4.19, no GKI: el piloto se compila dentro del árbol, con
  `ROOT_DRIVER=ksunext` o `ROOT_DRIVER=resukisu`. El build comprueba que el
  piloto esté en el `.config` resuelto antes de entregar la imagen. Ver
  [ROOT.md](ROOT.md).
- **Los dos a la vez: nunca.** Dos roots se pelean por el mismo terreno. El
  resultado es un teléfono que no arranca.
- **Las imágenes de root se publican con la release**: `boot-magisk-v31.1.img`
  y, cuando el build tiene la clave del propietario, `boot-apatch.img`. El
  parche que las produce corre en la máquina de build, no en el teléfono; las
  apps de gestión (Magisk, APatch, KernelSU-Next, ReSukiSU) van adjuntas y su
  huella está verificada.

### Dónde está cada cosa

- **La app Magisk**: es una aplicación, así que vive en el almacenamiento
  interno. `Format Data` la borra. Copia su archivo `.apk` a la tarjeta SD
  antes de empezar, o tendrás que descargarla otra vez.
- **La app KernelSU**: lo mismo, desaparece con el formateo. Y no podrá
  recuperar el root en esta ROM (ver arriba).
- **Los módulos Magisk** (lo que hubieras instalado antes): perdidos con el
  formateo, hay que reinstalarlos uno por uno después.

### Reponer el root, solo después de un primer arranque correcto

No mezcles dos problemas. Primero la ROM arranca y llega a la pantalla de
inicio. Después, solo entonces, el root.

**Lo más corto:** flashear la imagen publicada (`boot-magisk-v31.1.img` o
`boot-apatch.img`) en `Boot`, y luego instalar su app. El párrafo siguiente es
el método sin archivo publicado.

1. Saca `boot.img` de dentro de `OriginOS7-S20.zip` (una app que abra zip
   basta, en el teléfono).
2. Abre la app Magisk > `Install` > `Select and Patch a File` > elige
   `boot.img`.
3. Magisk escribe un archivo `magisk_patched-….img`. Cópialo a la tarjeta SD.
4. Reinicia en TWRP: `Install` > `Install Image` > elige ese archivo > destino
   **`Boot`** > desliza para confirmar.
5. `Reboot` > `System`. El teléfono arranca normalmente, y luego Magisk está
   ahí.

**Si un reinicio se queda en el logo después de eso**, es el root, no la ROM:

1. TWRP: `Install` > `Install Image` > el `boot.img` original (el del zip de la
   ROM) > destino `Boot`.
2. `Reboot` > `System`. El teléfono arranca sin root. El root se repone más
   tarde, sin formatear nada.
3. No vuelvas a flashear el zip de la ROM para eso: no hace falta y borra otra
   vez tus datos.

Nunca reutilices un archivo Magisk hecho para otra versión de la ROM.

---

## 6. Lo que la ROM hace, y lo que todavía no hace

Dicho sin rodeos.

**Lo que el zip hace hoy:**

- Escribe la zona `super` entera (9 382 658 048 octetos, tabla incluida), y
  luego `boot` (67 108 864 octetos) y `dtbo` (8 388 608 octetos). No escribe
  `vbmeta`, ni el bootloader, ni la recovery, ni el módem, ni el EFS.
- El instalador comprueba el nombre y el tamaño de cada partición antes del
  primer bloque escrito, y vuelve a leer cada partición después para comparar
  su huella con `images.sha256`.
- No es un sistema Android completo hecho para tu teléfono: es el sistema de un
  teléfono vivo puesto sobre la capa de hardware Samsung de ArtisanROM. Es esa
  mezcla la que hace el resultado incierto.
- El Play Store se inyecta en `product` durante el build. No se puede instalar
  bien después: tiene que estar en el sistema antes del primer arranque.
- La cámara es **Open Camera 1.57**: una app libre (GPLv3), instalada en
  `system/priv-app/OpenCamera`, que usa la API Camera2 y por tanto el HAL de
  cámara del `vendor` Samsung. La app de cámara de vivo no se borra ni se
  sustituye con este añadido.
- El root KernelSU no funciona con esta ROM.
- No hay actualización. Una versión nueva significa volver a flashear.

**Lo que es probable:** la pantalla, el táctil, el Wi-Fi, el Bluetooth, los
120 Hz (solo en resolución normal), la cámara con una app de terceros, el USB.

**Lo que es difícil, y por tanto puede no funcionar:** las llamadas, los SMS,
la 4G, la VoLTE, la huella digital, la pantalla siempre encendida.

**Lo que no va a funcionar:** las apps de banca y algunas apps de Google, que
rechazan un teléfono con el bootloader desbloqueado. No es un ajuste que se
corrija, es un límite.

En claro: pruebas una ROM, no un sistema terminado. Guarda tu zip de Evolution X
en la tarjeta.

---

## 7. Si tienes un ordenador a mano: un solo comando

El repositorio contiene una herramienta que mira tu teléfono y escribe **un
solo archivo** que explica lo que pasó. No flashea nada, no formatea nada, no
reinicia nada. Solo lee.

1. Descarga el repositorio desde GitHub (botón verde `Code` > `Download ZIP`) y
   descomprímelo.
2. Conecta el teléfono por USB, con la depuración USB activada.
3. Abre un terminal en la carpeta descomprimida y ejecuta:

```sh
cd originos7-s20 && sh tools/diag/diag.sh --wait 900
```

En Windows, usa Git Bash o WSL, con `adb` instalado.

**Qué da**: un archivo de texto, `runs/diag-<fecha>.txt`, con la conclusión
delante: lo que funcionó, lo que falló, la primera causa probable, y la
próxima acción. El archivo también dice si el teléfono arrancó, si se quedó en
el logo o si está en TWRP. Sustituye tu número de serie, tu IMEI y tu dirección
por `[MASCARADO]`, así que puedes compartirlo.

`--wait 900` significa: espera el teléfono hasta 15 minutos, porque un teléfono
que se reinicia en bucle pierde la conexión unos segundos en cada ciclo.

Si el informe no existe cuando el comando ha terminado, es que el teléfono no
respondió nunca: lee el mensaje que sale en pantalla, dice qué comprobar.

---

## Lo que no debes dar por cierto en esta guía

Relee esto antes de fiarte de una línea de este documento:

1. **El zip de la ROM está en un enlace de GoFile, no en una release.** Sus
   octetos y su huella están en `RELEASE.md`.
2. **Los tiempos de la sección 3** son los del ciclo de arranque de Android, no
   medidas de este teléfono.
3. **El mensaje exacto que sale durante el flash** viene de la documentación
   del repositorio, no de una captura en este teléfono.
4. **La vuelta (sección 4.4)** pasa por el zip de la ROM o por tu zip de
   Evolution X. El zip de restauración (4.3) solo repone la tabla, sin datos.
5. **La reposición del root (sección 5) nunca se observó en un teléfono.** Las
   imágenes `boot-magisk-*.img` y `boot-apatch.img` las produce y controla la
   máquina de build, y las cuatro apps de gestión están verificadas por su
   huella; que un root tome el control en este aparato depende del kernel, de
   Knox y de RKP, y se lee en el registro tras el flash.
6. **Los packs de root están en la página de la release**, no en el zip de la
   ROM: ver [ROOT.md](ROOT.md) para el archivo exacto y la vuelta atrás.
7. **Las funciones de la sección 6** se describen por lo que el build escribe.
   «Probable» y «difícil» son pronósticos, no resultados.
