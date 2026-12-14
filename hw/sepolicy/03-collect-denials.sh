#!/bin/sh
# 03-collect-denials.sh - collect the SELinux refusals of the first boot.
#
# At first boot the phone refuses access before anything is visible. This script
# takes the two logs that hold the AVC lines, plus the few properties that say
# in which mode the phone actually is, and gives one list, one line per distinct
# refusal, sorted by how often it happens.
#
#   sh hw/sepolicy/03-collect-denials.sh --wait 240 --out reports/selinux-1
#   sh hw/sepolicy/03-collect-denials.sh --serial R58M12ABCDE
#   sh hw/sepolicy/03-collect-denials.sh --from reports/selinux-1   # offline
#
# --wait polls adb until the phone answers, so the script is already running
# when the first boot finishes. It does not change anything on the phone: only
# getprop, getenforce, dmesg and logcat are read.
#
# Output in --out DIR:
#   raw/props.txt     mode, policy version, build type
#   raw/dmesg.txt     kernel log (holds the AVC lines when audit is on)
#   raw/logcat.txt    all log buffers
#   raw/audit.txt     /data/misc/audit/audit.log when it is readable
#   denials.raw       every AVC line found, unchanged
#   denials.txt       distinct refusals, most frequent first
#   denials.tsv       count, decision, source, target, class, permissions
#   REPORT.md         summary, with the next command
#
# Then: python3 hw/sepolicy/04-gen-allow.py --out DIR --input DIR/denials.raw
#
# Exit: 0 collected, 1 usage, 2 no device or no adb.

set -u

HERE=$(CDPATH= cd -- "$(dirname -- "$0")" 2>/dev/null && pwd) || HERE="."
ROOT=$(cd "$HERE/../.." && pwd)

OUT=""
FROM=""
SERIAL=""
WAIT=0

while [ $# -gt 0 ]; do
  case "$1" in
    --out) OUT=${2:-}; shift 2 ;;
    --from) FROM=${2:-}; shift 2 ;;
    --serial) SERIAL=${2:-}; shift 2 ;;
    --wait) WAIT=${2:-0}; shift 2 ;;
    -h|--help) sed -n '2,31p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
    *) echo "unknown option: $1" >&2; exit 1 ;;
  esac
done

die() { printf 'ERROR %s\n' "$*" >&2; exit 1; }
ok()  { printf 'OK    %s\n' "$*"; }
warn() { printf 'WARN  %s\n' "$*"; }

ADB="adb"
[ -n "$SERIAL" ] && ADB="adb -s $SERIAL"

if [ -n "$FROM" ]; then
  OUT=${OUT:-$FROM}
  [ -d "$FROM" ] || die "no such directory: $FROM"
  mkdir -p "$OUT/raw" || exit 1
  for f in props dmesg logcat audit; do
    if [ -f "$FROM/raw/$f.txt" ] && [ "$FROM/raw/$f.txt" != "$OUT/raw/$f.txt" ]; then
      cp "$FROM/raw/$f.txt" "$OUT/raw/$f.txt"
    fi
  done
  ok "offline: reading $FROM/raw"
else
  command -v adb >/dev/null 2>&1 || die "adb is missing"
  OUT=${OUT:-$ROOT/reports/selinux-$(date -u +%Y%m%d-%H%M%S)}
  mkdir -p "$OUT/raw" || exit 1

  if [ "$WAIT" -gt 0 ]; then
    printf 'waiting for the phone (max %s s)...' "$WAIT"
    n=0
    while [ "$n" -lt "$WAIT" ]; do
      st=$($ADB get-state 2>/dev/null | tr -d '\r')
      [ "$st" = device ] && break
      n=$((n + 10)); sleep 10; printf '.'
    done
    echo
    [ "$($ADB get-state 2>/dev/null | tr -d '\r')" = device ] || die "the phone did not answer in ${WAIT}s"
  fi
  $ADB get-state >/dev/null 2>&1 || die "no device. Check 'adb devices' and the RSA prompt."

  echo "--- props"
  {
    echo "# read $(date -u +%Y-%m-%dT%H:%M:%SZ)"
    echo "ro.build.type=$($ADB shell getprop ro.build.type 2>/dev/null | tr -d '\r')"
    echo "ro.debuggable=$($ADB shell getprop ro.debuggable 2>/dev/null | tr -d '\r')"
    echo "ro.boot.selinux=$($ADB shell getprop ro.boot.selinux 2>/dev/null | tr -d '\r')"
    echo "ro.vendor.build.version.sdk=$($ADB shell getprop ro.vendor.build.version.sdk 2>/dev/null | tr -d '\r')"
    echo "getenforce=$($ADB shell getenforce 2>/dev/null | tr -d '\r')"
    echo "enforce=$($ADB shell cat /sys/fs/selinux/enforce 2>/dev/null | tr -d '\r')"
    echo "policyvers=$($ADB shell cat /sys/fs/selinux/policyvers 2>/dev/null | tr -d '\r')"
    echo "boot_completed=$($ADB shell getprop sys.boot_completed 2>/dev/null | tr -d '\r')"
  } > "$OUT/raw/props.txt"
  ok "props: $(grep -c . "$OUT/raw/props.txt") lines"

  echo "--- dmesg"
  $ADB shell dmesg > "$OUT/raw/dmesg.txt" 2>/dev/null
  if [ ! -s "$OUT/raw/dmesg.txt" ]; then
    $ADB shell su -c dmesg > "$OUT/raw/dmesg.txt" 2>/dev/null
  fi
  if [ -s "$OUT/raw/dmesg.txt" ]; then
    ok "dmesg: $(grep -c 'avc:' "$OUT/raw/dmesg.txt") AVC line(s)"
  else
    warn "dmesg is empty. It needs root on a user build: 'adb root' or Magisk"
    : > "$OUT/raw/dmesg.txt"
  fi

  echo "--- logcat"
  $ADB logcat -b all -d > "$OUT/raw/logcat.txt" 2>/dev/null
  if [ -s "$OUT/raw/logcat.txt" ]; then
    ok "logcat: $(grep -c 'avc:' "$OUT/raw/logcat.txt") AVC line(s)"
  else
    warn "logcat is empty"
    : > "$OUT/raw/logcat.txt"
  fi

  echo "--- audit"
  $ADB shell su -c cat /data/misc/audit/audit.log > "$OUT/raw/audit.txt" 2>/dev/null
  [ -s "$OUT/raw/audit.txt" ] || : > "$OUT/raw/audit.txt"
  ok "audit: $(grep -c 'avc:' "$OUT/raw/audit.txt") AVC line(s)"
fi

echo
echo "--- aggregate"
cat "$OUT/raw/dmesg.txt" "$OUT/raw/logcat.txt" "$OUT/raw/audit.txt" 2>/dev/null \
  | grep -a 'avc:' > "$OUT/denials.raw"
TOTAL=$(wc -l < "$OUT/denials.raw")
ok "$TOTAL AVC line(s) in denials.raw"
if [ "$TOTAL" -eq 0 ]; then
  warn "no AVC line. Either the policy is clean, or audio/dmesg is closed."
fi

# One line per distinct rule: decision, source, target, class, permissions.
# pid, comm, path, ino and time differ for the same rule and are dropped.
# The permissions of one rule can differ from line to line (`read` then
# `open`): they are merged, not counted twice.
awk '
function fld(s, k,   n, i, a) {
  n = split(s, a, " ")
  for (i = 1; i <= n; i++)
    if (index(a[i], k "=") == 1) return substr(a[i], length(k) + 2)
  return "-"
}
function typ(ctx,   n, a) {
  if (ctx == "-") return "-"
  n = split(ctx, a, ":")
  return (n >= 3) ? a[3] : ctx
}
function sortw(s,   n, a, i, j, t) {
  n = split(s, a, " ")
  for (i = 2; i <= n; i++) {
    t = a[i]
    for (j = i - 1; j >= 1 && a[j] > t; j--) a[j + 1] = a[j]
    a[j + 1] = t
  }
  s = a[1]
  for (i = 2; i <= n; i++) s = s " " a[i]
  return s
}
{
  line = $0
  p = index(line, "avc:")
  if (!p) next
  line = substr(line, p)
  dec = "denied"
  if (index(line, "avc:  granted") || index(line, "avc: granted")) dec = "granted"
  perm = ""
  if (match(line, /\{[^}]*\}/))
    perm = substr(line, RSTART + 1, RLENGTH - 2)
  gsub(/^[ \t]+|[ \t]+$/, "", perm); gsub(/[ \t][ \t]+/, " ", perm)
  sc = fld(line, "scontext"); tc = fld(line, "tcontext"); cl = fld(line, "tclass")
  key = dec "\t" typ(sc) "\t" typ(tc) "\t" cl
  cnt[key]++
  n = split(perm, a, " ")
  for (i = 1; i <= n; i++)
    if (i <= n && P[key] !~ ("(^| )" a[i] "( |$)")) P[key] = (P[key] == "" ? a[i] : P[key] " " a[i])
}
END {
  for (k in cnt) printf "%d\t%s\t%s\n", cnt[k], k, sortw(P[k])
}' "$OUT/denials.raw" | sort -t"$(printf '\t')" -k1,1 -rn > "$OUT/.agg"

{
  printf 'count\tdecision\tsource\ttarget\tclass\tpermissions\n'
  cat "$OUT/.agg"
} > "$OUT/denials.tsv"

UNIQ=$(( $(wc -l < "$OUT/denials.tsv") - 1 ))
ok "$UNIQ distinct refusal(s)"

{
  echo "# SELinux refusals, by frequency"
  echo
  echo "Source folder: \`$OUT\`"
  echo
  echo "| count | decision | source domain | target type | class | permissions |"
  echo "|---:|---|---|---|---|---|"
  tail -n +2 "$OUT/denials.tsv" | head -40 | \
    awk -F'\t' '{ printf "| %s | %s | %s | %s | %s | %s |\n", $1, $2, $3, $4, $5, $6 }'
  echo
  echo "Only the refusals marked \`permissive=1\` were allowed. A refusal with"
  echo "\`permissive=0\` blocked the access: these are the ones that stop a service."
} > "$OUT/denials.txt"
rm -f "$OUT/.agg"

if [ -f "$OUT/raw/props.txt" ]; then
  MODE=$(sed -n 's/^getenforce=//p' "$OUT/raw/props.txt")
else
  MODE=""
fi

{
  echo "# First boot, SELinux"
  echo
  echo "Read on $(date -u +%Y-%m-%dT%H:%M:%SZ)."
  echo
  echo "| item | value |"
  echo "|---|---|"
  [ -n "$MODE" ] && echo "| mode at collection | \`$MODE\` |"
  echo "| AVC lines | $TOTAL |"
  echo "| distinct refusals | $UNIQ |"
  echo
  echo "## Files"
  echo
  echo "| file | what it holds |"
  echo "|---|---|"
  echo "| \`raw/props.txt\` | mode, policy version, build type |"
  echo "| \`raw/dmesg.txt\` | kernel log |"
  echo "| \`raw/logcat.txt\` | all log buffers |"
  echo "| \`denials.raw\` | every AVC line |"
  echo "| \`denials.tsv\` | distinct refusals, machine readable |"
  echo "| \`denials.txt\` | same, most frequent first |"
  echo
  echo "## Next"
  echo
  echo '```sh'
  echo "python3 hw/sepolicy/04-gen-allow.py --input $OUT/denials.raw --out $OUT/rules"
  echo '```'
  echo
  echo "A refusal that names \`permissive=0\` is the one that matters. A refusal"
  echo "that repeats hundreds of times is a loop, not a missing rule."
} > "$OUT/REPORT.md"

echo
echo "wrote:"
echo "  $OUT/denials.tsv"
echo "  $OUT/denials.txt"
echo "  $OUT/REPORT.md"
echo
echo "next: python3 hw/sepolicy/04-gen-allow.py --input $OUT/denials.raw --out $OUT/rules"
exit 0
