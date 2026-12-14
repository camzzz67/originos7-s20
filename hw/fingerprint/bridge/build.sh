#!/usr/bin/env bash
# Build the bridge jar for the repack workflow (no AOSP tree).
#
# Steps:
#   1. read the vivo HAL jar from the extracted tree
#   2. print the real HIDL callback signatures with javap, so a mismatch is
#      visible before the compile
#   3. compile the bridge and the generated adapter against android.jar and the
#      vivo jar
#   4. dex the classes with d8
#   5. merge into a copy of the vivo jar, replacing only the classes we provide
#
# Usage:
#   ./build.sh --tree <extracted tree> [--android-jar <android.jar>] [--sdk <dir>]
#
# Output: out/vendor.vivo.hardware.biometrics.fingerprint-V2.0-java.jar

set -euo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
OUT="$HERE/out"
TREE=""
ANDROID_JAR=""
SDK=${ANDROID_SDK_ROOT:-${ANDROID_HOME:-}}

while [ $# -gt 0 ]; do
    case "$1" in
        --tree) TREE=$2; shift 2 ;;
        --android-jar) ANDROID_JAR=$2; shift 2 ;;
        --sdk) SDK=$2; shift 2 ;;
        -h|--help) sed -n '2,18p' "$0"; exit 0 ;;
        *) echo "unknown option: $1" >&2; exit 2 ;;
    esac
done

if [ -z "$TREE" ]; then
    echo "error: --tree is required (the extracted ROM tree)" >&2
    exit 2
fi

find_tool() {
    local name=$1
    if command -v "$name" >/dev/null 2>&1; then command -v "$name"; return; fi
    if [ -n "$SDK" ]; then
        find "$SDK" -maxdepth 4 -name "$name" -type f 2>/dev/null | sort -V | tail -1
    fi
}

JAVAC=$(find_tool javac)
D8=$(find_tool d8)
JAVAP=$(find_tool javap)
for t in JAVAC D8 JAVAP; do
    if [ -z "${!t}" ]; then
        echo "missing tool: ${t,,}" >&2
        exit 1
    fi
done

if [ -z "$ANDROID_JAR" ]; then
    ANDROID_JAR=$(find "$SDK/platforms" -maxdepth 2 -name android.jar 2>/dev/null | sort -V | tail -1)
fi
if [ -z "$ANDROID_JAR" ] || [ ! -f "$ANDROID_JAR" ]; then
    echo "error: android.jar not found. Pass --android-jar." >&2
    exit 1
fi

VIVO_JAR=$(find "$TREE/system/framework" -maxdepth 1 \
    -name 'vendor.vivo.hardware.biometrics.fingerprint-*-java.jar' | head -1)
if [ -z "$VIVO_JAR" ]; then
    echo "error: vivo HAL jar not found in $TREE/system/framework" >&2
    exit 1
fi

HAL_JAR=$(find "$TREE/system/framework" -maxdepth 1 \
    -name 'android.hardware.biometrics.fingerprint@2.3-java.jar' | head -1)
if [ -z "$HAL_JAR" ]; then
    HAL_JAR=$(find "$TREE/system/framework" -maxdepth 1 \
        -name 'android.hardware.biometrics.fingerprint@2.1-java.jar' | head -1)
fi

mkdir -p "$OUT/classes" "$OUT/dex"

echo "== vivo jar : $VIVO_JAR"
echo "== hal jar  : ${HAL_JAR:-<not found, compile will fail>}"
echo

echo "== callback signatures (check these before the compile)"
if [ -n "$HAL_JAR" ]; then
    "$JAVAP" -classpath "$HAL_JAR" \
        android.hardware.biometrics.fingerprint.V2_1.IBiometricsFingerprintClientCallback \
        2>/dev/null | sed -n '/onEnrollResult/,/}/p' || true
    echo
    echo "   If a parameter is 'int' and SamsungHal.java uses FingerprintError,"
    echo "   change the two overrides in SamsungHal.java to int. One line each."
    echo
fi

echo "== compile"
CP="$ANDROID_JAR:$VIVO_JAR${HAL_JAR:+:$HAL_JAR}"
"$JAVAC" -source 17 -target 17 -nowarn -classpath "$CP" \
    -d "$OUT/classes" \
    $(find "$HERE/java" -name '*.java') \
    $(find "$HERE/out/vivo" -name '*.java' 2>/dev/null)

echo "== dex"
"$D8" --min-api 34 --output "$OUT/dex" \
    --lib "$ANDROID_JAR" \
    $(find "$OUT/classes" -name '*.class')

echo "== merge"
cp -f "$VIVO_JAR" "$OUT/merged.jar"
# Drop the classes we replace, then add ours. The vivo data classes stay.
python3 - "$OUT/merged.jar" "$OUT/classes" <<'PY'
import sys, zipfile, os
jar, classes = sys.argv[1], sys.argv[2]
ours = set()
for root, _, files in os.walk(classes):
    for f in files:
        if f.endswith(".class"):
            rel = os.path.relpath(os.path.join(root, f), classes)
            ours.add(rel.replace(os.sep, "/"))
with zipfile.ZipFile(jar) as z:
    names = z.namelist()
    keep = [(n, z.read(n)) for n in names if n not in ours]
with zipfile.ZipFile(jar, "w", zipfile.ZIP_DEFLATED) as z:
    for n, data in keep:
        z.writestr(n, data)
    print("kept %d entries, replaced %d" % (len(keep), len(ours)))
PY

echo
echo "== result"
ls -l "$OUT/merged.jar"
echo
echo "Next:"
echo "  ../inject/inject.sh --tree $TREE --bridge $OUT/merged.jar"
