#!/bin/sh
# Case for hw/look/fetch-sources.sh --check.
#
# The cache holds a 17 MiB APK and a font that only a download can produce.
# The case proves two things that need no network: --list reads the pinned
# list, and --check refuses a cache whose files are absent, with the size and
# hash rules intact.
set -eu
ROOT=${VERIFY_ROOT:?}
T=${VERIFY_TMP:?}
. "$ROOT/tools/verify/fixtures/lib.sh"
mkdir -p "$T/cache"

fx_run "$T/list.log" bash "$ROOT/hw/look/fetch-sources.sh" --list
fx_rc "fetch-sources.sh --list" 0 "$FX_RC"
fx_has "the launcher row is printed" "$T/list.log" "lawnchair"
fx_has "the font row is printed" "$T/list.log" "inter"

fx_run "$T/check.log" bash "$ROOT/hw/look/fetch-sources.sh" --check --dest "$T/cache"
fx_rc "fetch-sources.sh --check refuses an empty cache" 1 "$FX_RC"
fx_has "the launcher is reported missing" "$T/check.log" "MISSING lawnchair"
fx_has "the font is reported missing" "$T/check.log" "MISSING inter"
fx_has "the result is a refusal" "$T/check.log" "RESULT: REFUS"

# A file of the right name but the wrong size is refused, not accepted.
mkdir -p "$T/cache2/apk" "$T/cache2/fonts"
printf 'not the launcher\n' > "$T/cache2/apk/Lawnchair.apk"
printf 'not Inter\n' > "$T/cache2/fonts/Inter-var.ttf"
fx_run "$T/size.log" bash "$ROOT/hw/look/fetch-sources.sh" --check --dest "$T/cache2"
fx_rc "a file of the wrong size is refused" 1 "$FX_RC"
fx_has "the size rule names the file" "$T/size.log" "SIZE    lawnchair"

fx_end
