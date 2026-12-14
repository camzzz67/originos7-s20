#!/usr/bin/env bash
# Patch services.jar: LogicalDisplayMapper.updateLogicalDisplaysLocked()V.
#
# Usage:
#   bash 02-patch-services.sh --tree <extracted ROM tree> [--apply]
#   bash 02-patch-services.sh --jar <services.jar> [--apply]
#   bash 02-patch-services.sh --tree <tree> --check
#   bash 02-patch-services.sh --tree <tree> --revert
#   bash 02-patch-services.sh ... --state <dir>
#
# --tree    patch <tree>/system/framework/services.jar.
# --jar     patch this jar instead of the one of --tree.
# --apply   write the patch. Without it, the script only says what it would do.
# --check   read only; same as the default.
# --revert  put the original services.jar back, from the backup this folder
#           made. Nothing is written when there is no backup.
# --state   where the backup and the record go. Default: <tree>/.framework-patch,
#           or work/framework-patch when only --jar is given.
#
# What it changes, and only that:
#   updateLogicalDisplaysLocked()V becomes return-void at its first
#   instruction. The overloads updateLogicalDisplaysLocked(I)V and (IZ)V are
#   compared before and after, and the patch is refused if they moved.
#
# Safety chain, all on a copy, before services.jar is replaced:
#   1. the DEX that holds the class is found; the method is matched on name
#      and prototype "()V", never on the name alone;
#   2. the new instruction is written in place, the rest of the method becomes
#      nop, and the DEX checksum and signature are recomputed;
#   3. the DEX is read back and the instruction must be the first one;
#   4. the jar is rebuilt, passes unzip -t, and has the same entry count;
#   5. the DEX is read back from the rebuilt jar, and checked again.
# Only then is the file replaced, and the SHA-256 of both versions is recorded.
#
# Exit codes: 0 done, 1 a check failed, 2 bad usage or missing file.

set -euo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=lib/common.sh
. "$HERE/lib/common.sh"

TREE=""
JAR=""
STATE=""
MODE=dry

usage() { awk 'NR>1 && /^#/ {sub(/^# ?/, ""); print; next} NR>1 {exit}' "$0"; }

while [ $# -gt 0 ]; do
    case "$1" in
        --tree) TREE=${2:-}; shift 2 ;;
        --jar) JAR=${2:-}; shift 2 ;;
        --state) STATE=${2:-}; shift 2 ;;
        --apply) MODE=apply; shift ;;
        --check) MODE=dry; shift ;;
        --revert) MODE=revert; shift ;;
        -h|--help) usage; exit 0 ;;
        *) die "option inconnue: $1 (essayer --help)" ;;
    esac
done

[ -n "$TREE" ] || [ -n "$JAR" ] || die "--tree ou --jar est obligatoire"
[ -z "$TREE" ] || [ -d "$TREE" ] || die "$TREE n'est pas un dossier"
TREE=${TREE%/}
[ -n "$JAR" ] || JAR="$TREE/system/framework/services.jar"
[ -n "$STATE" ] || STATE=$(fp_state_default "$TREE" "$JAR")

fp_require unzip zip python3

say "services.jar: $FP_SERVICES_LABEL -> return-void"
say "mode:  $MODE"
say
fp_patch_jar "$JAR" "$FP_SERVICES_CLASS" "$FP_SERVICES_METHOD" "$FP_SERVICES_PROTO" \
    "$FP_SERVICES_BODY" "$FP_SERVICES_EXTRA" "$MODE" "$STATE" "$FP_SERVICES_LABEL"
say
if [ -n "$TREE" ]; then
    say "contrôle: bash $HERE/04-verify.sh --tree $TREE"
else
    say "contrôle: bash $HERE/04-verify.sh --services $JAR --framework <framework.jar>"
fi
