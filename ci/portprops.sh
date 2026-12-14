#!/usr/bin/env bash
# Stage 13c: the properties and the VINTF matrix the port needs, into the tree.
#
# Runs after brand.sh and before the last system image (ci/build9.sh), so every
# line lands in the packed image. Two things are written:
#
#   1. the active lines of hw/core/props/*.prop into system/build.prop. That
#      folder was written for the port and nothing read it: the properties were
#      never in an image.
#   2. hw/vintf/compatibility_matrix.4.xml into system/etc/vintf/. The Samsung
#      vendor declares target-level="4" and the vivo system has no matrix for
#      that level.
#
# A required key that is still missing after the write stops the build: a first
# boot with short timeouts is exactly what these lines prevent.
set -uo pipefail
CHECK_ONLY=0
[ "${1:-}" = "--check-only" ] && CHECK_ONLY=1
W="${WORK:-$PWD/work}"; R="$PWD/reports/last-run.md"
S="$W/vivo/root/system"; [ -d "$S/system/priv-app" ] && S="$S/system"
{ echo ""; echo "## 19b. Port properties and the level-4 matrix"; echo ""; } >> "$R"

[ -d "$S" ] || { echo "ECHEC: no system tree at $S" >> "$R"; echo "ERROR: no system tree at $S"; exit 1; }
echo "- tree: ${S#$W/}" >> "$R"

# What a first boot needs. Start of the line only: ro.product.first_api_level
# must never match ro.product.first_api_level_shipped_by_hand.
REQUIRED="ro.hw_timeout_multiplier ro.sf.lcd_density ro.product.first_api_level"

patch_prop() { # file key value
  local file=$1 key=$2 value=$3
  if [ ! -f "$file" ]; then
    echo "ECHEC: $file is missing, cannot write $key" >> "$R"
    echo "ERROR: $file is missing"; return 1
  fi
  sudo awk -v k="$key" -v v="$value" '
    BEGIN { done = 0 }
    {
      if (index($0, k "=") == 1) { print k "=" v; done = 1; next }
      print
    }
    END { if (!done) print k "=" v }
  ' "$file" > /tmp/portprop.tmp && sudo cp /tmp/portprop.tmp "$file"
  rm -f /tmp/portprop.tmp
}

BP="$S/build.prop"
[ -f "$BP" ] || BP="$S/system/build.prop"
[ -f "$BP" ] || { echo "ECHEC: no build.prop under $S" >> "$R"; echo "ERROR: no build.prop under $S"; exit 1; }

# 1. hw/core/props/*.prop, active lines only. Nothing is written in
# --check-only mode: a guard that can be run again without touching the tree is
# a guard that can be tested (ci/rehearse/negative.sh).
for f in hw/core/props/*.prop; do
  [ -f "$f" ] || continue
  [ "$CHECK_ONLY" = 1 ] && continue
  n=0
  while IFS= read -r line; do
    case "$line" in ''|'#'*) continue ;; esac
    case "$line" in *=*) ;; *) continue ;; esac
    k=${line%%=*}; v=${line#*=}
    patch_prop "$BP" "$k" "$v" || exit 1
    n=$((n+1))
  done < "$f"
  echo "- $f: $n properties written" >> "$R"
done

# 2. Values this port must carry. Written only when the key is absent for
# first_api_level: the OTA already answers it, and a wrong value changes how
# the framework treats the device. The other two are the port's own values.
write_if_absent() { # key value
  if sudo grep -qE "^$1=" "$BP"; then
    echo "- $1 present: $(sudo grep -m1 -E "^$1=" "$BP" | cut -d= -f2-)" >> "$R"
  else
    patch_prop "$BP" "$1" "$2" || exit 1
    echo "- $1 absent, written $2" >> "$R"
  fi
}
write_set() { # key value
  patch_prop "$BP" "$1" "$2" || exit 1
  echo "- $1 set to $2" >> "$R"
}
write_set ro.sf.lcd_density 600
write_if_absent ro.product.first_api_level 29
[ "$CHECK_ONLY" = 1 ] && echo "- --check-only: nothing written, the gate below decides" >> "$R"

# 3. The gate.
MISS=0
for k in $REQUIRED; do
  if sudo grep -qE "^$k=" "$BP"; then
    echo "- check $k: $(sudo grep -m1 -E "^$k=" "$BP" | cut -d= -f2-)" >> "$R"
  else
    echo "- ECHEC: $k is not in ${BP#$W/}" >> "$R"
    MISSING_KEY="$k"
    MISS=1
  fi
done
[ "$MISS" = 0 ] || { echo "ERROR: $MISSING_KEY is missing from ${BP#$W/} (required for the first boot)"; exit 1; }

[ "$CHECK_ONLY" = 1 ] && { echo "PORTPROPS check-only ok"; exit 0; }

# 4. The level-4 matrix.
VD="$S/etc/vintf"
sudo mkdir -p "$VD"
sudo cp hw/vintf/compatibility_matrix.4.xml "$VD/compatibility_matrix.4.xml" \
  || { echo "ECHEC: cannot copy compatibility_matrix.4.xml" >> "$R"; echo "ERROR: cannot copy the matrix"; exit 1; }
sudo chmod 0644 "$VD/compatibility_matrix.4.xml"
# A matrix that does not parse is worse than none: it is refused here. So is a
# matrix without level="4": checkDeprecation() only keeps the matrices whose
# level is equal to the vendor level, and the auto-fill of an empty level
# happens later, in CompatibilityMatrix::combine().
python3 - "$VD/compatibility_matrix.4.xml" <<'PY' || { echo "ERROR: compatibility_matrix.4.xml is not a level-4 framework matrix"; exit 1; }
import sys, xml.etree.ElementTree as ET
root = ET.parse(sys.argv[1]).getroot()
if root.tag != "compatibility-matrix":
    sys.exit("root is %s" % root.tag)
if root.get("type") != "framework":
    sys.exit("type is %s" % root.get("type"))
if root.get("level") != "4":
    sys.exit('level is %r, expected "4": checkvintf would find no matrix for the vendor level'
             % root.get("level"))
PY
echo "- matrix: ${VD#$W/}/compatibility_matrix.4.xml ($(stat -c%s "$VD/compatibility_matrix.4.xml") bytes, type=framework, level=4)" >> "$R"
echo "- date: $(date -Iseconds)" >> "$R"
echo "PORTPROPS ok"
