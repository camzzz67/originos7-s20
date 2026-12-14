# Stability: SELinux, memory, boot, performance

Full analysis: [docs/CORE.md §5](../../../docs/CORE.md).

## SELinux permissive

Knox first: the warranty bit is written by the bootloader when it is unlocked.
It is already set. Changing SELinux does not write it again. Knox apps do not
run on a vivo framework anyway, so there is nothing left to break there.

Two ways to be permissive:

| Method | Lasts | Cost |
|---|---|---|
| `androidboot.selinux=permissive` in the kernel command line | every boot, from the first second | edit `boot.img`, rebuild, flash |
| `su -c setenforce 0` after boot | until the next reboot | Magisk root, one command |

Use the second one for debugging. A reboot returns to enforcing, so forgotten
problems do not stay hidden.

Do not put permissive in `vendor` init scripts "to be safe". It hides the very
denials the port needs to collect.

### What permissive does not fix

- a missing file, a wrong owner, or a missing service: still fails;
- a VINTF mismatch: still fails, and permissive has nothing to do with it;
- `avc: denied` lines keep appearing. Collect them, then write the exact rule.

Rule template: `../sepolicy/core_vendor.te`. Add a rule only after the denial
names it. The rules belong to the vendor policy, which means `ci/`, not
`system`.

## Memory

| Item | Reality |
|---|---|
| zram | configured by `/vendor/etc/fstab.exynos990`, not by a property |
| lmkd | Android 17 uses lmkd and PSI, not `/sys/module/lowmemorykiller/parameters/minfree` |
| `ro.config.low_ram` | must stay `false` on 8 or 12 GiB |

Read-only checks:

```sh
cat /proc/swaps
cat /sys/block/zram0/disksize
cat /proc/pressure/memory
dumpsys meminfo | head -30
logcat -b events -d | grep -i lmkd | tail -20
```

If `/proc/swaps` is empty, zram is not set up. That is a vendor fstab problem,
not a tuning problem. Do not create a swap file by hand.

A tuning value without a measurement is a risk. Measure first.

## Boot

| Lever | Effect | Risk |
|---|---|---|
| Wait 15 minutes at first boot | ports often reboot once by themselves | none |
| `ro.hw_timeout_multiplier=10` | longer init timeouts; a slow service does not kill the boot | low |
| SELinux permissive | removes denials from the boot path | medium: hides errors |

The rest (init service order, mounts, `ueventd`) lives in `boot` and in the
vendor. Changing it without a test is the fastest way to a phone that does not
boot.

## Performance

What makes a real difference, in order:

1. **120 Hz in FHD.** The S20 does not do 120 Hz in QHD. QHD keeps 60 Hz and
   adds heat. This is a display setting, not a property.
2. **zram present.** Measured with the commands above.
3. **No aggressive debloat.** Removing vivo services to save memory usually
   breaks more than it saves.
4. **No `debug.sf.*` or benchmark properties.** A wrong value gives a black
   screen or a reboot.

## Do not touch

```
ro.boot.warranty_bit
ro.warranty_bit
ro.boot.verifiedbootstate
ro.boot.flash.locked
```

These come from the bootloader. Falsifying them repairs nothing and can make
services refuse to start.
