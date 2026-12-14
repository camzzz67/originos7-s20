#!/bin/sh
# selftest.sh - prove the four SELinux tools without a phone and without an image.
#
# It uses the trees in fixtures/:
#   - a vendor /etc/selinux tree with a small vendor_sepolicy.cil;
#   - a dmesg with three distinct refusals, one of them repeated three times.
#
# What it checks:
#   1. 01-state.sh reads the version, the digest and the mode, and reports a
#      domain that is missing from the CIL;
#   2. 01-state.sh reports the same domain once it is compiled in;
#   3. 02 --check lists the domains the fixture CIL declares, and writes nothing;
#   4. 02 --apply adds one statement per domain, and the square brackets balance;
#   5. 02 --revert puts the CIL back byte for byte (same sha256);
#   6. 02 refuses a domain name it cannot find (exit 3);
#   7. 03-collect-denials.sh --from sorts the refusals by frequency;
#   8. 04-gen-allow.py turns them into rules, with a warning where it matters;
#   9. 04-gen-allow.py on an empty input says so instead of writing rules.
#
# This proves the parsing and the arithmetic. It proves nothing about a phone:
# the logs are synthetic and no policy is compiled.
#
# Usage: sh hw/sepolicy/selftest.sh
# Exit: 0 every check passed, 1 one or more failed.

set -u

HERE=$(CDPATH= cd -- "$(dirname -- "$0")" 2>/dev/null && pwd) || HERE="."
FIX=$HERE/fixtures
T=$(mktemp -d 2>/dev/null || echo "/tmp/sepolicy-selftest-$$")
mkdir -p "$T" || exit 1
trap 'rm -rf "$T"' 0 1 2 15

PASS=0
FAIL=0

pass() { PASS=$((PASS + 1)); printf 'OK   %s\n' "$1"; }
fail() { FAIL=$((FAIL + 1)); printf 'FAIL %s\n' "$1"; }

has() {
  if grep -q -F -- "$2" "$3" 2>/dev/null; then pass "$1"; else fail "$1 (no \"$2\" in $(basename "$3"))"; fi
}
hasnt() {
  if grep -q -F -- "$2" "$3" 2>/dev/null; then fail "$1 (found \"$2\")"; else pass "$1"; fi
}
same() {
  if [ "$2" = "$3" ]; then pass "$1"; else fail "$1 (wanted $2, got $3)"; fi
}
same_file() {
  a=$(sha256sum "$2" | cut -d' ' -f1); b=$(sha256sum "$3" | cut -d' ' -f1)
  if [ "$a" = "$b" ]; then pass "$1"; else fail "$1 (sha256 $a != $b)"; fi
}

echo "1. 01-state.sh on the fixture tree"
cp -R "$FIX/vendor" "$T/vendor"
sh "$HERE/01-state.sh" --vendor "$T/vendor" --check-type gcam_config > "$T/s1.txt" 2>&1
same "exit 3 with warnings" 3 $?
has  "reads plat_sepolicy_vers.txt" "202604" "$T/s1.txt"
has  "reads the plat digest"        "ff3041d3a7edff36c930712e8b316d1746f0d9bb178cba6215705d64257e51ad" "$T/s1.txt"
has  "names the mapping file"       "/system/etc/selinux/mapping/202604.cil" "$T/s1.txt"
has  "says enforcing"               "Expected first boot: ENFORCING" "$T/s1.txt"
has  "flags the camera domain"      "gcam_config: MISSING" "$T/s1.txt"
has  "flags the missing precompiled" "no precompiled_sepolicy" "$T/s1.txt"

echo "2. 01-state.sh once the camera domain is compiled in"
printf '(type gcam_config)\n(typeattributeset domain (gcam_config))\n' >> "$T/vendor/etc/selinux/vendor_sepolicy.cil"
sh "$HERE/01-state.sh" --vendor "$T/vendor" > "$T/s2.txt" 2>&1
has  "camera domain present" "gcam_config: compiled into vendor_sepolicy.cil" "$T/s2.txt"
hasnt "no camera warning"    "gcam_config: MISSING" "$T/s2.txt"

echo "3. 02 --check"
cp -R "$FIX/vendor" "$T/v2"
BEFORE=$(sha256sum "$T/v2/etc/selinux/vendor_sepolicy.cil" | cut -d' ' -f1)
sh "$HERE/02-vendor-permissive.sh" --tree "$T/v2" > "$T/s3.txt" 2>&1
same "exit 0 on a clean check" 0 $?
has  "finds hal_audio_default" "(typepermissive hal_audio_default)" "$T/s3.txt"
has  "finds hal_camera_default" "(typepermissive hal_camera_default)" "$T/s3.txt"
hasnt "ignores a non-domain type" "(typepermissive vendor_camera_prop)" "$T/s3.txt"
same_file "check wrote nothing" "$FIX/vendor/etc/selinux/vendor_sepolicy.cil" "$T/v2/etc/selinux/vendor_sepolicy.cil"
same "check left the CIL alone" "$BEFORE" "$(sha256sum "$T/v2/etc/selinux/vendor_sepolicy.cil" | cut -d' ' -f1)"

echo "4. 02 --apply"
sh "$HERE/02-vendor-permissive.sh" --tree "$T/v2" --apply > "$T/s4.txt" 2>&1
same "exit 0" 0 $?
has  "writes the marker"   "OriginOS7 first-boot permissive" "$T/v2/etc/selinux/vendor_sepolicy.cil"
has  "writes one statement" "(typepermissive hal_camera_default)" "$T/v2/etc/selinux/vendor_sepolicy.cil"
has  "keeps the old text"   "(allow hal_camera_default camera_device" "$T/v2/etc/selinux/vendor_sepolicy.cil"
N=$(grep -c '^(typepermissive ' "$T/v2/etc/selinux/vendor_sepolicy.cil")
same "one statement per domain" 2 "$N"
if [ -s "$T/v2/etc/selinux/vendor_sepolicy.cil.orig" ]; then pass "keeps the original CIL"; else fail "no .orig kept"; fi
sh "$HERE/02-vendor-permissive.sh" --tree "$T/v2" --apply > "$T/s4b.txt" 2>&1
same "a second apply is refused" 1 $?

echo "5. 02 --revert"
sh "$HERE/02-vendor-permissive.sh" --tree "$T/v2" --revert > "$T/s5.txt" 2>&1
same "exit 0" 0 $?
same_file "CIL is byte for byte the fixture" "$FIX/vendor/etc/selinux/vendor_sepolicy.cil" "$T/v2/etc/selinux/vendor_sepolicy.cil"
hasnt "marker gone" "OriginOS7 first-boot permissive" "$T/v2/etc/selinux/vendor_sepolicy.cil"

echo "6. 02 refuses an unverified name"
cp -R "$FIX/vendor" "$T/v3"
sh "$HERE/02-vendor-permissive.sh" --tree "$T/v3" --domain hal_audio_default_x --apply > "$T/s6.txt" 2>&1
same "exit 3" 3 $?
has  "says why" "unverified" "$T/s6.txt"
same_file "nothing written" "$FIX/vendor/etc/selinux/vendor_sepolicy.cil" "$T/v3/etc/selinux/vendor_sepolicy.cil"

echo "7. 03-collect-denials.sh --from"
mkdir -p "$T/col/raw"
cp "$FIX/dmesg.txt" "$T/col/raw/dmesg.txt"
: > "$T/col/raw/logcat.txt"
: > "$T/col/raw/audit.txt"
cp "$FIX/collected/raw/props.txt" "$T/col/raw/props.txt"
sh "$HERE/03-collect-denials.sh" --from "$T/col" --out "$T/col" > "$T/s7.txt" 2>&1
same "exit 0" 0 $?
has  "wrote the aggregate"   "denials.tsv" "$T/s7.txt"
has  "counts the repeat"     "3	denied	hal_audio_default	vendor_configs_file	file	open read" "$T/col/denials.tsv"
TOP=$(sed -n '2p' "$T/col/denials.tsv" | cut -f1)
same "most frequent first" 3 "$TOP"
has  "keeps permissive=1 rule" "hal_camera_default	camera_device	chr_file" "$T/col/denials.tsv"
has  "keeps the granted line" "granted	init	sysfs_leds	dir" "$T/col/denials.tsv"

echo "8. 04-gen-allow.py"
python3 "$HERE/04-gen-allow.py" --input "$T/col/denials.raw" --out "$T/rules" > "$T/s8.txt" 2>&1
same "exit 0" 0 $?
has  "writes the rule"      "allow hal_camera_default camera_device:chr_file { ioctl read write };" "$T/rules/candidate.te"
has  "warns on init"        "WARNING: \`init\` is part of the boot chain" "$T/rules/candidate.te"
has  "warns on broad type"  "target \`sysfs\` is a whole class of files" "$T/rules/candidate.te"
has  "notes permissive=1"   "1 of the 1 lines say \`permissive=1\`" "$T/rules/candidate.te"
has  "writes the report"    "Candidate rules from the refusals" "$T/rules/REPORT.md"
has  "says it is not a policy" "NOT a policy yet" "$T/rules/candidate.te"
python3 "$HERE/04-gen-allow.py" --input "$T/col/denials.raw" --out "$T/rules2" --min-count 2 > "$T/s8b.txt" 2>&1
hasnt "min-count drops the rare rule" "allow hal_camera_default camera_device" "$T/rules2/candidate.te"

echo "9. 04 on an empty input"
: > "$T/empty.txt"
python3 "$HERE/04-gen-allow.py" --input "$T/empty.txt" --out "$T/rules3" > "$T/s9.txt" 2>&1
same "exit 1" 1 $?
has  "says there is no avc line" "no avc: line" "$T/s9.txt"
if [ -f "$T/rules3/candidate.te" ]; then fail "wrote rules from nothing"; else pass "wrote no rules"; fi

echo "10. 02 --img without erofs-utils"
if command -v mkfs.erofs >/dev/null 2>&1; then
  echo "SKIP mkfs.erofs is installed here: the --img path is not exercised"
else
  : > "$T/fake.img"
  sh "$HERE/02-vendor-permissive.sh" --img "$T/fake.img" --apply > "$T/s10.txt" 2>&1
  same "exit 2 when the tool is missing" 2 $?
  has  "names the package" "erofs-utils" "$T/s10.txt"
  has  "shows the manual command" "mkfs.erofs -zlz4hc,12" "$T/s10.txt"
fi

echo
echo "--------------------------------------------------------"
printf 'passed %d, failed %d\n' "$PASS" "$FAIL"
echo "--------------------------------------------------------"
[ "$FAIL" = 0 ] || exit 1
exit 0
