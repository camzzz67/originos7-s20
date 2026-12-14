#!/usr/bin/env bash
# Defect 4: the automatic brightness curve does not fit this panel.
#
# Answer to "a file the system can read, or not possible without the Samsung
# framework": YES, there is such a file, and it is not a Samsung file.
# The AOSP display service reads a per-display XML at
#   /vendor/etc/displays/display_id_<physical id>.xml
# (DisplayDeviceConfig, tags verified against the AOSP schema
#  services/core/xsd/display-device-config/display-device-config.xsd).
# The auto-brightness curve lives in it:
#   <autoBrightness enable="true">
#     <brighteningLightDebounceMillis>...</brighteningLightDebounceMillis>
#     <darkeningLightDebounceMillis>...</darkeningLightDebounceMillis>
#     <displayBrightnessMapping>
#       <displayBrightnessPoint><lux>50</lux><nits>45.32</nits></displayBrightnessPoint>
#     </displayBrightnessMapping>
#   </autoBrightness>
# This folder ships that file. What it cannot do is measure the panel: the nits
# column is a starting point from the S20 panel figures, not a measurement.
# Read docs/POLISH.md section 4 before trusting it.
#
# Usage:
#   bash 04-brightness.sh [--tree <extracted ROM>] [--apply | --revert]
#                         [--id <display id>] [--show]
#
# Default is a dry run. --apply writes the file in the tree and keeps a backup
# of the previous one. --revert puts the previous file back, or deletes the one
# this script created.
#
# Failure mode is benign: if the framework rejects the file, it logs an error
# and falls back to config.xml. No boot loss.

set -euo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=lib/polish-kit.sh
. "$HERE/lib/polish-kit.sh"

SCRIPT=04-brightness
TPL="$HERE/brightness/display_id_4633128672291735937.xml"
CURVE="$HERE/brightness/curve.tsv"
DEFAULT_ID=4633128672291735937

TREE=""
APPLY=0
REVERT=0
ID=$DEFAULT_ID
SHOW=0

usage() { sed -n '2,35p' "$0"; }

while [ $# -gt 0 ]; do
    case "$1" in
        --tree) TREE=${2:-}; shift 2 ;;
        --apply) APPLY=1; shift ;;
        --revert) REVERT=1; shift ;;
        --id) ID=${2:-}; shift 2 ;;
        --show) SHOW=1; shift ;;
        -h|--help) usage; exit 0 ;;
        *) pdie "unknown option: $1 (try --help)" ;;
    esac
done

[ -f "$TPL" ] || pdie "missing template: $TPL"
REL="vendor/etc/displays/display_id_$ID.xml"

if [ "$SHOW" = "1" ]; then
    say "file:   /$REL"
    say "reader: com.android.server.display.DisplayDeviceConfig (AOSP)"
    say "tags:   autoBrightness/displayBrightnessMapping/displayBrightnessPoint(lux,nits)"
    say
    say "curve, lux -> nits:"
    [ -f "$CURVE" ] && awk -F'\t' '!/^#/ && NF >= 2 { printf "  %8s lux -> %6s nits\n", $1, $2 }' "$CURVE"
    say
    say "These nits are a starting point, not a measurement. Calibrate on the phone:"
    say "  bash hw/polish/check/check-device.sh brightness"
    exit 0
fi

# ---------------------------------------------------------------- revert
if [ "$REVERT" = "1" ]; then
    [ -n "$TREE" ] || pdie "--tree is required"
    p_init "$TREE"
    say "revert $SCRIPT in $TREE"
    row=$(p_last "$TREE" "$SCRIPT" "$REL")
    if [ -z "$row" ]; then
        say "  no record for $REL: nothing to revert."
        exit 0
    fi
    action=$(printf '%s' "$row" | cut -f2)
    backup=$(printf '%s' "$row" | cut -f6)
    after=$(printf '%s' "$row" | cut -f5)

    if [ -e "$TREE/$REL" ] && [ "$(p_sha "$TREE/$REL")" != "$after" ]; then
        warn "$REL changed since this kit wrote it; not touching it."
        exit 1
    fi

    case "$action" in
        replace)
            [ "$backup" != "-" ] && [ -e "$TREE/$backup" ] \
                || pdie "backup missing: ${backup}"
            mv "$TREE/$backup" "$TREE/$REL" || pdie "cannot restore $REL"
            say "  restored $REL from the backup"
            ;;
        add)
            rm -f "$TREE/$REL"
            rmdir "$(dirname "$TREE/$REL")" 2>/dev/null || true
            say "  deleted $REL (this kit created it)"
            ;;
        *)
            pdie "unknown action in the record: $action"
            ;;
    esac
    p_drop_rows "$TREE" "$SCRIPT"
    say "  record removed."
    exit 0
fi

# ----------------------------------------------------------------- apply
say "tree:   ${TREE:-(none)}"
say "file:   $REL"
say "mode:   $([ "$APPLY" = "1" ] && echo apply || echo dry-run)"
say

if [ ! -f "$CURVE" ]; then
    warn "curve.tsv missing; the template file is used as is"
fi

python3 - "$TPL" <<'PY' || pdie "the template is not valid XML"
import sys, xml.etree.ElementTree as ET
ET.parse(sys.argv[1])
PY
say "template: valid XML"

if [ "$APPLY" = "0" ]; then
    say
    say "[1] keep the existing file (densityMapping and anything else) as is"
    say "[2] remove any previous <autoBrightness> block, append this one:"
    sed -n '/<autoBrightness/,/<\/autoBrightness>/p' "$TPL" | sed 's/^/    /'
    say
    say "Nothing was written. Add --apply to write."
    exit 0
fi

[ -n "$TREE" ] || pdie "--tree is required with --apply"
[ -d "$TREE" ] || pdie "$TREE is not a directory"
p_init "$TREE"

target="$TREE/$REL"
mkdir -p "$(dirname "$target")" || pdie "cannot create $(dirname "$REL")"

if [ -f "$target" ]; then
    action=replace
    before=$(p_sha "$target")
    backup="$POLISH_DIR/backup/$REL"
    mkdir -p "$(dirname "$TREE/$backup")"
    cp -a "$target" "$TREE/$backup" || pdie "cannot back up $REL"
    say "existing file kept as a backup: $backup"
    mode_bits=$(p_mode "$target")
    say "merge: keep every element, replace the autoBrightness block"
    python3 - "$TPL" "$target" <<'PY' || pdie "cannot merge the curve into the existing file"
import re, sys
tpl, tgt = sys.argv[1], sys.argv[2]
block = re.search(r'[ \t]*<autoBrightness\b.*?</autoBrightness>\s*', open(tpl).read(), re.S)
if not block:
    sys.exit("the template has no autoBrightness block")
text = open(tgt).read()
text = re.sub(r'[ \t]*<autoBrightness\b.*?</autoBrightness>\s*', '', text, flags=re.S)
if '</displayConfiguration>' not in text:
    sys.exit("the existing file has no displayConfiguration end tag")
text = text.replace('</displayConfiguration>', block.group(0) + '</displayConfiguration>', 1)
open(tgt, 'w').write(text)
PY
else
    action=add
    before=""
    backup=""
    mode_bits=644
    say "no display config for this id: creating $REL"
    cp -f "$TPL" "$target" || pdie "cannot write $REL"
fi

python3 - "$target" <<'PY' || pdie "the result is not valid XML; the backup is untouched"
import sys, xml.etree.ElementTree as ET
root = ET.parse(sys.argv[1]).getroot()
auto = root.find('autoBrightness')
if auto is None:
    sys.exit("no autoBrightness element after the merge")
pts = auto.findall('displayBrightnessMapping/displayBrightnessPoint')
if len(pts) < 8:
    sys.exit("only %d curve points" % len(pts))
luv = [float(p.find('lux').text) for p in pts]
if any(b <= a for a, b in zip(luv, luv[1:])):
    sys.exit("lux values are not increasing")
print("checked: %d points, lux increasing" % len(pts))
PY

chmod "$mode_bits" "$target" 2>/dev/null || true
after=$(p_sha "$target")
p_record "$TREE" "$SCRIPT" "$action" "$REL" "$before" "$after" "${backup:--}" "$mode_bits" "autoBrightness"

say "installed $REL"
say "  action: $action"
say "  sha256: $after"
say
say "Next: rebuild the image in ci/ (this folder does not build), then flash."
say "Check on the phone (no write):"
say "  bash hw/polish/check/check-device.sh brightness"
say "Revert:"
say "  bash hw/polish/04-brightness.sh --tree $TREE --revert"
