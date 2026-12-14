# The two jar patches: the exact list

State on 2026-12-13. The two patches cover the jars of the vivo system OriginOS 7
(PD2609, Android 17, SDK 37) and no other file. The measurements below come from
[BOOT-PATCHES.md](BOOT-PATCHES.md) §4.5 and §4.7, made on the OTA of 2026-09-19.
The jars are patched and checked outside the phone. The tools are in
[`hw/framework-patch/`](../hw/framework-patch/README.md).

## 1. What changes

| # | File | Exact class and method | Before | After |
|---|---|---|---|---|
| 1 | `system/framework/services.jar` | `Lcom/android/server/display/LogicalDisplayMapper;` → `updateLogicalDisplaysLocked()V` | recomputes the logical displays | `return-void` at the first instruction |
| 2 | `system/framework/framework.jar` | `Landroid/os/vibrator/PrebakedSegment;` → `getEffectId()I` | returns the vivo effect identifier | `const/4 v0, 0x0` then `return v0` |

What does not change, and is checked: `updateLogicalDisplaysLocked(I)V` and
`updateLogicalDisplaysLocked(IZ)V`. Those two overloads take a difference mask;
they stay intact, byte for byte.

## 2. The two jars, measured

| File | Bytes | SHA-256 | Source |
|---|---|---|---|
| `services.jar` | 38 433 461 | `92b124462bc0a177dda7e87ebcb400d2d87f64688b4a0efeb1ca1f48f05cf57a` | BOOT-PATCHES §4.7 |
| `framework.jar` | 55 040 417 | `ed41413d7ec4b8e43bfc9424a451dfc6d8922e4b5a4e35745129224ae600c29a` | BOOT-PATCHES §4.5 |

Both are zip files that `unzip` reads, with `classes*.dex` entries. `services.jar`
has four (`classes.dex` to `classes4.dex`). The files are stored in an EROFS image
where each file is compressed in lz4hc: `dump.erofs` (or `fsck.erofs`) is needed
to get them out decompressed.

## 3. Why those two targets

### 3.1 `LogicalDisplayMapper`: five similar names

The class holds five methods whose name speaks of display:

| # | Name and signature |
|---|---|
| 1 | `createNewLogicalDisplayLocked(…DisplayDevice;I)…LogicalDisplay;` |
| 2 | `updateLogicalDisplaysLocked(I)V` |
| 3 | `updateLogicalDisplaysLocked(IZ)V` |
| 4 | `updateLogicalDisplays()V` |
| 5 | `updateLogicalDisplaysLocked()V` |

The target is entry 5, the only one that takes no argument. A patch on `(I)V` or
`(IZ)V` would cover another call path. The tools therefore never search on the
name alone: they take the name **and** the `()V` signature.

### 3.2 `getEffectId`: the right class, and a false name

`getEffectId` **does not exist** in `VibratorController`. The string is absent
from `classes.dex`, `classes2.dex` and `classes4.dex` of `services.jar`. The only
`getEffectId` of `classes3.dex` belongs to:

- `Landroid/os/vibrator/PrebakedSegment;` → `getEffectId()I`;
- `Landroid/os/vibrator/ExtPrebakedSegment;`, which inherits from the first.

`VibratorController.on(JJLandroid/os/vibrator/PrebakedSegment;)J` calls it
(`VibratorController.smali`, line 900), converts the result into a `long` and
sends it to the HAL. Patching the method covers the two measured callers,
`VibratorController.on(…PrebakedSegment)J` and `PerformPrebakedVibratorStep`.
Patching one caller alone would cover one only.

**The name `PreakedSegment` is false.** The `b` of `Prebaked` is missing. That
string exists in no DEX of the two jars: a script that looks for it finds nothing,
and a patch written with that name never applies. The only spelling that exists
is `PrebakedSegment`. The script of that folder refuses to work on another class.

The method is `()I`, not `()J`: the identifier is an `int`, converted further on
by `int-to-long`.

## 4. What is not in the repository

**The two patched jars are not published.** `services.jar` is 32 MiB and
`framework.jar` 48 MiB (38 433 461 and 55 040 417 bytes). The repository keeps the
text: the scripts, the hashes and this document. The build makes the jars again
with `hw/framework-patch/`, from the extracted vivo image.

Practical consequence: a build tree must run the scripts. A tree that holds the
original jars is not patched, and `04-verify.sh` says so.

## 5. The tools

| File | Role |
|---|---|
| `01-extract-jars.sh` | takes the two jars out of `/system/framework` (EROFS image, or already extracted tree) |
| `02-patch-services.sh` | patch 1: `return-void` |
| `03-patch-framework.sh` | patch 2: `const/4 v0, 0x0 ; return v0` |
| `04-verify.sh` | changes nothing; refuses an unpatched tree |
| `selftest.sh` | proves the chain on a test DEX of 824 bytes, plus a DEX that only names the class |
| `lib/dexpatch.py` | reads and rewrites one method in a DEX, without Java |
| `lib/mkdex.py` | builds the test DEX (selftest only) |

`lib/dexpatch.py` uses the Python 3 standard library only. No `baksmali`, no
`smali`, no `java`.

`selftest.sh` proves 30 points on two test jars: `01` on an extracted tree,
refusal of an unpatched tree, choice of the right DEX, intact overloads, a second
`--apply` with no effect, `--revert` to the byte. The last line is
`SELFTEST: OK - 30 contrôles passés`. The `dump.erofs` path of `01` was not run:
`erofs-utils` is not installed on the writing machine, and the 9.8 GB `system`
image does not fit there. The "extracted tree" path only was proven.

The patch is written in place: the new instruction goes at the start of the
method, the rest of the method becomes `nop`, `insns_size` does not change, and
the DEX header is sealed again (adler32 + SHA-1). No offset of the file moves;
that is what makes the patch checkable: the new instruction at the head and
`nop` after it. An original jar therefore always fails, a patched jar always
passes.

## 6. The build command

```sh
bash hw/framework-patch/01-extract-jars.sh --tree out \
  && bash hw/framework-patch/02-patch-services.sh --tree out --apply \
  && bash hw/framework-patch/03-patch-framework.sh --tree out --apply \
  && bash hw/framework-patch/04-verify.sh --tree out
```

`out` is the extracted tree: the jars are read and written in
`out/system/framework/`. With an image alone, replace the first line by
`01-extract-jars.sh --image out/system.img --out out/framework` and pass `--jar`
to steps 2 and 3.

### What the script shows on success

```
services.jar   <taille> o  sha256 <début>…<fin>  classesN.dex  Lcom/android/server/display/LogicalDisplayMapper;
framework.jar  <taille> o  sha256 <début>…<fin>  classes3.dex  Landroid/os/vibrator/PrebakedSegment;
PATCHÉ   LogicalDisplayMapper.updateLogicalDisplaysLocked()V (classesN.dex)
PATCHÉ   PrebakedSegment.getEffectId()I (classes3.dex)
surcharges: intactes (comparées à la sauvegarde de out/.framework-patch/backup)
FRAMEWORK-PATCH: OK - 2 jarres patchés, prêts pour la reconstruction de l'image.
```

`classes3.dex` is the measured value for `framework.jar` (BOOT-PATCHES §4.5). For
`services.jar`, the DEX that **defines** the class was not measured: the script
shows it, it does not guess it. The other DEX of the jar can name the class
without defining it; they are skipped, on `class_defs` and not on the presence of
the string alone.

The last line commits: `OK` means that both methods carry the new body and that
the overloads did not move. On failure, the same line says `NON`, and the script
exits with code 1.

Exit codes: `0` everything is right, `1` a check failed, `2` wrong use or missing
file.

## 7. What the check proves, and what it does not prove

Proven, to the byte:

| Point | How |
|---|---|
| the target method is the right one | exact name + signature, no approximate search |
| the body is written | the leading instructions are compared, the rest must be `nop` |
| the DEX is sound | checksum and SHA-1 computed again, DEX read again after the write |
| the jar is sound | `unzip -t`, same number of entries, DEX read again from the jar |
| the overloads did not move | SHA-256 of the `code_item` of `(I)V` and `(IZ)V`, before and after |
| the rollback is exact | `--revert` gives a file identical to the original |

Not proven, and that needs the phone:

| Point | Why |
|---|---|
| that the framework loads the patched jar | signature, `verity` and `dexopt` decide at run time |
| that `updateLogicalDisplaysLocked()V` is the cause of the reboot | the method exists and the patch installs; the effect on the screen remains to be measured |
| that `getEffectId()I` is the cause of the vibration that lasts | the method exists and two callers read it; the effect on the finger remains to be measured |
| that the generic effect works on the Samsung HAL | depends on the `VibratorInfo` of the `vendor` |

## 8. What stays uncertain

| Point | Why it is not settled |
|---|---|
| Is the patch enough to stabilise the display? | The described symptom ("reboot after the animation") comes from a published port, not from a measurement here. |
| The vibration after the patch | The vivo effect is lost: the vibration becomes the generic effect. Remains to see whether the Samsung HAL accepts it. |
| `VibratorController` fallback | If the vivo effect goes through `VibrationEffect$VendorEffect` and not through `PrebakedSegment`, the target would be `VibratorController.on(JJLandroid/os/VibrationEffect$VendorEffect;)J`, in `return 0` (`long`). Not implemented: two writers on `services.jar` break a port. |
| Another OTA version | A different size or hash is reported by `01-extract-jars.sh`. With `--strict`, it is an error. The scripts do not guess. |
| `ExtPrebakedSegment` | It inherits from `PrebakedSegment`: the patched `getEffectId` covers it. No other patch is needed, and none is made. |
