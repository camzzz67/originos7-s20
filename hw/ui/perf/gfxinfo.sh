#!/usr/bin/env bash
# Measure the smoothness of one app, before and after a change.
#
# Usage:
#   ./gfxinfo.sh <package> [label] [seconds]
#
#   package  app under test, for example com.android.settings
#   label    name of the run, for example "before" or "after-blur"
#   seconds  fixed length of the gesture window. 0 (default) waits for you to
#            press Enter, which gives a repeatable hand gesture instead.
#
# Output: reports/ui/<label>-<date>/
#   framestats.txt  raw framestats (one line per frame)
#   summary.txt     the app summary: "Janky frames: x (y%)"
#   frames.tsv      one frame duration per line, milliseconds
#   stats.txt       count, average, p50, p90, p99, frames over 16.7 and 33.4 ms
#
# How to read the result:
#   p99 under 33 ms and janky frames under 5 % is a smooth UI.
#   A p99 over 50 ms, or any frame over 100 ms, is a visible stutter.
#   Compare the same label, same gesture, same brightness, phone not charging.
#
# This reads, it changes nothing. It does reset the app's frame stats.

set -uo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
ROOT=$(cd "$HERE/../../.." && pwd)   # hw/ui/perf -> repo root

[ $# -ge 1 ] || { sed -n '2,22p' "$0"; exit 2; }
PKG=$1
LABEL=${2:-$PKG}
SECS=${3:-0}

command -v adb >/dev/null 2>&1 || { echo "adb not found" >&2; exit 1; }
adb get-state >/dev/null 2>&1 || { echo "no device" >&2; exit 1; }

OUT="$ROOT/reports/ui/$LABEL-$(date +%Y%m%d-%H%M%S)"
mkdir -p "$OUT"

if ! adb shell pidof "$PKG" >/dev/null 2>&1; then
    echo "warning: $PKG is not running. Open it first, then rerun." >&2
fi

echo "package: $PKG"
echo "output:  $OUT"
echo

adb shell dumpsys gfxinfo "$PKG" reset >/dev/null 2>&1
echo "stats reset."

if [ "$SECS" -gt 0 ] 2>/dev/null; then
    echo "do your gesture now, for $SECS seconds..."
    sleep "$SECS"
else
    echo "start the app, then do the SAME gesture every run:"
    echo "  pull the notification panel down and up, 3 times;"
    echo "  open the control centre and close it, 3 times;"
    echo "  open recents, swipe between two apps, come back."
    printf 'press Enter when the gesture is finished... '
    read -r _
fi

adb shell dumpsys gfxinfo "$PKG" framestats >"$OUT/framestats.txt" 2>&1
adb shell dumpsys gfxinfo "$PKG" >"$OUT/summary.txt" 2>&1

# Frame duration = FrameCompleted - IntendedVsync, in milliseconds.
# Column names come from the header line, so a new column does not break this.
awk '
    /^Flags,/ {
        for (i = 1; i <= NF; i++) idx[$i] = i
        header = 1
        next
    }
    /^---PROFILEDATA---/ { next }
    header && /^[0-9-]/ {
        if (!("IntendedVsync" in idx) || !("FrameCompleted" in idx)) next
        # $(...) is required: $idx[...] would read ($idx)[...] and fail.
        a = $(idx["IntendedVsync"]); b = $(idx["FrameCompleted"])
        if (a + 0 == 0 || b + 0 == 0) next
        ms = (b - a) / 1000000.0
        if (ms > 0 && ms < 1000) print ms
    }
' FS=, "$OUT/framestats.txt" >"$OUT/frames.tsv"

COUNT=$(wc -l <"$OUT/frames.tsv" | tr -d ' ')
if [ "$COUNT" -eq 0 ]; then
    echo
    echo "no frame data. Causes: the app was not drawing during the gesture,"
    echo "the app is not HWUI (a native or game surface), or the dump failed."
    echo "Read $OUT/summary.txt and try the system UI package instead."
    exit 1
fi

sort -n "$OUT/frames.tsv" | awk '
    { v[NR] = $1; s += $1
      if ($1 > 16.7) j1++
      if ($1 > 33.4) j2++
      if ($1 > 100)  j3++ }
    END {
        n = NR
        p50 = v[int(n * 0.50) + (n > 1 ? 0 : 0)]
        p90 = v[int(n * 0.90) + 0]
        p99 = v[int(n * 0.99) + 0]
        if (p50 == "") p50 = v[n]
        if (p90 == "") p90 = v[n]
        if (p99 == "") p99 = v[n]
        printf "frames            %d\n", n
        printf "average           %.2f ms\n", s / n
        printf "p50               %.2f ms\n", p50
        printf "p90               %.2f ms\n", p90
        printf "p99               %.2f ms\n", p99
        printf "over 16.7 ms      %d  (%.1f %%)\n", j1 + 0, (j1 + 0) * 100 / n
        printf "over 33.4 ms      %d  (%.1f %%)\n", j2 + 0, (j2 + 0) * 100 / n
        printf "over 100 ms       %d  (%.1f %%)\n", j3 + 0, (j3 + 0) * 100 / n
    }
' >"$OUT/stats.txt"

cat "$OUT/stats.txt"
echo
echo "from the app summary:"
grep -iE "Janky frames|50th|90th|95th|99th|Slow UI|Slow issue" "$OUT/summary.txt" | sed 's/^ *//'
echo
echo "real display rate (not the setting):"
adb shell dumpsys SurfaceFlinger 2>/dev/null | grep -iE "refresh|fps" | head -5
echo
echo "done: $OUT"
