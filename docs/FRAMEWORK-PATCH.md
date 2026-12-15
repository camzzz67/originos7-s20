# The two jar patches

State on 2026-12-13. The two patches cover only two jars of the vivo OriginOS 7 system (PD2609, Android 17, SDK 37). The measurements come from [BOOT-PATCHES.md](BOOT-PATCHES.md) §4.5 and §4.7, on the OTA of 2026-09-19. The jars are patched and checked outside the phone. The tools are in [`hw/framework-patch/`](../hw/framework-patch/README.md).

## 1. What changes

| # | File | Exact class and method | Before | After |
|---|---|---|---|---|
| 1 | `system/framework/services.jar` | `Lcom/android/server/display/LogicalDisplayMapper;` → `updateLogicalDisplaysLocked()V` | Recomputes the logical displays. | `return-void` at the first instruction. |
| 2 | `system/framework/framework.jar` | `Landroid/os/vibrator/PrebakedSegment;` → `getEffectId()I` | Returns the vivo effect identifier. | `const/4 v0, 0x0` then `return v0`. |

The overloads `updateLogicalDisplaysLocked(I)V` and `updateLogicalDisplaysLocked(IZ)V` take a difference mask. They stay intact, byte for byte.

## 2. The two jars, measured

| File | Bytes | SHA-256 | Source |
|---|---|---|---|
| `services.jar` | 38 433 461 | `92b124462bc0a177dda7e87ebcb400d2d87f64688b4a0efeb1ca1f48f05cf57a` | BOOT-PATCHES §4.7 |
| `framework.jar` | 55 040 417 | `ed41413d7ec4b8e43bfc9424a451dfc6d8922e4b5a4e35745129224ae600c29a` | BOOT-PATCHES §4.5 |

Both are zip files read by `unzip`, with `classes*.dex` entries. `services.jar` has four (`classes.dex` to `classes4.dex`). The files are stored in an EROFS image with lz4hc compression. `dump.erofs` or `fsck.erofs` is needed to extract them decompressed.

## 3. Why those two targets

### 3.1 `LogicalDisplayMapper`: five similar names

The class has five methods whose names refer to the display:

| # | Name and signature |
|---|---|
| 1 | `createNewLogicalDisplayLocked(…DisplayDevice;I)…LogicalDisplay;` |
| 2 | `updateLogicalDisplaysLocked(I)V` |
| 3 | `updateLogicalDisplaysLocked(IZ)V` |
| 4 | `updateLogicalDisplays()V` |
| 5 | `updateLogicalDisplaysLocked()V` |

The target is entry 5, the only one with no argument. A patch on `(I)V` or `(IZ)V` would cover another call path. The tools therefore search on both the name and the `()V` signature.

### 3.2 `getEffectId`: the right class, and a false name

`getEffectId` does not exist in `VibratorController`. The string is absent from `classes.dex`, `classes2.dex` and `classes4.dex` of `services.jar`. The only `getEffectId` in `classes3.dex` belongs to:

- `Landroid/os/vibrator/PrebakedSegment;` → `getEffectId()I`;
- `Landroid/os/vibrator/ExtPrebakedSegment;`, which inherits from the first.

`VibratorController.on(JJLandroid/os/vibrator/PrebakedSegment;)J` calls it (`VibratorController.smali`, line 900), converts the result to a `long` and sends it to the HAL. Patching the method covers the two measured callers: `VibratorController.on(…PrebakedSegment)J` and `PerformPrebakedVibratorStep`. Patching one caller would cover only one.

The spelling `PreakedSegment` is false; it lacks the `b` of `Prebaked`. That string exists in no DEX of the two jars. A script that searches for it finds nothing, and a patch using it never applies. The only spelling that exists is `PrebakedSegment`. The script of that folder refuses to work on another class.

The method signature is `()I`, not `()J`: the identifier is an `int`, converted later by `int-to-long`.

## 4. What is not in the repository

The two patched jars are not published. `services.jar` is 32 MiB and `framework.jar` 48 MiB (38 433 461 and 55 040 417 bytes). The repository keeps the text: scripts, hashes and this document. The build makes the jars again with `hw/framework-patch/`, from the extracted vivo image.

A build tree must run the scripts. A tree that holds the original jars is not patched, and `04-verify.sh` reports it.

## 5. The tools

| File | Role |
|---|---|
| `01-extract-jars.sh` | Extracts the two jars from `/system/framework` (EROFS image or extracted tree). |
| `02-patch-services.sh` | Patch 1: `return-void`. |
| `03-patch-framework.sh` | Patch 2: `const/4 v0, 0x0 ; return v0`. |
| `04-verify.sh` | Changes nothing; refuses an unpatched tree. |
| `selftest.sh` | Proves the chain on a test DEX of 824 bytes, plus a DEX that only names the class. |
| `lib/dexpatch.py` | Reads and rewrites one method in a DEX without Java. |
| `lib/mkdex.py` | Builds the test DEX (selftest only). |

`lib/dexpatch.py` uses only the Python 3 standard library. It needs no `baksmali`, `smali` or `java`.

`selftest.sh` proves 30 points on two test jars: `01` on an extracted tree, refusal of an unpatched tree, choice of the right DEX, intact overloads, a second `--apply` with no effect, and `--revert` to the byte. The last line is `SELFTEST: OK - 30 contrôles passés`. The `dump.erofs` path of `01` was not run: `erofs-utils` is not installed on the writing machine, and the 9.8 GB `system` image does not fit there. Only the extracted-tree path was proven.

The patch is written in place. The new instruction goes at the start of the method. The rest of the method becomes `nop`, `insns_size` does not change, and the DEX header is sealed again (adler32 + SHA-1). No offset moves. The new instruction at the head and `nop` after it make the patch checkable: an original jar always fails and a patched jar always passes.

## 6. The build command

```sh
bash hw/framework-patch/01-extract-jars.sh --tree out \
  && bash hw/framework-patch/02-patch-services.sh --tree out --apply \
  && bash hw/framework-patch/03-patch-framework.sh --tree out --apply \
  && bash hw/framework-patch/04-verify.sh --tree out
```

`out` is the extracted tree. The jars are read and written in `out/system/framework/`. With an image alone, replace the first line with `01-extract-jars.sh --image out/system.img --out out/framework` and pass `--jar` to steps 2 and 3.

### What the script shows on success

```
services.jar   <taille> o  sha256 <début>…<fin>  classesN.dex  Lcom/android/server/display/LogicalDisplayMapper;
framework.jar  <taille> o  sha256 <début>…<fin>  classes3.dex  Landroid/os/vibrator/PrebakedSegment;
PATCHÉ   LogicalDisplayMapper.updateLogicalDisplaysLocked()V (classesN.dex)
PATCHÉ   PrebakedSegment.getEffectId()I (classes3.dex)
surcharges: intactes (comparées à la sauvegarde de out/.framework-patch/backup)
FRAMEWORK-PATCH: OK - 2 jarres patchés, prêts pour la reconstruction de l'image.
```

`classes3.dex` is the measured value for `framework.jar` (BOOT-PATCHES §4.5). For `services.jar`, the DEX that defines the class was not measured. The script displays it and does not guess it. Other DEX files can name the class without defining it; they are skipped based on `class_defs`, not on the string alone.

The last line is authoritative: `OK` means both methods carry the new body and the overloads did not move. On failure the same line says `NON`, and the script exits with code 1.

Exit codes: `0` everything is correct; `1` a check failed; `2` wrong use or missing file.

## 7. What the check proves and does not prove

Proven to the byte:

| Point | How |
|---|---|
| The target method is the right one. | Exact name and signature; no approximate search. |
| The body is written. | The leading instructions are compared; the rest must be `nop`. |
| The DEX is sound. | Checksum and SHA-1 are recomputed, and the DEX is read again after the write. |
| The jar is sound. | `unzip -t`, same entry count, DEX read again from the jar. |
| The overloads did not move. | SHA-256 of the `code_item` of `(I)V` and `(IZ)V`, before and after. |
| The rollback is exact. | `--revert` gives a file identical to the original. |

Not proven; these points need the phone:

| Point | Why |
|---|---|
| The framework loads the patched jar. | Signature, `verity` and `dexopt` decide at run time. |
| `updateLogicalDisplaysLocked()V` causes the reboot. | The method exists and the patch installs; the effect on the screen remains to be measured. |
| `getEffectId()I` causes the vibration that lasts. | The method exists and two callers read it; the effect on the finger remains to be measured. |
| The generic effect works on the Samsung HAL. | It depends on the `VibratorInfo` of the `vendor`. |

## 8. What stays uncertain

| Point | Why it is not settled |
|---|---|
| Is the patch enough to stabilise the display? | The described symptom ("reboot after the animation") comes from a published port, not from a measurement here. |
| The vibration after the patch | The vivo effect is lost; the vibration becomes the generic effect. Whether the Samsung HAL accepts it remains to be seen. |
| `VibratorController` fallback | If the vivo effect goes through `VibrationEffect$VendorEffect` and not through `PrebakedSegment`, the target would be `VibratorController.on(JJLandroid/os/VibrationEffect$VendorEffect;)J`, with `return 0` (`long`). Not implemented: two writers on `services.jar` break a port. |
| Another OTA version | A different size or hash is reported by `01-extract-jars.sh`. With `--strict` it is an error. The scripts do not guess. |
| `ExtPrebakedSegment` | It inherits from `PrebakedSegment`; the patched `getEffectId` covers it. No other patch is needed or made. |
