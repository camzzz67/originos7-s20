#!/bin/sh
# selftest-verify-release.sh - build two synthetic bench archives and prove
# that verify-release.sh passes the good one, refuses the bad one, and removes
# its temporary directory in both cases.
#
# The bench uses the tiny EROFS and super.img doubles in ci/rehearse/bin and
# ci/rehearse/lp-write.py. It writes only a few MiB under a temporary directory
# and deletes it on exit. No phone, no network, no real release is used.

set -u

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/../.." 2>/dev/null && pwd) || exit 2
BENCH=$(mktemp -d "${TMPDIR:-/tmp}/verify-release-selftest.XXXXXX") || exit 2
cleanup() { if [ -n "$BENCH" ] && [ -d "$BENCH" ]; then rm -rf "$BENCH"; fi; }
trap cleanup EXIT HUP INT TERM

FSCK="$ROOT/ci/rehearse/bin/fsck.erofs"
export FSCK_EROFS="$FSCK"
FAILS=0
pass() { printf '  [ OK ]  %s\n' "$*"; }
fail() { FAILS=$((FAILS + 1)); printf '  [FAIL]  %s\n' "$*"; }

echo "1. Build the synthetic good and bad archives"
python3 "$ROOT/tools/audit/fixtures/release-bench.py" \
    --out "$BENCH/good" --repo "$ROOT" > "$BENCH/build-good.log" 2>&1 || {
    cat "$BENCH/build-good.log"; echo "SELFTEST: FAIL (good bench build)"; exit 1; }
# Missing one manifest library and corrupting another one (size and SHA-256).
MISSING=$(awk -F'\t' '!/^#/ && NF>=8 {print $1; exit}' "$ROOT/assets/hidl-libs.manifest.tsv")
TAMPER=$(awk -F'\t' '!/^#/ && NF>=8 {n++; if (n==2) {print $1; exit}}' "$ROOT/assets/hidl-libs.manifest.tsv")
python3 "$ROOT/tools/audit/fixtures/release-bench.py" \
    --out "$BENCH/bad" --repo "$ROOT" \
    --drop-lib "$MISSING" --tamper-lib "$TAMPER" > "$BENCH/build-bad.log" 2>&1 || {
    cat "$BENCH/build-bad.log"; echo "SELFTEST: FAIL (bad bench build)"; exit 1; }
cat "$BENCH/build-good.log" "$BENCH/build-bad.log"
pass "good and bad archives built (bad: $MISSING missing, $TAMPER tampered)"

run_case() { # name archive manifest outdir tmpdir
  name=$1 archive=$2 manifest=$3 outdir=$4 tmpdir=$5
  set -- $(cat "$outdir/expected.txt")
  size=$1 sha=$2
  mkdir -p "$tmpdir"
  TMPDIR="$tmpdir" sh "$ROOT/tools/audit/verify-release.sh" \
      "$archive" --size "$size" --sha256 "$sha" \
      --manifest "$manifest" --min-free 0 > "$outdir/run.log" 2>&1
  RC=$?
  echo "$RC" > "$outdir/rc"
  if [ -z "$(find "$tmpdir" -mindepth 1 -print -quit 2>/dev/null)" ]; then
    echo "clean" > "$outdir/clean"
  else
    echo "dirty" > "$outdir/clean"
  fi
}

echo ""
echo "2. Good synthetic archive: verify-release.sh must PASS and clean up"
GOOD_MANIFEST="$BENCH/good/manifest.tsv"
run_case good "$BENCH/good/archive.zip" "$GOOD_MANIFEST" "$BENCH/good" "$BENCH/tmp-good"
cat "$BENCH/good/run.log"
[ "$(cat "$BENCH/good/rc")" = 0 ] && pass "exit code 0" || fail "exit code $(cat "$BENCH/good/rc")"
grep -q '^VERDICT: PASS$' "$BENCH/good/run.log" && pass "unique verdict PASS" \
  || fail "no PASS verdict"
[ "$(cat "$BENCH/good/clean")" = clean ] && pass "temporary directory removed" \
  || fail "temporary files remain"
grep -q '48/48 HIDL/AIDL libraries' "$BENCH/good/run.log" \
  && pass "48/48 libraries checked" || fail "library check absent"
grep -q '60 typepermissive' "$BENCH/good/run.log" \
  && pass "60 typepermissive checked" || fail "CIL check absent"
grep -q 'VINTF manifests 3/3' "$BENCH/good/run.log" \
  && pass "3 VINTF manifests checked" || fail "VINTF check absent"
grep -q 'sk_dup' "$BENCH/good/run.log" \
  && pass "sk_dup reported" || fail "sk_dup not reported"

echo ""
echo "3. Bad synthetic archive: verify-release.sh must FAIL and clean up"
BAD_MANIFEST="$BENCH/bad/manifest.tsv"
run_case bad "$BENCH/bad/archive.zip" "$BAD_MANIFEST" "$BENCH/bad" "$BENCH/tmp-bad"
cat "$BENCH/bad/run.log"
[ "$(cat "$BENCH/bad/rc")" = 1 ] && pass "exit code 1" || fail "exit code $(cat "$BENCH/bad/rc")"
grep -q '^VERDICT: FAIL' "$BENCH/bad/run.log" && pass "unique verdict FAIL" \
  || fail "no FAIL verdict"
[ "$(cat "$BENCH/bad/clean")" = clean ] && pass "temporary directory removed on failure" \
  || fail "temporary files remain on failure"
grep -q "$MISSING: missing" "$BENCH/bad/run.log" && pass "missing library named" \
  || fail "missing library not named"
grep -q "$TAMPER: size" "$BENCH/bad/run.log" && pass "bad library digest named" \
  || fail "bad library digest not named"

echo ""
echo "4. Wrong super.img SHA-256 must FAIL before extraction"
WRONG=$(printf '%064d' 0)
mkdir -p "$BENCH/tmp-sha"
set -- $(cat "$BENCH/good/expected.txt")
TMPDIR="$BENCH/tmp-sha" sh "$ROOT/tools/audit/verify-release.sh" \
    "$BENCH/good/archive.zip" --size "$1" --sha256 "$WRONG" \
    --manifest "$GOOD_MANIFEST" --min-free 0 > "$BENCH/good/run-sha.log" 2>&1
RC=$?
if [ "$RC" = 1 ] && grep -q 'SHA-256 mismatch' "$BENCH/good/run-sha.log" \
   && [ -z "$(find "$BENCH/tmp-sha" -mindepth 1 -print -quit 2>/dev/null)" ]; then
  pass "wrong super.img SHA-256 refused and cleaned up"
else
  fail "wrong super.img SHA-256 was not refused cleanly (rc=$RC)"
  tail -20 "$BENCH/good/run-sha.log"
fi

echo ""
if [ "$FAILS" -gt 0 ]; then
  echo "SELFTEST: FAIL - $FAILS problem(s)"
  exit 1
fi
echo "SELFTEST: PASS"
exit 0
