#!/usr/bin/env bash
# Patch framework.jar: PrebakedSegment.getEffectId()I returns 0.
#
# Usage:
#   bash 03-patch-framework.sh --tree <extracted ROM tree> [--apply]
#   bash 03-patch-framework.sh --jar <framework.jar> [--apply]
#   bash 03-patch-framework.sh --tree <tree> --check
#   bash 03-patch-framework.sh --tree <tree> --revert
#   bash 03-patch-framework.sh ... --state <dir>
#
# --tree    patch <tree>/system/framework/framework.jar.
# --jar     patch this jar instead of the one of --tree.
# --apply   write the patch. Without it, the script only says what it would do.
# --check   read only; same as the default.
# --revert  put the original framework.jar back, from the backup this folder
#           made. Nothing is written when there is no backup.
# --state   where the backup and the record go. Default: <tree>/.framework-patch,
#           or work/framework-patch when only --jar is given.
#
# What it changes, and only that:
#   getEffectId()I becomes  const/4 v0, 0x0 ; return v0
#   The method is matched on its exact prototype "()I". The class is
#   Landroid/os/vibrator/PrebakedSegment;. There is no PreakedSegment and no
#   PrebakedSegement in any DEX: that spelling appears in no image.
#
# Safety chain: same as 02-patch-services.sh (DEX found by class, body written
# in place, checksum recomputed, DEX read back, jar rebuilt and read back,
# entry count kept). Only then is framework.jar replaced.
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
[ -n "$JAR" ] || JAR="$TREE/system/framework/framework.jar"
[ -n "$STATE" ] || STATE=$(fp_state_default "$TREE" "$JAR")

fp_require unzip zip python3

say "framework.jar: $FP_FRAMEWORK_LABEL -> const/4 v0, 0x0 ; return v0"
say "mode:  $MODE"
say
fp_patch_jar "$JAR" "$FP_FRAMEWORK_CLASS" "$FP_FRAMEWORK_METHOD" "$FP_FRAMEWORK_PROTO" \
    "$FP_FRAMEWORK_BODY" "$FP_FRAMEWORK_EXTRA" "$MODE" "$STATE" "$FP_FRAMEWORK_LABEL"
say
if [ -n "$TREE" ]; then
    say "contrôle: bash $HERE/04-verify.sh --tree $TREE"
else
    say "contrôle: bash $HERE/04-verify.sh --services <services.jar> --framework $JAR"
fi
