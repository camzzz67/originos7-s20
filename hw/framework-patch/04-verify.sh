#!/usr/bin/env bash
# Check that the two jars carry the two patches. Writes nothing.
#
# Usage:
#   bash 04-verify.sh --tree <extracted ROM tree> [--state <dir>]
#   bash 04-verify.sh --services <services.jar> --framework <framework.jar>
#
# --tree      read <tree>/system/framework/services.jar and framework.jar.
# --services  read this services.jar instead.
# --framework read this framework.jar instead.
# --state     where the backup and the record are. Default: <tree>/.framework-patch,
#             or work/framework-patch when only the two jars are given.
#
# The answer is per jar:
#   PATCHÉ   <method> (<classes*.dex>)   the instruction is the first one
#   NON PATCHÉ <method>                  the method is the original one
#   ABSENT / CASSE                       the jar is missing or is not a zip
# When this folder made a backup, the untouched overloads are compared with it
# and a moved overload is named:
#   SURCHARGE MODIFIÉE updateLogicalDisplaysLocked(I)V dans <jar>
#
# An unpatched tree is refused: exit code 1, and the last line says F, not OK.
#
# Exit codes: 0 both jars patched and the overloads intact,
#             1 at least one check failed, 2 bad usage.

set -euo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=lib/common.sh
. "$HERE/lib/common.sh"

TREE=""
SERVICES=""
FRAMEWORK=""
STATE=""
FAILED=0

usage() { awk 'NR>1 && /^#/ {sub(/^# ?/, ""); print; next} NR>1 {exit}' "$0"; }

while [ $# -gt 0 ]; do
    case "$1" in
        --tree) TREE=${2:-}; shift 2 ;;
        --services) SERVICES=${2:-}; shift 2 ;;
        --framework) FRAMEWORK=${2:-}; shift 2 ;;
        --state) STATE=${2:-}; shift 2 ;;
        -h|--help) usage; exit 0 ;;
        *) die "option inconnue: $1 (essayer --help)" ;;
    esac
done

[ -n "$TREE" ] || [ -n "$SERVICES" ] || [ -n "$FRAMEWORK" ] || \
    die "--tree, ou --services et --framework, est obligatoire"
if [ -n "$TREE" ]; then
    [ -d "$TREE" ] || die "$TREE n'est pas un dossier"
    TREE=${TREE%/}
    SERVICES=${SERVICES:-$TREE/system/framework/services.jar}
    FRAMEWORK=${FRAMEWORK:-$TREE/system/framework/framework.jar}
fi
[ -n "$SERVICES" ] || die "--services est obligatoire quand --tree est absent"
[ -n "$FRAMEWORK" ] || die "--framework est obligatoire quand --tree est absent"
[ -n "$STATE" ] || STATE=$(fp_state_default "$TREE" "$SERVICES")

fp_require unzip python3

say "services.jar   $SERVICES"
say "framework.jar  $FRAMEWORK"
say

fp_check_jar "$SERVICES" "$FP_SERVICES_CLASS" "$FP_SERVICES_METHOD" "$FP_SERVICES_PROTO" \
    "$FP_SERVICES_BODY" "$FP_SERVICES_EXTRA" "$FP_SERVICES_LABEL" "$STATE" || FAILED=1
fp_check_jar "$FRAMEWORK" "$FP_FRAMEWORK_CLASS" "$FP_FRAMEWORK_METHOD" "$FP_FRAMEWORK_PROTO" \
    "$FP_FRAMEWORK_BODY" "$FP_FRAMEWORK_EXTRA" "$FP_FRAMEWORK_LABEL" "$STATE" || FAILED=1

say
if [ "$FAILED" != "0" ]; then
    say "FRAMEWORK-PATCH: NON - au moins un jarre n'est pas patché, ou une surcharge a bougé."
    say "  appliquer : bash $HERE/02-patch-services.sh --tree <arbre> --apply"
    say "              bash $HERE/03-patch-framework.sh --tree <arbre> --apply"
    exit 1
fi

if [ -f "$STATE/applied.tsv" ]; then
    say "surcharges: intactes (comparées à la sauvegarde de $STATE/backup)"
else
    say "surcharges: ${FP_SERVICES_EXTRA:-aucune}, non comparées (pas de sauvegarde ici)"
fi
say "FRAMEWORK-PATCH: OK - 2 jarres patchés, prêts pour la reconstruction de l'image."
