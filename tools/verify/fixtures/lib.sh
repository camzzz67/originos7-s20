#!/bin/sh
# lib.sh - helpers for the cases in tools/verify/cases. Sourced, not run.
#
# A case builds a fake input in $VERIFY_TMP, runs the real test with the right
# arguments, and asserts what the test reported. It must not write in the
# repository: all.sh compares git status before and after.

FX_BAD=${FX_BAD:-0}

# The marker of a fake input. Every fake tree gets this file; the real scripts
# refuse a tree that carries it (see tools/verify/fixtures/README.md).
fx_marker() {
    [ -d "$1" ] || mkdir -p "$1" || return 1
    {
        printf 'FAKE INPUT - verification fixture\n'
        printf 'This is not a phone, a ROM image or an extracted system.\n'
        printf 'tools/verify/all.sh made it; a real run must refuse it.\n'
    } > "$1/FIXTURE-MARKER"
}

# Installs the fake adb where a test finds it on PATH. The copy is executable,
# so the repository can keep its scripts without the execute bit.
fx_fake_adb() { # dir -> prints the bin directory
    mkdir -p "$1" || return 1
    cp "$VERIFY_ROOT/tools/verify/fixtures/bin/adb" "$1/adb" || return 1
    chmod +x "$1/adb" || return 1
    printf '%s' "$1"
}

fx_ok()  { printf 'OK   %s\n' "$*"; }
fx_bad() { FX_BAD=$((FX_BAD + 1)); printf 'FAIL %s\n' "$*"; }

fx_rc() { # label expected actual
    if [ "$2" = "$3" ]; then fx_ok "$1 (exit $3)"; else fx_bad "$1: expected exit $2, got $3"; fi
}

fx_equal() { # label expected actual
    if [ "$2" = "$3" ]; then fx_ok "$1 ($3)"; else fx_bad "$1: expected '$2', got '$3'"; fi
}

fx_has() { # label file text
    if grep -q -F -- "$3" "$2" 2>/dev/null; then
        fx_ok "$1"
    else
        fx_bad "$1: '$3' is absent from ${2##*/}"
    fi
}

fx_lacks() { # label file text
    if grep -q -F -- "$3" "$2" 2>/dev/null; then
        fx_bad "$1: '$3' is in ${2##*/}"
    else
        fx_ok "$1"
    fi
}

fx_file() { # label path
    if [ -s "$2" ]; then fx_ok "$1"; else fx_bad "$1: no $2"; fi
}

fx_no_file() { # label path
    if [ -e "$2" ]; then fx_bad "$1: $2 exists"; else fx_ok "$1"; fi
}

# Runs a command, keeps its output in $FX_LOG, prints the output, sets FX_RC.
fx_run() { # logfile command...
    log=$1
    shift
    set +e
    "$@" > "$log" 2>&1
    FX_RC=$?
    set -e
    cat "$log"
}

fx_end() {
    if [ "$FX_BAD" -ne 0 ]; then
        printf '\nRESULT: FAIL - %s check(s) failed.\n' "$FX_BAD"
        exit 1
    fi
    printf '\nRESULT: PASS - the fake input drove the real test.\n'
}
