#!/usr/bin/env bash
# Defect 2: the vivo vibration effect that does not exist in AOSP.
#
# The vivo framework calls VibratorController.getEffectId()I and sends the
# result to the HAL as a waveform id. AOSP has no such effect table: the id is
# unknown to the Samsung HAL, so the vibrator either does nothing or runs one
# waveform forever.
#
# The fix already exists in this repository, with the whole DEX safety chain:
#   hw/boot/03-framework-smali.sh --target vibration
# It makes getEffectId return 0, so the framework falls back to the generic
# effect. This folder does not copy that code: two writers for services.jar is
# how a port stops booting. This script adds what was missing around it:
#   - a precondition check that says what will be patched, before any write;
#   - the apply step, with the tool's own read-back verification;
#   - a static verification of the installed jar (verify-boot-kit.sh);
#   - a revert, and the warning that the revert restores the whole jar.
#
# Usage:
#   bash 02-vibration.sh --tree <extracted ROM> [--apply | --revert | --check]
#                        [--baksmali JAR] [--smali JAR] [--jar PATH]
#                        [--match REGEX]
#
# Default is a dry run: the tool lists the candidate methods and writes nothing.
#
# Needs java, baksmali and smali (https://github.com/baksmali/smali/releases).

set -euo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=lib/polish-kit.sh
. "$HERE/lib/polish-kit.sh"

SCRIPT=02-vibration
TOOL="$HERE/../boot/03-framework-smali.sh"
VERIFY="$HERE/../boot/verify-boot-kit.sh"

TREE=""
APPLY=0
REVERT=0
CHECK=0
BAKSMALI_OPT=""
SMALI_OPT=""
JAR_OPT=""
MATCH_OPT=""

usage() { sed -n '2,30p' "$0"; }

while [ $# -gt 0 ]; do
    case "$1" in
        --tree) TREE=${2:-}; shift 2 ;;
        --apply) APPLY=1; shift ;;
        --revert) REVERT=1; shift ;;
        --check) CHECK=1; shift ;;
        --baksmali) BAKSMALI_OPT=${2:-}; shift 2 ;;
        --smali) SMALI_OPT=${2:-}; shift 2 ;;
        --jar) JAR_OPT=${2:-}; shift 2 ;;
        --match) MATCH_OPT=${2:-}; shift 2 ;;
        -h|--help) usage; exit 0 ;;
        *) pdie "unknown option: $1 (try --help)" ;;
    esac
done

[ -n "$TREE" ] || pdie "--tree is required"
[ -d "$TREE" ] || pdie "$TREE is not a directory"
[ -f "$TOOL" ] || pdie "missing $TOOL. This script drives the boot kit; it does not replace it."

# 03-framework-smali.sh repacks the jar like this:
#   ( cd "$WORK" && zip -q -X "$WORK/new.jar" classes.dex )
# A relative --tree makes "$WORK" relative too, so after the cd the output path
# no longer resolves and zip fails with "Could not create output file". The
# polish kit therefore hands the tool an absolute tree, and it works the same
# from any directory. (Reported; the one-line fix belongs to hw/boot.)
TREE=$(cd "$TREE" && pwd -P) || pdie "cannot resolve $TREE"
if [ -n "$JAR_OPT" ]; then
    JAR_OPT=$(cd "$(dirname "$JAR_OPT")" && pwd -P)/$(basename "$JAR_OPT")
fi

JAR=${JAR_OPT:-$TREE/system/framework/services.jar}
[ -f "$JAR" ] || pdie "services.jar not found: $JAR"

# A tree made by tools/verify carries FIXTURE-MARKER. Only --check, run by the
# verification, may read it: a real run must never patch a fake tree.
if [ -e "$TREE/FIXTURE-MARKER" ]; then
    if [ "${ORIGINOS_FIXTURE:-0}" != "1" ] || [ "$CHECK" != "1" ]; then
        pdie "refus: $TREE est une fausse entree de verification (FIXTURE-MARKER)"
    fi
fi

say "tree:   $TREE"
say "jar:    $JAR"
say "tool:   $TOOL --target vibration"
say

if [ "$CHECK" = "1" ]; then
    say "static check: re-read the jar and look for the instruction"
    if [ -f "$VERIFY" ]; then
        set +e
        bash "$VERIFY" --tree "$TREE" ${BAKSMALI_OPT:+--baksmali "$BAKSMALI_OPT"}
        rc=$?
        set -e
        exit "$rc"
    fi
    say "  verify-boot-kit.sh is absent; run with baksmali by hand:"
    say "    baksmali d <jar> -o out/ && grep -A3 'getEffectId' out/.../VibratorController.smali"
    exit 0
fi

if [ "$REVERT" = "1" ]; then
    warn "the tool restores the ORIGINAL services.jar, so a display patch recorded"
    warn "in the same jar is rolled back too. That is by design: one coherent jar."
    exec bash "$TOOL" --tree "$TREE" --target vibration --revert \
        ${BAKSMALI_OPT:+--baksmali "$BAKSMALI_OPT"} ${SMALI_OPT:+--smali "$SMALI_OPT"} \
        ${JAR_OPT:+--jar "$JAR_OPT"}
fi

say "what the patch does:"
say "  VibratorController.getEffectId()I returns 0 instead of a vivo effect id."
say "  The HAL gets the generic effect, which the Samsung vibrator HAL knows."
say "  The method does not exist in AOSP: if --list-candidates finds none, the"
say "  jar is not the vivo one, and nothing is written."
say

if [ "$APPLY" = "0" ]; then
    say "dry run: the tool below lists the candidate methods and stops."
    say
    exec bash "$TOOL" --tree "$TREE" --target vibration --list-candidates \
        ${BAKSMALI_OPT:+--baksmali "$BAKSMALI_OPT"} ${SMALI_OPT:+--smali "$SMALI_OPT"} \
        ${JAR_OPT:+--jar "$JAR_OPT"} ${MATCH_OPT:+--match "$MATCH_OPT"}
fi

say "apply: the tool checks the DEX before it replaces the jar."
say
bash "$TOOL" --tree "$TREE" --target vibration --apply \
    ${BAKSMALI_OPT:+--baksmali "$BAKSMALI_OPT"} ${SMALI_OPT:+--smali "$SMALI_OPT"} \
    ${JAR_OPT:+--jar "$JAR_OPT"} ${MATCH_OPT:+--match "$MATCH_OPT"}

say
say "static verification:"
say "  bash hw/polish/02-vibration.sh --tree $TREE --check"
say "On the phone (no write):"
say "  bash hw/polish/check/check-device.sh vibration"
say "Revert:"
say "  bash hw/polish/02-vibration.sh --tree $TREE --revert"
