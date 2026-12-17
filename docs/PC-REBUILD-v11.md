# PC rebuild recipe: full v11 ROM on Matt's PC

Date: 2026-12-17. This page is the step-by-step recipe for the full v11 rebuild
that could not run on the cloud disk. It was validated at blank on synthetic
fixtures only: no real image, no phone, no flash and no rebuild of a real image
was used. The fixes, checks and unverified points are listed at the end.

The v11 plan in [STATE.md](STATE.md) §3.1 stays the reference for the decision.
This page gives the exact commands, the order, the expected output of each
command, the disk space at each step and the known pitfalls.

## 0. What the rebuild changes

Starting point: the v10 build tree `<tree>` (the flat root that holds `system/`,
`vendor/` and `product/`; on this project it was `work/rebuild`), the v10
`out/` images and `work/art/dtbo.img`.

Changes made by v11:

1. 22 vivo `.rc` files in `<tree>/system/etc/init` become `.rc.off`:
   `hw/vivo/targets/services-off.tsv`. This includes `vspflinger.rc`, `vspr.rc`
   and `dcdiming.rc`.
2. The health HAL path is completed on the tree: vendor rc and VINTF fragment
   when missing, and the system HIDL client jar
   `system/framework/android.hardware.health-V2.0-java.jar` from the file given
   with `--health-jar`.
3. `out/system.img` and `out/vendor.img` are rebuilt with pinned erofs-utils
   1.8.1 and `-E legacy-compress`.
4. `out/super.img` is rebuilt from the five images.
5. The zip is packed with `out/boot-v11.img` (44,883,968 bytes, SHA-256
   `8174b3d539e877defeb94b1dca3b8ca67012abe938bd8f05ac7df3d02647a591`), never
   with the v10 boot (`89fbedd6…`).

`product.img`, `system_ext.img` and `odm.img` are not modified by v11. They
stay the v10 images.

## 1. Prerequisites and input checks

Run every command from the repository root. Relative paths in `ci/` scripts
(`out/`, `work/`, `reports/`, `tools/`) are resolved from the current
directory.

### 1.1 Disk

The 12 GiB figure of the first plan is **not enough** for `ci/build12.sh`. That
script copies `super.img` from `out/super.img` to `out/pkg/super.img`, then
writes `out/OriginOS7-S20.zip`, while the five images and the tree are still on
disk.

Measured sizes of v10 give the peak:

| Item on disk at the same time | Size |
|---|---:|
| Five images in `out/` (sum of v10 partitions) | about 9.37 GB (8.7 GiB) |
| `out/super.img` | 9.437 GB (8.8 GiB) |
| `out/pkg/super.img` copy (created by `ci/build12.sh`) | 9.437 GB (8.8 GiB) |
| `out/OriginOS7-S20.zip` (v10 size) | 5.815 GB (5.4 GiB) |
| `work/rebuild` tree (`system/`, `vendor/`, `product/`) | about 8.8 GB (8.2 GiB) |

Peak during `ci/build12.sh`: about **42.5 GB (39.6 GiB)**, before logs and
temporary files. Start with **at least 45 GiB free** (`df -BG .`). Keep room
for the v10 zip backup if you keep one. `out/pkg` stays after a successful
build; remove it after the build (`rm -rf out/pkg`) to get about 8.8 GiB back.

Space per step, in addition to what is already on disk:

| Step | Additional space | What is written |
|---|---:|---|
| 1. `ci/erofs-pin.sh` | under 100 MiB (temporary in `/tmp`) | probe image; tarball only if it builds 1.8.1 |
| 2. vivo services | none | renames only (optional packages backup if `--with-packages`) |
| 3. `health_fix.py` | under 5 MiB | rc, VINTF fragment, jar, state file |
| 4. repack `system.img`, `vendor.img` | about 1–2 GiB headroom | same output paths, truncated and rewritten |
| 5. `ci/make-super.sh` | up to about 18 GiB peak, 8.8 GiB kept | padded copies in `work/super/` (removed after), then `out/super.img` |
| 6. `ci/build12.sh` | up to about 23 GiB | `out/pkg/` copy (8.8 GiB) and `out/OriginOS7-S20.zip` (about 5.8 GB); `out/super.img` already present |
| 7. `ci/images-fit.sh` | none | report text |
| 8. audits and preflight | a few GiB of `super.img` read, no large copy | reports and temporary files under `/tmp` |
| 9. streaming verification | none | reads the URL by HTTP ranges |

### 1.2 Tools

```sh
command -v python3 zip unzip sha256sum sudo awk od
command -v mkfs.erofs dump.erofs fsck.erofs lpmake lpdumps lpunpack
```

- `lpmake`, `lpdumps` and `lpunpack` must be in `PATH`, or `LPM`/`LPD` must
  name them. `ci/make-super.sh` now takes `lpmake` from `PATH` first, then
  `assets/lpmake`, then its test double `ci/rehearse/bin/lpmake`. Check the
  printed `lpmake tool:` line; it must not name `ci/rehearse/bin/lpmake`.
- `mkfs.erofs` must be 1.8.1 with `--file-contexts`; step 1 pins it.
  `ci/erofs-pin.sh` installs `mkfs.erofs` and `fsck.erofs` in `/usr/bin` via
  `sudo ln -sf`; `dump.erofs` is installed in `/usr/local/bin` by
  `make install` and must be in `PATH`. `ci/build12.sh` calls `dump.erofs`
  directly; when it is missing the error says a file is not in `system.img`,
  which is misleading.
- `zip`, `unzip`, `python3`, `sha256sum`, `od` and `sudo` are required.
- `readelf` (binutils) is optional; preflight prints a WARN when absent.

### 1.3 Check the build tree layout

`<tree>` must be a **flat** build root. The v11 scripts expect this layout:

```text
<tree>/system/build.prop          (vivo SDK 37 fingerprint)
<tree>/system/etc/init/hw/init.rc
<tree>/system/etc/init/vdfs.rc
<tree>/system/etc/init/*.rc       (the 22 service files)
<tree>/system/etc/selinux/plat_file_contexts
<tree>/system/framework/services.jar
<tree>/vendor/etc/vintf/
<tree>/vendor/etc/selinux/vendor_file_contexts
<tree>/vendor/bin/hw/android.hardware.health@2.1-service-samsung
<tree>/product/...                (for preflight tree checks)
```

It is **not** the nested CI extraction `work/vivo/root/system/system`. Check
the tree before touching it:

```sh
TREE=${TREE:-$PWD/work/rebuild}
test -f "$TREE/system/build.prop" && grep -q '^ro.build.version.sdk=37$' "$TREE/system/build.prop"
test -f "$TREE/system/build.prop" && grep -q '^ro.system.build.fingerprint=vivo/' "$TREE/system/build.prop"
test -f "$TREE/system/etc/init/hw/init.rc" && test -f "$TREE/system/etc/init/vdfs.rc"
test -d "$TREE/vendor/etc/vintf" && test -d "$TREE/system/framework"
echo "TREE=$TREE"
```

If these tests fail, stop. `hw/vivo/neutralize-boot-services.sh` and
`hw/health/health_fix.py` also refuse or stop on a wrong tree; do not work
around them with a nested path.

### 1.4 Check the input files

```sh
ls -l out/system.img out/system_ext.img out/product.img out/vendor.img out/odm.img
stat -c '%s %n' out/boot-v11.img work/art/dtbo.img
sha256sum out/boot-v11.img work/art/dtbo.img
```

Expected:

- `out/boot-v11.img`: 44,883,968 bytes, SHA-256
  `8174b3d539e877defeb94b1dca3b8ca67012abe938bd8f05ac7df3d02647a591`.
- `work/art/dtbo.img`: 1,115,448 bytes, SHA-256
  `7200573f6001679357dce0c96c23714826f84f354ef5f4cd00704db50eebceea`.
- All five images non-empty. `out/system_ext.img` must exist: `ci/make-super.sh`
  rebuilds it only from the CI tree `work/vivo/root/system_ext`, not from
  `work/rebuild`. v11 does not change `system_ext`, so keep the v10 image.
- `out/OriginOS7-S20.zip` is deleted by `ci/build12.sh` before writing the new
  zip. Copy the v10 zip elsewhere first if you keep it.

The health jar is an external input: pass its real path with `--health-jar`.
The repository does not carry it. If it is absent and
`system/framework/*health*.jar` is missing, stop before `--apply`.

## 2. Step-by-step rebuild

### Step 1 — Pin erofs-utils 1.8.1

```sh
bash ci/erofs-pin.sh
```

Expected, exit code 0:

```text
- mkfs.erofs: /usr/local/bin/mkfs.erofs, version 1.8.1, sha256 <hex>
- source tarball: https://codeload.github.com/erofs/erofs-utils/tar.gz/refs/tags/v1.8.1, sha256 5dbf7b49...
- probe image: magic e2e1f5e0, feature_incompat 00000000
- OK: 1.8.1 writes layout 1, feature_incompat 0, with --file-contexts: what the 4.19 kernel mounts
```

If the script says `mkfs.erofs in PATH is not the pinned 1.8.1 with
--file-contexts`, it builds 1.8.1 from the pinned tarball; that needs network
and `sudo apt-get`. Refuse to continue if it ends with `ERROR:`. Then check:

```sh
mkfs.erofs --version | head -1
dump.erofs --version 2>/dev/null | head -1 || command -v dump.erofs
```

### Step 2 — Neutralise the 22 vivo services

```sh
bash hw/vivo/neutralize-boot-services.sh --tree "$TREE" --check
bash hw/vivo/neutralize-boot-services.sh --tree "$TREE" --apply \
  --backup "$PWD/work/v11-backup-vivo"
```

`--check` is read only and exits 0. Expected counters:

```text
COMPTEURS
  fichiers .rc dans /system/etc/init : <N>
  dont neutralises (.rc.off)         : 0
  services de la liste actifs        : 22
  services de la liste neutralises   : 0

Rien n'a ete ecrit. --apply pour appliquer.
```

`--apply` renames 22 files and exits 0. Expected lines:

```text
neutralise: <rc> (<service>)        (22 lines)
services actifs de la liste: 0, neutralises: 22
fichiers .rc actifs: <N> (dont 22 en .rc.off)
applique: 22 changement(s). Sauvegarde: <backup path>
```

`--backup` keeps the backup outside the tree. Without it the backup is
`dirname($TREE)/vivo-off-$(basename $TREE)`, also outside the tree. The script
stops with exit 2 if a listed `.rc` is absent and not already `.rc.off`; with
exit 3 if `system/build.prop` is not the vivo SDK 37 fingerprint.

Check again after `--apply`: the same `--check` must report
`services de la liste actifs        : 0` and
`services de la liste neutralises   : 22`. Rollback is
`bash hw/vivo/neutralize-boot-services.sh --tree "$TREE" --revert --backup "$PWD/work/v11-backup-vivo"`.
Do not use `--with-packages` in this v11 recipe: the v11 plan disables the 22
services, and the package list changes `system.img` more.

`hw/vivo/display-services-off.sh` is the two-file display-only alternative
(`vspflinger.rc`, `vspr.rc`). Do not run both without a reason; if you run it
after the 22-service script it reports both as already neutralised.

### Step 3 — Check and apply the health fix

```sh
python3 hw/health/health_fix.py --tree "$TREE" --check
```

Exit code 3 means at least one half is missing; exit 0 means both halves are
already present. Read every line of `SYSTEM` and `VENDOR`:

- `vendor_binary` absent -> `BLOCKED`; stop. The binary belongs to the vendor
  image/tree and this tool does not invent it.
- `services.jar` lines: note whether `HealthServiceWrapperHidl` is `present` or
  `ABSENT`. If it is `ABSENT`, the HIDL jar alone is not proven enough; the
  documented alternative is an AIDL health service in `system_ext` (see
  [BOOT-DIAG.md](BOOT-DIAG.md) §17.4). Stop and review before publishing v11.

Apply with the jar path:

```sh
JAR=/absolute/path/to/android.hardware.health-V2.0-java.jar
python3 hw/health/health_fix.py --tree "$TREE" --apply --health-jar "$JAR"
```

Expected, exit code 0:

- `health jar verified: <N> dex match(es), e.g. ...` when the jar is installed;
- `wrote: <tree>/vendor/etc/init/android.hardware.health@2.1-service-samsung.rc`
  and/or `wrote: <tree>/vendor/etc/vintf/manifest/android.hardware.health@2.1-samsung.xml`
  when each is missing;
- `wrote: <tree>/system/framework/android.hardware.health-V2.0-java.jar`
  when the jar was missing;
- `state: <tree>/.health-fix/state.json`;
- final verdict `OK: vendor health binary + rc + VINTF and system HIDL client
  jar are present. Runtime start is still phone-only.`

The tool never overwrites an existing file; if it stops with `refusing to
overwrite`, inspect the existing file and do not replace it blindly. `--check`
must exit 0 after `--apply`. The default state directory is `<tree>/.health-fix`
(outside `system/` and `vendor/`, so it is not packed). Rollback uses the same
tree (or the same `--state`):
`python3 hw/health/health_fix.py --tree "$TREE" --revert`.

### Step 4 — Repack `system.img` and `vendor.img`

The renames and health files are in the trees; the images must be rebuilt
before `super.img`. These are the v10 build options of
[REBASE-BUILD.md](REBASE-BUILD.md) §3.6:

```sh
sudo mkfs.erofs -zlz4hc,12 -E legacy-compress -T 0 --all-root \
  --mount-point=/system \
  --file-contexts="$TREE/system/etc/selinux/plat_file_contexts" \
  out/system.img "$TREE/system"

sudo mkfs.erofs -zlz4hc,12 -E legacy-compress -T 0 --all-root \
  --mount-point=/vendor \
  --file-contexts="$TREE/vendor/etc/selinux/vendor_file_contexts" \
  out/vendor.img "$TREE/vendor"
```

Both commands must exit 0. Check the format of each image (magic at offset
1024, `feature_incompat` at offset 1104) and read it with `fsck.erofs`:

```sh
for p in system vendor; do
  printf '%s magic=' "$p"; od -An -tx1 -j1024 -N4 "out/$p.img" | tr -d ' \n'; echo
  printf '%s feature_incompat=' "$p"; od -An -tx4 -j1104 -N4 "out/$p.img" | tr -d ' \n'; echo
  fsck.erofs "out/$p.img" >/dev/null || echo "FSCK FAILED $p"
done
```

Expected for both: `magic=e2e1f5e0`, `feature_incompat=00000000`, and
`fsck.erofs` exit 0. A non-zero `feature_incompat` means mkfs.erofs 1.9 or
newer wrote a 5.4 layout; the 4.19 kernel cannot mount it. Stop and rerun
step 1.

Check the size margin before `super.img`:

```sh
python3 - <<'PY'
import os
r = lambda p: (os.path.getsize(p) + 1048575) // 1048576 * 1048576
parts = "system system_ext product vendor odm".split()
sizes = {p: r("out/%s.img" % p) for p in parts}
total = sum(sizes.values())
limit = 9437184000 - 4 * 1048576       # group_basic maximum on the S20
print(sizes)
print("rounded sum", total, "group margin left", limit - total)
assert total <= limit, "the five rounded images do not fit group_basic"
PY
```

The five rounded images must fit the group maximum (9,432,989,696 bytes =
device less 4 MiB). In v10 the group margin was about 62 MiB; the v11 changes
are small, but a repack with different options can grow an image by more.
`ci/make-super.sh` recomputes each partition size from the actual image rounded
to 1 MiB; capacities in the v10 table are not fixed limits.

Sanity check on the changes inside the image (optional but useful):

```sh
dump.erofs --path=/etc/init/vspflinger.rc.off out/system.img | head -3
dump.erofs --path=/etc/init/vspflinger.rc out/system.img | head -3
dump.erofs --path=/framework/android.hardware.health-V2.0-java.jar out/system.img | head -3
dump.erofs --path=/etc/vintf/manifest/android.hardware.health@2.1-samsung.xml out/vendor.img | head -3
```

The `.rc.off` and the jar must show a `Size:` line; the old
`/etc/init/vspflinger.rc` must not.

### Step 5 — Build `super.img`

Dry run first (writes nothing, calls no lpmake):

```sh
bash ci/make-super.sh --dry-run
```

Expected, exit code 0:

```text
DRY-RUN: no file written, no lpmake call
device super 9437184000 bytes
group group_basic maximum <group max: 9,432,989,696> bytes
partitions 5
  system <bytes> bytes group group_basic
  system_ext <bytes> bytes group group_basic
  product <bytes> bytes group group_basic
  vendor <bytes> bytes group group_basic
  odm <bytes> bytes group group_basic
sum <bytes> bytes, limit 9437184000 bytes, free <bytes> bytes
```

The script prints the group maximum as a raw integer on that line; it is
9,432,989,696 bytes here.

If `sum` exceeds the limit the script exits 7. Then build:

```sh
bash ci/make-super.sh
```

Expected, exit code 0 (the `lpmake tool:` path must be the real tool, never
`ci/rehearse/bin/lpmake`):

```text
lpmake tool: /usr/local/bin/lpmake
lpmake: device 9437184000, group group_basic, 5 partitions, <sum> bytes of data
table read with /usr/local/bin/lpdumps
table checked with tools/super/lp-read.py
SUPER 9437184000 <sha256>
device 9437184000 bytes, image 9437184000 bytes, 0 MiB free
```

When no lpdump tool is installed, the `table read with ...` line is replaced by
`table reader: no lpdump tool in ci/rehearse/bin, assets/ or PATH; using
tools/super/lp-read.py`.

Check the image and table:

```sh
stat -c%s out/super.img        # 9437184000
python3 tools/super/lp-read.py out/super.img | sed -n '1,20p'
```

Expected: `image out/super.img: 9437184000 bytes`, `block device super:
9437184000 bytes`, one `group group_basic: flags 0, maximum <group max>` line,
five `partition <name> <bytes> bytes group group_basic ...` lines, and
`TABLE OK: 5 partition(s) at the expected sizes`. The table lists five
partitions, never `vendor_dlkm`. The padded copies in `work/super/` are removed
by the script at the end.

### Step 6 — Pack the zip with the v11 boot

```sh
ROM_VERSION=v11 KERNEL_BOOT=out/boot-v11.img bash ci/build12.sh
```

`ROM_VERSION=v11` is required: without it `FLASH-INFO.txt` says `VERSION=local`.
`KERNEL_BOOT` is relative to the repository root.

Expected, exit code 0:

```text
BOOT 44883968 61865984
IMAGE system.img <bytes> <sha256>
IMAGE system_ext.img <bytes> <sha256>
IMAGE product.img <bytes> <sha256>
IMAGE vendor.img <bytes> <sha256>
IMAGE odm.img <bytes> <sha256>
IMAGE boot.img 44883968 8174b3d539e877defeb94b1dca3b8ca67012abe938bd8f05ac7df3d02647a591
IMAGE dtbo.img 1115448 7200573f6001679357dce0c96c23714826f84f354ef5f4cd00704db50eebceea
SUPER 9437184000 9437184000
ZIPBUILT <abs>/out/OriginOS7-S20.zip <zip bytes>
```

The EROFS guard runs inside this step against `out/boot-v11.img` for
`system`, `system_ext`, `product` and `vendor` (`odm` is skipped: factory image
kept byte for byte). Any `ERROR:` line stops the zip. When it says
`cannot read the kernel config from ...`, the boot image has no readable
IKCONFIG; do not fake a config, use the real v11 boot.

Check the zip content:

```sh
unzip -p out/OriginOS7-S20.zip FLASH-INFO.txt | head -12
unzip -p out/OriginOS7-S20.zip boot.img | sha256sum
unzip -l out/OriginOS7-S20.zip
stat -c '%s %n' out/OriginOS7-S20.zip
sha256sum out/OriginOS7-S20.zip
md5sum out/OriginOS7-S20.zip
rm -rf out/pkg
```

Expected: `FORMAT=1`, `VERSION=v11`, `SUPER_PARTITION=9437184000`,
`SUPER_IMAGE=9437184000`, `GROUP_NAME=group_basic`, `GROUP_MAX=<group max>`,
`PARTITION_COUNT=5` and five `PARTITION <name> <bytes>` lines; the boot hash
inside the zip is `8174b3d5…`; `unzip -l` shows 13 entries (`super.img`,
`boot.img`, `dtbo.img`, `install-logical.sh`, `check-super.sh`,
`images.sha256`, `FLASH-INFO.txt`, `META-INF/` and its three subdirectories,
`update-binary`, `updater-script`). `rm -rf out/pkg` frees the staging copy made
by the script. Record the measured zip size, SHA-256 and MD5 for the docs and
the release.

### Step 7 — Fit check

```sh
bash ci/images-fit.sh
```

Run from the repository root: the script reads
`hw/partitions/device-layout.tsv` and `out/super.img`. Expected, exit code 0:

```text
- super.img: 9437184000 bytes, super partition 9437184000 bytes
- super.img fits: 0 MiB stay free on the partition
- information only: <name> is <bytes> bytes, the old table had <size> (fits)
- the installer writes this file in one pass: nothing has to be cut
FIT-IMAGES PASS: super.img 9437184000 bytes fits the super partition, 0 bytes free
```

The detail is also appended to `reports/last-run.md`. Exit 1 means
`super.img` is larger than 9,437,184,000 bytes; stop.

### Step 8 — Offline audits, preflight and verification

1. Deep audit:

```sh
bash tools/audit/audit-zip.sh --deep out/OriginOS7-S20.zip | tee reports/AUDIT-v11.txt
```

This reads the whole zip and streams `super.img` once. Expected: no `[REFUS]`
line, final line `VERDICT: PASS - <N> check(s) passed, <N> warning(s)`, exit
code 0. Exit 1 (`VERDICT: REFUS`) stops the publication.

2. Size consistency on the zip:

```sh
sh tools/docs/check-sizes.sh out/OriginOS7-S20.zip
```

Expected: `63 passed, 0 failed`, exit code 0. Without the zip argument the
script runs 58 checks and skips section 6.

3. Preflight with the v11 vendor baseline:

The tracked `tools/preflight/stock-images.conf` names the **factory** images
(`vendor` SHA-256 `1c08aef3…`, `odm` `3036ebe2…`). Since v10, the ROM uses the
rebuilt ColorOS vendor (`c9b92277…` in v10), and v11 rebuilds it again for the
health rc/VINTF. With the default conf, control C13 fails even for a correct
zip. Do not edit the tracked factory conf. Write the v11 baseline after the
repack and pass it with `--stock`:

```sh
printf 'vendor %s %s\nodm %s %s\n' \
  "$(stat -c%s out/vendor.img)" "$(sha256sum out/vendor.img | cut -d' ' -f1)" \
  "$(stat -c%s out/odm.img)" "$(sha256sum out/odm.img | cut -d' ' -f1)" \
  > work/v11-stock.conf

bash tools/preflight/preflight.sh out/OriginOS7-S20.zip \
  --tree "$TREE" --stock work/v11-stock.conf | tee reports/PREFLIGHT-v11.txt
```

Expected: the progress `scan ... / 8.29 Gio` for `super.img`, all blocking
controls `PASS`, `C13 PASS` with the v11 vendor and odm values, no `FAIL` line,
and exit code 0 (last line `PRÊT À FLASHER - ...`). If you pipe to `tee`, read
`${PIPESTATUS[0]}` or enable `set -o pipefail` so the script exit code is not
hidden. Non-blocking `WARN` lines are possible and do not stop the flash:

- `C07` / `C08`: `services.jar` / `framework.jar` patch state not recorded in
  `$TREE/.boot-kit/applied.tsv` (fixed earlier in the tree, or run
  `hw/boot/03-framework-smali.sh --tree "$TREE" --apply`);
- `C12`: no `rild` binary in the vendor tree (radio warning, not a boot stop);
- `C05`: `init`/`libfs_mgr.so` symbol comparison warning.

Do not ignore any `FAIL`. In particular `C14`/`C15` FAIL means the packed
`system.img` lacks the 30.0 mapping or VNDK 30 APEX; `C04`/`C06` FAIL means the
tree passed to `--tree` is not the flat build root or still holds
`Vivo3rdAlgoService`.

4. Optional full release check on the local zip (needs `fsck.erofs` and free
space for extraction; the blank validation did not run it):

```sh
bash tools/release/verify-zip.sh out/OriginOS7-S20.zip \
  --announced-size <zip bytes> --announced-sha256 <zip sha256>
```

### Step 9 — After upload: streaming verification

Upload `out/OriginOS7-S20.zip` to GoFile as one file, then verify the remote
copy in streaming mode. `docs/ZIP.txt` still holds the v10 numbers until the
docs are updated; pass the measured v11 values explicitly, or update the docs
first:

```sh
bash tools/release/verify-zip.sh --streaming <GoFile link> \
  --announced-size <zip bytes> --announced-sha256 <zip sha256> \
  --announced-md5 <zip md5>
```

Expected: exit code **3**, `VERDICT: PARTIAL`, every streaming check passed
(archive size/hash/MD5, entries, `super.img` table/extents/tail, `boot.img`,
`dtbo.img`, manifests, installer scripts). Exit code 1 is a refusal: stop.
Exit code 0 is not the normal result of streaming mode. The EROFS trees,
`check_content`, `check_libraries` and `check_properties` are skipped in
streaming mode and stay unverified without local extraction; write that limit
in `reports/VERIFY-v11.md`.

Then update `docs/ZIP.txt`, `docs/DOWNLOAD.md`
(`tools/release/update-docs.sh --size ... --sha256 ... --url ...`, plus the MD5
line and the v11 boot fields), `releases/RELEASE_NOTES.md`,
`reports/VERIFY-v11.md`, and publish release/tag `v11`. Keep v10 and
`boot-fix-v11` unchanged.

## 3. What was validated on synthetic fixtures, and what was fixed

Blank validation run on 2026-12-17 with throwaway fixtures under `/tmp` (all
removed after the run): fake vivo trees, fake health jar/zip, small images, a
small synthetic lint table and a fake zip. 58 checks passed after the fix.

Fixed in the repository:

- `ci/make-super.sh`: `lpmake` was looked up in the repository
  (`ci/rehearse/bin/lpmake`, the test double) **before** `PATH`. On a PC with
  the real `lpmake`, the script could still pack with the bench double. It now
  takes `lpmake` from `PATH` first, then `assets/lpmake`, then the double. It
  also refuses a five-partition sum above the group maximum before calling
  `lpmake`.
- Documentation of the tool order updated in `docs/PUBLISH-CHECKLIST.md` and
  the `ci/super-selftest.sh` comment.

Negative and positive fixture results:

| Script / step | Fixture tests | Result |
|---|---|---|
| `hw/vivo/neutralize-boot-services.sh` | 22-row vivo tree: `--check`, `--apply`, idempotent `--apply`, `--with-packages`, `--revert`, missing target (exit 2), wrong tree (exit 3), backup inside tree (exit 2) | pass |
| `hw/vivo/display-services-off.sh` | tree root, system-partition root, `--check`/`--apply`/`--revert`, absent rc, wrong tree | pass |
| `hw/health/health_fix.py` | `--check` (exit 3), apply without jar (exit 2), apply with synthetic jar, `--check` (exit 0), `--system/--vendor`, `--revert`, tampered file skipped, missing vendor binary `BLOCKED` | pass |
| `ci/make-super.sh` | PATH `lpmake` preferred over repo double, `--dry-run`, real table build with the double, `system_ext.img` rebuild path with fake sudo/mkfs and labels, oversize refusal (exit 7), bench `ci/super-selftest.sh` | pass |
| `ci/build12.sh` | full script in a sandbox with five tiny images, synthetic liblp table (device 9,437,184,000), fake boot with embedded kernel config, synthetic `dump.erofs`, real zip/unzip: `ROM_VERSION=v11`, `VERSION=v11` in `FLASH-INFO.txt`, missing `system_ext.img` (exit 1), missing boot (exit 1) | pass |
| `ci/images-fit.sh` | fit pass, oversize refusal (exit 1) | pass |
| `tools/docs/check-sizes.sh` | base tree (58 passed) and synthetic zip with v11-shaped `FLASH-INFO.txt`/`check-super.sh` (63 passed) | pass |
| `tools/preflight/preflight.sh` | existing `tools/preflight/selftest.sh` 19 ok, 0 failed; C13 uses the stock conf (`--stock`) and passes on the fixture baseline | pass |
| `tools/audit/audit-zip.sh`, `ci/vivo-neutralize.sh --selftest` | existing selftests | pass |

Other checks run: `bash -n` on every tracked `*.sh` (0 errors) and
`python3 -m py_compile` on every tracked `*.py` (0 errors).

## 4. What cannot be tested without the real images

These points stay unverified until Matt runs the commands above with the real
v10 tree, images and v11 boot:

- `ci/erofs-pin.sh` building or accepting 1.8.1 on Matt's PC, and `dump.erofs`
  being present in `PATH`.
- The real `--check` of the 22 vivo services on the v10 tree (the fixture had
  22 rows; the v10 tree is expected to have all 22 active), and the real
  `services.jar` health references and vendor health rc/VINTF state.
- `health_fix.py --apply` with the real `android.hardware.health-V2.0-java.jar`
  (validity and whether it matches the framework) and whether
  `HealthServiceWrapperHidl` is present.
- Real `mkfs.erofs 1.8.1` repacking of `system.img` and `vendor.img` (the
  validation had no mkfs.erofs and no images): resulting sizes, capacity and
  group margin, `fsck.erofs` / `dump.erofs` on the real images, and the real
  EROFS guard against `out/boot-v11.img` (including reading IKCONFIG from that
  boot).
- Real `lpmake`/`lpdumps` 9,437,184,000-byte `super.img`, the real table sizes
  and `group_basic` margin, disk peak (about 42.5 GB) and build time.
- Real `ci/build12.sh` zip size/hashes (the sandbox used a 64 KiB super
  image), real 13-entry listing and the real `out/boot-v11.img` hash inside
  the zip.
- Real `audit-zip.sh --deep`, `check-sizes.sh` with the real zip, full
  `preflight.sh --tree work/rebuild --stock work/v11-stock.conf` (controls
  C04–C15 on real image bytes), `verify-release.sh`, GoFile upload and
  streaming verification (network and GoFile API).
- Phone behavior. Nothing here proves that v11 boots or that a function works.
  The full-boot estimate stays 10–20 % (static only), and the phone test needs
  Matt's explicit agreement.
