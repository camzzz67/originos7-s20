#!/bin/sh
# selftest-boot-tools.sh - test first-boot-capture.sh and boot-restore.sh with
# a fake phone, no device, no network.
#
# A small adb replaces the real one on PATH. It serves files from a fake device
# root, so every command of the two scripts runs for real: the reads, the
# pulls, the pushes, the dd, the hashes.
#
#   sh tools/device/selftest-boot-tools.sh
#
# Needs python3 (for the fake adb), sha256sum, zip, mktemp.

set -u
HERE=$(cd "$(dirname "$0")" && pwd) || exit 2
WORK=${TMPDIR:-/tmp}/boot-tools-selftest
FAIL=0

say() { printf '%s\n' "$*"; }
check() { # <name> <condition>
    if eval "$2"; then say "  PASS  $1"; else say "  FAIL  $1"; FAIL=$((FAIL + 1)); fi
}

for t in python3 sha256sum zip mktemp; do
    command -v "$t" >/dev/null 2>&1 || { say "STOP: $t is missing (Debian/Ubuntu: sudo apt install $t)"; exit 2; }
done

rm -rf "$WORK"; mkdir -p "$WORK/bin" "$WORK/dev" "$WORK/out"

# ------------------------------------------------------------- the fake adb
cat > "$WORK/bin/adb" <<'PY'
#!/usr/bin/env python3
import hashlib, os, shutil, sys

ROOT = os.environ.get("FAKE_ADB_ROOT", "/nonexistent")
args = sys.argv[1:]
if not os.path.isdir(ROOT) or os.path.exists(os.path.join(ROOT, ".no-device")):
    sys.exit(1)

def dev(p):
    return os.path.join(ROOT, p.lstrip("/"))

def sha(p):
    try:
        h = hashlib.sha256()
        with open(dev(p), "rb") as f:
            for b in iter(lambda: f.read(1 << 20), b""):
                h.update(b)
        return h.hexdigest()
    except OSError:
        return None

def shell(cmd):
    c = cmd.strip()
    if c == "getprop":
        p = dev("/system/build.prop")
        if os.path.exists(p):
            sys.stdout.write(open(p).read()); return 0
        return 1
    if c == "dmesg":
        p = dev("/dmesg.txt")
        if os.path.exists(p): sys.stdout.write(open(p).read()); return 0
        return 1
    if c == "lshal":
        p = dev("/lshal.txt")
        if os.path.exists(p): sys.stdout.write(open(p).read()); return 0
        return 1
    if c.startswith("logcat"):
        p = dev("/logcat.txt")
        if os.path.exists(p): sys.stdout.write(open(p).read()); return 0
        return 1
    if c == "lpdump":
        p = dev("/lpdump.txt")
        if os.path.exists(p): sys.stdout.write(open(p).read()); return 0
        return 1
    if c == "mount":
        p = dev("/mounts.txt")
        if os.path.exists(p): sys.stdout.write(open(p).read()); return 0
        return 1
    if c.startswith("ls -l "):
        d = dev(c.split(" ", 2)[2])
        if not os.path.isdir(d): return 1
        for n in sorted(os.listdir(d)):
            sys.stdout.write("lrwxrwxrwx 1 root root 16 2026-01-01 00:00 %s\n" % n)
        return 0
    if c.startswith("cat "):
        p = dev(c[4:])
        if os.path.exists(p): sys.stdout.write(open(p).read()); return 0
        return 1
    if c.startswith("test -f "):
        return 0 if os.path.isfile(dev(c[8:])) else 1
    if c.startswith("blockdev --getsize64 "):
        p = dev(c[21:])
        if not os.path.exists(p): return 1
        print(os.path.getsize(p)); return 0
    if c.startswith("sha256sum "):
        v = sha(c[10:])
        if v is None: return 1
        print("%s  %s" % (v, c[10:])); return 0
    if c.startswith("dd "):
        parts = dict(p.split("=", 1) for p in c.split()[1:] if "=" in p)
        src, dst = dev(parts["if"]), dev(parts["of"])
        os.makedirs(os.path.dirname(dst), exist_ok=True)
        shutil.copyfile(src, dst); return 0
    if c.startswith("rm -f "):
        try: os.unlink(dev(c[5:]))
        except OSError: pass
        return 0
    return 1

if args and args[0] == "get-state":
    print("device"); sys.exit(0)
if args and args[0] == "get-serialno":
    print("FAKE-SERIAL"); sys.exit(0)
if args and args[0] == "devices":
    print("List of devices attached"); print("FAKE-SERIAL\tdevice"); sys.exit(0)
if args and args[0] == "shell":
    sys.exit(shell(" ".join(args[1:])))
if args and args[0] == "pull":
    src, dst = dev(args[1]), args[2]
    if os.path.isdir(src):
        shutil.copytree(src, dst, dirs_exist_ok=True); sys.exit(0)
    if not os.path.isfile(src): sys.exit(1)
    os.makedirs(os.path.dirname(dst) or ".", exist_ok=True)
    shutil.copyfile(src, dst); sys.exit(0)
if args and args[0] == "push":
    src, dst = args[1], dev(args[2])
    if not os.path.isfile(src): sys.exit(1)
    os.makedirs(os.path.dirname(dst), exist_ok=True)
    shutil.copyfile(src, dst); sys.exit(0)
sys.exit(1)
PY
chmod +x "$WORK/bin/adb"
export FAKE_ADB_ROOT="$WORK/dev"
export PATH="$WORK/bin:$PATH"

# ----------------------------------------------------------- a full device
build_device() { # <mode: full|sparse>
    mode=$1
    rm -rf "$WORK/dev"; mkdir -p "$WORK/dev/dev/block/by-name" "$WORK/dev/system"
    printf 'ro.product.device=x1s\nro.build.version.sdk=37\n' > "$WORK/dev/system/build.prop"
    printf '[    0.000000] Booting Linux\n' > "$WORK/dev/dmesg.txt"
    printf 'android.hardware.health@2.1::IHealth/default\n' > "$WORK/dev/lshal.txt"
    printf '01-01 00:00:00.000  1234  1234 E AndroidRuntime: boot\n' > "$WORK/dev/logcat.txt"
    printf 'super: 3 extents\n    system 7258865664\n    system_ext 357175296\n    vendor 1072431104\n' > "$WORK/dev/lpdump.txt"
    printf '/dev/block/by-name/boot on / type ext4\n' > "$WORK/dev/mounts.txt"
    mkdir -p "$WORK/dev/proc"
    printf 'console=ttySAC2\n' > "$WORK/dev/proc/cmdline"
    printf 'Linux version 5.10\n' > "$WORK/dev/proc/version"
    head -c 4096 /dev/zero | tr '\0' 'B' > "$WORK/dev/dev/block/by-name/boot"
    head -c 4096 /dev/zero | tr '\0' 'D' > "$WORK/dev/dev/block/by-name/dtbo"
    head -c 4096 /dev/zero | tr '\0' 'S' > "$WORK/dev/dev/block/by-name/super"
    if [ "$mode" = full ]; then
        mkdir -p "$WORK/dev/sys/fs/pstore" "$WORK/dev/tmp" "$WORK/dev/cache/recovery" \
                 "$WORK/dev/sdcard/OriginOS7-images" "$WORK/dev/sdcard/OriginOS7-backup"
        printf 'ramoops: panic\n' > "$WORK/dev/sys/fs/pstore/console-ramoops-0"
        printf 'last kmsg\n' > "$WORK/dev/proc/last_kmsg"
        printf 'recovery session\n' > "$WORK/dev/tmp/recovery.log"
        printf 'last log\n' > "$WORK/dev/cache/recovery/last_log"
        for p in system system_ext product vendor odm; do
            head -c 2048 /dev/zero | tr '\0' "$(echo "$p" | cut -c1)" > "$WORK/dev/sdcard/OriginOS7-images/$p.img"
        done
        head -c 4096 /dev/zero | tr '\0' 'K' > "$WORK/dev/sdcard/OriginOS7-backup/boot.img"
        head -c 4096 /dev/zero | tr '\0' 'J' > "$WORK/dev/sdcard/OriginOS7-backup/dtbo.img"
    fi
}

say "SELFTEST boot tools"
say "work: $WORK"

say ""
say "1. capture on a full device"
build_device full
sh "$HERE/first-boot-capture.sh" --out "$WORK/out/full" > "$WORK/out/cap-full.log" 2>&1
check "exit 0" '[ $? -eq 0 ]'
check "zip written" '[ -s "$WORK/out/full.zip" ]'
check "resume says complete" 'grep -q "VERDICT: complete" "$WORK/out/full/resume.txt"'
check "resume lists the pstore files" 'grep -q "found   raw/pstore" "$WORK/out/full/resume.txt"'
check "partitions.tsv holds the boot hash" 'awk -F"\t" "\$1==\"boot\" && \$2==4096 && length(\$3)==64" "$WORK/out/full/partitions.tsv" | grep -q .'
check "partitions.tsv holds the five images" '[ "$(grep -c "no-image-on-device" "$WORK/out/full/partitions.tsv")" -eq 0 ] && [ "$(wc -l < "$WORK/out/full/partitions.tsv")" -eq 8 ]'
check "getprop captured" '[ -s "$WORK/out/full/text/getprop.txt" ]'

say ""
say "2. capture on a bare device"
build_device sparse
sh "$HERE/first-boot-capture.sh" --out "$WORK/out/sparse" > "$WORK/out/cap-sparse.log" 2>&1
check "exit 1 when items are missing" '[ $? -eq 1 ]'
check "resume says partial" 'grep -q "VERDICT: partial" "$WORK/out/sparse/resume.txt"'
check "resume names a missing item" 'grep -q "MISSING raw/pstore" "$WORK/out/sparse/resume.txt"'
check "sizes still come from lpdump" 'awk -F"\t" "\$1==\"system\" && \$2==7258865664 && \$3==\"no-image-on-device\"" "$WORK/out/sparse/partitions.tsv" | grep -q .'

say ""
say "3. capture without a device"
touch "$WORK/dev/.no-device"
sh "$HERE/first-boot-capture.sh" --out "$WORK/out/nodev" > "$WORK/out/cap-nodev.log" 2>&1
check "exit 2 without a device" '[ $? -eq 2 ]'
rm -f "$WORK/dev/.no-device"

say ""
say "4. restore refuses a wrong backup"
build_device full
printf 'not the saved image\n' > "$WORK/dev/sdcard/OriginOS7-backup/boot.img"
before=$(sha256sum "$WORK/dev/dev/block/by-name/boot" | cut -d' ' -f1)
sh "$HERE/boot-restore.sh" > "$WORK/out/res-bad.log" 2>&1
check "exit 4 on a wrong hash" '[ $? -eq 4 ]'
check "says it refused" 'grep -q "REFUSED" "$WORK/out/res-bad.log"'
check "the boot partition was not touched" '[ "$(sha256sum "$WORK/dev/dev/block/by-name/boot" | cut -d" " -f1)" = "$before" ]'

say ""
say "5. restore writes the good backup, and reads it back"
build_device full
GOOD=$(sha256sum "$WORK/dev/sdcard/OriginOS7-backup/boot.img" | cut -d' ' -f1)
before=$(sha256sum "$WORK/dev/dev/block/by-name/boot" | cut -d' ' -f1)
BOOT_EXPECTED_SHA256=$GOOD sh "$HERE/boot-restore.sh" > "$WORK/out/res-ok.log" 2>&1
check "exit 0 on the good backup" '[ $? -eq 0 ]'
check "says it verified" 'grep -q "verified: the partition holds the backup" "$WORK/out/res-ok.log"'
check "the partition now holds the backup" '[ "$(sha256sum "$WORK/dev/dev/block/by-name/boot" | cut -d" " -f1)" = "$GOOD" ]'
check "the partition changed" '[ "$(sha256sum "$WORK/dev/dev/block/by-name/boot" | cut -d" " -f1)" != "$before" ]'
check "the override is announced" 'grep -q "OVERRIDDEN by BOOT_EXPECTED_SHA256" "$WORK/out/res-ok.log"'

say ""
say "6. restore with --dtbo, and in dry run"
build_device full
DT=$(sha256sum "$WORK/dev/sdcard/OriginOS7-backup/dtbo.img" | cut -d' ' -f1)
BOOT_EXPECTED_SHA256=$(sha256sum "$WORK/dev/sdcard/OriginOS7-backup/boot.img" | cut -d' ' -f1) \
    sh "$HERE/boot-restore.sh" --dtbo > "$WORK/out/res-dtbo.log" 2>&1
check "exit 0 with --dtbo" '[ $? -eq 0 ]'
check "dtbo restored" '[ "$(sha256sum "$WORK/dev/dev/block/by-name/dtbo" | cut -d" " -f1)" = "$DT" ]'

build_device full
before=$(sha256sum "$WORK/dev/dev/block/by-name/boot" | cut -d' ' -f1)
BOOT_EXPECTED_SHA256=$(sha256sum "$WORK/dev/sdcard/OriginOS7-backup/boot.img" | cut -d' ' -f1) \
    sh "$HERE/boot-restore.sh" --dry-run > "$WORK/out/res-dry.log" 2>&1
check "exit 0 in dry run" '[ $? -eq 0 ]'
check "dry run writes nothing" '[ "$(sha256sum "$WORK/dev/dev/block/by-name/boot" | cut -d" " -f1)" = "$before" ]'
check "dry run says so" 'grep -q "DRY RUN" "$WORK/out/res-dry.log"'

say ""
say "7. restore without a backup, and without adb"
build_device full
rm -f "$WORK/dev/sdcard/OriginOS7-backup/boot.img"
sh "$HERE/boot-restore.sh" > "$WORK/out/res-nobk.log" 2>&1
check "exit 3 without a backup" '[ $? -eq 3 ]'

env PATH=/usr/bin:/bin sh "$HERE/boot-restore.sh" > "$WORK/out/res-noadb.log" 2>&1
check "exit 2 without adb" '[ $? -eq 2 ]'

say ""
if [ "$FAIL" -eq 0 ]; then say "SELFTEST PASSED"; exit 0; fi
say "SELFTEST FAILED: $FAIL check(s)"
exit 1
