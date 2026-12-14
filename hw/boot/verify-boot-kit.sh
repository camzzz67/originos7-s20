#!/usr/bin/env bash
# Read-only check of the boot kit on an extracted tree.
#
# Usage:
#   ./verify-boot-kit.sh --tree <extracted ROM> [--baksmali JAR|CMD]
#
# It changes nothing. It reads .boot-kit/applied.tsv, hashes the files, and
# checks the patches themselves where the tools allow it.
#
# Results:
#   PASS     the check ran and is good
#   FAIL     the kit is missing or the tree drifted
#   WARN     a backup or a label cannot be checked
#   UNKNOWN  the check needs a tool that is not here (baksmali, java)
#
# Exit code: 0 when no FAIL, 1 otherwise. Warnings do not fail the check.
#
# What it cannot prove: that the files are the right ones for x1s, that the
# smali method is the one that reboots, or that the ROM boots. Only a phone
# can show that.

set -euo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=lib/boot-kit.sh
. "$HERE/lib/boot-kit.sh"

SCRIPT=verify-boot-kit
PATCHER="$HERE/lib/smali-patch.py"
TREE=""
BAKSMALI_OPT=""

usage() { sed -n '2,18p' "$0"; }

while [ $# -gt 0 ]; do
    case "$1" in
        --tree) TREE=${2:-}; shift 2 ;;
        --baksmali) BAKSMALI_OPT=${2:-}; shift 2 ;;
        -h|--help) usage; exit 0 ;;
        *) kit_die "unknown option: $1 (try --help)" ;;
    esac
done

[ -n "$TREE" ] || kit_die "--tree is required"
[ -d "$TREE" ] || kit_die "$TREE is not a directory"

PASSES=0
FAILS=0
WARNS=0
UNKNOWNS=0

pass()    { PASSES=$((PASSES + 1));    printf 'PASS    %s\n' "$*"; }
fail()    { FAILS=$((FAILS + 1));      printf 'FAIL    %s\n' "$*"; }
warnc()   { WARNS=$((WARNS + 1));      printf 'WARN    %s\n' "$*"; }
unknown() { UNKNOWNS=$((UNKNOWNS + 1)); printf 'UNKNOWN %s\n' "$*"; }

STATE="$TREE/$KIT_DIR/applied.tsv"

say "boot kit check: $TREE"
say "==============="

# --------------------------------------------------------------- state
say
say "state"
if [ ! -f "$STATE" ]; then
    fail "no $KIT_DIR/applied.tsv: the boot kit was not applied to this tree"
else
    COUNT=$(grep -c . "$STATE" || true)
    if [ "${COUNT:-0}" = "0" ]; then
        fail "the state file is empty"
    else
        pass "state file: $COUNT record(s)"
        SCRIPTS=$(cut -f1 "$STATE" | LC_ALL=C sort -u | tr '\n' ' ')
        say "        scripts: $SCRIPTS"
    fi

    # Every record: file present/absent as expected, hash, backup.
    while IFS=$'\t' read -r s action rel before after backup mode detail; do
        [ -n "$s" ] || continue
        [ "$after" = "-" ] && after=""
        [ "$backup" = "-" ] && backup=""
        [ "$detail" = "-" ] && detail=""
        case "$action" in
            replace)
                LAST=$(kit_last_record "$TREE" "$s" "$rel" || true)
                LAST_AFTER=$(printf '%s' "$LAST" | cut -f5)
                if [ ! -e "$TREE/$rel" ]; then
                    fail "$rel is recorded as replaced but absent"
                elif [ "$after" != "$LAST_AFTER" ]; then
                    # An older record for the same file (two smali targets share
                    # services.jar). Only the last state counts.
                    pass "$rel: earlier state, superseded by a later patch"
                elif [ -n "$after" ] && [ "$(kit_sha "$TREE/$rel")" != "$after" ]; then
                    fail "$rel changed since the kit wrote it"
                else
                    pass "$rel matches its recorded hash"
                fi
                [ -n "$backup" ] && [ -e "$TREE/$backup" ] || \
                    warnc "no backup for $rel: --revert cannot restore it"
                ;;
            add)
                if [ -e "$TREE/$rel" ]; then
                    pass "$rel present (added by $s)"
                else
                    fail "$rel is recorded as added but absent"
                fi
                ;;
            remove)
                if [ -e "$TREE/$rel" ]; then
                    fail "$rel is recorded as removed but is back"
                else
                    pass "$rel absent (removed by $s)"
                fi
                [ -n "$backup" ] && [ -e "$TREE/$backup" ] || \
                    warnc "no backup for $rel: --revert cannot restore it"
                ;;
            *)
                fail "unknown action '$action' in the state file"
                ;;
        esac
    done < "$STATE"
fi

# ------------------------------------------------------------- triplet
say
say "boot triplet"
for rel in system/bin/init system/lib64/libfs_mgr.so system/lib64/libfs_mgr_binder.so; do
    if [ ! -f "$TREE/$rel" ]; then
        fail "$rel is missing"
        continue
    fi
    if ! kit_is_elf "$TREE/$rel"; then
        fail "$rel is not an ELF file"
        continue
    fi
    if [ "$rel" = "system/bin/init" ]; then
        if [ -x "$TREE/$rel" ]; then
            pass "$rel: ELF 64-bit, executable"
        else
            fail "$rel is not executable"
        fi
    else
        pass "$rel: ELF $(kit_elf_class "$TREE/$rel")-bit"
    fi
done

if [ -f "$STATE" ] && ! grep -q '^01-boot-triplet' "$STATE"; then
    fail "the triplet is not recorded: these files are the vivo originals"
fi

# --------------------------------------------------------- vivo services
say
say "vivo services"
for rel in system/system/app/Vivo3rdAlgoService system/app/Vivo3rdAlgoService; do
    if [ -e "$TREE/$rel" ]; then
        fail "$rel is still present"
    fi
done
if [ -f "$STATE" ] && grep -q '^02-vivo-services' "$STATE"; then
    pass "Vivo3rdAlgoService is gone (record present)"
else
    warnc "no 02-vivo-services record: the gallery may still loop"
fi

# ---------------------------------------------------------------- smali
say
say "smali patches"
if ! grep -q '^03-framework-smali' "$STATE" 2>/dev/null; then
    warnc "no 03-framework-smali record"
else
    BAKSMALI_CMD=()
    BVAL=${BAKSMALI_OPT:-${BAKSMALI:-}}
    if [ -n "$BVAL" ]; then
        if [ -f "$BVAL" ]; then BAKSMALI_CMD=(java -jar "$BVAL"); else BAKSMALI_CMD=("$BVAL"); fi
    elif command -v baksmali >/dev/null 2>&1; then
        BAKSMALI_CMD=(baksmali)
    elif command -v java >/dev/null 2>&1; then
        for j in "$HERE"/lib/baksmali.jar "$HERE"/../tools/baksmali.jar; do
            [ -f "$j" ] && BAKSMALI_CMD=(java -jar "$j") && break
        done
    fi

    while IFS=$'\t' read -r s action rel before after backup mode detail; do
        [ "$s" = "03-framework-smali" ] || continue
        [ "$detail" = "-" ] && detail=""
        [ -n "$detail" ] || { warnc "record without target detail"; continue; }
        target=${detail%%:*}
        method=${detail#*:}

        case "$target" in
            display)   DESC='Lcom/android/server/display/LogicalDisplayMapper;'; MODE=void ;;
            vibration) DESC='Lcom/android/server/vibrator/VibratorController;';   MODE=zero ;;
            *) warnc "unknown smali target '$target'"; continue ;;
        esac

        JAR="$TREE/$rel"
        if [ ! -f "$JAR" ]; then
            fail "$rel is missing"
            continue
        fi
        unzip -tq "$JAR" >/dev/null 2>&1 || { fail "$rel is not a valid zip"; continue; }

        if [ "${#BAKSMALI_CMD[@]}" -eq 0 ]; then
            unknown "$rel: baksmali/java absent, cannot read the DEX"
            continue
        fi

        TMP=$(mktemp -d) || kit_die "cannot make a temp dir"
        DEX=""
        for d in $(unzip -Z1 "$JAR" | grep -E '^classes([0-9]+)?\.dex$'); do
            unzip -p "$JAR" "$d" > "$TMP/scan.dex"
            if grep -a -q -F "$DESC" "$TMP/scan.dex"; then DEX=$d; break; fi
        done
        if [ -z "$DEX" ]; then
            fail "$rel: class $DESC not found"
            rm -rf "$TMP"
            continue
        fi
        unzip -p "$JAR" "$DEX" > "$TMP/$DEX"
        CLASS_SMALI=$(printf '%s' "$DESC" | sed 's/^L//; s/;$//; s/\./\//g').smali
        if ! "${BAKSMALI_CMD[@]}" d --use-locals "$TMP/$DEX" -o "$TMP/out" > "$TMP/log" 2>&1; then
            unknown "$rel: baksmali could not read the DEX ($(tail -1 "$TMP/log"))"
            rm -rf "$TMP"
            continue
        fi
        if python3 "$PATCHER" check "$TMP/out/$CLASS_SMALI" --name "$method" --mode "$MODE" > "$TMP/check" 2>&1; then
            pass "$target: $method patched ($(cat "$TMP/check"))"
        else
            fail "$target: $method is not patched ($(cat "$TMP/check"))"
        fi
        rm -rf "$TMP"
    done < "$STATE"
fi

# ---------------------------------------------------------------- radio
say
say "radio and IMS"
if [ -f "$TREE/system/etc/vintf/compatibility_matrix.xml" ]; then
    if grep -q '<name>android.hardware.radio</name>' "$TREE/system/etc/vintf/compatibility_matrix.xml"; then
        pass "compatibility matrix has a HIDL radio entry"
    else
        warnc "no HIDL radio entry in the matrix: checkvintf may refuse the vendor"
    fi
else
    warnc "system/etc/vintf/compatibility_matrix.xml is missing"
fi

if [ -e "$TREE/system/priv-app/imsservice" ]; then
    if grep -a -q 'android.telephony.ims.ImsService' "$TREE/system/priv-app/imsservice/imsservice.apk" 2>/dev/null; then
        pass "patched IMS APK installed"
    else
        fail "imsservice is present but does not declare android.telephony.ims.ImsService"
    fi
else
    warnc "no IMS APK installed; IMS stays unbound"
fi

if [ -d "$TREE/vendor" ]; then
    if [ -f "$TREE/vendor/lib64/libsec-ril.so" ] && [ -f "$TREE/vendor/bin/hw/rild" ]; then
        pass "Samsung RIL is present in vendor"
    else
        fail "rild or libsec-ril.so missing from vendor"
    fi
fi

# --------------------------------------------------------------- labels
say
say "labels"
if command -v getfattr >/dev/null 2>&1; then
    LABEL=$(getfattr -n security.selinux --only-values "$TREE/system/bin/init" 2>/dev/null || true)
    if [ -n "$LABEL" ]; then
        said=${LABEL%$'\0'}
        case "$said" in
            *init*) pass "system/bin/init label: $said" ;;
            *) warnc "unexpected label on system/bin/init: $said" ;;
        esac
    else
        unknown "no xattr on system/bin/init: an extracted tree loses labels. Check on the image with mount."
    fi
else
    unknown "getfattr is absent: labels not checked"
fi

# -------------------------------------------------------------- summary
say
say "==============="
printf 'pass %d  fail %d  warn %d  unknown %d\n' "$PASSES" "$FAILS" "$WARNS" "$UNKNOWNS"
if [ "$FAILS" != "0" ]; then
    say "Result: FAIL. Fix the lines above."
    exit 1
fi
say "Result: no failure. A phone test is still required."
exit 0
