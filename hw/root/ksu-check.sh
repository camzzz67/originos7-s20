#!/usr/bin/env bash
# ksu-check.sh - does the kernel that was just configured really carry the root?
#
# A KernelSU-shaped root lives in the kernel. Two things must be true after
# `olddefconfig`:
#   1. the config the build resolved has the driver on;
#   2. the hook path that driver needs is there.
#
#   ksunext   CONFIG_KSU=y and CONFIG_KSU_SYSCALL_TABLE_HOOK=y   (no source edit:
#             the driver patches sys_call_table itself, for kernels 4.17+)
#   resukisu  CONFIG_KSU=y and CONFIG_KSU_MANUAL_HOOK=y, and the five hook sites
#             of the tree call the driver (fs/exec.c, fs/open.c, fs/read_write.c,
#             fs/stat.c, kernel/reboot.c). Without them the driver's Kbuild
#             stops the build; this reads the same fact first, with a name.
#
# Usage:
#   bash hw/root/ksu-check.sh --flavor ksunext  --config out/.config
#   bash hw/root/ksu-check.sh --flavor resukisu --config out/.config --src KERNEL
#
# Exit: 0 the kernel carries this root, 1 it does not, 2 usage.
set -uo pipefail

FLAVOR=""
CONFIG=""
SRC=""
while [ $# -gt 0 ]; do
  case "$1" in
    --flavor) FLAVOR=${2:-}; shift 2 ;;
    --config) CONFIG=${2:-}; shift 2 ;;
    --src) SRC=${2:-}; shift 2 ;;
    -h|--help) sed -n '2,22p' "$0"; exit 0 ;;
    *) echo "ksu-check.sh: unknown option: $1" >&2; exit 2 ;;
  esac
done
[ -n "$FLAVOR" ] || { echo "ksu-check.sh: --flavor is required" >&2; exit 2; }
[ -n "$CONFIG" ] || { echo "ksu-check.sh: --config is required" >&2; exit 2; }
[ -f "$CONFIG" ] || { echo "ksu-check.sh: FAIL: no config at $CONFIG" >&2; exit 1; }

has() { grep -qx "$1" "$CONFIG"; }
bad=0
need() {
  if has "$1"; then echo "ok  $1"; else echo "FAIL $1 is not set in $CONFIG"; bad=$((bad + 1)); fi
}

echo "flavor: $FLAVOR, config: $CONFIG"
need CONFIG_KSU=y
case "$FLAVOR" in
  ksunext)
    need CONFIG_KSU_SYSCALL_TABLE_HOOK=y
    ;;
  resukisu)
    need CONFIG_KSU_MANUAL_HOOK=y
    [ -n "$SRC" ] || { echo "FAIL a resukisu kernel needs --src to read the hook sites" >&2; bad=$((bad + 1)); }
    if [ -n "$SRC" ]; then
      for f in fs/exec.c fs/open.c fs/read_write.c fs/stat.c kernel/reboot.c; do
        if [ -f "$SRC/$f" ] && grep -q 'ksu_handle_' "$SRC/$f"; then
          echo "ok  hook site $f calls the driver"
        else
          echo "FAIL hook site $f has no ksu_handle_ call: apply the driver's manual hooks"
          bad=$((bad + 1))
        fi
      done
    fi
    ;;
  *) echo "ksu-check.sh: unknown flavor: $FLAVOR" >&2; exit 2 ;;
esac

[ "$bad" = 0 ] || { echo "KSU FAIL ($bad)"; exit 1; }
echo "KSU PASS: the kernel carries $FLAVOR"
