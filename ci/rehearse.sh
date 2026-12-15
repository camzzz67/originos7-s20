#!/usr/bin/env bash
# rehearse.sh - run the whole chain, in the order the workflow runs it, on a
# small fake ROM.
#
# The point: the first real build costs hours, and there may be only one or
# two. This finds the wiring faults first: a stage that reads a file no earlier
# stage wrote, a stage that writes into a copy, a variable that falls back to a
# wrong default, a stage the workflow never calls, a guard that passes when it
# should fail.
#
# How it stays honest:
#   * the command list is not written here: it is taken from
#     .github/workflows/build.yml, step "Build", so the order cannot drift;
#   * every stage runs for real, with test doubles only for the tools this
#     machine does not have (ci/rehearse/bin: sudo, mkfs.erofs, fsck.erofs,
#     lpmake, payload-dumper-go, brotli, getfattr, setfiles);
#   * the fake images are 8 KiB EROFS headers plus a tar: the wiring and the
#     guards run, the EROFS payload does not;
#   * ci/build15.sh and ci/vndk.sh skip themselves under REHEARSE=1, because
#     they need a 938 MB zip and a 4.5 GiB image with fixed sha256. vendor.img
#     and odm.img come from ci/rehearse/vendor-standin.sh instead, and the log
#     says SUBSTITUTE.
#
# Usage:
#   bash ci/rehearse.sh [--keep] [--dir DIR]
# Exit: 0 every stage the workflow gates on passed and tools/release/
#       pack-coherence.sh says PASS; 1 a stage failed; 2 the harness cannot run.
set -uo pipefail
SRC=$(cd "$(dirname "$0")/.." && pwd)
KEEP=0; T=""; KSHA_OVERRIDE=""
while [ $# -gt 0 ]; do
  case "$1" in
    --keep) KEEP=1; shift ;;
    --dir) T=${2:-}; shift 2 ;;
    # Write this sha256 in the kernel pin instead of the real one: the run must
    # stop at ci/kernel-boot.sh and build no zip.
    --kernel-sha) KSHA_OVERRIDE=${2:-}; shift 2 ;;
    -h|--help) sed -n '2,32p' "$0"; exit 0 ;;
    *) echo "usage: $0 [--keep] [--dir DIR]"; exit 2 ;;
  esac
done
[ -n "$T" ] || T=$(mktemp -d /tmp/rehearse.XXXXXX)
[ -d "$T" ] || mkdir -p "$T"

step() { printf '\n=== %s ===\n' "$*"; }

step "0. sandbox $T"
# A copy of the repo: the stages write reports/, work/, out/ and docs/, and the
# real ones must stay untouched.
( cd "$SRC" && tar --exclude=./.git --exclude=./work --exclude=./out \
    --exclude=./reports --exclude=./.content-build --exclude=./.rehearse \
    -cf - . ) | tar -xf - -C "$T"
[ -f "$T/ci/build12.sh" ] || { echo "rehearse: the copy is incomplete"; exit 2; }
chmod +x "$T"/ci/rehearse/bin/* "$T"/ci/rehearse/*.sh 2>/dev/null
export PATH="$T/ci/rehearse/bin:$PATH"
export WORK="$T/work" REHEARSE=1 NO_PUBLISH=1 CONTENT=1
# The real super partition is 8.8 GiB. The fake images are 154 MiB, so the
# bench packs a 320 MiB device instead: same code, same table, small file.
export SUPER_DEVICE=335544320
REHEARSE_DATA="$T/rehearse-data"; export REHEARSE_DATA
export OTA_URL="file://$T/rehearse-data/ota.zip"
export ARTISAN_URL="file://$T/rehearse-data/artisan.zip"

step "1. fake ROM (ci/rehearse/fakeroot.sh)"
( cd "$T" && bash ci/rehearse/fakeroot.sh "$T/rehearse-data" ) || { echo "rehearse: fakeroot failed"; exit 2; }
mkdir -p "$WORK/dl"
cp -f "$T/rehearse-data/ota.zip" "$WORK/dl/vivo-ota.zip"
cp -f "$T/rehearse-data/artisan.zip" "$WORK/dl/artisan.zip"
cp -f "$T/rehearse-data/base.zip" "$WORK/dl/base.zip"

# The kernel of the pack, as the workflow gets it: a boot.img and a pin line.
# The fake kernel boot.img is not the ArtisanROM one, so the chain proves which
# file travels to the zip.
KB="$T/rehearse-data/kernel-boot.img"
[ -s "$KB" ] || { echo "rehearse: fakeroot gave no kernel-boot.img"; exit 2; }
PIN="$T/rehearse-data/kernel-pin.txt"
KSHA=${KSHA_OVERRIDE:-$(sha256sum "$KB" | cut -d' ' -f1)}
KBYTES=$(stat -c%s "$KB")
printf '%s %s rehearse: fake kernel boot.img\n' "$KBYTES" "$KSHA" > "$PIN"
export KERNEL_BOOT_SRC="$KB" KERNEL_PIN_FILE="$PIN" KERNEL_SOURCE_PIN_FILE="$PIN"
# The build boot of the fake kernel: the fake kernel boot after the real
# ramdisk edit. It is the pin of the check-zip control 5 and of the ramdisk
# edit, as kernel/boot-pinned.txt is in a real run.
BPIN="$T/rehearse-data/boot-build-pin.txt"
python3 "$T/hw/boot/lib/ramdisk_edit.py" --boot "$KB" \
  --ref "$T/hw/ref/fstab.exynos990.s20plus" \
  --out "$T/rehearse-data/boot-build.img" >/dev/null || { echo "rehearse: the ramdisk edit failed on the fake kernel boot"; exit 2; }
printf '%s %s rehearse: fake build boot.img\n' \
  "$(stat -c%s "$T/rehearse-data/boot-build.img")" \
  "$(sha256sum "$T/rehearse-data/boot-build.img" | cut -d' ' -f1)" > "$BPIN"
export BOOT_PIN_FILE="$BPIN" BOOT_SOURCE_PIN_FILE="$PIN"
echo "   kernel: $KB ($KBYTES bytes), source pin $KSHA, build pin $(awk '{print $2}' "$BPIN")"

step "2. the command list, read from .github/workflows/build.yml"
python3 - "$T" <<'PY' || { echo "rehearse: cannot read the Build step"; exit 2; }
import sys
T = sys.argv[1]
lines = open(T + "/.github/workflows/build.yml").read().splitlines()
def find(name):
    for i, l in enumerate(lines):
        if l.strip() == "- name: " + name:
            return i
    return -1
i = find("Build")
if i < 0:
    sys.exit("no 'Build' step")
j = -1
for k in range(i, len(lines)):
    if lines[k].strip() == "run: |":
        j = k
        break
if j < 0:
    sys.exit("no 'run: |' under 'Build'")
indent = len(lines[j]) - len(lines[j].lstrip()) + 2
body = []
for k in range(j + 1, len(lines)):
    l = lines[k]
    if l.strip() and (len(l) - len(l.lstrip())) < indent:
        break
    body.append(l[indent:] if len(l) >= indent else "")
text = "\n".join(body)
text = text.replace("${{ inputs.tag }}", "rehearse-1")
# The one substitution: build15 needs the real 938 MB base zip.
text = text.replace("bash ci/build15.sh || exit 1",
                    "bash ci/rehearse/vendor-standin.sh || exit 1")
open(T + "/rehearse-build.sh", "w").write("#!/usr/bin/env bash\n" + text + "\n")
print("   %d commands, wrote rehearse-build.sh" % len(body))
PY
chmod +x "$T/rehearse-build.sh"

step "3. the workflow's Build step, once"
( cd "$T" && bash ./rehearse-build.sh ) > "$T/rehearse.log" 2>&1
RC=$?
echo "   exit code: $RC (this is the exit code of the whole Build step)"
echo "   log: $T/rehearse.log"

# The Build step exported KERNEL_BOOT inside its own shell; this one needs it
# for tools/release/pack-coherence.sh, which compares the boot.img of the zip
# with the file the run chose.
if [ -s "$T/work/kernel/boot.path" ]; then
  KERNEL_BOOT=$(cat "$T/work/kernel/boot.path"); export KERNEL_BOOT
fi

step "4. the stages that ran, and their own verdicts"
grep -aE '^(=== |KERNEL_BOOT |KERNEL-BOOT|VIVO-NEUTRALIZE|PATCHES ok|FIT cut|FIT-IMAGES|SELFTEST|MAPPING |VNDK |VENDOR |ODM |PORTPROPS|SUPER |TABLE OK|ZIPBUILT|IMAGE |BRAND |ZIP |RESULT |SKIP |SUBSTITUTE|ERROR:|AVERTISSEMENT)' "$T/rehearse.log" \
  | sed 's/^/   /' | head -90

step "5. the guards that spoke"
grep -aE 'ECHEC|ERROR|FAIL|MANQUE|not in system.img|WARN' "$T/rehearse.log" | sed 's/^/   /' | head -40

step "6. pack coherence"
if [ -f "$T/out/OriginOS7-S20.zip" ]; then
  PCOUT=$( cd "$T" && bash tools/release/pack-coherence.sh out/OriginOS7-S20.zip --out out --work work 2>&1 ); PC=$?
  printf '%s\n' "$PCOUT" | sed 's/^/   /'
else
  echo "   no zip: ci/build12.sh did not finish"; PC=1
fi

step "7. reports"
for f in "$T/reports/tree.txt" "$T/reports/abort.txt"; do
  [ -f "$f" ] && echo "   $f: $(head -1 "$f")"
done
echo "   report sections: $(grep -ac '^## ' "$T/reports/last-run.md" 2>/dev/null || echo 0) in reports/last-run.md"

if [ "$KEEP" = 1 ]; then echo "kept: $T"; else echo "sandbox: $T"; fi
[ "$RC" = 0 ] && [ "${PC:-1}" = 0 ] && { echo "REHEARSE PASS"; exit 0; }
echo "REHEARSE FAIL (build rc=$RC, pack rc=${PC:-?})"
exit 1
