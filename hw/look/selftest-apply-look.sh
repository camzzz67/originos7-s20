#!/usr/bin/env bash
# selftest-apply-look.sh - prove apply-look.sh on a trial tree, offline.
#
# It builds a small tree that looks like an extracted vivo OriginOS 7 system
# for this phone (system/build.prop plus the two settings-provider XML files),
# keeps a pristine copy, then runs the three steps the owner will use:
#
#   --check   reports the drift and writes nothing
#   --apply   writes the proved keys
#   --revert  puts every file back, compared with cmp, byte for byte
#
# It also checks the refusals: a tree with no vivo marker, the wrong device, an
# Android version out of range, a tree with no writable file, and a revert with
# no backup. None of them may write.
#
# Usage: bash hw/look/selftest-apply-look.sh
# Exit: 0 all checks passed, 1 one or more failed.

set -u

HERE=$(cd "$(dirname "$0")" && pwd)
TOOL=$HERE/apply-look.sh
TMP=$(mktemp -d) || exit 2
trap 'rm -rf "$TMP"' EXIT

PASS=0
FAIL=0
ok() { PASS=$((PASS + 1)); printf '  PASS  %s\n' "$*"; }
no() { FAIL=$((FAIL + 1)); printf '  FAIL  %s\n' "$*"; }
eq() { if [ "$2" = "$3" ]; then ok "$1 ($3)"; else no "$1: expected '$2', got '$3'"; fi; }
head_() { printf '\n%s\n' "$*"; }

[ -f "$TOOL" ] || { printf 'error: no %s\n' "$TOOL" >&2; exit 2; }

# ------------------------------------------------------------- the trial tree
make_tree() { # dir
    _t=$1
    mkdir -p "$_t/system" "$_t/data/system/users/0"
    cat > "$_t/system/build.prop" <<'EOF'
# begin build properties
ro.build.id=UP1A.231005.007
ro.build.version.sdk=37
ro.build.version.release=17
ro.product.device=x1s
ro.boot.em.model=SM-G980F
ro.product.model=S20
ro.vivo.os.version=7
ro.vivo.os.build.display.id=OriginOS 7
ro.vivo.product.release.name=SM-G980F
ro.launcher.blur.appLaunch=0
persist.vivo.phone.fps_max=120
persist.vivo.phone.fps_default=1
# end build properties
EOF
    cat > "$_t/data/system/users/0/settings_global.xml" <<'EOF'
<?xml version='1.0' encoding='utf-8' standalone='yes' ?>
<settings version="-1">
    <setting id="1" name="window_animation_scale" value="1.0" package="android" defaultValue="1.0" />
    <setting id="2" name="transition_animation_scale" value="1.0" package="android" defaultValue="1.0" />
    <setting id="3" name="animator_duration_scale" value="1.0" package="android" defaultValue="1.0" />
    <setting id="9" name="disable_window_blurs" value="1" package="android" />
</settings>
EOF
    cat > "$_t/data/system/users/0/settings_system.xml" <<'EOF'
<?xml version='1.0' encoding='utf-8' standalone='yes' ?>
<settings version="-1">
    <setting id="1" name="peak_refresh_rate" value="60.0" package="android" />
    <setting id="2" name="show_refresh_rate" value="0" package="android" />
</settings>
EOF
}

TREE=$TMP/tree
PRISTINE=$TMP/pristine
make_tree "$TREE"
mkdir -p "$PRISTINE"
cp -a "$TREE/system" "$PRISTINE/system"
cp -a "$TREE/data" "$PRISTINE/data"

PROP=$TREE/system/build.prop
GXML=$TREE/data/system/users/0/settings_global.xml
SXML=$TREE/data/system/users/0/settings_system.xml
PPROP=$PRISTINE/system/build.prop
PGXML=$PRISTINE/data/system/users/0/settings_global.xml
PSXML=$PRISTINE/data/system/users/0/settings_system.xml

sums() { sha256sum "$PROP" "$GXML" "$SXML" | cut -d' ' -f1 | tr '\n' ' '; }
psums() { sha256sum "$PPROP" "$PGXML" "$PSXML" | cut -d' ' -f1 | tr '\n' ' '; }

printf 'apply-look selftest\n'
printf 'tree: %s\ntool: %s\n' "$TREE" "$TOOL"

# ------------------------------------------------------------------- 1. check
head_ "1. --check reports the drift and writes nothing"
before=$(sums)
out=$(bash "$TOOL" --check --tree "$TREE" 2>&1); rc=$?
eq "check exit code on a drifting tree" 1 "$rc"
echo "$out" | grep -q "window_animation_scale" && ok "the report names window_animation_scale" || no "report omits window_animation_scale"
echo "$out" | grep -q "disable_window_blurs" && ok "the report names disable_window_blurs" || no "report omits disable_window_blurs"
echo "$out" | grep -q "min_refresh_rate" && ok "the report names min_refresh_rate" || no "report omits min_refresh_rate"
echo "$out" | grep -q "assumed" && ok "the report separates the assumed keys" || no "no 'assumed' line"
echo "$out" | grep -q "persist.vivo.phone.fps_max" && ok "the report lists the known-but-unproved vivo properties" || no "fps_max is not listed"
eq "check changed no byte" "$before" "$(sums)"
[ -e "$TREE/.originos7-look-state" ] && no "check created a state folder" || ok "check created no state folder"

# ------------------------------------------------------------------- 2. apply
head_ "2. --apply writes the proved keys"
out=$(bash "$TOOL" --apply --tree "$TREE" 2>&1); rc=$?
eq "apply exit code" 0 "$rc"
echo "$out" | grep -q "wrote" && ok "the report says it wrote" || no "the report does not say it wrote"

eq "blur property in build.prop" 1 "$(grep -c '^ro.surface_flinger.supports_background_blur=1$' "$PROP")"
eq "blur algorithm in build.prop" 1 "$(grep -c '^debug.renderengine.blur_algorithm=kawase2$' "$PROP")"
eq "window scale" 0.85 "$(awk -F'"' '/name="window_animation_scale"/ { print $6 }' "$GXML")"
eq "transition scale" 0.85 "$(awk -F'"' '/name="transition_animation_scale"/ { print $6 }' "$GXML")"
eq "animator scale" 0.85 "$(awk -F'"' '/name="animator_duration_scale"/ { print $6 }' "$GXML")"
eq "blur enabled (disable_window_blurs=0)" 0 "$(awk -F'"' '/name="disable_window_blurs"/ { print $6 }' "$GXML")"
eq "peak refresh" 120.0 "$(awk -F'"' '/name="peak_refresh_rate"/ { print $6 }' "$SXML")"
eq "min refresh added" 120.0 "$(awk -F'"' '/name="min_refresh_rate"/ { print $6 }' "$SXML")"
eq "one min_refresh_rate only" 1 "$(grep -c 'name="min_refresh_rate"' "$SXML")"
eq "the vivo properties are untouched" 120 "$(sed -n 's/^persist\.vivo\.phone\.fps_max=//p' "$PROP")"
eq "the XML stays well formed" 1 "$(grep -c '^</settings>$' "$GXML")"
if command -v python3 >/dev/null 2>&1; then
    python3 - "$GXML" "$SXML" <<'EOF' && ok "python3 parses both XML files" || no "python3 cannot parse the XML"
import sys, xml.etree.ElementTree as ET
for p in sys.argv[1:]:
    ET.parse(p)
EOF
fi
after_first=$(sums)

# ---------------------------------------------------------- 3. check again
head_ "3. --check on the applied tree is green"
out=$(bash "$TOOL" --check --tree "$TREE" 2>&1); rc=$?
eq "check exit code after apply" 0 "$rc"
echo "$out" | grep -q "every proved key is at its wanted value" && ok "the report says the tree is at the wanted values" || no "green report missing"

# --------------------------------------------------------- 4. apply twice
head_ "4. a second --apply changes no byte"
out=$(bash "$TOOL" --apply --tree "$TREE" 2>&1); rc=$?
eq "second apply exit code" 0 "$rc"
echo "$out" | grep -q "kept" && ok "the second run says the keys are kept" || no "the second run does not say kept"
eq "second apply wrote nothing" "$after_first" "$(sums)"
eq "the property marker appears once" 1 "$(grep -c '^# --- originos7-look' "$PROP")"
eq "no duplicate blur key" 1 "$(grep -c '^ro.surface_flinger.supports_background_blur=' "$PROP")"

# ------------------------------------------------------------------ 5. revert
head_ "5. --revert restores the exact original bytes"
out=$(bash "$TOOL" --revert --tree "$TREE" 2>&1); rc=$?
eq "revert exit code" 0 "$rc"
echo "$out" | grep -q "restored" && ok "the report names the restored files" || no "the report does not name a restore"
cmp -s "$PROP" "$PPROP" && ok "system/build.prop is byte for byte the original" || no "system/build.prop differs from the original"
cmp -s "$GXML" "$PGXML" && ok "settings_global.xml is byte for byte the original" || no "settings_global.xml differs from the original"
cmp -s "$SXML" "$PSXML" && ok "settings_system.xml is byte for byte the original" || no "settings_system.xml differs from the original"
eq "the three files hash to the pristine set" "$(psums)" "$(sums)"
[ -e "$TREE/.originos7-look-state" ] && no "the state folder is still there" || ok "the state folder was removed"

# --------------------------------------------------------- 6. revert twice
head_ "6. a second --revert says there is nothing to undo"
out=$(bash "$TOOL" --revert --tree "$TREE" 2>&1); rc=$?
eq "revert with no backup" 5 "$rc"
echo "$out" | grep -q "nothing to undo" && ok "the refusal says nothing to undo" || no "the refusal message is unclear"

# ----------------------------------------------------------- 7. other values
head_ "7. --scale 1.0 and --refresh 60 write those values, not a fixed pair"
out=$(bash "$TOOL" --apply --tree "$TREE" --scale 1.0 --refresh 60 2>&1); rc=$?
eq "apply with other values" 0 "$rc"
eq "window scale at 1.0" 1.0 "$(awk -F'"' '/name="window_animation_scale"/ { print $6 }' "$GXML")"
eq "peak refresh at 60" 60.0 "$(awk -F'"' '/name="peak_refresh_rate"/ { print $6 }' "$SXML")"
bash "$TOOL" --revert --tree "$TREE" >/dev/null 2>&1
cmp -s "$PROP" "$PPROP" && ok "revert after custom values is byte exact" || no "revert after custom values differs"
eq "custom run left no trace" "$(psums)" "$(sums)"

# -------------------------------------------------------------- 8. refusals
head_ "8. the tool refuses a tree it does not know, and writes nothing"
refuse() { # label expected-exit dir
    _out=$(bash "$TOOL" --check --tree "$3" 2>&1); _rc=$?
    eq "$1" "$2" "$_rc"
    printf '%s\n' "$_out" | sed -n '1p' | sed 's/^/        /'
}

BAD=$TMP/not-vivo
make_tree "$BAD"
sed -i '/^ro\.vivo\./d' "$BAD/system/build.prop"
refuse "no vivo marker is refused" 3 "$BAD"

BAD=$TMP/other-device
make_tree "$BAD"
sed -i 's/^ro\.product\.device=.*/ro.product.device=y2s/; s/^ro\.boot\.em\.model=.*/ro.boot.em.model=SM-A515F/' "$BAD/system/build.prop"
refuse "another device is refused" 3 "$BAD"

BAD=$TMP/old-api
make_tree "$BAD"
sed -i 's/^ro\.build\.version\.sdk=.*/ro.build.version.sdk=30/' "$BAD/system/build.prop"
refuse "Android API 30 is refused" 3 "$BAD"

BAD=$TMP/empty
mkdir -p "$BAD"
refuse "an empty tree is refused" 3 "$BAD"

out=$(bash "$TOOL" --apply --tree "$BAD" 2>&1); rc=$?
eq "apply on an empty tree is refused too" 3 "$rc"
[ -e "$BAD/.originos7-look-state" ] && no "the refused tree got a state folder" || ok "the refused tree got no state folder"
refuse "a tree with no build.prop at all is refused" 3 "$TMP/empty"

# A vivo tree with a flat build.prop and no settings XML: a system-only
# extraction. The property keys apply; the settings keys are reported absent,
# with the on-device commands printed.
EMPTYISH=$TMP/emptyish
mkdir -p "$EMPTYISH"
printf 'ro.product.device=x1s\nro.vivo.os.version=7\nro.build.version.sdk=37\n' > "$EMPTYISH/build.prop"
out=$(bash "$TOOL" --check --tree "$EMPTYISH" 2>&1); rc=$?
eq "a system-only tree is recognised and shows drift" 1 "$rc"
echo "$out" | grep -q "adb shell settings put global disable_window_blurs 0" \
    && ok "it prints the on-device command for the settings keys" || no "no on-device fallback printed"
out=$(bash "$TOOL" --apply --tree "$EMPTYISH" 2>&1); rc=$?
eq "apply on a system-only tree" 0 "$rc"
echo "$out" | grep -q "no data/system/users/0/settings_global.xml" \
    && ok "apply warns that the global keys were not applied" || no "apply does not say the global keys were skipped"
eq "the flat build.prop got the blur key" 1 "$(grep -c '^ro.surface_flinger.supports_background_blur=1$' "$EMPTYISH/build.prop")"
bash "$TOOL" --revert --tree "$EMPTYISH" >/dev/null 2>&1
eqq=$(cat "$EMPTYISH/build.prop")
eq "the flat build.prop is back to three lines" "ro.product.device=x1s ro.vivo.os.version=7 ro.build.version.sdk=37" "$(echo "$eqq" | tr '\n' ' ' | sed 's/ *$//')"

out=$(bash "$TOOL" --tree "$TREE" 2>&1); rc=$?
eq "no mode is a usage error" 2 "$rc"
out=$(bash "$TOOL" --check 2>&1); rc=$?
eq "no tree is a usage error" 2 "$rc"
out=$(bash "$TOOL" --check --tree "$TREE" --refresh 90 2>&1); rc=$?
eq "refresh 90 is refused" 2 "$rc"

# ------------------------------------------------------------------ verdict
printf '\n'
if [ "$FAIL" -gt 0 ]; then
    printf 'RESULT: FAIL - %d check(s) failed, %d passed.\n' "$FAIL" "$PASS"
    exit 1
fi
printf 'RESULT: PASS - %d checks passed.\n' "$PASS"
printf 'Not proved here: that the live system reads the keys back, that the blur appears on\n'
printf 'the panel, and that the panel takes 120 Hz in FHD. Those need the S20.\n'
