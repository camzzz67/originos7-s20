#!/usr/bin/env bash
# Stage: the look of the owner, written into the tree before the last image.
#
# The profile is three files of this repository, not a memory of a chat:
#   hw/ui/props/10-anim.prop     blur allowed for SurfaceFlinger (active lines)
#   hw/look/module/lib/settings.tsv  the three animation scales at 0.85
#   hw/display/force/            120 Hz, applied by ci/build14.sh
#
# Two of them can be written at build time: a property in build.prop, and the
# settings keys the tree already carries (a tree taken from a running phone).
# A settings key that is not in the tree cannot be invented: the first boot
# creates /data. hw/look's Magisk module covers that case, and the release
# publishes it.
set -uo pipefail
W="${WORK:-$PWD/work}"; R="$PWD/reports/last-run.md"
S="$W/vivo/root/system"; [ -d "$S/system/priv-app" ] && S="$S/system"
STREE=$(dirname "$S")
PROPS="$PWD/hw/ui/props/10-anim.prop"
{ echo ""; echo "## 13a. Look profile"; echo ""; } >> "$R"

[ -d "$S" ] || { echo "- no system tree at $S" >> "$R"; echo "ECHEC: no system tree"; exit 1; }
[ -f "$PROPS" ] || { echo "- ECHEC: no $PROPS" >> "$R"; echo "ECHEC: no $PROPS"; exit 1; }

# A build.prop of the tree. The same three paths ci/brand.sh patches.
target_prop() {
  for f in "$S/build.prop" "$S/system/build.prop" "$S/etc/build.prop"; do
    [ -f "$f" ] && { echo "$f"; return 0; }
  done
  return 1
}
PROP=$(target_prop) || { echo "- ECHEC: no build.prop in $S" >> "$R"; echo "ECHEC: no build.prop"; exit 1; }

# Only the uncommented KEY=VALUE lines of the profile. A line that starts with #
# is a candidate the owner has not decided on (see the file).
n=0
while IFS= read -r line; do
  case "$line" in ''|'#'*) continue ;; esac
  case "$line" in *=*) ;; *) continue ;; esac
  key=${line%%=*}
  if sudo grep -q "^$key=" "$PROP"; then
    sudo sed -i "s|^$key=.*|$line|" "$PROP"
    echo "- replaced $key" >> "$R"
  else
    printf '%s\n' "$line" | sudo tee -a "$PROP" >/dev/null
    echo "- added $key" >> "$R"
  fi
  n=$((n + 1))
done < "$PROPS"
echo "- profile lines applied to ${PROP#$W/vivo/root/}: $n" >> "$R"

# Read back each line: a write that did not land is the failure this stage is
# for. brand.sh and this stage write the same file, so the read is after both.
bad=0
while IFS= read -r line; do
  case "$line" in ''|'#'*) continue ;; esac
  case "$line" in *=*) ;; *) continue ;; esac
  key=${line%%=*}
  if sudo grep -qx "$line" "$PROP"; then
    echo "  ok $line" >> "$R"
  else
    echo "  ECHEC $key is not in $PROP" >> "$R"
    bad=$((bad + 1))
  fi
done < "$PROPS"
echo "LOOK props=$n missing=$bad"
[ "$bad" = 0 ] || { echo "ECHEC: the look properties did not land"; exit 1; }

# The settings keys, when the tree carries them. Exit 4 means the tree has no
# settings file: the image is built from partition images, /data is created at
# the first boot, and the Magisk module of hw/look is the path for those keys.
if [ -f "$PWD/hw/look/apply-look.sh" ]; then
  set +e
  OUT=$(sudo -E bash hw/look/apply-look.sh --apply --tree "$STREE" --scale 0.85 --refresh 120 2>&1)
  rc=$?
  set -e
  printf '%s\n' "$OUT" | head -12 | sed 's/^/  /' >> "$R"
  case "$rc" in
    0) echo "- settings: the three animation scales and the two rate bounds are written in the tree" >> "$R"
       echo "LOOK settings=written" ;;
    4) # A tree built from partition images has no /data settings file; the
       # first boot creates it, and the module of hw/look carries the keys.
       echo "- settings: the tree carries no settings file (first boot creates /data); the module of hw/look carries these keys" >> "$R"
       echo "LOOK settings=module" ;;
    3) # apply-look.sh wants ro.vivo.os.version in a build.prop. A real build
       # tree is the vivo one and has it; the rehearsal tree is not.
       if [ "${REHEARSE:-0}" = 1 ]; then
         echo "- settings: SKIP (REHEARSE: the fake tree is not a vivo tree, apply-look.sh exit 3)" >> "$R"
         echo "SKIP settings (REHEARSE)"
       else
         echo "- ECHEC: apply-look.sh says this is not a vivo tree (exit 3): the settings keys were not written" >> "$R"
         echo "ECHEC: the build tree is not a vivo tree, apply-look.sh exit 3"
         exit 1
       fi ;;
    *) echo "- AVERTISSEMENT: apply-look.sh exit $rc, nothing written for the settings" >> "$R"
       echo "AVERTISSEMENT: apply-look.sh exit $rc" ;;
  esac
fi
echo "- date: $(date -Iseconds)" >> "$R"
