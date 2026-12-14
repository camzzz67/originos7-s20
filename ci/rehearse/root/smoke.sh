#!/usr/bin/env bash
# smoke.sh - read the fake tree with two real stages, and nothing else.
#
#   bash ci/rehearse/root/smoke.sh <fakeroot dir>
#
# Runs ci/fit.sh and ci/vivo-neutralize.sh on a copy of the fake tree, in a
# sandbox with its own reports/, so the real reports/last-run.md is never
# touched. Those two stages need no sudo and no image tool, so they are the
# cheapest proof that the tree reads.
set -uo pipefail
FK=${1:-}
[ -n "$FK" ] || { echo "usage: $0 <fakeroot dir>" >&2; exit 2; }
REPO=$(cd "$(dirname "$0")/../../.." && pwd)
E=$(mktemp -d)
trap 'rm -rf "$E"' EXIT
mkdir -p "$E/reports" "$E/work/vivo"
cp -a "$FK/tree" "$E/work/vivo/root"
ln -s "$REPO/ci" "$E/ci"
cd "$E" || exit 2

R="$E/work/vivo/root/system"
[ -d "$R/system/priv-app" ] && R="$R/system"
echo "== tree the stages resolve: ${R#$E/}"
[ -f "$R/bin/init" ] && echo "   bin/init present" || echo "   ECHEC: no bin/init"
[ -f "$R/etc/init/vivonrtservice.rc" ] && echo "   vivo .rc present"
[ -f "$R/etc/selinux/plat_file_contexts" ] && echo "   plat_file_contexts present"
[ -d "$R/etc/selinux/mapping" ] && echo "   etc/selinux/mapping present"
[ -f "$R/etc/init/gapps.rc" ] && echo "   gapps.rc present"

echo "== ci/fit.sh"
WORK="$E/work" bash ci/fit.sh 2>&1 | tail -14
echo "   fit rc=$?"

echo "== ci/vivo-neutralize.sh"
WORK="$E/work" bash ci/vivo-neutralize.sh 2>&1 | tail -14
echo "   neutralize rc=$?"

echo "== what is left"
echo "   custom/app:      $(ls "$R/custom/app" 2>/dev/null | tr '\n' ' ')"
echo "   custom/priv-app: $(ls "$R/custom/priv-app" 2>/dev/null | tr '\n' ' ')"
echo "   active .rc:      $(ls "$R/etc/init" | grep -c '\.rc$')"
echo "   commented vivo services: $(grep -rl '^# service .*vivo' "$R/etc/init" 2>/dev/null | wc -l)"
grep -h '^# service' "$R/etc/init"/*.rc 2>/dev/null | sed 's/^/   /'
echo "   init.rc untouched: $(grep -c '^service rehearse_neutral' "$R/etc/init/init.rc") neutral service line(s)"
echo "   report sections: $(grep -c '^## ' "$E/reports/last-run.md")"
