#!/usr/bin/env bash
# Proves that ci/layout-check.sh reads what mkfs.erofs actually wrote.
#
# Three cases, on real images built here with the erofs-utils of the runner:
#   1. mkfs.erofs -zlz4hc -E legacy-compress  -> a layout 1 inode, exit 0;
#   2. mkfs.erofs -zlz4hc                     -> a layout 3 inode, exit 3;
#   3. a tree with no compressed file          -> exit 0, and no "layout 3".
#
# The warning of ci/build9.sh fires on case 2 and only on case 2.
#
# Run: bash ci/test-layout-check.sh
# Exit 0 all three cases as expected, or the erofs tools are missing (SKIP).

set -uo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
CHECK="$HERE/layout-check.sh"

for t in mkfs.erofs dump.erofs; do
  command -v "$t" >/dev/null 2>&1 || {
    echo "SKIP: $t is not installed, the layout check needs erofs-utils"; exit 0; }
done

T=$(mktemp -d) || exit 1
trap 'rm -rf "$T"' EXIT INT TERM

mkdir -p "$T/big/etc" "$T/small/etc"
# 2 MB of one repeated line: what mkfs.erofs compresses.
yes "the quick brown fox jumps over the lazy dog" | head -c 2000000 > "$T/big/etc/big.txt"
# One tiny file: nothing worth compressing.
printf 'ro.build.id=RQ3A\n' > "$T/small/etc/build.prop"

fail() { echo "FAIL: $*"; exit 1; }

mkfs.erofs -zlz4hc -E legacy-compress "$T/legacy.img" "$T/big" >/dev/null 2>&1 ||
  fail "mkfs.erofs -E legacy-compress"
mkfs.erofs -zlz4hc "$T/compact.img" "$T/big" >/dev/null 2>&1 ||
  fail "mkfs.erofs without the flag"

echo "== case 1: -E legacy-compress"
out=$(bash "$CHECK" "$T/legacy.img" "$T/big"); rc=$?
echo "$out" | sed 's/^/   /'
[ "$rc" = 0 ] || fail "legacy image: exit $rc, want 0"
echo "$out" | grep -q "layout 1" || fail "legacy image: no layout 1 read"
echo "$out" | grep -q "layout 3" && fail "legacy image: layout 3 reported, it is not there"

echo "== case 2: no flag"
out=$(bash "$CHECK" "$T/compact.img" "$T/big"); rc=$?
echo "$out" | sed 's/^/   /'
[ "$rc" = 3 ] || fail "compact image: exit $rc, want 3"
echo "$out" | grep -q "layout 3" || fail "compact image: no layout 3 read"

echo "== case 3: nothing to compress"
mkfs.erofs -zlz4hc -E legacy-compress "$T/small.img" "$T/small" >/dev/null 2>&1 ||
  fail "mkfs.erofs on the small tree"
out=$(bash "$CHECK" "$T/small.img" "$T/small"); rc=$?
echo "$out" | sed 's/^/   /'
[ "$rc" = 0 ] || fail "small tree: exit $rc, want 0"
echo "$out" | grep -q "layout 3" && fail "small tree: layout 3 reported, it is not there"

echo "PASS: layout 1 with -E legacy-compress, layout 3 without it, no false alarm"
