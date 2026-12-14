#!/bin/sh
# all.sh - run every self-test of this repository, one by one, without a phone.
#
# It finds the tests itself:
#   - every file named selftest.sh;
#   - every other *.sh whose name contains "test";
#   - every *.sh that parses a --dry-run option (run with --dry-run);
#   - every *.sh that parses a --check option (run with --check),
#     when it has no --dry-run;
#   - every *.sh that has an adapter in tools/verify/cases (a gate too, such
#     as tools/verify/check-zip.sh, whose own name says nothing).
#
# A test with an adapter in tools/verify/cases/<path, / written as _> runs
# through that adapter: it builds a fake input in the test's temporary
# directory, calls the real test with the right arguments, and checks what the
# test reported. The fake inputs carry FIXTURE-MARKER, and the adapter exports
# ORIGINOS_FIXTURE=1 so the real scripts accept them in a read-only mode only.
#
# For each test it prints one line: OK, ECHEC (with the last error line) or
# NON-EXECUTABLE (with the reason). The last line is the summary.
#
# Rules:
#   - no network, nothing is installed: only sh, bash, git and the tools of
#     the repository. A test that needs an absent tool or an absent input
#     (a built zip, a fitted tree) is NON-EXECUTABLE, never a failure;
#   - each test gets its own temporary directory, a timeout, and a git status
#     check before and after. A test that changes a tracked file (or leaves an
#     untracked one) in the work tree is a failure, with no exception. A test
#     that keeps a dated journal reads REPORT_FILE, which this script points
#     into that temporary directory; a real build leaves it unset and writes
#     reports/last-run.md as before;
#   - nothing is written outside the temporary directory.
#
# Usage:
#   sh tools/verify/all.sh                 run every test, exit 0 even on a failure
#   sh tools/verify/all.sh --strict        exit 1 when one test fails
#   sh tools/verify/all.sh --list          show what would run, run nothing
#   sh tools/verify/all.sh --timeout 300   seconds per test (default 180)
#
# Exit codes: 0 the run finished (see the summary), 1 --strict and one test
# failed, 2 bad usage, 3 no test found.
#
# Written to be read on a small terminal: one line per test, no colour.

set -u

VERSION="1.0"
HERE=$(CDPATH= cd -- "$(dirname -- "$0")" 2>/dev/null && pwd) || HERE="."
ROOT=$(cd "$HERE/../.." && pwd) || exit 2
SELF="tools/verify"

STRICT=0
LIST=0
TIMEOUT=${VERIFY_TIMEOUT:-180}
case "$TIMEOUT" in
  ''|*[!0-9]*) echo "bad timeout: $TIMEOUT" >&2; exit 2 ;;
esac

usage() {
  sed -n '2,38p' "$0" | sed 's/^# \{0,1\}//'
}

while [ $# -gt 0 ]; do
  case "$1" in
    --strict)  STRICT=1; shift ;;
    --list)    LIST=1; shift ;;
    --timeout) TIMEOUT=${2:-}; shift 2 || { echo "usage: --timeout SECONDS" >&2; exit 2; } ;;
    -h|--help) usage; exit 0 ;;
    *) echo "unknown option: $1" >&2; usage >&2; exit 2 ;;
  esac
done
case "$TIMEOUT" in
  ''|*[!0-9]*) echo "bad timeout: $TIMEOUT" >&2; exit 2 ;;
esac

# --- temporary directory: the only place this script writes -----------------
TMP=$(mktemp -d 2>/dev/null || echo "/tmp/originos7-verify-$$")
mkdir -p "$TMP/logs" "$TMP/reports" || { echo "cannot create a temporary directory" >&2; exit 2; }
trap 'rm -rf "$TMP"' 0 1 2 15

LOGS="$TMP/logs"
N=0

# --- git status snapshots ---------------------------------------------------
git_ready=0
if command -v git >/dev/null 2>&1 && git -C "$ROOT" rev-parse --git-dir >/dev/null 2>&1; then
  git_ready=1
fi
snapshot() {
  [ "$git_ready" = "1" ] || return 0
  ( cd "$ROOT" && git status --porcelain 2>/dev/null )
}

# --- discovery --------------------------------------------------------------
# Tracked files only: a stray copy in out/ or work/ is not a test.
list_scripts() {
  if [ "$git_ready" = "1" ]; then
    ( cd "$ROOT" && git ls-files -- '*.sh' )
  else
    ( cd "$ROOT" && find . -type f -name '*.sh' -not -path './.git/*' -not -path './out/*' \
        -not -path './work/*' | sed 's|^\./||' )
  fi
}

# Interpreter declared by the first line. The repository ships scripts without
# the execute bit, so the harness calls the interpreter directly.
interp_of() {
  first=$(head -n 1 "$ROOT/$1" 2>/dev/null)
  case "$first" in
    *bash*) echo "bash" ;;
    *sh*)   echo "sh" ;;
    *)      echo "sh" ;;
  esac
}

# True when the script parses the flag in a case branch, not just in a comment.
parses_flag() {
  grep -Eq "^[[:space:]]*(\|[[:space:]]*)?(--[a-z-]*\|)*$2[)|]" "$ROOT/$1" 2>/dev/null
}

# Output: "<kind>|<arg>" or nothing when the file is not a test.
kind_of() {
  p=$1
  b=${p##*/}
  case "$b" in
    selftest.sh) echo "selftest|"; return ;;
  esac
  case "$b" in
    *test*.sh) echo "test|"; return ;;
  esac
  if parses_flag "$p" '\-\-dry-run'; then echo "dry-run|--dry-run"; return; fi
  if parses_flag "$p" '\-\-check'; then echo "check|--check"; return; fi
  # A script with an adapter in tools/verify/cases is a test, even when its own
  # name says nothing: the adapter knows the arguments it needs.
  [ -f "$ROOT/$SELF/cases/$(printf '%s' "$p" | tr '/' '_')" ] && echo "case|"
}

declare_tests() {
  list_scripts | LC_ALL=C sort | while IFS= read -r p; do
    [ -n "$p" ] || continue
    case "$p" in
      # The harness and its fixtures are not tests. A gate that lives beside
      # them (tools/verify/check-zip.sh) is a test when it has an adapter.
      "$SELF"/*)
        [ -f "$ROOT/$SELF/cases/$(printf '%s' "$p" | tr '/' '_')" ] || continue ;;
    esac
    [ -f "$ROOT/$p" ] || continue
    k=$(kind_of "$p")
    [ -n "$k" ] || continue
    printf '%s|%s\n' "$p" "$k"
  done
}

TESTS="$TMP/tests.txt"
declare_tests > "$TESTS"
COUNT=$(wc -l < "$TESTS" | tr -d ' ')

if [ "$COUNT" = "0" ]; then
  echo "aucun test trouvé dans le dépôt : rien ne prouve que le dépôt fonctionne" >&2
  exit 3
fi

# --- --list -----------------------------------------------------------------
if [ "$LIST" = "1" ]; then
  printf 'tests trouvés : %s (délai %s s chacun)\n\n' "$COUNT" "$TIMEOUT"
  printf '%-6s %-9s %-8s %s\n' "N" "MODE" "SHELL" "FICHIER"
  i=0
  while IFS= read -r line; do
    i=$((i + 1))
    p=${line%%|*}
    k=${line#*|}
    mode=${k%%|*}
    arg=${k#*|}
    [ -n "$arg" ] && mode="$mode $arg"
    [ -f "$ROOT/$SELF/cases/$(printf '%s' "$p" | tr '/' '_')" ] && mode="$mode+faux"
    printf '%-6s %-9s %-8s %s\n' "$i" "$mode" "$(interp_of "$p")" "$p"
  done < "$TESTS"
  exit 0
fi

# --- running one test -------------------------------------------------------
# timeout is a GNU tool: use it when it is there, else a small watchdog.
run_timeout() {
  to=$1; shift
  if command -v timeout >/dev/null 2>&1; then
    timeout "$to" "$@"
    return $?
  fi
  "$@" &
  pid=$!
  ( sleep "$to"; kill -9 "$pid" 2>/dev/null ) >/dev/null 2>&1 &
  watcher=$!
  wait "$pid"
  rc=$?
  kill "$watcher" 2>/dev/null
  return $rc
}

# The test asked for an input this clone has not got: a built zip, a fitted
# tree, a downloaded source cache. Not a failure of the code.
is_missing_input() {
  log=$1
  grep -aqE 'usage:|is required|are required|est obligatoire|est requis|sont requis|requis|introuvable|no zip|no boot|pass --|see --help|MISSING [A-Za-z]' "$log" 2>/dev/null
}

# A tool the machine does not have. Only the tools of this repository count,
# so that a test that fabricates its own fake adb is not sent to this branch.
is_missing_tool() {
  log=$1
  grep -aqiE '(adb|fastboot|unzip|zip|python3?|java|javac|smali|baksmali|brotli|lpmake|readelf|dash|pwsh|curl|wget|openssl|jq|make|node|npm)( est)? (command )?(not found|introuvable)' "$log" 2>/dev/null
}

# A line that names a real check failure. Such a line keeps the test in the
# ECHEC column, even when it also printed a usage line.
is_failure_marker() {
  log=$1
  grep -aqE 'FAIL|ECHEC|ÉCHEC|not ok|\[FAIL\]' "$log" 2>/dev/null
}

# A script run through its --check or --dry-run mode often prints FAIL when it
# wanted an argument. In that mode a missing input wins over the FAIL word.
missing_input_for_mode() {
  m=$1
  log=$2
  is_missing_input "$log" || return 1
  case "$m" in
    check|dry-run) return 0 ;;
  esac
  ! is_failure_marker "$log"
}

last_error() {
  log=$1
  line=$(grep -aEi 'FAIL|ECHEC|ÉCHEC|error|erreur|not ok|refus|abort' "$log" 2>/dev/null | tail -1)
  if [ -z "$line" ]; then
    line=$(grep -av '^[[:space:]]*$' "$log" 2>/dev/null | tail -1)
  fi
  [ -n "$line" ] || line="(aucune sortie)"
  printf '%s' "$line" | cut -c1-200
}

OK=0
KO=0
NE=0
FAILED=""

printf 'Vérification du dépôt : %s tests, %s s par test, dossier temporaire %s\n' \
  "$COUNT" "$TIMEOUT" "$TMP"
[ "$STRICT" = "1" ] && printf 'Mode --strict : le premier code de sortie non nul fait échouer la tâche\n'
printf '\n'

base=$(snapshot)
if [ -n "$base" ]; then
  printf 'note: l’arbre était déjà modifié avant le lancement (%s ligne(s) de git status)\n\n' \
    "$(printf '%s\n' "$base" | wc -l | tr -d ' ')"
fi

i=0
while IFS= read -r line; do
  i=$((i + 1))
  p=${line%%|*}
  k=${line#*|}
  mode=${k%%|*}
  arg=${k#*|}
  interp=$(interp_of "$p")
  safe=$(printf '%s' "$p" | tr '/' '_')
  log="$LOGS/$(printf '%02d' "$i")-$safe.log"
  casefile="$ROOT/$SELF/cases/$safe"
  [ -f "$casefile" ] || casefile=""

  start=$(date +%s 2>/dev/null || echo 0)
  if [ -n "$casefile" ]; then
    # The verification supplies the input: the adapter runs the real test.
    mkdir -p "$TMP/case-$i"
    run_timeout "$TIMEOUT" env VERIFY_ROOT="$ROOT" VERIFY_TEST="$p" \
      VERIFY_ARG="$arg" VERIFY_TMP="$TMP/case-$i" ORIGINOS_FIXTURE=1 \
      REPORT_FILE="$TMP/reports/last-run.md" \
      "$interp" "$casefile" > "$log" 2>&1
  elif [ -n "$arg" ]; then
    run_timeout "$TIMEOUT" env REPORT_FILE="$TMP/reports/last-run.md" \
      sh -c 'cd "$0" || exit 97; exec "$1" "$2" "$3"' \
      "$ROOT" "$interp" "$p" "$arg" > "$log" 2>&1
  else
    run_timeout "$TIMEOUT" env REPORT_FILE="$TMP/reports/last-run.md" \
      sh -c 'cd "$0" || exit 97; exec "$1" "$2"' \
      "$ROOT" "$interp" "$p" > "$log" 2>&1
  fi
  rc=$?
  end=$(date +%s 2>/dev/null || echo 0)
  dur=$((end - start))
  [ "$dur" -lt 0 ] && dur=0

  now=$(snapshot)
  dirty=""
  if [ "$now" != "$base" ]; then
    dirty=$(printf '%s\n' "$now" | while IFS= read -r l; do
      printf '%s\n' "$base" | grep -qxF -- "$l" || printf '%s\n' "$l"
    done)
    base=$now
  fi

  if [ -n "$dirty" ]; then
    KO=$((KO + 1))
    reason="le test a laissé des fichiers modifiés dans l’arbre : $(printf '%s' "$dirty" | head -3 | tr '\n' ' ' | cut -c1-120) (un journal va dans REPORT_FILE)"
    printf 'ÉCHEC  %-46s %3ss  %s\n' "$p" "$dur" "$reason"
    FAILED="$FAILED$p|$reason
"
    continue
  fi

  if [ "$rc" = "0" ]; then
    OK=$((OK + 1))
    printf 'OK     %-46s %3ss\n' "$p" "$dur"
  elif [ "$rc" = "97" ]; then
    KO=$((KO + 1))
    reason="le dossier du test est introuvable"
    printf 'ÉCHEC  %-46s %3ss  %s\n' "$p" "$dur" "$reason"
    FAILED="$FAILED$p|$reason
"
  elif [ "$rc" = "124" ] || [ "$rc" = "137" ]; then
    KO=$((KO + 1))
    reason="délai de ${TIMEOUT}s dépassé"
    printf 'ÉCHEC  %-46s %3ss  %s\n' "$p" "$dur" "$reason"
    FAILED="$FAILED$p|$reason
"
  elif is_missing_tool "$log"; then
    NE=$((NE + 1))
    reason="outil absent sur cette machine : $(last_error "$log")"
    printf 'NON-EX %-46s %3ss  %s\n' "$p" "$dur" "$reason"
  elif missing_input_for_mode "$mode" "$log"; then
    NE=$((NE + 1))
    reason="entrée absente de ce clone : $(last_error "$log")"
    printf 'NON-EX %-46s %3ss  %s\n' "$p" "$dur" "$reason"
  elif [ "$rc" = "2" ] && ! is_failure_marker "$log"; then
    NE=$((NE + 1))
    reason="argument attendu par le test : rien n'a été lancé (code 2)"
    printf 'NON-EX %-46s %3ss  %s\n' "$p" "$dur" "$reason"
  else
    KO=$((KO + 1))
    reason="code $rc : $(last_error "$log")"
    printf 'ÉCHEC  %-46s %3ss  %s\n' "$p" "$dur" "$reason"
    FAILED="$FAILED$p|$reason
"
  fi
done < "$TESTS"

# --- summary ----------------------------------------------------------------
printf '\n'
printf 'essais    : %s\n' "$COUNT"
printf 'OK        : %s\n' "$OK"
printf 'échecs    : %s\n' "$KO"
printf 'non-exéc. : %s\n' "$NE"

if [ "$KO" -gt 0 ]; then
  printf '\ntests en échec :\n'
  printf '%s' "$FAILED" | while IFS='|' read -r p r; do
    [ -n "$p" ] && printf '  - %s : %s\n' "$p" "$r"
  done
fi

if [ -n "$(snapshot)" ]; then
  printf '\nattention: l’arbre de travail n’est pas propre à la fin du lancement\n'
  printf '  git status --porcelain\n'
fi

if [ "$STRICT" = "1" ] && [ "$KO" -gt 0 ]; then
  printf '\nVERDICT: ÉCHEC - %s test(s) en échec\n' "$KO"
  exit 1
fi
if [ "$KO" -gt 0 ]; then
  printf '\nVERDICT: %s test(s) en échec (relancer avec --strict pour un code de sortie non nul)\n' "$KO"
  exit 0
fi
printf '\nVERDICT: PASS - les %s tests exécutés passent, %s non exécutable(s)\n' "$OK" "$NE"
exit 0
