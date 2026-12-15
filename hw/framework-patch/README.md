# `hw/framework-patch/`: the two jar patches

This folder extracts the two jars from vivo `/system/framework`, writes one patch into each, and verifies the result. It does not touch `ci/`, `hw/boot/`, `hw/vivo/`, or `.github/workflows/build.yml`.

The reasoning, measurements and hashes are in [docs/FRAMEWORK-PATCH.md](../../docs/FRAMEWORK-PATCH.md).

**The patched jars are not in the repository.** `services.jar` is 38 MB and `framework.jar` is 55 MB. The build recreates them from the vivo image with these scripts. See section 4 of that document.

## The four steps

| Step | Script | Action | Undo |
|---|---|---|---|
| 1 | `01-extract-jars.sh` | extracts `services.jar` and `framework.jar` from `/system/framework` (EROFS image, lz4hc per file) | `--force` to redo |
| 2 | `02-patch-services.sh` | `LogicalDisplayMapper.updateLogicalDisplaysLocked()V` -> `return-void` | `--revert` |
| 3 | `03-patch-framework.sh` | `PrebakedSegment.getEffectId()I` -> `const/4 v0, 0x0` + `return v0` | `--revert` |
| 4 | `04-verify.sh` | modifies nothing; refuses an unpatched tree | — |
| — | `selftest.sh` | tests the chain on a test DEX | — |

Each script is a dry run by default. `--apply` writes. `--revert` restores the original jar byte for byte from the backup.

The files are committed with mode 644. Run them with `bash hw/framework-patch/<script>.sh`, not with `./<script>.sh`.

## Usage

```sh
# 1. extract the two jars into the extracted tree
bash hw/framework-patch/01-extract-jars.sh --tree out

# or from a single image
bash hw/framework-patch/01-extract-jars.sh --image out/system.img --out out/framework
# and for an image inside a super.img
bash hw/framework-patch/01-extract-jars.sh --image super.img --offset 1048576 --out jars

# 2. and 3. patch, then check
bash hw/framework-patch/02-patch-services.sh --tree out --apply
bash hw/framework-patch/03-patch-framework.sh --tree out --apply
bash hw/framework-patch/04-verify.sh --tree out

# revert
bash hw/framework-patch/03-patch-framework.sh --tree out --revert
bash hw/framework-patch/02-patch-services.sh --tree out --revert

# test the tools without any ROM jar
bash hw/framework-patch/selftest.sh
```

`--jar <services.jar|framework.jar>` replaces `--tree` when working on a single file.

## Build command

```sh
bash hw/framework-patch/01-extract-jars.sh --tree out \
  && bash hw/framework-patch/02-patch-services.sh --tree out --apply \
  && bash hw/framework-patch/03-patch-framework.sh --tree out --apply \
  && bash hw/framework-patch/04-verify.sh --tree out
```

Expected output on success (the last line is the result that matters). The `classes*.dex` number comes from the jar and is not known in advance; `classes3.dex` is the measured value for `framework.jar`:

```
PATCHÉ   LogicalDisplayMapper.updateLogicalDisplaysLocked()V (classesN.dex)
PATCHÉ   PrebakedSegment.getEffectId()I (classes3.dex)
surcharges: intactes (comparées à la sauvegarde de out/.framework-patch/backup)
FRAMEWORK-PATCH: OK - 2 jarres patchés, prêts pour la reconstruction de l'image.
```

`04-verify.sh` exits 1 if either jar is not patched, or if an overload changed. The last line then says `FRAMEWORK-PATCH: NON`.

## How the patch is written

The DEX is not decompiled. `lib/dexpatch.py` finds the class, then the method by its name **and** exact signature, and rewrites its instructions in place:

- the new instruction sequence goes at the start of the method;
- the rest of the method becomes `nop` (`0x0000`);
- `insns_size` does not change, so no file offset moves;
- the adler32 checksum and SHA-1 signature of the DEX header are recomputed.

The padding `nop` is also the proof: `04-verify.sh` requires the new instruction at the start and `nop` after it. An original jar therefore always fails.

Full chain before the jar is replaced:

1. The DEX containing the class is found (`classes*.dex`).
2. The method is selected by name and signature; `(I)V` and `(IZ)V` are never candidates.
3. The body is written, checksums are recomputed, and the DEX is read back.
4. The jar is rebuilt, passes `unzip -t`, and keeps its entry count.
5. The DEX is read again **from the rebuilt jar** and rechecked.
6. The `(I)V` and `(IZ)V` overloads are compared before and after; if they changed, the patch is refused.
7. Only then is the file replaced, and both SHA-256 values are recorded.

No Java tool is needed: `python3`, `unzip`, `zip`.

## State and revert

The state folder is `<tree>/.framework-patch/` (or `work/framework-patch/` with `--jar` alone):

| Path | Content |
|---|---|
| `applied.tsv` | one line per patched jar: path, target, SHA-256 before and after, backup |
| `backup/` | the original jar, unchanged |
| `work/` | workspace, deleted at the end of each step |

`.framework-patch/` is at the root of the tree, not in `system/`. The image build does not see it. Do not copy it into the zip.

`--revert` restores from `backup/` and deletes the state line. `02` restores only `services.jar`; `03` restores only `framework.jar`.

## Selftest

`selftest.sh` builds a real 824-byte DEX 035 with `lib/mkdex.py`: `LogicalDisplayMapper` with its three overloads `()V`, `(I)V` and `(IZ)V`, and `PrebakedSegment` with `getEffectId()I` and a witness method. It makes two jars of three entries each, applies the patches, and checks 30 points: `01` on an extracted tree (and its `--strict`), refusal before patch, acceptance after, selection of `classes2.dex`, intact overloads, a second `--apply` with no effect, entry count, an intact non-DEX entry, and `--revert` identical to the original.

Each test jar also carries a `classes.dex` that **names** the class without defining it (`mkdex.py --refs`). This matches a real jar: one DEX defines the class; the others only reference it. The patch must select `classes2.dex` and leave that `classes.dex` intact; the test checks this.

Final line on success: `SELFTEST: OK - 30 contrôles passés`.

The selftest does not cover the `dump.erofs` / `fsck.erofs` path of `01` (these tools are not installed on the machine that wrote the scripts) or a real vivo jar. `01` was tested only on an extracted tree.

## Limits

- The scripts do not rebuild the image. Run `mkfs.erofs -zlz4hc` as for any other file in the tree.
- The scripts do not prove that the vivo framework loads the patched jar. Signature, `verity`, `dexopt` and boot are visible only on the phone.
- The scripts do not silently patch a jar from another OTA version. A different size or hash is reported, and `--strict` makes it an error.
- The scripts do not touch other classes. `VibratorController` is not modified, and `getEffectId` does not exist there (see the document).
