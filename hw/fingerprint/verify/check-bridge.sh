#!/usr/bin/env bash
# Compile the Java bridge, then dex it. This is the check that the bridge is
# real code and not a sketch.
#
# Classpath, best first:
#   rom    the HIDL Java jars and the vivo HAL jar from the extracted image
#          (the real signatures, and the generated vivo adapter)
#   stubs  the API-shaped stubs in hw/fingerprint/bridge/stubs/ (the repository
#          has no JDK and no android.jar, so the SDK supplies android.jar and
#          the stubs supply the HIDL classes)
#
# Usage:
#   ./check-bridge.sh --android-jar <android.jar> [--tree <dir>] [--d8 <path>] [--out <dir>]
#
# Exit 0: compiled and dexed. Exit 1: a real compile error, printed.

set -euo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
BRIDGE=$(cd "$HERE/../bridge" && pwd)
OUT=""
ANDROID_JAR=""
TREE=""
D8=""
SDK="${ANDROID_SDK_ROOT:-${ANDROID_HOME:-}}"
JAVA_HOME_DIR="${JAVA_HOME:-}"

while [ $# -gt 0 ]; do
    case "$1" in
        --android-jar) ANDROID_JAR=$2; shift 2 ;;
        --tree) TREE=$2; shift 2 ;;
        --d8) D8=$2; shift 2 ;;
        --sdk) SDK=$2; shift 2 ;;
        --out) OUT=$2; shift 2 ;;
        -h|--help) sed -n '2,19p' "$0"; exit 0 ;;
        *) echo "unknown option: $1" >&2; exit 2 ;;
    esac
done

[ -n "$OUT" ] || OUT="$BRIDGE/out/check"
[ -n "$ANDROID_JAR" ] || { echo "CHECK FAIL: --android-jar is required" >&2; exit 1; }
[ -f "$ANDROID_JAR" ] || { echo "CHECK FAIL: $ANDROID_JAR not found" >&2; exit 1; }

JAVAC=""
if [ -n "$JAVA_HOME_DIR" ] && [ -x "$JAVA_HOME_DIR/bin/javac" ]; then
    JAVAC="$JAVA_HOME_DIR/bin/javac"
elif command -v javac >/dev/null 2>&1; then
    JAVAC=$(command -v javac)
fi
[ -n "$JAVAC" ] || { echo "CHECK FAIL: no javac. Install a JDK 17 (setup-java)." >&2; exit 1; }

if [ -z "$D8" ]; then
    if command -v d8 >/dev/null 2>&1; then
        D8=$(command -v d8)
    elif [ -n "$SDK" ]; then
        D8=$(find "$SDK/build-tools" -maxdepth 2 -name d8 -type f 2>/dev/null | sort -V | tail -1)
    fi
fi

CLASSES="$OUT/classes"
STUB_CLASSES="$OUT/stub-classes"
DEX="$OUT/dex"
GENERATED="$OUT/generated"
mkdir -p "$CLASSES" "$OUT"
rm -rf "$CLASSES" "$STUB_CLASSES" "$DEX" "$GENERATED"
mkdir -p "$CLASSES"

note() { printf '%s\n' "$*"; }
fail() { printf 'CHECK FAIL: %s\n' "$*" >&2; exit 1; }

HIDL_JARS=()
VIVO_JAR=""
if [ -n "$TREE" ] && [ -d "$TREE" ]; then
    while IFS= read -r jar; do HIDL_JARS+=("$jar"); done < <(
        find "$TREE" -maxdepth 3 -type f \
            \( -name 'android.hardware.biometrics.fingerprint@2.*-java.jar' \
               -o -name 'android.hidl.base*-java.jar' \) 2>/dev/null | sort)
    VIVO_JAR=$(find "$TREE" -maxdepth 3 \
        -name 'vendor.vivo.hardware.biometrics.fingerprint-*-java.jar' 2>/dev/null | head -1)
fi

CP="$ANDROID_JAR"
MODE_HIDL="stubs"
MODE_VIVO="no"

if [ ${#HIDL_JARS[@]} -gt 0 ]; then
    MODE_HIDL="rom"
    for jar in "${HIDL_JARS[@]}"; do CP="$CP:$jar"; done
    note "HIDL classes: from the ROM (${#HIDL_JARS[@]} jar(s))"
else
    note "HIDL classes: from bridge/stubs (the ROM has no HIDL Java jar here)"
    "$JAVAC" -source 17 -target 17 -nowarn -Xlint:-options \
        -classpath "$ANDROID_JAR" -d "$STUB_CLASSES" \
        $(find "$BRIDGE/stubs" -name '*.java') \
        || fail "the stubs do not compile"
    CP="$CP:$STUB_CLASSES"
fi

SOURCES=$(find "$BRIDGE/java" -name '*.java' | sort)

if [ -n "$VIVO_JAR" ] && [ -f "$VIVO_JAR" ]; then
    note "vivo HAL jar: $VIVO_JAR"
    ( cd "$BRIDGE" && ./extract-vivo-hal.sh --tree "$TREE" >/dev/null ) \
        || fail "extract-vivo-hal.sh failed on $TREE"
    ( cd "$BRIDGE" && python3 gen-vivo-stub.py out/contract.txt --out "$GENERATED" ) \
        || fail "gen-vivo-stub.py failed"
    GENERATED_SOURCES=$(find "$GENERATED" -name '*.java' | sort)
    if [ -z "$GENERATED_SOURCES" ]; then
        fail "no adapter was generated from the vivo contract"
    fi
    # The generated delegate lives in the vivo package. Put the real vivo jar
    # on the classpath so a name or type clash with the ROM shows up here.
    CP="$CP:$VIVO_JAR"
    SOURCES="$SOURCES $GENERATED_SOURCES"
    MODE_VIVO="generated"
else
    note "vivo HAL jar: not in the tree, compiling the hand-written core only"
fi

note "== compile"
# shellcheck disable=SC2086
"$JAVAC" -source 17 -target 17 -nowarn -Xlint:-options \
    -classpath "$CP" -d "$CLASSES" $SOURCES \
    || fail "javac rejected the bridge sources. The first error above is the real one.
If it names android.util.Slog, the bridge must use android.util.Log (public SDK)."

# ------------------------------------------------------------------- dex
if [ -n "$D8" ] && [ -x "$D8" ]; then
    note "== dex with $D8"
    mkdir -p "$DEX"
    CLASS_FILES=$(find "$CLASSES" -name '*.class')
    # shellcheck disable=SC2086
    "$D8" --min-api 34 --lib "$ANDROID_JAR" --output "$DEX" $CLASS_FILES \
        || fail "d8 rejected the classes"
    [ -s "$DEX/classes.dex" ] || fail "d8 wrote no classes.dex"
    note "ok: $(stat -c '%s' "$DEX/classes.dex") bytes of dex"
else
    note "warning: d8 not found, stopped after javac"
fi

{
    echo "android_jar=$ANDROID_JAR"
    echo "hidl_classes=$MODE_HIDL"
    echo "vivo_adapter=$MODE_VIVO"
    echo "classes=$(find "$CLASSES" -name '*.class' | wc -l)"
    [ -s "$DEX/classes.dex" ] && echo "dex_bytes=$(stat -c '%s' "$DEX/classes.dex")"
} | tee "$OUT/bridge.txt"

note
note "RESULT: the bridge compiles${D8:+ and dexes} with this classpath."
if [ "$MODE_HIDL" = "stubs" ]; then
    note "Limit: the HIDL signatures came from the stubs, not from the ROM."
    note "Pass --tree with an extracted image that has the HIDL Java jars to check the real signatures."
fi
