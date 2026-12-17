#!/bin/sh
# selftest-verify-release.sh - build two synthetic bench archives and prove:
#   - verify-release.sh passes the good one, refuses the bad one, and removes
#     its temporary directory in both cases;
#   - it works with an fsck.erofs that supports --path and with an fsck.erofs
#     without --path (full-image extraction, version 1.8.1);
#   - GoFile resolution works through the current API (guest account,
#     X-Website-Token from /js/wt.obf.js) and falls back to the CDN when the
#     API is unreachable, without manual intervention;
#   - NEEDED names present under vendor/lib64/vndk resolve.
#
# The bench uses the tiny EROFS and super.img doubles in ci/rehearse/bin and
# ci/rehearse/lp-write.py, plus a local GoFile API/CDN double. It writes only
# a few MiB under a temporary directory and deletes it on exit. No phone, no
# real network, no real release is used.

set -u

ROOT=$(CDPATH= cd -- "$(dirname -- "$0")/../.." 2>/dev/null && pwd) || exit 2
BENCH=$(mktemp -d "${TMPDIR:-/tmp}/verify-release-selftest.XXXXXX") || exit 2
SERVER_PID=""
cleanup() {
    if [ -n "$SERVER_PID" ]; then kill "$SERVER_PID" 2>/dev/null || true; fi
    if [ -n "$BENCH" ] && [ -d "$BENCH" ]; then rm -rf "$BENCH"; fi
}
trap cleanup EXIT HUP INT TERM

FSCK_PATH="$ROOT/ci/rehearse/bin/fsck.erofs"
FSCK_FULL="$BENCH/bin/fsck.erofs-181"
mkdir -p "$BENCH/bin"
# Test double for erofs-utils 1.8.1: reports its version, rejects --path and
# supports only full-image extraction (--extract=DIR IMAGE).
cat > "$FSCK_FULL" <<EOF
#!/bin/sh
case "\${1:-}" in
  --version|-V) echo "fsck.erofs (erofs-utils) 1.8.1"; exit 0 ;;
  --help|-h) echo "Usage: fsck.erofs [--extract[=X]] IMAGE"; exit 0 ;;
esac
for a in "\$@"; do
  case "\$a" in
    --path*) echo "fsck.erofs: unrecognized option '\$a'" >&2; exit 1 ;;
  esac
done
exec "$FSCK_PATH" "\$@"
EOF
chmod +x "$FSCK_FULL"
export FSCK_EROFS="$FSCK_PATH"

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

run_verify() { # logfile tmpdir fsck archive manifest [env NAME=VALUE ...]
    log=$1 tmp=$2 fsck=$3 archive=$4 manifest=$5
    shift 5
    set -- $(cat "$(dirname "$manifest")/expected.txt") "$@" \
        TMPDIR="$tmp" FSCK_EROFS="$fsck"
    size=$1 sha=$2
    shift 2
    mkdir -p "$tmp"
    env "$@" sh "$ROOT/tools/audit/verify-release.sh" \
        "$archive" --size "$size" --sha256 "$sha" \
        --manifest "$manifest" --min-free 0 > "$log" 2>&1
    RC=$?
    echo "$RC" > "$log.rc"
    if [ -z "$(find "$tmp" -mindepth 1 -print -quit 2>/dev/null)" ]; then
        echo "clean" > "$log.clean"
    else
        echo "dirty" > "$log.clean"
    fi
}

echo ""
echo "2. Good synthetic archive with fsck --path: PASS and clean up"
GOOD_MANIFEST="$BENCH/good/manifest.tsv"
run_verify "$BENCH/good/run.log" "$BENCH/tmp-good" "$FSCK_PATH" \
    "$BENCH/good/archive.zip" "$GOOD_MANIFEST"
cat "$BENCH/good/run.log"
[ "$(cat "$BENCH/good/run.log.rc")" = 0 ] && pass "exit code 0" \
    || fail "exit code $(cat "$BENCH/good/run.log.rc")"
grep -q '^VERDICT: PASS$' "$BENCH/good/run.log" && pass "unique verdict PASS" \
    || fail "no PASS verdict"
[ "$(cat "$BENCH/good/run.log.clean")" = clean ] && pass "temporary directory removed" \
    || fail "temporary files remain"
grep -q '48/48 HIDL/AIDL libraries' "$BENCH/good/run.log" \
    && pass "48/48 libraries checked" || fail "library check absent"
grep -q '60 typepermissive' "$BENCH/good/run.log" \
    && pass "60 typepermissive checked" || fail "CIL check absent"
grep -q 'VINTF manifests 3/3' "$BENCH/good/run.log" \
    && pass "3 VINTF manifests checked" || fail "VINTF check absent"
grep -q 'sk_dup' "$BENCH/good/run.log" \
    && pass "sk_dup reported" || fail "sk_dup not reported"
grep -q 'mode --path' "$BENCH/good/run.log" \
    && pass "fsck --path mode reported" || fail "path mode not reported"
grep -q 'fsck.erofs: fsck.erofs (test double) 1.9.4-path' "$BENCH/good/run.log" \
    && pass "fsck version reported in path mode" || fail "fsck version missing"
[ -f "$BENCH/good/vendorroot/lib64/vndk/libvndkbench.so" ] \
    && pass "vndk fixture built" || fail "vndk fixture absent"
! grep -q 'system provider leaves missing' "$BENCH/good/run.log" \
    && pass "vendor/lib64/vndk NEEDED resolved (no false missing provider)" \
    || fail "vndk NEEDED still reported missing"

echo ""
echo "3. Bad synthetic archive: verify-release.sh must FAIL and clean up"
BAD_MANIFEST="$BENCH/bad/manifest.tsv"
run_verify "$BENCH/bad/run.log" "$BENCH/tmp-bad" "$FSCK_PATH" \
    "$BENCH/bad/archive.zip" "$BAD_MANIFEST"
cat "$BENCH/bad/run.log"
[ "$(cat "$BENCH/bad/run.log.rc")" = 1 ] && pass "exit code 1" \
    || fail "exit code $(cat "$BENCH/bad/run.log.rc")"
grep -q '^VERDICT: FAIL' "$BENCH/bad/run.log" && pass "unique verdict FAIL" \
    || fail "no FAIL verdict"
[ "$(cat "$BENCH/bad/run.log.clean")" = clean ] && pass "temporary directory removed on failure" \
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
TMPDIR="$BENCH/tmp-sha" FSCK_EROFS="$FSCK_PATH" sh "$ROOT/tools/audit/verify-release.sh" \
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
echo "5. fsck without --path (1.8.1): full-image extraction and cleanup"
run_verify "$BENCH/good/run-full.log" "$BENCH/tmp-good-full" "$FSCK_FULL" \
    "$BENCH/good/archive.zip" "$GOOD_MANIFEST"
cat "$BENCH/good/run-full.log" | sed -n '1,35p'
[ "$(cat "$BENCH/good/run-full.log.rc")" = 0 ] && pass "exit code 0 without --path" \
    || fail "exit code $(cat "$BENCH/good/run-full.log.rc")"
grep -q '^VERDICT: PASS$' "$BENCH/good/run-full.log" \
    && pass "verdict PASS without --path" || fail "no PASS verdict without --path"
[ "$(cat "$BENCH/good/run-full.log.clean")" = clean ] \
    && pass "temporary full extraction removed" \
    || fail "temporary files remain after full extraction"
grep -q 'fsck.erofs: fsck.erofs (erofs-utils) 1.8.1' "$BENCH/good/run-full.log" \
    && pass "fsck 1.8.1 version reported" || fail "fsck 1.8.1 version missing"
grep -q 'mode full-image extraction' "$BENCH/good/run-full.log" \
    && pass "full-image extraction mode reported" || fail "full mode not reported"
grep -q '48/48 HIDL/AIDL libraries' "$BENCH/good/run-full.log" \
    && pass "48/48 libraries checked in full mode" || fail "full-mode library check absent"
grep -q '60 typepermissive' "$BENCH/good/run-full.log" \
    && pass "CIL checked in full mode" || fail "full-mode CIL check absent"
grep -q 'VINTF manifests 3/3' "$BENCH/good/run-full.log" \
    && pass "VINTF checked in full mode" || fail "full-mode VINTF check absent"
grep -q 'sk_dup' "$BENCH/good/run-full.log" \
    && pass "sk_dup checked in full mode" || fail "full-mode sk_dup check absent"

echo ""
echo "6. GoFile resolution: API reachable and API unreachable -> CDN fallback"
GOFILE_CODE="benchcid"
GOFILE_FID="11111111-2222-3333-4444-555555555555"
GOFILE_NAME="OriginOS7-S20.zip"
GOFILE_TOKEN="benchtoken"
GOFILE_PORT_FILE="$BENCH/gofile.port"
GOFILE_REQ="$BENCH/gofile.requests"
: > "$GOFILE_REQ"
python3 "$ROOT/tools/audit/fixtures/gofile-bench-server.py" \
    --archive "$BENCH/good/archive.zip" --code "$GOFILE_CODE" \
    --fid "$GOFILE_FID" --name "$GOFILE_NAME" --token "$GOFILE_TOKEN" \
    --port-file "$GOFILE_PORT_FILE" --request-log "$GOFILE_REQ" \
    > "$BENCH/gofile-server.log" 2>&1 &
SERVER_PID=$!
i=0
while [ ! -s "$GOFILE_PORT_FILE" ] && [ "$i" -lt 50 ]; do
    sleep 0.1
    i=$((i + 1))
done
GPORT=$(cat "$GOFILE_PORT_FILE" 2>/dev/null || true)
if [ -z "$GPORT" ]; then
    fail "GoFile bench server did not start"
    cat "$BENCH/gofile-server.log"
    exit 1
fi
GOFILE_URL="https://gofile.io/d/$GOFILE_CODE"

# 6a. API reachable: the resolver must mint an account, fetch wt.obf.js,
#     send X-Website-Token and use the link returned by /contents.
: > "$GOFILE_REQ"
run_verify "$BENCH/good/run-gofile-api.log" "$BENCH/tmp-gofile-api" \
    "$FSCK_PATH" "$GOFILE_URL" "$GOOD_MANIFEST" \
    "GOFILE_API_BASE=http://127.0.0.1:$GPORT/api" \
    "GOFILE_SITE_BASE=http://127.0.0.1:$GPORT" "GOFILE_API_TIMEOUT=2" \
    "GOFILE_METADATA=$BENCH/no-such-metadata.json"
cat "$BENCH/good/run-gofile-api.log" | sed -n '1,12p'
[ "$(cat "$BENCH/good/run-gofile-api.log.rc")" = 0 ] \
    && pass "GoFile API path: exit code 0" \
    || fail "GoFile API path: exit code $(cat "$BENCH/good/run-gofile-api.log.rc")"
grep -q '^VERDICT: PASS$' "$BENCH/good/run-gofile-api.log" \
    && pass "GoFile API path: verdict PASS" || fail "GoFile API path: no PASS"
grep -q 'GoFile resolved:' "$BENCH/good/run-gofile-api.log" \
    && pass "GoFile API path: link resolved" || fail "GoFile API path: not resolved"
grep -q '/api/contents/benchcid' "$GOFILE_REQ" \
    && pass "GoFile API path: API endpoint called" || fail "GoFile API endpoint not called"
grep -q '/js/wt.obf.js' "$GOFILE_REQ" \
    && pass "GoFile API path: wt.obf.js fetched" || fail "GoFile wt.obf.js not fetched"
grep -q 'X-Website-Token\|wt=bench-wt-benchtoken' "$GOFILE_REQ" \
    && pass "GoFile API path: X-Website-Token accepted" || fail "GoFile API path: website token missing"
grep -q '/download/web/' "$GOFILE_REQ" \
    && pass "GoFile API path: CDN link fetched" || fail "GoFile CDN not fetched"
[ "$(cat "$BENCH/good/run-gofile-api.log.clean")" = clean ] \
    && pass "GoFile API path: temporary directory removed" \
    || fail "GoFile API path: temporary files remain"

# 6b. API unreachable: the resolver must fall back to the local CDN descriptor
#     automatically, without a local relay or a manual step.
DEAD_PORT=$(python3 - <<'PY'
import socket
s = socket.socket()
s.bind(("127.0.0.1", 0))
print(s.getsockname()[1])
s.close()
PY
)
cat > "$BENCH/gofile-meta.json" <<EOF
{"status":"ok","data":{"type":"file","id":"$GOFILE_FID","name":"$GOFILE_NAME","parentFolderCode":"$GOFILE_CODE","downloadPage":"$GOFILE_URL","servers":["store-test"],"guestToken":"$GOFILE_TOKEN","size":1}}
EOF
: > "$GOFILE_REQ"
run_verify "$BENCH/good/run-gofile-cdn.log" "$BENCH/tmp-gofile-cdn" \
    "$FSCK_PATH" "$GOFILE_URL" "$GOOD_MANIFEST" \
    "GOFILE_API_BASE=http://127.0.0.1:$DEAD_PORT/api" "GOFILE_API_TIMEOUT=1" \
    "GOFILE_METADATA=$BENCH/gofile-meta.json" \
    "GOFILE_CDN_BASE=http://127.0.0.1:$GPORT/cdn"
cat "$BENCH/good/run-gofile-cdn.log" | sed -n '1,12p'
[ "$(cat "$BENCH/good/run-gofile-cdn.log.rc")" = 0 ] \
    && pass "GoFile CDN fallback: exit code 0" \
    || fail "GoFile CDN fallback: exit code $(cat "$BENCH/good/run-gofile-cdn.log.rc")"
grep -q '^VERDICT: PASS$' "$BENCH/good/run-gofile-cdn.log" \
    && pass "GoFile CDN fallback: verdict PASS" || fail "GoFile CDN fallback: no PASS"
grep -q 'GoFile API unavailable' "$BENCH/good/run-gofile-cdn.log" \
    && pass "GoFile CDN fallback: API failure reported" \
    || fail "GoFile CDN fallback: API failure not reported"
grep -q 'CDN fallback from' "$BENCH/good/run-gofile-cdn.log" \
    && pass "GoFile CDN fallback: metadata descriptor used" \
    || fail "GoFile CDN fallback: metadata not used"
! grep -q '/api/contents/' "$GOFILE_REQ" \
    && pass "GoFile CDN fallback: no API request reached" \
    || fail "GoFile CDN fallback: API was called"
grep -q '/download/web/' "$GOFILE_REQ" \
    && pass "GoFile CDN fallback: CDN download fetched" \
    || fail "GoFile CDN fallback: CDN not fetched"
[ "$(cat "$BENCH/good/run-gofile-cdn.log.clean")" = clean ] \
    && pass "GoFile CDN fallback: temporary directory removed" \
    || fail "GoFile CDN fallback: temporary files remain"

kill "$SERVER_PID" 2>/dev/null || true
wait "$SERVER_PID" 2>/dev/null || true
SERVER_PID=""

echo ""
if [ "$FAILS" -gt 0 ]; then
    echo "SELFTEST: FAIL - $FAILS problem(s)"
    exit 1
fi
echo "SELFTEST: PASS"
exit 0
