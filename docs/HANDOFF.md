# Taking the project over: OriginOS 7 for Galaxy S20

Document for the agent who takes the work over on Matt's machine, with the phone
plugged in TWRP mode. Everything written here was measured or observed, and
every claim names the file or the command behind it.

## 1. The exact goal

An **OriginOS 7** ROM (vivo, Android 17), flashable on the Samsung Galaxy S20
`SM-G980F` / `SM-G981B` (codename `x1s`, Exynos 990).

The result Matt expects is simple:

1. he downloads **one file**;
2. he flashes it in TWRP;
3. he reboots;
4. he has Origin OS 7.

No gluing pieces together, no image to flash one by one.

Project constraints:

- repository: <https://github.com/camzzz67/originos7-s20>
- the whole repository is in English;
- branding: `Origin OS 7 for S20 by camzzz | TikTok: flobrg59`;
- `ro.product.model=S20`;
- supported models: **SM-G980F and SM-G981B only**, the script refuses the
  others;
- never write that a feature "works" without a real test on the device.

## 2. Real state on 12 December 2026

### Measured and checked

| Point | Value | Where it is checked |
|---|---|---|
| `system`, bloated down and rebuilt | 6 922 MiB | `reports/last-run.md` |
| `product`, rebuilt | 373 MiB | `reports/last-run.md` |
| `system_ext` (vivo stock image) | 341 MiB | `reports/last-run.md` |
| `vendor` (ArtisanROM) | 1 023 MiB | `reports/last-run.md` |
| `odm` (ArtisanROM) | less than 1 MiB | `reports/last-run.md` |
| Total of the partitions | 8 660 MiB | section 15 of the report |
| `super` budget of the S20 | 9 000 MiB (9 437 184 000 bytes) | measured (`blockdev`), `BOARD_SUPER_PARTITION_SIZE`; [PARTITIONS.md](PARTITIONS.md) |
| `super.img` built by `lpmake` | 9 000 MiB | section 15 of the report |
| SELinux labels on `system.img` | correct types | section 18 of the report |
| SELinux labels on `product.img` | check added on 12/12 | section 18 of the report |
| Single flashable zip | about 7.05 GiB | section 18 of the report |

Labels read by mounting with the kernel (`mount -t erofs -o loop,ro`) then
`getfattr`:

| File | Expected label | Found |
|---|---|---|
| `bin/app_process64` | `u:object_r:zygote_exec:s0` | yes |
| `bin/toybox` | `u:object_r:toolbox_exec:s0` | yes |
| `etc/selinux/plat_file_contexts` | `u:object_r:file_contexts_file:s0` | yes |
| `framework/framework.jar` | `u:object_r:system_file:s0` | yes |
| `build.prop` | `u:object_r:system_file:s0` | yes |

### What the build does not check

The device features: screen, touch, Wi-Fi, Bluetooth, mobile data, calls,
sound, camera, fingerprint, sensors, fast charging.

The behaviour of the zip in a real TWRP.

The cross-vendor port can fail further than the labels: camera HAL, IMS/VoLTE,
fingerprint, VINTF between the vivo `system` and the Samsung `vendor`.

That is why the pack carries a safety net (backup of `boot` + `dtbo`) and a
rollback procedure.

## 3. Repository tree

```
.github/workflows/build.yml   full build + release publication
assets/updater-script         TWRP script (edify): model check, backup,
                              update_dynamic_partitions, write of the 7 partitions
ci/build2.sh                  tools, OTA download, payload extraction,
                              extraction of the erofs trees, budget
ci/build4.sh                  overlay + props (branding, ro.product.model=S20)
ci/build6.sh                  first bloat removal pass on the vivo system
ci/build7.sh                  product bloat removal + product.img rebuild
                              (with SELinux labels since 12/12)
ci/build9.sh                  final bloat removal + system.img rebuild
                              with `mkfs.erofs --file-contexts`
ci/build12.sh                 system_ext.img, super.img, TWRP zip, completeness check
                              (sole owner of those three files)
ci/build13.sh                 proof of the labels by kernel mount, gofile upload
ci/debloat.txt                list of the vivo packages removed
ci/build14.sh                 workflow step, after build4.sh
ci/brand.sh                   branding, workflow step after build14.sh
ci/build15.sh                 factory vendor and odm of the x1s, from the base zip
ci/build16.sh                 boot/dtbo in work/art, SELinux mapping check
docs/INSTALL.md               installation and rollback
/docs/STATUS.md               what the build checks, step by step
docs/BUILD.md                 local build
docs/SOURCES.md               sources, sizes, tools, super budget
docs/PROMPTS.md               log of the successive requests
docs/HANDOFF.md               this document
odin/README.md                ArtisanROM Odin pack: content, link, flash
releases/README.md            index of the releases, links and sums
tools/README.md               inventory of the tools
reports/last-run.md           full report of the last build (sections 1 to 18)
reports/download.txt          3 lines: size, sha256, gofile link of the zip
README.md / .fr.md / .zh-CN.md  presentation EN / FR / ZH
releases/RELEASE_NOTES.md     release notes of v0.1.0-pre
releases/CHANGELOG.md         history
CONTRIBUTING.md, CREDITS.md   contributions, credits
```

The workflow calls, in this order:
`build2.sh -> build4.sh -> build14.sh -> build6.sh -> brand.sh -> build7.sh ->
build9.sh -> build15.sh -> build16.sh -> build12.sh -> build13.sh`.

Each file has a single owner, and that owner is called: `out/super.img` and
`out/system_ext.img` come from `build12.sh` alone, `out/vendor.img` and
`out/odm.img` from `build15.sh` alone. `ci/wiring-check.sh` fails if a script of
`ci/` is not called by any workflow.

`reports/last-run.md` is rewritten at the start of `build2.sh`, then each step
adds its section. It is the source of truth for the sizes and the labels.

## 4. Sources

| Source | Detail | Size |
|---|---|---|
| vivo X500 OTA | OriginOS 7 `PD2609`, build `17.0.14.9.W10.V000L1` | ~12 570 MB |
| OTA URL | `https://sysupdxdl.vivo.com.cn/upgrade/oem/files/20260919214152e4ba49adf9db36886a6d44311a581940.zip` | |
| ArtisanROM Aether 4.0.2 (`x1s`) | vendor, odm, boot, dtbo, update-binary | vendor 1 019 MB, boot 64 MB, dtbo 8 MB |
| ArtisanROM URL | `https://pixeldrain.com/api/file/rdFK8ZWq?download` | |

Full detail of the sources, the tools and the budget: `docs/SOURCES.md`.

The vivo OTA holds an A/B `payload.bin`: `payload-dumper-go -p
system,product,system_ext` takes the three erofs images out. ArtisanROM is a
classic TWRP zip: `vendor.new.dat.br` + `vendor.transfer.list` (same for `odm`),
plus `boot.img` and `dtbo.img` in clear.

The `update-binary` of the final zip is the ArtisanROM one (TWRP ELF binary). It
is not rebuilt: `img2sdat` cannot be used on the runner (missing Python modules),
so `system`, `product` and `system_ext` are written as raw erofs images by
`package_extract_file`, and `vendor`/`odm` as sdat by `block_image_update`.

## 5. `super` budget

The S20 has a `super` of **9 437 184 000 bytes = 9 000 MiB**.
The original vivo system is **9 348 MiB on its own**: it does not fit. At least
2.2 GiB must go.

Two bloat removal passes (`build6.sh`, `build9.sh`) plus the `ci/debloat.txt`
list bring `system` to 6 922 MiB. Total of the five partitions: **8 660 MiB**,
that is 336 MiB of margin.

`mkfs.erofs -zlz4hc` compresses, but the size that counts for `lpmake` is the
size of the image file, not the size of the tree.

## 6. Starting a full build again

### Option A: GitHub Actions (no machine to prepare)

1. Open <https://github.com/camzzz67/originos7-s20/actions>.
2. Pick **Build Origin OS 7 for S20** > **Run workflow**.
3. The two inputs already have the right default URLs: confirm.
4. The run takes about 45 min (12.5 GB download, extraction, erofs, zip,
   upload).
5. At the end: `reports/last-run.md` is pushed, the `v0.1.0-pre` release is
   recreated with 4 parts + `sha256.txt`, and `reports/download.txt` gives the
   link of the single zip.

Never start two runs at once: both write `reports/last-run.md` and overwrite each
other.

### Option B: local machine (Ubuntu 22.04/24.04, 120 GB free)

```bash
sudo apt-get update
sudo apt-get install -y unzip zip erofs-utils erofsfuse brotli attr \
  android-sdk-libsparse-utils policycoreutils python3 curl git
sudo curl -fsSL -o /usr/local/bin/lpmake \
  https://raw.githubusercontent.com/Rprop/aosp15_partition_tools/main/linux_glibc_x86_64/lpmake
sudo chmod +x /usr/local/bin/lpmake
# payload-dumper-go (Go 1.22+)
go install github.com/ssut/payload-dumper-go@latest
export PATH="$HOME/go/bin:$PATH"

git clone https://github.com/camzzz67/originos7-s20
cd originos7-s20
export OTA_URL="https://sysupdxdl.vivo.com.cn/upgrade/oem/files/20260919214152e4ba49adf9db36886a6d44311a581940.zip"
export ARTISAN_URL="https://pixeldrain.com/api/file/rdFK8ZWq?download"

# sudo is needed: mkfs.erofs, fsck.erofs and mount run as root
sudo -E bash -c '
  export OTA_URL ARTISAN_URL
  bash ci/build2.sh
  bash ci/build4.sh
  bash ci/build6.sh
  bash ci/build7.sh
  bash ci/build9.sh
  bash ci/build12.sh
  bash ci/build13.sh
'
```

Outputs: `out/system.img`, `out/product.img`, `out/system_ext.img`,
`out/vendor.img`, `out/odm.img`, `out/super.img`, `out/OriginOS7-S20.zip`.

`build13.sh` mounts the images and writes the labels into the report, then sends
the zip to gofile and writes `reports/download.txt` (size, sha256, page). It
skips the upload if the sha256 of the zip is already the one of
`reports/download.txt`.

## 7. The SELinux label problem (important)

### Symptom

`mkfs.erofs` without `--file-contexts` writes an image with no
`security.selinux` xattr at all. At boot, the kernel finds no label: SELinux
refuses the accesses, `init` cannot start `zygote`, black screen after the logo.

### First attempt, wrong

Add `--file-contexts=plat_file_contexts` while removing the `/system/` prefix
from the paths (`sed 's#^/system/#/#'`), thinking the paths had to be relative to
the image. Result: `getfattr` answered `u:object_r:system_file:s0` **everywhere**,
`bin/app_process64` included.

### Real cause

With `--mount-point=/system`, `mkfs.erofs` prefixes the path with `/system`
before it looks in the contexts file. The rules rewritten as `/bin/...` therefore
matched nothing. Only the general `system_file` rule (all files not listed)
applied. The zip was flashable, but `app_process64` had no `zygote_exec`, and the
boot was lost.

### Fix

```bash
FC="$S/etc/selinux/plat_file_contexts"
sudo mkfs.erofs -zlz4hc --mount-point=/system --file-contexts="$FC" out/system.img "$S"
```

The paths keep their `/system/` prefix. Do not rewrite them.
Same logic for `product` (`--mount-point=/product` +
`product_file_contexts`, otherwise a general `system_file` rule as a fallback),
and for `system_ext` when it is rebuilt.

Important: `fsck.erofs --extract` **loses the xattrs**. A check by extraction
always says "no label" and proves nothing. The image has to be mounted.

### Check the result

```bash
sudo mkdir -p /mnt/ero
sudo mount -t erofs -o loop,ro out/system.img /mnt/ero
sudo getfattr -n security.selinux --only-values /mnt/ero/bin/app_process64   # zygote_exec
sudo getfattr -n security.selinux --only-values /mnt/ero/bin/toybox          # toolbox_exec
sudo getfattr -n security.selinux --only-values /mnt/ero/etc/selinux/plat_file_contexts  # file_contexts_file
sudo umount /mnt/ero
```

`build13.sh` does exactly that on `system.img`, on the stock image and on
`product.img`, and writes the values into section 18 of the report.

## 8. Content of the zip

```
META-INF/com/google/android/update-binary   TWRP update-binary (Artisan)
META-INF/com/google/android/updater-script  edify script of the project
dynamic_partitions_op_list                  remove_all_groups + 5 partitions
unsparse_super_empty.img                    empty super metadata
system.img / system_ext.img / product.img   raw erofs images
vendor.new.dat.br / vendor.transfer.list    Artisan sdat
odm.new.dat.br / odm.transfer.list          Artisan sdat
boot.img / dtbo.img                         kernel + Artisan overlays
```

`build12.sh` refuses to create the zip if one of those files is missing or empty,
and lists each one with its size in the report.

The TWRP script does, in this order: check of `ro.boot.em.model`
(SM-G980F/SM-G981B) and of `ro.product.device` (`x1s`), backup of `boot` and
`dtbo` into `/sdcard/OriginOS7-backup/`, `update_dynamic_partitions`, write of
the five partitions, write of `boot` and `dtbo`, final message.

## 9. Testing on the device

Prerequisites: unlocked bootloader, TWRP for `x1s` already installed, battery
above 50 %, data backed up (the flash formats `/data`).

```bash
# 1. the phone must be seen
adb devices

# 2. reboot into recovery
adb reboot recovery
adb wait-for-device
adb devices                 # must show "recovery"

# 3. push the zip and flash it
adb push OriginOS7-S20.zip /sdcard/
adb shell twrp install /sdcard/OriginOS7-S20.zip

# 4. get the flash log
adb pull /tmp/recovery.log recovery.log

# 5. format the data then reboot
adb shell twrp wipe data
adb reboot
```

After the reboot, if adb answers:

```bash
adb wait-for-device
adb shell getprop sys.boot_completed
adb logcat -d > logcat.txt
```

If the phone stays black or loops, go back into TWRP and collect:

```bash
adb shell "cat /proc/last_kmsg" > last_kmsg.txt        # if present
adb shell "ls /sys/fs/pstore"                          # otherwise ramoops
adb shell "cat /sys/fs/pstore/console-ramoops-0" > ramoops.txt
adb pull /tmp/recovery.log recovery.log
```

### Rollback

Both files are in `/sdcard/OriginOS7-backup/` (written by the zip before any
write):

```bash
adb shell "dd if=/sdcard/OriginOS7-backup/boot.img of=/dev/block/by-name/boot"
adb shell "dd if=/sdcard/OriginOS7-backup/dtbo.img of=/dev/block/by-name/dtbo"
adb shell twrp wipe data
adb reboot
```

Full return: flash the stock Android 13 firmware of the exact model
(AP + BL + CP + CSC) with Odin. It is the only guaranteed method.

## 10. What remains to be done, by priority

1. **First boot**: flash, collect `recovery.log` and the last kernel log,
   identify the blocking point (SELinux, VINTF, HAL, props).
2. **VINTF**: compare `system/etc/vintf/manifest.xml` (vivo) with the Samsung
   vendor manifest. A HAL declared on the system side and absent on the vendor
   side blocks `hwservicemanager`.
3. **Props**: `ro.product.model=S20`, `ro.product.device=x1s`,
   `ro.build.fingerprint` consistent with the vendor.
4. **Camera / IMS / fingerprint**: to be handled only after a successful boot.
5. Update `docs/STATUS.md` after each real test, with the log.

## 11. Useful links and commits

- Repository: <https://github.com/camzzz67/originos7-s20>
- Release: <https://github.com/camzzz67/originos7-s20/releases/tag/v0.1.0-pre>
- Single zip: see `handoff/GET-THE-ROM.txt` and `reports/download.txt`
- Report of the last build:
  <https://github.com/camzzz67/originos7-s20/blob/main/reports/last-run.md>
- Commits that count:
  - `81065242` completeness check of the zip (`build12.sh`)
  - `eeb5cc98` SELinux labels on `product.img` (`build7.sh`)
  - `411d2d79` check of the product labels (`build13.sh`)
  - `02264b9d` fix of the system labels: `/system/` paths kept
  - `ddf9b669` gofile upload only if the zip changes

## 12. Rules to keep

- Never write "works" without a test on an SM-G980F or an SM-G981B.
- Never rewrite the paths of `file_contexts`: keep `/system/`, `/product/`,
  `/system_ext/`.
- Never check the labels with `fsck.erofs --extract`: mount the image.
- One build run at a time.
- The zip must stay one file for Matt. The 4 parts of the release are only a
  mirror.
