#!/bin/sh
# selftest-dry-run.sh - replay the read-only steps of the first-boot runbook
# on this computer, with a fake adb, and no phone.
#
# It does what docs/FIRST-BOOT-RUNBOOK.md asks for steps 1 to 4, in a temporary
# directory: adb devices, read-images.sh, check-zip.sh, then
# flash-pc.sh --check-only. It then shows that the stop point refuses a zip the
# gate rejects, and that the page's messages and exit codes are the ones the
# scripts print - including the states where no phone answers.
#
# The fake adb is tools/pc-test/fixtures/adb. It is not adb: it answers the
# commands of the page, it refuses everything else, and it never installs
# anything. A passing run proves the scripts and the page; it does not prove
# that an S20 starts.
#
# Usage: sh tools/pc-test/selftest-dry-run.sh
#
# Exit codes: 0 every check agrees with the page, 1 one check disagrees,
# 2 the fixture could not be built (python3 absent).
#
# Nothing is written outside the temporary directory.

set -u

HERE=$(CDPATH= cd -- "$(dirname -- "$0")" 2>/dev/null && pwd) || HERE=.
ROOT=$(cd "$HERE/../.." && pwd) || exit 2
STUB="$ROOT/tools/pc-test/fixtures/adb"
MAKE="$ROOT/tools/verify/fixtures/make-gate-zip.py"

T=$(mktemp -d 2>/dev/null || echo "/tmp/originos7-dryrun-$$")
mkdir -p "$T/store" "$T/out" || exit 2
trap 'rm -rf "$T"' 0 1 2 15

BAD=0
RC=0
LOG="$T/last.log"

ok()   { printf 'OK   %s\n' "$*"; }
bad()  { BAD=$((BAD + 1)); printf 'FAIL %s\n' "$*"; }
say()  { printf '%s\n' "$*"; }

# run LOGFILE COMMAND... -> RC, and the output goes to LOGFILE
run() {
    log=$1
    shift
    "$@" > "$log" 2>&1
    RC=$?
    LOG=$log
}

expect_rc() { # LABEL EXPECTED
    if [ "$2" = "$RC" ]; then ok "$1 (exit $RC)"
    else bad "$1: expected exit $2, got $RC"; fi
}

has() { # LABEL TEXT
    if grep -q -F -- "$2" "$LOG" 2>/dev/null; then ok "$1"
    else bad "$1: '$2' is absent from the output"; fi
}

lacks() { # LABEL TEXT
    if grep -q -F -- "$2" "$LOG" 2>/dev/null; then bad "$1: '$2' is in the output"
    else ok "$1"; fi
}

failmsg() { # LABEL UGLY WORD
    if grep -q -Ei -- "$2" "$LOG" 2>/dev/null; then bad "$1: the output carries '$2'"
    else ok "$1"; fi
}

command -v python3 >/dev/null 2>&1 || {
    say "python3 not found: the fixture zip cannot be built, nothing was run."
    exit 2
}

# build NAME [flags...] -> ZIP, PIN
build() {
    name=$1
    shift
    mkdir -p "$T/$name"
    out=$(python3 "$MAKE" "$T/$name" "$@" 2>"$T/$name/make.err") || {
        cat "$T/$name/make.err"
        say "the fixture zip could not be built: nothing was proven."
        exit 2
    }
    ZIP=$(printf '%s\n' "$out" | sed -n 1p)
    PIN=$(printf '%s\n' "$out" | sed -n 2p)
    [ -f "$ZIP" ] && [ -f "$PIN" ] || { say "the fixture zip is incomplete."; exit 2; }
}

# The fake adb answers only inside a test, and its store holds what it copies.
ORIGINOS_FIXTURE=1
ADB_FIXTURE_STORE="$T/store"
export ORIGINOS_FIXTURE ADB_FIXTURE_STORE

say ""
say "DRY RUN OF THE RUNBOOK - no phone, fake adb"
say "temp dir : $T"
say ""

if [ ! -x "$STUB" ]; then
    say "the fake adb is missing or not executable: $STUB"
    exit 2
fi

# Each fixture zip carries its own boot pin: the zip is not the released one,
# so BOOT_PIN_FILE points at the pin of the fixture, not at kernel/boot-pinned.txt.
build good
GOOD=$ZIP
GOOD_PIN=$PIN
GOOD_SHA=$(sha256sum "$GOOD" 2>/dev/null | cut -d' ' -f1)
[ -n "$GOOD_SHA" ] || GOOD_SHA=$(shasum -a 256 "$GOOD" | cut -d' ' -f1)
build nodtbo --no-dtbo
NODTBO=$ZIP
NODTBO_PIN=$PIN
build badboot --bad-boot
BADBOOT=$ZIP
BADBOOT_PIN=$PIN

# --- the fake adb itself ---------------------------------------------------
say "-- the fake adb"
run "$T/devices.log" "$STUB" devices
expect_rc "adb devices answers" 0
has "it shows one device" "FIXTURE01"
has "the phone is in recovery" "recovery"

run "$T/nofix.log" env ORIGINOS_FIXTURE=0 "$STUB" devices
expect_rc "the fake adb refuses to run outside a test" 97

run "$T/refuse1.log" "$STUB" shell 'rm -rf /sdcard'
expect_rc "it refuses a command it does not simulate" 1
has "it names the command" "shell command: rm -rf /sdcard"

run "$T/refuse2.log" "$STUB" shell 'twrp install /sdcard/x.zip'
expect_rc "it refuses to install a zip" 1
has "it says why" "cannot install a zip"
say ""

# --- step 1 ---------------------------------------------------------------
say "-- step 1: the phone answers (page: exit 0, one line, recovery)"
run "$T/step1.log" "$STUB" devices
expect_rc "adb devices" 0
has "one line with the serial and recovery" "FIXTURE01"
say ""

# --- step 2 ---------------------------------------------------------------
say "-- step 2: read-images.sh (page: 0 read, 1 unreadable input, 2 tool absent)"
run "$T/step2.log" sh "$ROOT/tools/device/read-images.sh" "$GOOD" --work "$T/read-work"
expect_rc "read-images on the fixture zip" 0
has "it gives a verdict" "VERDICT"
has "it says a partition it could not read is UNKNOWN, not absent" "UNKNOWN"
has "it wrote nothing to a phone" "Nothing was written to a phone"

printf 'not a zip\n' > "$T/not-a-zip"
run "$T/step2b.log" sh "$ROOT/tools/device/read-images.sh" "$T/not-a-zip" --work "$T/read-work2"
expect_rc "read-images on a file it cannot read" 1
say ""

# --- step 3 ---------------------------------------------------------------
say "-- step 3: check-zip.sh (page: 0 good, 2 partition absent, 7 boot not pinned)"
run "$T/gate-good.log" env BOOT_PIN_FILE="$GOOD_PIN" \
    bash "$ROOT/tools/verify/check-zip.sh" "$GOOD" "$T/gate-work-good"
expect_rc "the gate accepts the good zip" 0
has "it says the zip is good" "ZIP: OK"

run "$T/gate-nodtbo.log" env BOOT_PIN_FILE="$NODTBO_PIN" \
    bash "$ROOT/tools/verify/check-zip.sh" "$NODTBO" "$T/gate-work-nodtbo"
expect_rc "the gate refuses a zip without dtbo.img" 2
has "it names dtbo" "dtbo.img is not in the zip"

run "$T/gate-badboot.log" env BOOT_PIN_FILE="$BADBOOT_PIN" \
    bash "$ROOT/tools/verify/check-zip.sh" "$BADBOOT" "$T/gate-work-badboot"
expect_rc "the gate refuses a boot.img that is not the pinned one" 7
say ""

# --- step 4 ---------------------------------------------------------------
say "-- step 4: flash-pc.sh --check-only (page: 0 all green, 2 no usable phone, 3 a check failed)"
run "$T/step4.log" sh "$ROOT/tools/pc-test/flash-pc.sh" \
    --zip "$GOOD" --sha256 "$GOOD_SHA" --check-only --adb "$STUB" --out "$T/out"
expect_rc "flash-pc --check-only" 0
has "the summary names the model" "SM-G980F"
has "it says the zip is conform" "zip present et conforme"
has "it says the shares match" "empreinte SHA256 identique"
has "it says the phone has room" "espace suffisant"
has "it says the partitions are there" "partitions attendues presentes"
has "it says twrp is available" "commande twrp disponible"
FIVE=$(grep -c '^OK   ' "$T/step4.log")
if [ "$FIVE" = "5" ]; then ok "five OK lines, as the page says"
else bad "the page announces five OK lines, the run printed $FIVE"; fi
has "its last line is the one the page quotes" "Mode --check-only : tout est pret. Rien n'a ete installe."
if [ -z "$(ls -A "$T/store" 2>/dev/null)" ]; then ok "nothing was pushed to the phone"
else bad "the check-only run copied a file to the store"; fi
say ""

say "-- the stop point blocks a zip the gate refuses"
run "$T/sha.log" sh "$ROOT/tools/pc-test/flash-pc.sh" \
    --zip "$GOOD" --sha256 0000000000000000000000000000000000000000000000000000000000000000 \
    --check-only --adb "$STUB" --out "$T/out"
expect_rc "a wrong SHA256 stops before any write" 3
has "it names the fingerprint" "le SHA256 ne correspond pas"
has "it says nothing was copied" "rien n'a ete copie, rien n'a ete installe"
if [ -z "$(ls -A "$T/store" 2>/dev/null)" ]; then ok "still nothing pushed"
else bad "a file reached the store on a refused run"; fi
say ""

say "-- the states where no usable phone answers"
run "$T/absent.log" sh "$ROOT/tools/pc-test/flash-pc.sh" \
    --zip "$GOOD" --sha256 "$GOOD_SHA" --check-only --adb "$STUB" --out "$T/out" --wait 0
expect_rc "no phone (absent)" 2
has "it says no device answered" "Aucun appareil adb"
failmsg "it does not show a raw adb error" "command not found|Traceback|not simulated"

for mode in unauthorized sideload offline booted; do
    run "$T/$mode.log" env ADB_FIXTURE_MODE="$mode" sh "$ROOT/tools/pc-test/flash-pc.sh" \
        --zip "$GOOD" --sha256 "$GOOD_SHA" --check-only --adb "$STUB" --out "$T/out" --wait 2
    expect_rc "fixture in mode $mode" 2
    failmsg "mode $mode: no raw adb error in the message" "not comfound|not found|not simulated"
done
has_mode() { # FILE TEXT
    if grep -q -F -- "$2" "$1" 2>/dev/null; then ok "it names the state: $2"
    else bad "the message does not name '$2'"; fi
}
has_mode "$T/unauthorized.log" "unauthorized"
has_mode "$T/sideload.log" "sideload"
has_mode "$T/offline.log" "offline"
has_mode "$T/booted.log" "n'est pas dans TWRP"
say ""

# --- nothing outside the temporary directory -------------------------------
say "-- nothing was written outside $T"
if [ -e "$ROOT/tools/pc-test/runs" ]; then
    bad "tools/pc-test/runs was created in the repository"
else
    ok "no tools/pc-test/runs in the repository"
fi
if [ -d "$T/read-work" ] || [ -d "$T/out" ]; then ok "the work folders are all inside the temp dir"
else bad "a work folder is missing from the temp dir"; fi
say ""

if [ "$BAD" -ne 0 ]; then
    printf 'RESULT: FAIL - %s check(s) failed.\n' "$BAD"
    exit 1
fi
printf 'RESULT: PASS - the fake adb drove the real scripts, and the page matches them.\n'
printf 'This proves the scripts and the page. It does not prove that an S20 starts.\n'
exit 0
