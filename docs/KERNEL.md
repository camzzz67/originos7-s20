# Kernel for the Galaxy S20 (Exynos 990): build, overclock, rollback

This page describes the OriginOS 7 port kernel for `x1s` (SM-G980F, SM-G981B):
how to build it, where the frequency and voltage tables are, what is reachable,
and how to roll back.

The kernel comes from ArtisanROM / ArtisanKRNL:
<https://github.com/Android-Artisan/android_kernel_samsung_exynos990>, branch
`bpf111` (default branch). It is Linux **4.19.325**, non-GKI, with
`LOCALVERSION` `-ArtisanKRNL-v5.0.0` in the defconfig.

## 0. Confidence levels

| Point | Level | Evidence |
|---|---|---|
| Toolchain `clang-r450784d`, `LLVM=1 LLVM_IAS=1`, no GCC | **Certain** | `build.sh` of the kernel repository, lines 50-100 |
| Defconfig `exynos9830_defconfig` + `x1s.config` | **Certain** | `build.sh` (`make ... exynos9830_defconfig $MODEL.config`) |
| `boot.img` header v2, 2048-byte pages, base `0x10000000` | **Certain** | `build.sh` and `android_device_samsung_universal9830-common/BoardConfigCommon.mk` |
| DTS `max-freq` masks frequency steps; it creates none | **Certain** | `exynos-acme.c`, `init_table()` |
| Frequency/voltage pairs come from ECT (bootloader blob, `0x90000000`) | **Certain** | DTS `ect` node, `ect_parser.c`, `vclk.c` |
| ACPM firmware applies and can refuse a frequency step, often **without error** | **Probable** | `acpm_dvfs.c` (IPC `FREQ_REQ`), measured XDA reports |
| 2834 MHz is stable on most units | **Probable** | XDA measurements on S20/S20 Ultra |
| 3016 MHz is stable on some units, not all | **To test** | One stable measurement at stock voltage, one unstable |
| Above 3016 MHz (3068, 3341) | **Not reachable** | 3068 MHz reboots; the measured "3341" ran at 2834 |
| Undervolt uses a percentage margin, not a per-step table | **Certain** | `fvmap.c`, `/sys/kernel/percent_margin/*` |
| Stock kernel and the 2834 MHz variant compile in CI | **Certain** | Two green runs on 2026-12-12, see §6 |
| This kernel boots on the S20 | **To test** | The proof is read on the device (see §6) |

## 1. Build method

### 1.1 Exact toolchain

Identical to `build.sh` in the kernel repository:

- **clang-r450784d**, AOSP archive
  `android-13.0.0_r13/clang-r450784d.tar.gz`, unpacked into
  `toolchain/clang_14` (project script: `kernel/.toolchain/clang-14`).
- `LLVM=1 LLVM_IAS=1`: LLVM assembler and linker. No
  `aarch64-linux-android-gcc` is needed.
- `ARCH=arm64`, `O=out`, `PLATFORM_VERSION=11`, `ANDROID_MAJOR_VERSION=r`.

GCC 4.9 or another clang also produces a kernel, but not the same binary as
ArtisanROM. Do not mix them.

### 1.2 Defconfig

```bash
make O=out ARCH=arm64 LLVM=1 LLVM_IAS=1 exynos9830_defconfig x1s.config
```

- `arch/arm64/configs/exynos9830_defconfig`: SoC base, 6 765 lines.
- `arch/arm64/configs/x1s.config`: one line, `CONFIG_MODEL_X1S=y`.
- `kernel/config/oc.config`: project minimal options (ACPM, PSTORE,
  `SEC_DEBUG_LAST_KMSG`, `PSTATE_HAFM`), applied by `scripts/config`.

Note: `android_device_samsung_x1s/BoardConfig.mk` requests
`exynos9830-x1sxxx_defconfig`. That file does not exist in these branches. It is
a leftover from Samsung's OSRC repository. The build above, the one in
`build.sh`, is the working one.

### 1.3 Build and assemble `boot.img`

```bash
bash kernel/build-kernel.sh            # OC=none UV=0 by default
MODEL=x1s OC=2834 UV=0 bash kernel/build-kernel.sh
```

The script runs, in order:

1. Shallow clone of the kernel (`KERNEL_REF`) **with its `KernelSU-Next`
   submodule**: `drivers/kernelsu` links to `../KernelSU-Next/kernel`, and
   `drivers/Kconfig` reads it.
2. Applies patches after `git apply --check`.
3. Downloads clang.
4. Runs defconfig + `oc.config` + `LOCALVERSION`
   (`-ArtisanKRNL-v5.0.0-stock-oc2834`).
5. Runs `make` (Image, dtbs, modules).
6. Assembles `boot.img` and `dtbo.img`.
7. Verifies and writes the zip.

Each step writes a full log in `kernel/out/<tag>/` (`configure.log`,
`olddefconfig.log`, `build.log`). On failure it prints the last 80 lines. The zip
contains `files/boot.img` and the Artisan `update-binary`, but **its own**
`updater-script` (`kernel/zip/updater-script`), which writes `boot` only. The
kernel repository script also writes `dtbo`, and this zip does not contain that
file.

`boot.img` is rebuilt around the compiled kernel and the existing ramdisk:

```bash
# boot.img DTB container: one entry, exynos9830.dtb
toolchain/mkdtimg cfg_create dtb.img build/dtconfigs/exynos9830.cfg \
    -d out/arch/arm64/boot/dts/exynos

# dtbo: the 5 hardware-revision overlays of x1s
toolchain/mkdtimg cfg_create dtbo.img build/dtconfigs/x1s.cfg \
    -d out/arch/arm64/boot/dts/samsung

# ramdisk: from the kernel repository, unchanged (init, fstab.exynos990, dev, proc, sys, mnt)
cd build/ramdisk && find . ! -name . | LC_ALL=C sort | \
    cpio -o -H newc -R root:root | gzip > ramdisk.cpio.gz

toolchain/mkbootimg \
    --base 0x10000000 --board SRPSI19A018KU \
    --cmdline "androidboot.hardware=exynos990 loop.max_part=7" \
    --dtb dtb.img --dtb_offset 0x00000000 \
    --hashtype sha1 --header_version 2 \
    --kernel Image --kernel_offset 0x00008000 \
    --os_patch_level 2026-05 --os_version 16.0.0 --pagesize 2048 \
    --ramdisk ramdisk.cpio.gz --ramdisk_offset 0x01000000 \
    --second_offset 0xF0000000 --tags_offset 0x00000100 \
    -o boot.img
```

Every value comes from `build.sh`. Two points matter:

- The S20 bootloader **ignores the header cmdline** (comment in
  `BoardConfigCommon.mk` and `build.sh`). The real cmdline is the
  `chosen/bootargs` node of the DTS. Changing `--cmdline` has no effect.
- `dtbo.img` is not modified by the project patches. The limit is in the base
  DTB, inside `boot.img`. The test zip writes **only** `boot`.

### 1.4 Verify the result

Off the phone, `kernel/verify-boot.py` (called by the script) checks:

- header v2, 2048-byte pages;
- kernel section identical to the compiled `Image` (byte-by-byte comparison);
- ramdisk non-empty and gzip;
- `dtb.img` = 1 entry, `dtbo.img` = several entries;
- expected `max-freq` present in the base DTB, through `dtc -I dtb -O dts`.

On the phone, after a flash:

```bash
adb shell uname -r          # 4.19.325-ArtisanKRNL-v5.0.0-stock-oc2834
adb shell dmesg | grep "CPUFREQ of domain2"
# CPUFREQ of domain2 max freq : 2834000 kHz, min freq : 546000 kHz
# CPUFREQ of domain2 : L 0  2834000 kHz
adb shell cat /sys/devices/system/cpu/cpufreq/policy6/scaling_available_frequencies
```

If `max freq` shows 2834000 but `scaling_cur_freq` stays lower under load, the
limit is downstream (ACPM, thermal, OCP), not in the DTS.

### 1.5 `boot` partition limit

The `x1s` `boot` partition is **61 865 984 bytes** (59 MiB), not 64 MiB:

| Source | Value |
|---|---|
| `blockdev --getsize64 /dev/block/by-name/boot`, SM-G981B, `G981BXXSNHYB1` | 61 865 984 |
| `BOARD_BOOTIMAGE_PARTITION_SIZE`, `android_device_samsung_universal9830-common/BoardConfigCommon.mk`, `lineage-23.0` and `lineage-23.2` | 61 865 984 |
| `boot.img` published by LineageOS for `x1s` | 61 865 984 |

A larger image is not written: `dd` stops at 59 MiB of 64 with
`No space left on device`, and the old `boot` stays in place. Four locations
check the size:

| File | Check |
|---|---|
| `kernel/verify-boot.py` | `--max-boot-bytes` (default 61 865 984): `FAIL`, exit 1 |
| `kernel/build-kernel.sh` | Same check, then exit 8 before writing the zip; `BOOT_MAX` in `report.txt` |
| `ci/kernel-boot.sh` | Refuses a retrieved `boot.img` above the limit (exit 3) |
| `ci/build12.sh` | Refuses to put such a `boot.img` in the ROM zip |

The kernel built here gives **44 994 560 bytes**, leaving 16 871 424 bytes of
margin. No recompression is needed, and there is no "rev 23" build to make: the
`boot` size is the same on both LineageOS branches of the current revision.

## 2. Overclock: where the tables are

### 2.1 Four layers, from source to silicon

| Layer | File | Role |
|---|---|---|
| Kernel limit | `arch/arm64/boot/dts/exynos/exynos9830.dts`, nodes `cpufreq_domain0/1/2` | `max-freq`, `min-freq`: the kernel marks entries above them `CPUFREQ_ENTRY_INVALID` |
| Frequency steps | ECT, `0x90000000` (DTS `ect` node, 0x4B000 bytes), read by `ect_parser.c` | Blocks `DVFS`, `ASV`, `GEN` (`MINMAX_CPUCL2`) |
| Voltage | ASV groups burned in efuse (`asv_exynos9830.h`, SMC `0x10009000`) + ECT voltage table | One voltage per ASV group and frequency step |
| Application | ACPM (Cortex-M firmware), through `cal-if/acpm_dvfs.c` | Programs PLL and regulator; can refuse |

`exynos-acme.c` (`init_table()`) calls `cal_dfs_get_rate_table()` +
`cal_dfs_get_asv_table()`, invalidates every step outside
`[min-freq, max-freq]`, and sends `cal_dfs_set_rate()` at each change. **The
kernel contains no frequency/voltage table for the cores.** There is nothing to
edit in `drivers/` for overclocking.

### 2.2 Clock plan values

In `exynos9830.dts`:

- `cpufreq_domain0` (cpus 0-3): 2002 MHz max, 442 MHz min;
- `cpufreq_domain1` (cpus 4-5): 2600 MHz max, 507 MHz min;
- `cpufreq_domain2` (cpus 6-7): **2730 MHz** max, 546 MHz min;
- `exynos-hiu`: `boost-max = <2730000>` (boost limit);
- `exynos-ocp`: `max-freq-wo-ocp = <2002000>` (overcurrent protection);
- `cpufreq_domain2` `mif-perf` table: lists **3016000, 2834000, 2730000,
  2626000, 2522000**…

The 2834 and 3016 MHz steps exist in Samsung's clock plan and are known to the
kernel, but the `cpufreq_domain2` node limit cuts them. The project patches
remove that limit.

### 2.3 ACPM mechanism and the truth about 3016

`acpm_dvfs.c` sends the firmware a message `{id, rate, FREQ_REQ, 0}`. The
firmware selects the PLL and ASV-group voltage, then applies them. Three
consequences:

1. The kernel does not program the CPUCL2 PLL. It **requests** it.
2. A refusal is hard to see. The kernel error path
   (`failed to scale frequency of domain%d`) triggers only when the IPC fails.
   A step refused by the firmware can be silently replaced by the step below,
   while `scaling_cur_freq` shows the requested value.
3. The only acceptable proof is a **measurement**: PMU cycles on a pinned
   thread, or a varying benchmark. `scaling_cur_freq` is not proof.

Public measurements on Exynos 990 (XDA, S20/S20+/Ultra):

| Step | Result |
|---|---|
| 2730 MHz | Stock. |
| 2834 MHz | Stable; measured real gain of about +3.8 %. |
| 2912 MHz | Stable on at least one unit. |
| 3016 MHz | Stable at stock voltage on some units; reboots on others. |
| 3068 MHz | Starts, then reboots. |
| 3120 MHz | +12 % voltage; unstable under load. |
| 3341 MHz | Announced, then **withdrawn** by its author: ACPM refused, and the CPU ran at 2834 MHz. |

**2834 MHz is probably reachable. 3016 MHz needs a device test and is not
promised. Higher steps are not reachable.** The limiting factor is power
delivery (SMPL_WARN 3.1 V, 4 000 mAh battery on the S20), not temperature.

### 2.4 How tables are changed

Changes made:

- `kernel/patches/0001-oc-big-2834.patch`: `max-freq` 2730 → 2834 MHz and
  `exynos-hiu boost-max` likewise;
- `kernel/patches/0002-oc-big-3016.patch`: both to 3016 MHz;
- `kernel/patches/0003-uv-big-margin.patch`: default voltage margin of the big
  cluster (see §4).

Changes not made:

- Modify ECT blocks: they are in reserved RAM, written by the bootloader; any
  change is lost at reboot.
- Add an invented frequency entry: the kernel has no table to edit.
- Touch `exynos-ocp max-freq-wo-ocp`: it is a protection, not a performance
  limit. Raising or lowering it changes overcurrent behaviour, not maximum
  frequency.

## 3. Step-by-step targets

Four steps, each testable alone. Each build answers a different question.

### Step 0: stock kernel recompiled (no overclock)

```bash
OC=none UV=0 bash kernel/build-kernel.sh     # or the workflow, inputs none / 0
```

Question: does the build chain produce a `boot.img` the phone boots? The kernel
is functionally identical to the ROM kernel.

Pass criteria: Samsung logo, boot animation, `uname -r` ends with `-stock`,
Wi-Fi and network work, no reboot in 30 minutes.

### Step 1: 2834 MHz

```bash
OC=2834 UV=0
```

Checks: `dmesg | grep "CPUFREQ of domain2"` shows 2834000; under load
(`taskset` + loop, or a game) `scaling_cur_freq` reaches 2834000; a cycle
measurement confirms the gain. Stable for 10 minutes of load, then suspend and
resume.

### Step 2: 3016 MHz

```bash
OC=3016 UV=0
```

Same checks. If the phone reboots under load, or the measurement shows 2834
despite a displayed 3016, ACPM refuses the step: stay at stage 1.

### Step 3: undervolt

```bash
OC=2834 UV=1     # then UV=2, then UV=3
```

Percentage voltage margin applied to the big cluster at boot
(`/sys/kernel/percent_margin/big_margin` accepts -100..100; the patch sets the
initial value). Check with `dmesg | grep -i margin`, then a long load test. An
excessive undervolt appears as a correctable error, a reboot or a freeze, not as
a message.

Undervolt does not make overclocking more reachable. It reduces power at the
same frequency. Test it **after** validating the frequency.

## 4. Voltage and margin

The kernel has **no per-step voltage table**. Voltage comes from the SoC ASV
group (efuse) and the ECT table. The only clean control is the margin:

- `/sys/kernel/percent_margin/big_margin` (same for `mid`, `lit`, `mif`, `g3d`),
  root write, `-100..100`, sent to ACPM as `MARGIN_REQ`;
- `early_param("big=")` exists in `fvmap.c`, but the S20 bootloader ignores the
  `boot.img` cmdline; it would have to go through DTS `chosen/bootargs`;
- the project patch sets the value **at boot** through `init_margin_table`.

Two caveats to check on the device:

- ACPM can lose the margin after suspend (community report, not verified here).
  Reapply the write at resume if needed.
- The exact semantics of `MARGIN_REQ` (percent or µV) are undocumented. The node
  name and range -100..100 indicate a percentage. Start with -1 %, one hour of
  load, then -2 %.

## 5. Risk and rollback

### 5.1 Keep the original boot

Before **any** flash, in TWRP:

```bash
adb shell "mkdir -p /sdcard/kernel-backup"
adb shell "dd if=/dev/block/by-name/boot of=/sdcard/kernel-backup/boot-orig.img"
adb shell "dd if=/dev/block/by-name/dtbo of=/sdcard/kernel-backup/dtbo-orig.img"
adb pull /sdcard/kernel-backup ./kernel-backup
```

Keep `boot-orig.img` on the PC **and** on the card. The ROM installer already
backs up `boot` and `dtbo` into `/sdcard/OriginOS7-backup/`, but formatting
`/data` can erase that folder.

The project kernel zip writes only `boot`. It writes neither `dtbo`, `vbmeta`
nor `system`: a bad kernel does not break the ROM, and rollback is one file.

### 5.2 Rollback

```bash
# TWRP: Install > Install Image > boot-orig.img > Boot
# or in a shell:
adb shell "dd if=/sdcard/kernel-backup/boot-orig.img of=/dev/block/by-name/boot"
adb shell sync && adb reboot
```

If the phone no longer reaches recovery, use download mode and flash the full
stock firmware of the exact model (AP + BL + CP + CSC) with Odin. That is the
only guaranteed method. After a stock flash, `vbmeta` returns with verification
enabled; flash the disabled `vbmeta` from the pack in [odin/](../odin/README.md)
to boot a modified image. `KG Status: PRENORMAL` blocks unsigned binaries, not
official firmware, which is why stock firmware remains the recovery route.

### 5.3 Diagnose a kernel that does not boot

The S20 keeps two traces of the previous boot:

| Source | Path | Note |
|---|---|---|
| Samsung `last_kmsg` | `/proc/last_kmsg` | Region `debug_snapshot/log_kernel` at `0xfd910000`, 2 MB, `CONFIG_SEC_DEBUG_LAST_KMSG=y` |
| pstore / ramoops | `/sys/fs/pstore/console-ramoops-0`, `dmesg-ramoops-0` or `dmesg-ramoops-0.enc.z` | `CONFIG_PSTORE_RAM`, `PSTORE_CONSOLE` |

Procedure: after the failure, boot **directly** into TWRP without letting
Android start, then:

```bash
adb shell ls -l /sys/fs/pstore
adb pull /sys/fs/pstore ./pstore
adb shell cat /proc/last_kmsg > last_kmsg.txt
```

Read `console-ramoops-0` first (plain text). `dmesg-ramoops-0.enc.z` is raw
DEFLATE without a zlib header:

```bash
python3 -c "import zlib,sys; d=open(sys.argv[1],'rb').read().split(b'\n',1)[1]; \
  sys.stdout.buffer.write(zlib.decompress(d,-15))" dmesg-ramoops-0.enc.z > dmesg.txt
```

Two pitfalls:

- TWRP has its own kernel. If that kernel reuses the same region,
  `/proc/last_kmsg` can contain the TWRP log. Check `/sys/fs/pstore` first, and
  check the timestamp.
- A real power cut loses RAM. A forced reset (Volume down + Power) keeps it.

Typical symptoms: black screen before the logo = kernel or DTB refused by the
bootloader; logo then reboot = early panic, often the DTB or voltage margin; boot
animation then reboot = later stage, often `vendor`/`system`, not the kernel.

## 6. Actual builds (2026-12-12)

Two runs of the **Build S20 kernel (Exynos 990)** workflow on `main` (commit
`c244284`), inputs `kernel_ref=bpf111`, `model=x1s`, `uv=0`. Kernel `bpf111` @
`0fc53c9`. Runner `ubuntu-24.04`, `JOBS=4`, clang-r450784d.

| | Run `oc=none` | Run `oc=2834` |
|---|---|---|
| Run | [49010911626](https://github.com/camzzz67/originos7-s20/actions/runs/49010911626) | [49012361634](https://github.com/camzzz67/originos7-s20/actions/runs/49012361634) |
| Result | **success** | **success** |
| Job duration | 13 min 40 s | 14 min 50 s |
| Build step | 12 min 02 s | 13 min 44 s |
| `LOCALVERSION` | `-ArtisanKRNL-v5.0.0-stock` | `-ArtisanKRNL-v5.0.0-stock-oc2834` |
| `uname -r` in the image | `4.19.325-cip119-st3-ArtisanKRNL-v5.0.0-stock+` | `4.19.325-cip119-st3-ArtisanKRNL-v5.0.0-stock-oc2834+` |
| Big-cluster `max-freq` in the DTB | 2 730 000 kHz | 2 834 000 kHz |
| `Image` | 43 954 192 bytes | 43 954 192 bytes |
| `boot.img` | 44 994 560 bytes | 44 994 560 bytes |
| `boot.img` SHA256 | `d94329b497b430d4da14b04f41058299fcd56b7abc87651ebf7a651e46070556` | `f112ddf911c1e82479b15c734c9f678556d997e4804390aa265ae124974de52c` |
| Artifact | `kernel-x1s-none-uv0` | `kernel-x1s-2834-uv0` |
| Zip | `ArtisanKRNL-x1s-stock-20261212-1837.zip` | `ArtisanKRNL-x1s-stock-oc2834-20261212-1850.zip` |
| Zip size | 21 531 479 bytes | 21 532 297 bytes |
| Zip SHA256 | `7acfb6850377ae58245ec3920efd14adc65d19ae45a441ad150f3f03460e7c20` | `5f7d798f8ab55ec32d6d2b533eef6c7f4842965a75a876bdb8e3e6f9d448f583` |
| `verify-boot.py` | all PASS | all PASS |

Each artifact contains the zip, its `.sha256` and `dtbo-x1s-*.img`. The `dtbo` is
**not** needed by the kernel: the limit is in the `boot.img` DTB, and the zip
does not write it.

Errors found and fixed during these runs:

1. **Run 1** ([49007185140](https://github.com/camzzz67/originos7-s20/actions/runs/49007185140),
   failed): `configure` failed with
   `drivers/Kconfig:258: can't open file "drivers/kernelsu/Kconfig"`. Cause:
   clone without the submodule. Fix: `--recurse-submodules`, plus
   `git submodule update --init` on a reused tree.
2. **Hidden error message**: the step ended with `| tail -5`, which cut the
   `conf` message. Fix: `run_logged` keeps the full log and prints the last 80
   lines; the logs are in the artifact.
3. **Dangerous zip**: the kernel repository `updater-script` writes `boot` **and**
   `dtbo`, while the zip contains only `boot.img`. The script would touch `dtbo`
   and then fail. Fix: `kernel/zip/updater-script` (boot only) and a blocking
   check in the build script. The stock run was restarted to produce a correct
   zip.
4. An `oc=2834` run started before fix 3 was cancelled and restarted.

Reproduce: **Actions > Build S20 kernel (Exynos 990) > Run workflow**, then
`oc=none` / `uv=0` and `oc=2834` / `uv=0`.

### 6.1 Run of 2026-12-14: `boot.img` under the partition limit

One more run on `main` at `b51b9d83`, inputs `kernel_ref=bpf111`, `model=x1s`,
`oc=none`, `uv=0`, with the size check in place:

| | |
|---|---|
| Run | [49376770166](https://github.com/camzzz67/originos7-s20/actions/runs/49376770166) |
| Result | **success** |
| Job duration | 15 min 13 s, including 12 min 20 s of compilation |
| `Image` | 43 954 192 bytes |
| `boot.img` | **44 994 560 bytes** |
| `boot.img` SHA256 | `3521f615624f182a12c5104c6711f33352ea6ee9857286aca359e75dd9013652` |
| `boot` partition limit | 61 865 984 bytes |
| Margin | **16 871 424 bytes** |
| `verify-boot.py` | all PASS, including `boot.img fits the boot partition` |
| Zip | `ArtisanKRNL-x1s-stock-20261214-1950.zip` 21 532 166 bytes, sha256 `7f15359fccbd4ae4c5eb5f0985238615fc0a46c5816433c013232da84d1e92bb` |
| Artifact | `kernel-x1s-none-uv0` |

The same file is pinned in `kernel/boot-pinned.txt`: `ci/kernel-boot.sh`
retrieves it and `ci/build12.sh` puts it in the ROM zip. Any other file is
refused (exit 2), and a file larger than the partition is also refused (exit 3).

## 7. Device checks not yet performed

| Item | Expected observation |
|---|---|
| Flash `ArtisanKRNL-x1s-stock-20261214-1950.zip` (stock kernel, 44.99 MB) | `uname -r` ends with `-stock`. |
| Flash `ArtisanKRNL-x1s-stock-oc2834-20261212-1850.zip` | `dmesg | grep "CPUFREQ of domain2"` shows 2 834 000 kHz. A load test and cycle measurement follow; `scaling_cur_freq` is not sufficient. |
| Further variants | `oc=3016`, then `uv=1`, `uv=2`, `uv=3` if 2834 MHz is stable. |

Not verified: real frequencies, stability, the margin value accepted by ACPM,
and kernel behaviour on the ROM. One change per build isolates the cause.

## 8. What the shipped image proves

Everything below was read back from the artifact of run `49376770166`, artifact
`kernel-x1s-none-uv0`, file `stock/boot.img`:

| Field | Value |
|---|---|
| `boot.img` | 44 994 560 bytes, sha256 `3521f615…dd9013652` |
| kernel section (`Image`) | 43 954 192 bytes |
| ramdisk | 693 594 bytes (gzip, 1 507 328 bytes unpacked) |
| device tree | 340 940 bytes, one entry |
| `dtbo.img` in the zip | 1 115 448 bytes, five entries |

The boot image is the one pinned in `kernel/boot-pinned.txt`. The copy inside
`ArtisanKRNL-x1s-stock-20261214-1950.zip` was extracted again and has the same
sha256, so both packages carry the same kernel.

### 8.1 Kernel configuration, read from the binary

The kernel was built with `CONFIG_IKCONFIG=y` and `CONFIG_IKCONFIG_PROC=y`, so the
configuration it was compiled with is embedded in the kernel section: the gzip
stream between `IKCFG_ST` and `IKCFG_ED` starts at offset 20 314 664 of the
`Image` and decompresses to 183 327 bytes, 6 755 lines. That is the configuration
of this exact binary, not the `.config` file of the source tree.

| Option | Value | Needed for |
|---|---|---|
| `CONFIG_EROFS_FS` | `y` | mounting `system`, `product`, `vendor`, `odm` as EROFS |
| `CONFIG_EROFS_FS_XATTR` | `y` | extended attributes on EROFS |
| `CONFIG_EROFS_FS_SECURITY` | `y` | `security.selinux` labels on EROFS files |
| `CONFIG_EROFS_FS_ZIP` | `y` | compressed EROFS (`mkfs.erofs -zlz4hc`) |
| `CONFIG_LZ4_DECOMPRESS` | `y` | the decompressor that compressed EROFS uses here |
| `CONFIG_ZSTD_DECOMPRESS` | `y` | not used by the project images; available |
| `CONFIG_EROFS_FS_ZIP_LZMA` | absent | correct: no such option in 4.19; the project images are not LZMA |
| `CONFIG_BLK_DEV_DM` | `y` | device mapper, hence `dm-linear` for the logical partitions |
| `CONFIG_DM_VERITY` | `y` | `dm-verity` target |
| `CONFIG_DM_VERITY_FEC` | `y` | forward error correction for `dm-verity` |
| `CONFIG_EXT4_FS` | `y` | `prism`, `optics`, `metadata`, `cache`, `efs`, `keydata`, `keyrefuge` |
| `CONFIG_EXT4_FS_POSIX_ACL`, `CONFIG_EXT4_FS_SECURITY` | `y` | ACL and SELinux labels on those ext4 partitions |
| `CONFIG_F2FS_FS` | `y` | `/data` |
| `CONFIG_F2FS_FS_XATTR`, `_POSIX_ACL`, `_SECURITY` | `y` | labels and quota on `/data` |
| `CONFIG_QUOTA`, `CONFIG_QFMT_V2` | `y` | the `quota` flag of the `/data` line |
| `CONFIG_ANDROID_BINDERFS` | `y` | binder devices for Android 13 userspace |
| `CONFIG_SECURITY_SELINUX_DEVELOP` | `y` | SELinux |
| `CONFIG_OVERLAY_FS`, `CONFIG_TMPFS_XATTR` | `y` | overlay mounts used by the system |
| `CONFIG_KSU` | `y` | the KernelSU driver is inside this image |
| `CONFIG_SQUASHFS` | absent | not used by this port |

Cross-check on the binary itself: the kernel section holds `erofs` 45 times,
`dm-verity` 10, `linear` 16, `f2fs` 130 and `EXT4-fs` 33. Strings alone prove
little; they agree with the configuration above, which is the proof.

`dm-linear` has no configuration symbol of its own: it is always part of
`dm-mod`, which is present as `CONFIG_BLK_DEV_DM=y`. `CONFIG_DM_VERITY` covers the
verity target that the dynamic partitions of an Android 13 image are built with.

### 8.2 What the ramdisk asks for

The ramdisk of the same `boot.img` contains `fstab.exynos990` (2 917 bytes). The
four dynamic partitions are listed three times each, EROFS first:

```
system   /system   erofs  ro  wait,logical,first_stage_mount
system   /system   ext4   ro  wait,logical,first_stage_mount
system   /system   f2fs   ro  wait,logical,first_stage_mount
product  /product  erofs  ro  wait,logical,first_stage_mount
vendor   /vendor   erofs  ro  wait,logical,first_stage_mount
odm      /odm      erofs  ro  wait,logical,first_stage_mount
```

The rest of the table mounts `prism` and `optics` as ext4, `metadata` as ext4,
`/data` as f2fs with `quota,reservedsize=128M,checkpoint=fs,length=-20480`, and
`efs`, `cpefs`, `keydata`, `keyrefuge` as ext4. First-stage init maps the logical
partitions through `dm-linear` and mounts them read-only, EROFS first.

So the kernel of this build carries every read path that the `fstab` of this
`boot.img` can take: EROFS read with xattr, SELinux xattr and LZ4 decompression,
`dm-linear`, `dm-verity`, ext4 and f2fs.

### 8.3 What section 8 does not prove

- That the EROFS images inside the ROM zip use the on-disk format of Linux 4.19.
  An image written by a recent `mkfs.erofs` with 5.4-era features is refused with
  `unsupported feature` even by a kernel with `CONFIG_EROFS_FS=y`.
- That first-stage init reaches the end of the `fstab` and hands over to
  `system/bin/init`.
- That the SELinux policy of the port accepts the labels carried by the images.
- That the bootloader accepts the image, and that the phone boots. Nothing was
  flashed here.

## 9. Command line and device tree

The header of `boot.img` carries `androidboot.hardware=exynos990 loop.max_part=7`.
The S20 bootloader ignores it: LineageOS says so in the field it leaves
commented, and the kernel tree does the same. The command line that reaches the
kernel is the `chosen/bootargs` of the device tree inside `boot.img`:

```
androidboot.hardware=exynos990 bcm_setup=0xffffff80f8e00000 firmware_class.path=/vendor/firmware
reserve-fimc=0xffffff90f9fe0000 nohugeiomap epx_activate=true fpsimd_check_context=y
rcupdate.rcu_expedited=1 corememsize=8G cgroup.memory=nokmem loop.max_part=7
```

Read back from the `dtb` of this image: container of 340 940 bytes with one
entry, a 340 876-byte flattened tree, 1 817 nodes and 11 737 properties, root
`compatible = "samsung,armv8"`, `dtb-hw_rev = 0`, and the `/chosen` node holding
the line above plus `linux,initrd-start` and `linux,initrd-end`.

What the userspace needs from it:

| Parameter | Consumer |
|---|---|
| `androidboot.hardware=exynos990` | `ro.boot.hardware`, matched against the `vendor` partition by init and the HALs |
| `firmware_class.path=/vendor/firmware` | request_firmware for the Wi-Fi, modem and camera blobs |
| `loop.max_part=7` | loop devices for the vendor images |
| `cgroup.memory=nokmem` | the memory cgroup layout Android 13 expects |
| `corememsize=8G` | the reserved memory layout of the board |

Nothing the system asks for is missing from this tree. The properties that do
not appear here (`androidboot.selinux`, `androidboot.veritymode`,
`androidboot.serialno`, the slot and boot-mode flags) are not in any `boot.img`:
the bootloader adds them at boot. This tree is the one the port's vendor layer was
built against, and the tree was kept as it is apart from the two frequency
values.

Not proven: that this bootloader passes exactly these properties with
verification disabled, and that the vendor layer accepts the result.

## 10. Flashing `boot` alone

Two packages carry the same `boot.img`:

| Package | Path | Use |
|---|---|---|
| `boot-x1s-fit.tar` | Odin, **AP** slot, nothing else selected | writes `boot` only |
| `ArtisanKRNL-x1s-stock-20261214-1950.zip` | TWRP, *Install*, zip | `package_extract_file("files/boot.img", "/dev/block/by-name/boot")`, nothing else |

Both fit the partition: 44 994 560 bytes written into 61 865 984. Neither touches
`super`, `dtbo`, `vbmeta` or `userdata`.

### 10.1 From a shell with root, without Odin

Works in TWRP (already root) or in a booted ROM with `su`:

```bash
adb push boot.img /tmp/boot.img
adb shell "sha256sum /tmp/boot.img"
# 3521f615624f182a12c5104c6711f33352ea6ee9857286aca359e75dd9013652  /tmp/boot.img
adb shell "blockdev --getsize64 /dev/block/by-name/boot"
# 61865984
adb shell "dd if=/tmp/boot.img of=/dev/block/by-name/boot bs=1M"
# 44994560 bytes (42 MiB) copied, ...
adb shell sync
adb reboot
```

Read the `dd` output: it must report 44 994 560 bytes copied. A short write leaves
a mix of the old and the new kernel in the partition. The partition is not A/B:
there is no slot to fall back to, and `boot` is the only copy.

With `su` on a booted ROM, prefix the three `adb shell` commands with `su -c`.

### 10.2 From Odin

1. Power off. Hold **Volume down + Power** until the warning screen, then
   **Volume up** to enter download mode.
2. In Odin, load `boot-x1s-fit.tar` in **AP**. Leave `BL`, `CP`, `CSC` and `USERDATA`
   empty, and leave *Repartition*, *Nand Erase* and *EFS Clear* unchecked.
3. Start. Odin writes one partition, `boot`, and reboots.

A wrong `boot` does not brick the phone: download mode stays reachable with
Volume down + Power, and the stock `boot.img` of the ROM puts it back.

### 10.3 Check the package before writing it

```bash
sha256sum boot-x1s-fit.tar    # must match the value in sha256sums.txt
 tar -tvf boot-x1s-fit.tar    # one member: boot.img, 44994560 bytes
```

A tar with any other member is not an AP package for this job.
