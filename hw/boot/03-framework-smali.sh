#!/usr/bin/env bash
# Patch one class in services.jar: decode the DEX, edit the method, rebuild the
# DEX, check it, and put it back in the jar.
#
# Usage:
#   ./03-framework-smali.sh --tree <extracted ROM> --target display|vibration
#                           [--method NAME] [--signature (P)R]
#                           [--jar PATH] [--baksmali JAR|CMD] [--smali JAR|CMD]
#                           [--match REGEX] [--api N]
#                           [--list-candidates]
#                           [--list-methods] [--apply | --revert]
#
# --api is passed to smali. Without it, smali 3.0.10 stops on the first
# hiddenapi annotation, prints its errors to the log, and still exits 0 with
# no DEX. Default 30, which writes DEX version 040. 041 (--api 35) cannot be
# read back by baksmali 3.0.10, so the check below would fail.
#
# targets:
#   display    LogicalDisplayMapper -> the display recalculation method returns
#              void at once. Stops the display-driven soft reboots.
#   vibration  PrebakedSegment.getEffectId -> returns 0, in framework.jar. The
#              framework falls back to the generic vibration effect instead of a
#              vivo waveform. VibratorController has no getEffectId method: it
#              calls this one and turns the result into the long it sends to the
#              HAL (classes3.dex, VibratorController.smali line 900).
#
# Method choice:
#   The script never picks a method on its own when several names match. With
#   no --method it searches the class with a pattern:
#     display    updatelogical|updatedisplay|logicaldisplay
#     vibration  ^geteffectid$
#   One match: it uses it and prints the signature. More than one: it stops
#   and prints every candidate with its signature. Use --list-candidates to
#   see them, then pass --method NAME and --signature (P)R.
#
# The whole work is done on a copy. The jar is replaced only after:
#   1. smali rebuilt the DEX without error;
#   2. the new DEX starts with the dex magic and baksmali can read it again;
#   3. the method holds the new instruction;
#   4. the jar passes unzip -t and has the same entry count.
#
# --revert restores the original services.jar and drops every smali record.

set -euo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=lib/boot-kit.sh
. "$HERE/lib/boot-kit.sh"

SCRIPT=03-framework-smali
PATCHER="$HERE/lib/smali-patch.py"
TREE=""
JAR=""
TARGET=""
METHOD=""
SIGNATURE=""
BAKSMALI_OPT=""
SMALI_OPT=""
MATCH=""
API=30
APPLY=0
REVERT=0
LIST_METHODS=0
LIST_CANDIDATES=0

usage() { awk 'NR>1 && /^#/ {sub(/^# ?/, ""); print; next} NR>1 {exit}' "$0"; }

while [ $# -gt 0 ]; do
    case "$1" in
        --tree) TREE=${2:-}; shift 2 ;;
        --jar) JAR=${2:-}; shift 2 ;;
        --target) TARGET=${2:-}; shift 2 ;;
        --method) METHOD=${2:-}; shift 2 ;;
        --signature) SIGNATURE=${2:-}; shift 2 ;;
        --baksmali) BAKSMALI_OPT=${2:-}; shift 2 ;;
        --smali) SMALI_OPT=${2:-}; shift 2 ;;
        --match) MATCH=${2:-}; shift 2 ;;
        --api) API=${2:-}; shift 2 ;;
        --list-methods) LIST_METHODS=1; shift ;;
        --list-candidates) LIST_CANDIDATES=1; shift ;;
        --apply) APPLY=1; shift ;;
        --revert) REVERT=1; shift ;;
        -h|--help) usage; exit 0 ;;
        *) kit_die "unknown option: $1 (try --help)" ;;
    esac
done

[ -n "$TREE" ] || kit_die "--tree is required"
[ -d "$TREE" ] || kit_die "$TREE is not a directory"
[ -f "$PATCHER" ] || kit_die "missing helper: $PATCHER"

case "$TARGET" in
    display)
        CLASS_SMALI=com/android/server/display/LogicalDisplayMapper.smali
        DESCRIPTOR='Lcom/android/server/display/LogicalDisplayMapper;'
        RETURN=V
        MODE=void
        LABEL=LogicalDisplayMapper
        MATCH=${MATCH:-updatelogical|updatedisplay|logicaldisplay}
        ;;
    vibration)
        CLASS_SMALI=android/os/vibrator/PrebakedSegment.smali
        DESCRIPTOR='Landroid/os/vibrator/PrebakedSegment;'
        RETURN=I
        MODE=zero
        LABEL=PrebakedSegment
        MATCH=${MATCH:-^geteffectid$}
        JAR_DEFAULT=$TREE/system/framework/framework.jar
        ;;
    *)
        kit_die "--target is required: display or vibration"
        ;;
esac

JAR=${JAR:-${JAR_DEFAULT:-$TREE/system/framework/services.jar}}
[ -f "$JAR" ] || kit_die "jar not found: $JAR"

if [ "$REVERT" = "1" ]; then
    kit_init "$TREE"
    say "revert $SCRIPT in $TREE"
    file="$TREE/$KIT_DIR/applied.tsv"
    if [ ! -f "$file" ]; then
        say "  no state file: nothing to revert."
        exit 0
    fi

    # Every record points at the same original jar. Restore each backup once.
    while IFS=$'\t' read -r rel backup; do
        [ -n "$rel" ] || continue
        [ -n "$backup" ] || continue
        if [ -e "$TREE/$backup" ]; then
            cp -a "$TREE/$backup" "$TREE/$rel" || kit_die "cannot restore $rel"
            rm -f "$TREE/$backup"
            say "  restored $rel"
        else
            warn "backup missing for $rel"
        fi
    done < <(awk -F'\t' -v s="$SCRIPT" '$1==s && $6!="-" {print $3"\t"$6}' "$file" | LC_ALL=C sort -u)

    awk -F'\t' -v s="$SCRIPT" '$1!=s' "$file" > "$file.tmp"
    mv "$file.tmp" "$file"
    rm -rf "$TREE/$KIT_DIR/work/$SCRIPT"
    say "  records removed."
    exit 0
fi

# ---------------------------------------------------------------- tools
BAKSMALI_CMD=()
SMALI_CMD=()

pick_tool() {
    local kind=$1 opt=$2 envname=$3 val=""
    if [ -n "$opt" ]; then
        val=$opt
    elif [ -n "${!envname:-}" ]; then
        val=${!envname}
    elif command -v "$kind" >/dev/null 2>&1; then
        val=$kind
    fi
    [ -n "$val" ] || kit_die "$kind not found. Install it, set $envname, or pass --$kind <jar|command>.
  baksmali/smali: https://github.com/baksmali/smali/releases"

    if [ -f "$val" ]; then
        command -v java >/dev/null 2>&1 || kit_die "java is missing (needed for $val)"
        if [ "$kind" = "baksmali" ]; then
            BAKSMALI_CMD=(java -jar "$val")
        else
            SMALI_CMD=(java -jar "$val")
        fi
    else
        if [ "$kind" = "baksmali" ]; then
            BAKSMALI_CMD=("$val")
        else
            SMALI_CMD=("$val")
        fi
    fi
}

pick_tool baksmali "$BAKSMALI_OPT" BAKSMALI
pick_tool smali "$SMALI_OPT" SMALI
kit_require_tools "$SCRIPT" unzip zip python3

kit_init "$TREE"
WORK="$TREE/$KIT_DIR/work/$SCRIPT"
rm -rf "$WORK"
mkdir -p "$WORK"

say "tree:   $TREE"
say "jar:    $JAR"
say "target: $TARGET ($LABEL, ${METHOD:-auto})"
say "mode:   $([ "$APPLY" = 1 ] && echo apply || echo dry-run)"
say

unzip -tq "$JAR" >/dev/null 2>&1 || kit_die "$JAR is not a valid zip"

# ------------------------------------------------------- find the DEX
mapfile -t DEXES < <(unzip -Z1 "$JAR" | grep -E '^classes([0-9]+)?\.dex$' | LC_ALL=C sort)
[ "${#DEXES[@]}" -gt 0 ] || kit_die "$JAR holds no classes*.dex"

DEX_NAME=""
for d in "${DEXES[@]}"; do
    unzip -p "$JAR" "$d" > "$WORK/scan.dex" || kit_die "cannot read $d from $JAR"
    if grep -a -q -F "$DESCRIPTOR" "$WORK/scan.dex"; then
        DEX_NAME=$d
        break
    fi
done
[ -n "$DEX_NAME" ] || kit_die "class $DESCRIPTOR not found in $JAR"
say "dex:    $DEX_NAME"

unzip -p "$JAR" "$DEX_NAME" > "$WORK/$DEX_NAME" || kit_die "cannot extract $DEX_NAME"

say "decode: baksmali $DEX_NAME"
if ! "${BAKSMALI_CMD[@]}" d --use-locals "$WORK/$DEX_NAME" -o "$WORK/smali" > "$WORK/baksmali.log" 2>&1; then
    cat "$WORK/baksmali.log" >&2
    kit_die "baksmali failed"
fi
SMALI_FILE="$WORK/smali/$CLASS_SMALI"
[ -f "$SMALI_FILE" ] || kit_die "$CLASS_SMALI is not in $DEX_NAME"

# one "name(params)ret" per line, filtered by MATCH.
# The filter is applied to the method name only: the parameter types of this
# class contain "LogicalDisplay", so a filter on the whole line matches almost
# every method.
list_candidates() {
    python3 "$PATCHER" list "$SMALI_FILE" \
        | awk -v pat="$MATCH" 'BEGIN { pat = tolower(pat) }
            { name = $0; sub(/\(.*/, "", name); if (tolower(name) ~ pat) print }'
}

if [ "$LIST_METHODS" = "1" ]; then
    say
    say "methods in $LABEL:"
    python3 "$PATCHER" list "$SMALI_FILE" | sed 's/^/  /'
    say
    say "Nothing was written."
    exit 0
fi

if [ "$LIST_CANDIDATES" = "1" ]; then
    say
    say "candidate methods in $LABEL (filter: $MATCH):"
    mapfile -t CANDS < <(list_candidates)
    if [ "${#CANDS[@]}" -eq 0 ]; then
        say "  (none)"
    else
        i=0
        for row in "${CANDS[@]}"; do
            i=$((i + 1))
            say "  $i) $row"
        done
    fi
    say
    say "Nothing was written."
    exit 0
fi

if [ -z "$METHOD" ]; then
    mapfile -t CANDS < <(list_candidates)
    if [ "${#CANDS[@]}" -eq 0 ]; then
        say "no method name matches '$MATCH' in $LABEL."
        say "all methods:"
        python3 "$PATCHER" list "$SMALI_FILE" | sed 's/^/  /'
        kit_die "choose one with --method NAME --signature '(P)R'."
    fi
    if [ "${#CANDS[@]}" -gt 1 ]; then
        say "$LABEL: ${#CANDS[@]} candidates, none named. The patch will not guess."
        i=0
        for row in "${CANDS[@]}"; do
            i=$((i + 1))
            say "  $i) $row"
        done
        kit_die "pass --method NAME --signature '(P)R'."
    fi
    METHOD=${CANDS[0]%%(*}
    SIGNATURE=${CANDS[0]#"$METHOD"}
    say "one candidate: $METHOD$SIGNATURE"
else
    say "methods matching $METHOD:"
    mapfile -t MATCHES < <(python3 "$PATCHER" list "$SMALI_FILE" | grep -F "${METHOD}(" || true)
    if [ "${#MATCHES[@]}" -eq 0 ]; then
        kit_die "$LABEL has no method $METHOD. Run --list-candidates."
    fi
    printf '  %s\n' "${MATCHES[@]}"
fi

if [ "$APPLY" = "0" ]; then
    say
    say "Dry run. The method would become the first instruction of the patch."
    say "Add --apply to write."
    exit 0
fi

# --------------------------------------------------------------- patch
set +e
OUT=$(python3 "$PATCHER" patch "$SMALI_FILE" --name "$METHOD" --mode "$MODE" \
    --return "$RETURN" ${SIGNATURE:+--signature "$SIGNATURE"} 2>&1)
RC=$?
set -e
printf '%s\n' "$OUT" | sed 's/^/  /'

if [ "$RC" = "3" ] || [ "$RC" = "4" ] || [ "$RC" = "5" ]; then
    kit_die "the method cannot be patched: $OUT"
fi
if [ "$RC" != "0" ]; then
    kit_die "helper failed with code $RC"
fi

if printf '%s' "$OUT" | grep -q '^ALREADY'; then
    say "already patched in this jar. Nothing done."
    exit 0
fi

# ----------------------------------------------------------- rebuild DEX
say "encode: smali (api $API)"
if ! "${SMALI_CMD[@]}" a --api "$API" "$WORK/smali" -o "$WORK/new.dex" > "$WORK/smali.log" 2>&1; then
    cat "$WORK/smali.log" >&2
    kit_die "smali failed"
fi
# smali 3.0.10 can exit 0 after printing errors and write nothing.
if [ ! -s "$WORK/new.dex" ]; then
    tail -5 "$WORK/smali.log" >&2
    kit_die "smali wrote no DEX (see the log above). Try --api with another value."
fi

# magic: dex\n + a three digit version
MAGIC=$(head -c 8 "$WORK/new.dex" | od -An -c | tr -d ' \n')
case "$MAGIC" in
    dex\\n03[5-9]*|dex\\n04[0-9]*) : ;;
    *) kit_die "smali output is not a DEX (magic: $MAGIC)" ;;
esac
[ "$(stat -c '%s' "$WORK/new.dex")" -gt 112 ] || kit_die "smali output is too small to be a DEX"

# The strongest check: baksmali reads the new DEX and finds the instruction.
say "check:  decode the new DEX"
if ! "${BAKSMALI_CMD[@]}" d --use-locals "$WORK/new.dex" -o "$WORK/verify" > "$WORK/verify.log" 2>&1; then
    cat "$WORK/verify.log" >&2
    kit_die "the new DEX cannot be read back; it is not valid"
fi
[ -f "$WORK/verify/$CLASS_SMALI" ] || kit_die "$CLASS_SMALI vanished from the new DEX"
python3 "$PATCHER" check "$WORK/verify/$CLASS_SMALI" --name "$METHOD" --mode "$MODE" \
    | sed 's/^/  /'
python3 "$PATCHER" check "$WORK/verify/$CLASS_SMALI" --name "$METHOD" --mode "$MODE" \
    >/dev/null || kit_die "the instruction is not in the rebuilt DEX"

# ------------------------------------------------------------ rebuild jar
BEFORE_ENTRIES=$(unzip -Z1 "$JAR" | wc -l)
cp -f "$JAR" "$WORK/new.jar"
if ! zip -q -d "$WORK/new.jar" "$DEX_NAME" >/dev/null; then
    kit_die "cannot remove $DEX_NAME from the copy"
fi
mv "$WORK/new.dex" "$WORK/$DEX_NAME"
( cd "$WORK" && zip -q -X "$WORK/new.jar" "$DEX_NAME" ) || kit_die "cannot add $DEX_NAME back"
unzip -tq "$WORK/new.jar" >/dev/null 2>&1 || kit_die "the rebuilt jar fails unzip -t"
AFTER_ENTRIES=$(unzip -Z1 "$WORK/new.jar" | wc -l)
[ "$BEFORE_ENTRIES" = "$AFTER_ENTRIES" ] || \
    kit_die "entry count changed: $BEFORE_ENTRIES -> $AFTER_ENTRIES"

# A jar that was signed with jarsigner carries META-INF/*.SF and its block.
# The signature covers the old DEX, so the file must not keep it: a stale
# block is rejected wherever the platform checks it, and the framework jars of
# the system are not verified against it. The new DEX is not signed again for
# that reason: an unsigned jar with no signature block is the correct state.
if unzip -Z1 "$WORK/new.jar" | grep -qE '^META-INF/.*\.(SF|RSA|DSA|EC)$'; then
    SIGS=$(unzip -Z1 "$WORK/new.jar" | grep -E '^META-INF/.*\.(SF|RSA|DSA|EC)$')
    ( cd "$WORK" && printf '%s\n' "$SIGS" | while IFS= read -r s; do
          [ -n "$s" ] && zip -q -d new.jar "$s"
      done ) || kit_die "cannot drop the stale signature files"
    warn "dropped the stale jar signature files: $(printf '%s' "$SIGS" | tr '\n' ' ')"
    unzip -Z1 "$WORK/new.jar" | grep -qE '^META-INF/.*\.(SF|RSA|DSA|EC)$' && \
        kit_die "a signature file is still in the rebuilt jar"
    unzip -tq "$WORK/new.jar" >/dev/null 2>&1 || kit_die "the unsigned jar fails unzip -t"
fi

# Final check on the file that will be installed.
unzip -p "$WORK/new.jar" "$DEX_NAME" > "$WORK/final.dex"
"${BAKSMALI_CMD[@]}" d --use-locals "$WORK/final.dex" -o "$WORK/final" > "$WORK/final.log" 2>&1 || {
    cat "$WORK/final.log" >&2
    kit_die "the DEX inside the rebuilt jar cannot be read"
}
python3 "$PATCHER" check "$WORK/final/$CLASS_SMALI" --name "$METHOD" --mode "$MODE" >/dev/null || \
    kit_die "the instruction is absent from the jar copy"

# --------------------------------------------------------------- install
REL=${JAR#"$TREE"/}
[ "$REL" != "$JAR" ] || kit_die "--jar must be inside --tree"
BEFORE_SHA=$(kit_sha "$JAR")
AFTER_SHA=$(kit_sha "$WORK/new.jar")
MODE_BITS=$(kit_mode "$JAR")

PREV=$(kit_last_record "$TREE" "$SCRIPT" "$REL" || true)
if [ -n "$PREV" ]; then
    PREV_AFTER=$(printf '%s' "$PREV" | cut -f5)
    [ "$BEFORE_SHA" = "$PREV_AFTER" ] || \
        kit_die "$REL changed after this kit patched it. Run --revert first."
    BACKUP=$(printf '%s' "$PREV" | cut -f6)
    [ "$BACKUP" = "-" ] && BACKUP=""
else
    BACKUP=$(kit_backup "$TREE" "$REL")
fi

cp -f "$WORK/new.jar" "$JAR"
[ -n "$MODE_BITS" ] && chmod "$MODE_BITS" "$JAR"
kit_record "$TREE" "$SCRIPT" replace "$REL" "$BEFORE_SHA" "$AFTER_SHA" "$BACKUP" "$MODE_BITS" "$TARGET:$METHOD"
say "installed $REL"
say "  before: $BEFORE_SHA"
say "  after:  $AFTER_SHA"
say
say "done. Run hw/boot/verify-boot-kit.sh to check the tree."
