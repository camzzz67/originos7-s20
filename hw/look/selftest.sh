#!/usr/bin/env bash
# selftest.sh - prove what can be proved without a phone.
#
# It runs on the build host, with dash, python3 and zip. It checks:
#   1. every shell file parses under bash and under dash (the phone side runs
#      busybox ash, dash is the stricter reference);
#   2. the sound generator writes four valid WAV files;
#   3. the zip builds twice with the same SHA-256 and carries no system tree;
#   4. the device scripts apply and revert on a fake device, with fake
#      getprop / settings / pm / cmd: the settings come back, the launcher is
#      removed, the Home activity is restored, the files are deleted;
#   5. a second apply does not overwrite the saved values;
#   6. the checks refuse an older Android, a wrong model, and the vivo system.
#
# What it does NOT prove: that a real phone boots, that the launcher looks like
# OriginOS, that `pm install` succeeds on the real base, or that the saved
# Home activity is accepted. Those need the phone.
#
# Usage: bash hw/look/selftest.sh

set -u
# No pipefail here on purpose: a test line like `echo x | grep -q x` closes the
# pipe early, and pipefail would report that as a failure.

HERE=$(cd "$(dirname "$0")" && pwd)
ROOT=$(cd "$HERE/../.." && pwd)
TMP=$(mktemp -d) || exit 2
trap 'rm -rf "$TMP"' EXIT

PASS=0
FAIL=0
ok() { PASS=$((PASS + 1)); printf '  PASS  %s\n' "$*"; }
no() { FAIL=$((FAIL + 1)); printf '  FAIL  %s\n' "$*"; }
head_() { printf '\n%s\n' "$*"; }

eq() { # label expected actual
    if [ "$2" = "$3" ]; then ok "$1 ($3)"; else no "$1: expected '$2', got '$3'"; fi
}

echo "look pack selftest"
echo "tree: $HERE"

# ------------------------------------------------------------------ 1. syntax
head_ "1. syntax"
syntax=0
for f in "$HERE"/*.sh; do
    case "$f" in */selftest.sh) continue ;; esac
    bash -n "$f" || { no "bash -n ${f#$HERE/}"; syntax=1; }
done
bash -n "$HERE/selftest.sh" || { no "bash -n selftest.sh"; syntax=1; }
dev="$HERE/module/service.sh $HERE/module/uninstall.sh $HERE/module/customize.sh"
dev="$dev $HERE/module/lib/look-lib.sh $HERE/module/lib/device-apply.sh $HERE/module/lib/device-revert.sh"
dev="$dev $HERE/selftest/stubs/getprop $HERE/selftest/stubs/settings $HERE/selftest/stubs/pm $HERE/selftest/stubs/cmd"
for f in $dev; do
    sh -n "$f" || { no "dash -n ${f#$HERE/}"; syntax=1; }
done
[ "$syntax" = 0 ] && ok "every shell file parses under bash and dash"
python3 -m py_compile "$HERE/sounds/gen-tones.py" && ok "gen-tones.py compiles" || no "gen-tones.py does not compile"

# ------------------------------------------------------------------ 2. sounds
head_ "2. sounds"
WAV=$TMP/wav
mkdir -p "$WAV"
python3 "$HERE/sounds/gen-tones.py" --out "$WAV" >/dev/null 2>&1 || no "gen-tones.py run"
n=$(ls "$WAV"/*.wav 2>/dev/null | wc -l)
eq "four WAV files" 4 "$n"
bad=0
for f in "$WAV"/*.wav; do
    [ -f "$f" ] || continue
    sig=$(head -c 4 "$f" | od -An -c | tr -d ' ')
    echo "$sig" | grep -q RIFF || bad=1
    sz=$(stat -c%s "$f")
    [ "$sz" -gt 8000 ] || bad=1
done
[ "$bad" = 0 ] && ok "each WAV starts with RIFF and is not empty" || no "a WAV is not a valid RIFF file"

# --------------------------------------------------------------- 2b. images
head_ "2b. wallpapers"
WP=$TMP/wp
mkdir -p "$WP"
python3 "$HERE/wallpapers/gen-wallpapers.py" --out "$WP" --width 144 --height 320 >/dev/null 2>&1 \
    || no "gen-wallpapers.py run"
nw=$(ls "$WP"/*.png 2>/dev/null | wc -l)
eq "two wallpapers" 2 "$nw"
for f in "$WP"/*.png; do
    [ -f "$f" ] || continue
    sig=$(head -c 8 "$f" | od -An -tx1 | tr -d ' \n')
    eq "PNG signature of ${f##*/}" 89504e470d0a1a0a "$sig"
done

# ------------------------------------------------------------------- 3. build
head_ "3. build the zip (stub payload, no network)"
OUT=$TMP/out
bash "$HERE/build-look-zip.sh" --stub --out "$OUT" > "$TMP/build1.log" 2>&1 || {
    no "build 1 failed, see below"; sed 's/^/    /' "$TMP/build1.log"; }
Z1=$(ls "$OUT"/*.zip 2>/dev/null | head -1)
if [ -n "$Z1" ]; then
    ok "zip built: ${Z1##*/} ($(stat -c%s "$Z1") bytes)"
    A=$(sha256sum "$Z1" | cut -d' ' -f1)
    bash "$HERE/build-look-zip.sh" --stub --out "$OUT" > "$TMP/build2.log" 2>&1
    B=$(sha256sum "$Z1" | cut -d' ' -f1)
    eq "two builds give the same SHA-256" "$A" "$B"

    members=$(unzip -l "$Z1" | awk 'NF > 3 { print $NF }')
    for m in module.prop customize.sh service.sh uninstall.sh lib/look-lib.sh \
             lib/device-apply.sh lib/device-revert.sh lib/settings.tsv \
             apk/apks.tsv README-INSTALL.txt; do
        echo "$members" | grep -qx "$m" && ok "member $m" || no "missing member $m"
    done
    if echo "$members" | grep -qE '^(system|vendor|product|system_ext|odm)/'; then
        no "the zip carries a system tree"
    else
        ok "no system tree in the zip: the module mounts nothing"
    fi
    if unzip -l "$Z1" | grep -q "system.prop"; then
        no "the zip carries system.prop: it would change ro.* properties"
    else
        ok "no system.prop: no property of the base is changed"
    fi
    grep -q "^version=1\.0\.0$" <(unzip -p "$Z1" module.prop) \
        && ok "module.prop version comes from VERSION" || no "module.prop version"
else
    no "no zip was produced"
fi

# -------------------------------------------------------- 4. fake device run
head_ "4. apply and revert on a fake device"
STUBS=$HERE/selftest/stubs
MOD=$OUT/look-build/module
FAKE=$TMP/fake
STATE=$FAKE/state
SD=$FAKE/sdcard
mkdir -p "$FAKE" "$SD"
cp "$STUBS"/* "$FAKE/" 2>/dev/null
chmod +x "$FAKE/getprop" "$FAKE/settings" "$FAKE/pm" "$FAKE/cmd"

cat > "$FAKE/props" <<'EOF'
ro.boot.em.model=SM-G980F
ro.product.device=x1s
ro.product.model=S20
ro.build.version.sdk=37
ro.build.version.release=17
ro.build.display.id=lineage_x1s-user 17
ro.surface_flinger.supports_background_blur=1
EOF
cat > "$FAKE/settings.db" <<'EOF'
global	window_animation_scale	1.0
global	transition_animation_scale	1.0
global	animator_duration_scale	1.0
EOF
: > "$FAKE/packages"
echo "Lawnchair=app.lawnchair" > "$FAKE/apkmap"
echo "com.android.launcher3/.Launcher" > "$FAKE/home"
printf 'app.lawnchair/app.lawnchair.LawnchairLauncher\ncom.android.launcher3/.Launcher\n' > "$FAKE/queries"

run_device() { # script arguments...
    script=$1
    shift
    env -i PATH="$FAKE:/usr/bin:/bin" HOME=/tmp FAKE="$FAKE" \
        LOOK_MODDIR="$MOD" LOOK_STATE="$STATE" \
        LOOK_SDCARD="$SD/OriginOS7-look" LOOK_SDCARD_BASE="$SD" \
        sh "$MOD/lib/$script" "$@"
}
val() { awk -F'\t' -v s="$1" -v k="$2" '$1 == s && $2 == k { print $3 }' "$FAKE/settings.db"; }
count_old() { awk -F'\t' -v s="$1" -v k="$2" '$1 == s && $2 == k { c++ } END { print c + 0 }' "$STATE/settings.old" 2>/dev/null; }

run_device device-apply.sh > "$TMP/apply1.log" 2>&1
rc=$?
eq "apply exit code" 0 "$rc"
[ "$rc" = 0 ] || sed 's/^/    /' "$TMP/apply1.log"

eq "window_animation_scale" 0.85 "$(val global window_animation_scale)"
eq "animator_duration_scale" 0.85 "$(val global animator_duration_scale)"
eq "old value saved" 1.0 "$(awk -F'\t' '$2 == "window_animation_scale" { print $3 }' "$STATE/settings.old" 2>/dev/null)"
eq "launcher installed" 1 "$(grep -cx 'app.lawnchair' "$FAKE/packages")"
eq "Home set to Lawnchair" "app.lawnchair/app.lawnchair.LawnchairLauncher" "$(cat "$FAKE/home")"
eq "wallpapers placed" 2 "$(ls "$SD/OriginOS7-look/wallpapers" 2>/dev/null | wc -l)"
eq "font placed" 1 "$(ls "$SD/OriginOS7-look/fonts" 2>/dev/null | wc -l)"
eq "notification sounds in Notifications/" 2 "$(ls "$SD/Notifications" 2>/dev/null | wc -l)"
eq "ringtone in Ringtones/" 1 "$(ls "$SD/Ringtones" 2>/dev/null | wc -l)"
eq "alarm in Alarms/" 1 "$(ls "$SD/Alarms" 2>/dev/null | wc -l)"

run_device device-apply.sh > "$TMP/apply2.log" 2>&1
eq "second apply exit code" 0 "$?"
eq "second apply does not duplicate the saved value" 1 "$(count_old global window_animation_scale)"

run_device device-revert.sh > "$TMP/revert.log" 2>&1
eq "revert exit code" 0 "$?"
eq "window_animation_scale restored" 1.0 "$(val global window_animation_scale)"
eq "animator_duration_scale restored" 1.0 "$(val global animator_duration_scale)"
eq "launcher removed" 0 "$(grep -cx 'app.lawnchair' "$FAKE/packages")"
eq "Home restored" "com.android.launcher3/.Launcher" "$(cat "$FAKE/home")"
eq "placed files deleted" 0 "$(ls "$SD/OriginOS7-look/wallpapers" 2>/dev/null | wc -l)"
eq "notification sound deleted" 0 "$(ls "$SD/Notifications" 2>/dev/null | wc -l)"
if [ -f "$STATE/files.placed" ]; then no "the record of placed files is still there"; else ok "the record of placed files was removed"; fi
if [ -f "$STATE/settings.old" ]; then no "the saved settings are still there"; else ok "the saved settings were removed"; fi

# A file that was already on the phone must survive the revert.
echo keep > "$SD/Notifications/origin-notify.wav"
run_device device-apply.sh > "$TMP/apply3.log" 2>&1
run_device device-revert.sh > "$TMP/revert2.log" 2>&1
eq "a file that was already there is kept" keep "$(cat "$SD/Notifications/origin-notify.wav" 2>/dev/null)"

# ------------------------------------------------------------- 5. refusals
head_ "5. the checks refuse a base they must not touch"
check_base() {
    env -i PATH="$FAKE:/usr/bin:/bin" FAKE="$FAKE" LOOK_STATE="$STATE" \
        sh -c '. "$0/lib/look-lib.sh"; look_state_init; look_check_base' "$MOD" 2>&1
}

cp "$FAKE/props" "$TMP/props.good"
sed -i 's/^ro.build.version.sdk=.*/ro.build.version.sdk=30/' "$FAKE/props"
out=$(check_base); rc=$?
eq "older Android is refused" 1 "$rc"
echo "$out" | grep -q "outside" && ok "the refusal names the API range" || no "the refusal does not name the API range"
cp "$TMP/props.good" "$FAKE/props"

sed -i 's/^ro.product.device=.*/ro.product.device=y2s/' "$FAKE/props"
out=$(check_base); rc=$?
eq "another device is refused" 1 "$rc"
echo "$out" | grep -q "x1s" && ok "the refusal names x1s" || no "the refusal does not name x1s"
cp "$TMP/props.good" "$FAKE/props"

printf 'ro.vivo.os.version=7\n' >> "$FAKE/props"
out=$(check_base); rc=$?
eq "the vivo system is refused" 1 "$rc"
echo "$out" | grep -q "vivo" && ok "the refusal names the vivo system" || no "the refusal does not name vivo"
cp "$TMP/props.good" "$FAKE/props"

out=$(check_base); rc=$?
eq "the good base is accepted" 0 "$rc"

# --------------------------------------------------- 6. customize.sh refusals
head_ "6. the Magisk installer refuses before it enables the module"
run_customize() { # API extras...
    api=$1
    shift
    env -i PATH="$FAKE:/usr/bin:/bin" FAKE="$FAKE" \
        sh -c 'ui_print() { echo "ui $*"; }; abort() { echo "ABORT $*"; exit 9; }; API='"$api"'; ARCH=arm64; MODPATH=/nonexistent; . '"$MOD"'/customize.sh'
}
out=$(run_customize 30); rc=$?
eq "API 30 is refused at install" 9 "$rc"
echo "$out" | grep -q "outside" && ok "install refusal names the API range" || no "install refusal message"

out=$(run_customize 37); rc=$?
eq "API 37 passes the install check" 0 "$rc"

# ------------------------------------------------------------------ verdict
echo
if [ "$FAIL" -gt 0 ]; then
    echo "RESULT: FAIL - $FAIL check(s) failed, $PASS passed."
    exit 1
fi
echo "RESULT: PASS - $PASS checks passed."
echo "Not proved here: a boot on the phone, the launcher on screen, a real pm install,"
echo "and the Home activity accepted by the base. Those need the S20."
