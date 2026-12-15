# Project handoff: OriginOS 7 for Galaxy S20

Operational reference for building and testing the port. Measurements are dated 2026-12-12 and name their source file or command. Current state: [STATE.md](STATE.md).

## 1. Goal and constraints

Port **OriginOS 7** (vivo, Android 17) to the Samsung Galaxy S20 `SM-G980F` / `SM-G981B` (codename `x1s`, Exynos 990). The target is one file flashed in TWRP, followed by a reboot.

- Repository: <https://github.com/camzzz67/originos7-s20>
- Documentation language: English.
- Branding: `Origin OS 7 for S20 by camzzz | TikTok: flobrg59`.
- `ro.product.model=S20`.
- Supported models: **SM-G980F and SM-G981B only**; the installer refuses all others.
- Do not claim that a feature works without a test on the device.

## 2. Measured state, 2026-12-12

| Point | Value | Where checked |
|---|---|---|
| `system`, trimmed and rebuilt | 6 922 MiB | `reports/last-run.md` |
| `product`, rebuilt | 373 MiB | `reports/last-run.md` |
| `system_ext`, vivo stock image | 341 MiB | `reports/last-run.md` |
| `vendor`, ArtisanROM | 1 023 MiB | `reports/last-run.md` |
| `odm`, ArtisanROM | Less than 1 MiB | `reports/last-run.md` |
| Sum of partitions | 8 660 MiB | Section 15 of the report |
| `super` budget | 9 000 MiB (9 437 184 000 bytes), measured with `blockdev`; `BOARD_SUPER_PARTITION_SIZE` | [PARTITIONS.md](PARTITIONS.md) |
| `super.img` built by `lpmake` | 9 000 MiB | Section 15 of the report |
| SELinux labels on `system.img` | Correct types | Section 18 of the report |
| SELinux labels on `product.img` | Check added on 12/12 | Section 18 of the report |
| Single flashable zip | About 7.05 GiB | Section 18 of the report |

Labels read by mounting with `mount -t erofs -o loop,ro`, then `getfattr`:

| File | Expected label | Found |
|---|---|---|
| `bin/app_process64` | `u:object_r:zygote_exec:s0` | Yes |
| `bin/toybox` | `u:object_r:toolbox_exec:s0` | Yes |
| `etc/selinux/plat_file_contexts` | `u:object_r:file_contexts_file:s0` | Yes |
| `framework/framework.jar` | `u:object_r:system_file:s0` | Yes |
| `build.prop` | `u:object_r:system_file:s0` | Yes |

### Not checked by the build

Device features: screen, touch, Wi-Fi, Bluetooth, mobile data, calls, sound, camera, fingerprint, sensors and fast charging. The build also does not check the behaviour of the zip in a real TWRP.

A cross-vendor port can fail beyond the labels: camera HAL, IMS/VoLTE, fingerprint, and VINTF between the vivo `system` and the Samsung vendor. The zip backs up `boot` and `dtbo`, and the rollback procedure covers a failed flash.

## 3. Repository structure

```
.github/workflows/build.yml   full build and release publication
assets/updater-script         TWRP edify script: model check, backup,
                              update_dynamic_partitions, write of 7 partitions
ci/build2.sh                  tools, OTA download, payload extraction,
                              erofs trees, budget
ci/build4.sh                  overlay and props (branding, ro.product.model=S20)
ci/build6.sh                  first bloat removal pass on the vivo system
ci/build7.sh                  product bloat removal and product.img rebuild
                              (with SELinux labels since 12/12)
ci/build9.sh                  final bloat removal and system.img rebuild
                              with mkfs.erofs --file-contexts
ci/build12.sh                 system_ext.img, super.img, TWRP zip, completeness
                              check (sole owner of those three files)
ci/build13.sh                 label proof by kernel mount, gofile upload
ci/debloat.txt                removed vivo package list
ci/build14.sh                 workflow step after build4.sh
ci/brand.sh                   branding, workflow step after build14.sh
ci/build15.sh                 factory vendor and odm of x1s, from the base zip
ci/build16.sh                 boot/dtbo in work/art, SELinux mapping check
docs/INSTALL.md               installation and rollback
docs/STATE.md                 measured state, checks, missing inputs
docs/BUILD.md                 local build
docs/SOURCES.md               sources, sizes, tools, super budget
docs/HANDOFF.md               this page
odin/README.md                ArtisanROM Odin pack: content, link, flash
releases/README.md            release index, links and hashes
tools/README.md               tool inventory
reports/last-run.md           full report of the last build (sections 1 to 18)
reports/download.txt          size, SHA256 and gofile link of the zip
README.md / .fr.md / .zh-CN.md  presentation in EN / FR / ZH
releases/RELEASE_NOTES.md     release notes
CHANGELOG.md                  history
CONTRIBUTING.md, CREDITS.md   contributions, credits
```

Workflow call order: `build2.sh → build4.sh → build14.sh → build6.sh → brand.sh → build7.sh → build9.sh → build15.sh → build16.sh → build12.sh → build13.sh`.

Each file has one owner: `out/super.img` and `out/system_ext.img` come from `build12.sh` alone; `out/vendor.img` and `out/odm.img` come from `build15.sh` alone. `ci/wiring-check.sh` fails if a workflow does not call a `ci/` script.

`reports/last-run.md` is rewritten at the start of `build2.sh`; each step adds its section. It is the source of truth for sizes and labels.

## 4. Sources

| Source | Detail | Size |
|---|---|---|
| vivo X500 OTA | OriginOS 7 `PD2609`, build `17.0.14.9.W10.V000L1` | About 12 570 MB |
| OTA URL | `https://sysupdxdl.vivo.com.cn/upgrade/oem/files/20260919214152e4ba49adf9db36886a6d44311a581940.zip` | |
| ArtisanROM Aether 4.0.2 (`x1s`) | `vendor`, `odm`, `boot`, `dtbo`, `update-binary` | `vendor` 1 019 MB, `boot` 64 MB, `dtbo` 8 MB |
| ArtisanROM URL | `https://pixeldrain.com/api/file/rdFK8ZWq?download` | |

Full details of sources, tools and budget: `docs/SOURCES.md`.

The vivo OTA holds an A/B `payload.bin`; `payload-dumper-go -p system,product,system_ext` extracts the three erofs images. ArtisanROM is a classic TWRP zip: `vendor.new.dat.br` + `vendor.transfer.list` (same for `odm`), plus `boot.img` and `dtbo.img`.

The `update-binary` of the final zip is the ArtisanROM TWRP ELF binary. It is not rebuilt: `img2sdat` cannot run on the runner (missing Python modules), so `system`, `product` and `system_ext` are written as raw erofs images by `package_extract_file`, and `vendor`/`odm` as sdat by `block_image_update`.

## 5. `super` budget

The S20 `super` partition is **9 437 184 000 bytes = 9 000 MiB**. The original vivo system is **9 348 MiB** and does not fit; at least 2.2 GiB must be removed.

Two bloat removal passes (`build6.sh`, `build9.sh`) plus `ci/debloat.txt` bring `system` to 6 922 MiB. The five partitions total **8 660 MiB**, leaving 336 MiB margin.

`mkfs.erofs -zlz4hc` compresses, but `lpmake` uses the image file size, not the tree size.

## 6. Rebuilding

### Option A: GitHub Actions

1. Open <https://github.com/camzzz67/originos7-s20/actions>.
2. Select **Build Origin OS 7 for S20** > **Run workflow**.
3. Confirm the two default URLs.
4. The run takes about 45 minutes: 12.5 GB download, extraction, erofs, zip and upload.
5. At the end, `reports/last-run.md` is pushed, the `v0.1.0-pre` release is recreated with one zip and `sha256.txt`, and `reports/download.txt` gives the zip link.

Do not start two runs at once: both write `reports/last-run.md`.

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

Outputs: `out/system.img`, `out/product.img`, `out/system_ext.img`, `out/vendor.img`, `out/odm.img`, `out/super.img`, `out/OriginOS7-S20.zip`.

`build13.sh` mounts the images, writes labels into the report, sends the zip to gofile and writes `reports/download.txt` (size, SHA256, page). It skips the upload when the zip SHA256 equals the one in `reports/download.txt`.

## 7. SELinux labels

### Symptom

`mkfs.erofs` without `--file-contexts` writes an image with no `security.selinux` xattr. At boot the kernel finds no label, SELinux refuses accesses, `init` cannot start `zygote`, and the screen stays black after the logo.

### First attempt, wrong

The attempt added `--file-contexts=plat_file_contexts` while removing the `/system/` prefix from paths (`sed 's#^/system/#/#'`). `getfattr` returned `u:object_r:system_file:s0` everywhere, including `bin/app_process64`.

### Cause

With `--mount-point=/system`, `mkfs.erofs` prefixes the path with `/system` before reading the contexts file. Rules rewritten as `/bin/...` matched nothing. Only the general `system_file` rule applied. The zip was flashable, but `app_process64` lacked `zygote_exec`.

### Fix

```bash
FC="$S/etc/selinux/plat_file_contexts"
sudo mkfs.erofs -zlz4hc --mount-point=/system --file-contexts="$FC" out/system.img "$S"
```

Keep the `/system/` prefix in paths. Use the same logic for `product` (`--mount-point=/product` + `product_file_contexts`, otherwise a general `system_file` rule as fallback) and for `system_ext` when rebuilt.

`fsck.erofs --extract` **loses xattrs**. A check by extraction always reports no label and proves nothing. Mount the image.

### Check

```bash
sudo mkdir -p /mnt/ero
sudo mount -t erofs -o loop,ro out/system.img /mnt/ero
sudo getfattr -n security.selinux --only-values /mnt/ero/bin/app_process64   # zygote_exec
sudo getfattr -n security.selinux --only-values /mnt/ero/bin/toybox          # toolbox_exec
sudo getfattr -n security.selinux --only-values /mnt/ero/etc/selinux/plat_file_contexts  # file_contexts_file
sudo umount /mnt/ero
```

`build13.sh` does this on `system.img`, the stock image and `product.img`, and writes the values into section 18 of the report.

## 8. Zip contents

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

`build12.sh` refuses to create the zip if a file is missing or empty, and lists each file with its size in the report.

The TWRP script checks `ro.boot.em.model` (SM-G980F/SM-G981B) and `ro.product.device` (`x1s`), backs up `boot` and `dtbo` into `/sdcard/OriginOS7-backup/`, runs `update_dynamic_partitions`, writes the five partitions, writes `boot` and `dtbo`, and prints the final message.

## 9. Testing on the device

Prerequisites: unlocked bootloader, TWRP for `x1s` installed, battery above 50 %, data backed up (the flash formats `/data`).

```bash
# 1. phone must be visible
adb devices

# 2. reboot into recovery
adb reboot recovery
adb wait-for-device
adb devices                 # must show "recovery"

# 3. push the zip and flash it
adb push OriginOS7-S20.zip /sdcard/
adb shell twrp install /sdcard/OriginOS7-S20.zip

# 4. collect the flash log
adb pull /tmp/recovery.log recovery.log

# 5. format data and reboot
adb shell twrp wipe data
adb reboot
```

After reboot, if adb answers:

```bash
adb wait-for-device
adb shell getprop sys.boot_completed
adb logcat -d > logcat.txt
```

If the phone stays black or loops, return to TWRP and collect:

```bash
adb shell "cat /proc/last_kmsg" > last_kmsg.txt        # if present
adb shell "ls /sys/fs/pstore"                          # otherwise ramoops
adb shell "cat /sys/fs/pstore/console-ramoops-0" > ramoops.txt
adb pull /tmp/recovery.log recovery.log
```

### Rollback

Both files are in `/sdcard/OriginOS7-backup/`, written by the zip before any write:

```bash
adb shell "dd if=/sdcard/OriginOS7-backup/boot.img of=/dev/block/by-name/boot"
adb shell "dd if=/sdcard/OriginOS7-backup/dtbo.img of=/dev/block/by-name/dtbo"
adb shell twrp wipe data
adb reboot
```

Full return: flash the stock Android 13 firmware of the exact model (AP + BL + CP + CSC) with Odin. It is the only guaranteed method.

## 10. Links and commits

- Repository: <https://github.com/camzzz67/originos7-s20>
- Release: <https://github.com/camzzz67/originos7-s20/releases/tag/v0.1.0-pre>
- Single zip: `handoff/GET-THE-ROM.txt` and `reports/download.txt`
- Last build report: <https://github.com/camzzz67/originos7-s20/blob/main/reports/last-run.md>
- Commits:
  - `81065242` completeness check of the zip (`build12.sh`)
  - `eeb5cc98` SELinux labels on `product.img` (`build7.sh`)
  - `411d2d79` check of product labels (`build13.sh`)
  - `02264b9d` fix of system labels: `/system/` paths kept

## 11. Rules

- Do not write "works" without a test on an SM-G980F or SM-G981B.
- Do not rewrite `file_contexts` paths: keep `/system/`, `/product/`, `/system_ext/`.
- Do not check labels with `fsck.erofs --extract`: mount the image.
- Run one build at a time.
- Keep one zip for the owner. The release mirror carries the same file.
