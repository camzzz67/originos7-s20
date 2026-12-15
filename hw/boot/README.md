# `hw/boot/` — boot kit

Tools and targets for booting the vivo system on the Samsung `x1s` vendor. The
analysis, sources and limits are in
[docs/BOOT-PATCHES.md](../../docs/BOOT-PATCHES.md).

**Nothing here has been tested on an S20.** The scripts ran on a test tree and
on a small DEX built for the tests. No phone booted with this kit.

## Order

| Order | Script | What it changes | Undo |
|---|---|---|---|
| 1 | `01-boot-triplet.sh` | `system/bin/init`, `system/lib64/libfs_mgr.so`, `system/lib64/libfs_mgr_binder.so` | `--revert` |
| 2 | `02-vivo-services.sh` | removes the packages in `targets/vivo-services.tsv` | `--revert` |
| 3 | `03-framework-smali.sh` | `services.jar`: `LogicalDisplayMapper`; `framework.jar`: `PrebakedSegment.getEffectId` | `--revert` |
| 4 | `04-radio-ims.sh` | radio VINTF matrix, then the patched IMS APK when supplied | `--revert` |
| — | `verify-boot-kit.sh` | changes nothing | — |

Every script is in dry-run mode by default. `--apply` is required to write.
`--revert` restores the original files and removes its state lines.

The files in this folder are stored with mode 644. Run them with
`bash hw/boot/<script>.sh`, not `./<script>.sh`.

## Usage

```sh
# 1. replace the boot triplet (inspect first, then one file per trial)
bash hw/boot/01-boot-triplet.sh --tree out --source /path/to/base-x1s
bash hw/boot/01-boot-triplet.sh --tree out --source /path/to/base-x1s --only init --apply
bash hw/boot/01-boot-triplet.sh --tree out --only init --revert

# 2. remove the service that loops
bash hw/boot/02-vivo-services.sh --tree out --apply

# 3. patch the framework (baksmali and smali required)
export BAKSMALI=/path/to/baksmali.jar
export SMALI=/path/to/smali.jar
# list candidate methods before choosing
bash hw/boot/03-framework-smali.sh --tree out --target display --list-candidates
bash hw/boot/03-framework-smali.sh --tree out --target display --apply
bash hw/boot/03-framework-smali.sh --tree out --target vibration --apply

# 4. radio and IMS
bash hw/boot/04-radio-ims.sh --tree out --apply

# check without writing
bash hw/boot/verify-boot-kit.sh --tree out
```

`01` inspects each file before replacing it: architecture, type, `SONAME`,
required libraries, Android marker and the SDK of both `build.prop` files.
Verdicts are `COMPATIBLE`, `DOUTEUX` and `INCOMPATIBLE`. `DOUTEUX` requires
`--accept-risky`. `INCOMPATIBLE` is never installed. If no file is
`COMPATIBLE`, the script writes nothing.

`03` does not guess a method. Without `--method`, it uses the single candidate
method or stops with the list and signatures. `--list-candidates` prints that
list without changing anything.

`03` requires `java`, `baksmali` and `smali`. Get the jars from
<https://github.com/baksmali/smali/releases>
(`baksmali-*-fat-release.jar` and `smali-*-fat-release.jar`), or pass
`--baksmali <jar>` and `--smali <jar>`.

## State and revert

The scripts write state to `<tree>/.boot-kit/`:

| Path | Content |
|---|---|
| `applied.tsv` | one line per action, with SHA-256 hashes |
| `backup/` | original files at the same relative paths |
| `work/` | smali workspace, removable |

`--revert` restores from `backup/`. Patch 5 targets `services.jar`; patch 6
targets `framework.jar`. Reverting a target restores only its jar and removes
only its own state lines.

With `01 --only <file> --revert`, only that file is reverted; the other lines
stay. Use this for file-by-file trials.

`.boot-kit/` is working state. It must not enter the final image. `ci/`
rebuilds images from the tree files, not from this folder.

## What the kit does not do

- It does not build the zip, flash anything or modify `ci/`.
- It does not prove that the three boot files are compatible with Android 17.
  See section 3 of `docs/BOOT-PATCHES.md`.
- It does not bind IMS to the framework. `config_ims_mmtel_package` is in
  `Telephony.apk`, and the vivo package name must be read on the phone.
- It does not fix SELinux. An extracted tree loses labels; mount the image to
  check them.

## Rules

- Do not write "boots" before a real boot on SM-G980F or SM-G981B.
- Do not apply two patches without a reboot between them.
- Do not run `--revert` on a tree where files were changed afterwards.
  `verify-boot-kit.sh` reports this first.
- A `DOUTEUX` file accepted with `--accept-risky` is not proof. Record the
  verdict and reason in the build report.
