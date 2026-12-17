#!/bin/sh
# selftest-stream.sh - offline tests for stream-verify.py and the streaming
# modes of verify-release.sh, verify-zip.sh, audit-zip.sh and check-zip.sh.
#
# It builds a tiny synthetic v10-shaped archive, checks local streaming, the
# new GoFile API path through the local API/CDN double, one corrupted archive,
# and all four wrappers. No real network, no fsck.erofs and no phone are used.

set -u

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/../.." 2>/dev/null && pwd) || exit 2
TMP=$(mktemp -d "${TMPDIR:-/tmp}/stream-selftest.XXXXXX") || exit 2
SERVER_PID=""
cleanup() {
    if [ -n "$SERVER_PID" ]; then kill "$SERVER_PID" 2>/dev/null || true; fi
    [ -d "$TMP" ] && rm -rf "$TMP"
}
trap cleanup EXIT HUP INT TERM

export PYTHONDONTWRITEBYTECODE=1
FAILS=0
pass() { printf '  [ OK ]  %s\n' "$*"; }
fail() { FAILS=$((FAILS + 1)); printf '  [FAIL]  %s\n' "$*"; }

echo "1. Build the synthetic v10-shaped archive"
python3 "$ROOT/tools/audit/fixtures/stream-bench.py" "$TMP/good" >/dev/null || {
    echo "SELFTEST: FAIL (fixture build)"; exit 1; }
. "$TMP/good/expected.env"
pass "fixture $SIZE bytes, super.img $SUPER_SIZE bytes"

echo ""
echo "2. Local streaming: PARTIAL exit 3, skipped list printed"
python3 "$ROOT/tools/audit/stream-verify.py" "$ZIP" \
    --device FIX --conf "$CONF" --repo-dir "$ROOT" \
    --size "$SIZE" --sha256 "$SHA256" --md5 "$MD5" \
    --super-size "$SUPER_SIZE" --super-sha256 "$SUPER_SHA256" \
    > "$TMP/local.log" 2>&1
rc=$?
[ "$rc" = 3 ] && pass "local streaming exits 3 (PARTIAL)" \
    || fail "local streaming exit code $rc"
grep -q '^VERDICT: PARTIAL' "$TMP/local.log" \
    && pass "verdict is PARTIAL, not PASS" || fail "no PARTIAL verdict"
for want in "EROFS tree contents" "check_content" "check_libraries" "check_properties" \
            "entry super.img" "last non-zero byte" "images.sha256" "FLASH-INFO.txt" \
            "liblp table" "boot.img" "dtbo.img"; do
    grep -q "$want" "$TMP/local.log" && pass "reported: $want" \
        || fail "not reported: $want"
done
! grep -q 'VERDICT: PASS' "$TMP/local.log" \
    && pass "never says PASS" || fail "unexpected PASS verdict"

echo ""
echo "3. GoFile double: new API headers, wt.obf.js, HTTP Range streaming"
GOFILE_CODE=benchcid
GOFILE_FID=11111111-2222-3333-4444-555555555555
GOFILE_TOKEN=benchtoken
: > "$TMP/req.log"
python3 "$ROOT/tools/audit/fixtures/gofile-bench-server.py" \
    --archive "$ZIP" --code "$GOFILE_CODE" --fid "$GOFILE_FID" \
    --name OriginOS7-S20.zip --token "$GOFILE_TOKEN" \
    --port-file "$TMP/port" --request-log "$TMP/req.log" \
    > "$TMP/server.log" 2>&1 &
SERVER_PID=$!
i=0
while [ ! -s "$TMP/port" ] && [ "$i" -lt 50 ]; do sleep 0.1; i=$((i + 1)); done
GPORT=$(cat "$TMP/port" 2>/dev/null || true)
if [ -z "$GPORT" ]; then
    fail "GoFile double did not start"
else
    GOFILE_API_BASE="http://127.0.0.1:$GPORT/api" \
    GOFILE_SITE_BASE="http://127.0.0.1:$GPORT" \
    GOFILE_METADATA="$TMP/no-such.json" \
    python3 "$ROOT/tools/audit/stream-verify.py" \
        "https://gofile.io/d/$GOFILE_CODE" \
        --device FIX --conf "$CONF" --repo-dir "$ROOT" \
        --size "$SIZE" --sha256 "$SHA256" \
        > "$TMP/gofile.log" 2>&1
    rc=$?
    [ "$rc" = 3 ] && pass "GoFile streaming exits 3 (PARTIAL)" \
        || { fail "GoFile streaming exit code $rc"; sed 's/^/    /' "$TMP/gofile.log"; }
    grep -q '^VERDICT: PARTIAL' "$TMP/gofile.log" \
        && pass "GoFile verdict PARTIAL" || fail "GoFile no PARTIAL verdict"
    grep -q '/api/accounts' "$TMP/req.log" \
        && pass "guest account requested" || fail "no /api/accounts request"
    grep -q '/js/wt.obf.js' "$TMP/req.log" \
        && pass "wt.obf.js fetched" || fail "wt.obf.js not fetched"
    grep -q '/api/contents/benchcid.*wt=bench-wt-benchtoken' "$TMP/req.log" \
        && pass "contents called with X-Website-Token" || fail "website token missing"
    grep -q 'download/web/.*range=bytes=' "$TMP/req.log" \
        && pass "CDN fetched with HTTP Range" || fail "no Range fetch on CDN"
    grep -q 'GoFile metadata size' "$TMP/gofile.log" \
        && pass "GoFile metadata size checked" || fail "GoFile metadata size absent"
    GOFILE_API_BASE="http://127.0.0.1:$GPORT/api" \
    GOFILE_SITE_BASE="http://127.0.0.1:$GPORT" \
    GOFILE_METADATA="$TMP/no-such.json" \
    python3 "$ROOT/tools/audit/gofile.py" "https://gofile.io/d/$GOFILE_CODE" \
        --root "$ROOT" --probe-size > "$TMP/cli.log" 2>&1
    rc=$?
    [ "$rc" = 0 ] && pass "gofile.py CLI resolves and probes direct link" \
        || { fail "gofile.py CLI exit code $rc"; sed 's/^/    /' "$TMP/cli.log"; }
    grep -q "^via: api$" "$TMP/cli.log" \
        && pass "gofile.py CLI reports via: api" || fail "gofile.py CLI not via api"
    grep -q "^remote_size: $SIZE$" "$TMP/cli.log" \
        && pass "gofile.py CLI probes direct-link size $SIZE" \
        || fail "gofile.py CLI remote size mismatch"
fi
kill "$SERVER_PID" 2>/dev/null || true
wait "$SERVER_PID" 2>/dev/null || true
SERVER_PID=""

echo ""
echo "4. Corrupted archive: FAIL exit 1"
python3 "$ROOT/tools/audit/fixtures/stream-bench.py" "$TMP/bad" --bad-flash \
    >/dev/null || fail "bad fixture build"
python3 "$ROOT/tools/audit/stream-verify.py" "$TMP/bad/stream-fixture.zip" \
    --device FIX --conf "$CONF" --repo-dir "$ROOT" \
    > "$TMP/bad.log" 2>&1
rc=$?
[ "$rc" = 1 ] && pass "bad FLASH-INFO exits 1" || fail "bad archive exit code $rc"
grep -q '^VERDICT: FAIL' "$TMP/bad.log" \
    && pass "bad archive verdict FAIL" || fail "no FAIL verdict"

echo ""
echo "5. Wrappers: explicit --streaming mode on the good fixture"
mkdir -p "$TMP/tmp-empty"
STREAM_DEVICE=FIX STREAM_CONF="$CONF" TMPDIR="$TMP/tmp-empty" \
sh "$ROOT/tools/audit/verify-release.sh" "$ZIP" \
    --size "$SUPER_SIZE" --sha256 "$SUPER_SHA256" --streaming \
    --manifest "$ROOT/assets/hidl-libs.manifest.tsv" \
    > "$TMP/w-verify-release.log" 2>&1
rc=$?
[ "$rc" = 3 ] && pass "verify-release.sh --streaming exits 3" \
    || { fail "verify-release.sh --streaming exit code $rc"; tail -8 "$TMP/w-verify-release.log"; }
grep -q '^VERDICT: PARTIAL' "$TMP/w-verify-release.log" \
    && pass "verify-release.sh --streaming PARTIAL" || fail "verify-release no PARTIAL"

STREAM_DEVICE=FIX STREAM_CONF="$CONF" TMPDIR="$TMP/tmp-empty" \
bash "$ROOT/tools/release/verify-zip.sh" "$ZIP" --streaming \
    --announced-size "$SIZE" --announced-sha256 "$SHA256" \
    > "$TMP/w-verify-zip.log" 2>&1
rc=$?
[ "$rc" = 3 ] && pass "verify-zip.sh --streaming exits 3" \
    || { fail "verify-zip.sh --streaming exit code $rc"; tail -8 "$TMP/w-verify-zip.log"; }
grep -q '^VERDICT: PARTIAL' "$TMP/w-verify-zip.log" \
    && pass "verify-zip.sh --streaming PARTIAL" || fail "verify-zip no PARTIAL"

bash "$ROOT/tools/audit/audit-zip.sh" "$ZIP" --streaming \
    --device FIX --conf "$CONF" > "$TMP/w-audit-zip.log" 2>&1
rc=$?
[ "$rc" = 3 ] && pass "audit-zip.sh --streaming exits 3" \
    || { fail "audit-zip.sh --streaming exit code $rc"; tail -8 "$TMP/w-audit-zip.log"; }
grep -q '^VERDICT: PARTIAL' "$TMP/w-audit-zip.log" \
    && pass "audit-zip.sh --streaming PARTIAL" || fail "audit-zip no PARTIAL"

DEVICE=FIX DEVICES_CONF="$CONF" TMPDIR="$TMP/tmp-empty" \
bash "$ROOT/tools/verify/check-zip.sh" "$ZIP" --streaming \
    > "$TMP/w-check-zip.log" 2>&1
rc=$?
[ "$rc" = 3 ] && pass "check-zip.sh --streaming exits 3" \
    || { fail "check-zip.sh --streaming exit code $rc"; tail -8 "$TMP/w-check-zip.log"; }
grep -q '^VERDICT: PARTIAL' "$TMP/w-check-zip.log" \
    && pass "check-zip.sh --streaming PARTIAL" || fail "check-zip no PARTIAL"
grep -q 'boot-pinned.txt pin not enforced' "$TMP/w-check-zip.log" \
    && pass "check-zip.sh states the pin is skipped" || fail "check-zip pin note missing"
if [ -z "$(find "$TMP/tmp-empty" -mindepth 1 -print -quit 2>/dev/null)" ]; then
    pass "wrappers wrote no temporary file"
else
    fail "wrappers left temporary files"
fi

echo ""
if [ "$FAILS" -gt 0 ]; then
    echo "SELFTEST: FAIL - $FAILS problem(s)"
    exit 1
fi
echo "SELFTEST: PASS"
exit 0
