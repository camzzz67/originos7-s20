#!/usr/bin/env bash
# Stage: neutralise the vivo init services, with a rule, not a list.
#
# Runs after the debloat stages and before the images are made. It reads every
# .rc file of the four partitions that ship init files (system, system_ext,
# product, vendor) and, for each `service <name> <path>` whose name, executable
# or .rc file name has a vivo marker (vivo, iqoo, bbk, jovi), it comments the
# whole block and the `start` line that launches it. The .rc files of AOSP are
# never opened for writing.
#
# Three exceptions keep a service, and each one is written in the report:
#   * ci/vivo-allowlist.txt: fingerprint, camera, display, audio, battery,
#     sensors, connectivity, storage and what the Play Store needs;
#   * a dependency: another service that stays declares `wants X` or
#     `requires X`;
#   * no vivo marker at all: the service is not ours to touch.
#
# Every file that is rewritten is parsed again. A `service` line without a
# path, an option outside a block, or an empty `on` block is an error and stops
# the build (exit 2). A vivo service that is still active and not allowed stops
# the build too (exit 1).
#
# Usage:
#   bash ci/vivo-neutralize.sh            # read the tree, write, gate
#   bash ci/vivo-neutralize.sh --dry-run  # read the tree, write nothing, gate
#   bash ci/vivo-neutralize.sh --selftest # fake tree of 7 .rc files, before/after
set -uo pipefail
W="${WORK:-$PWD/work}"
# The journal of this stage. A real run writes it where it always has; a test
# run points REPORT_FILE into its own temporary directory, so the work tree
# stays clean (tools/verify/all.sh does that for every test it starts).
R="${REPORT_FILE:-$PWD/reports/last-run.md}"
ROOT="$W/vivo/root"
PY="$PWD/ci/lib/vivo_neutralize.py"
ALLOW="${VIVO_ALLOWLIST:-$PWD/ci/vivo-allowlist.txt}"
MODE=--apply

case "${1:-}" in
  --dry-run) MODE=--check ;;
  --selftest) MODE=--selftest ;;
  "") ;;
  *) echo "usage: $0 [--dry-run|--selftest]" >&2; exit 2 ;;
esac

# ------------------------------------------------------------------ selftest
selftest() {
  local T; T=$(mktemp -d)
  trap 'rm -rf "$T"' RETURN
  mkdir -p "$T/system/etc/init" "$T/vendor/etc/init" "$T/product/etc/init" "$T/reports"

  cat > "$T/system/etc/init/init.rc" <<'EOF'
# AOSP file: never rewritten, even when it names a vivo service.
import /init.environ.rc
on early-init
    write /proc/1/oom_score_adj -1000
service samsung_fake /system/bin/true
    class core
on boot
    start samsung_fake
EOF

  cat > "$T/system/etc/init/vivonrtservice.rc" <<'EOF'
service vivo_nrt_service /system/bin/vivo_nrt_service
    class core
    user root
    oneshot

on boot
    start vivo_nrt_service
EOF

  cat > "$T/system/etc/init/vivo_sealhost.rc" <<'EOF'
service vivo_sealhost /system/bin/vivo_sealhost
    class main
    disabled

service system_keep /system/bin/keep_me
    class main

on late-init
    start vivo_sealhost
    start system_keep
EOF

  cat > "$T/system/etc/init/vivo_power.rc" <<'EOF'
service vendor.vivo.hwmon /system/bin/hw/vivo_hwmon
    class hal

service powerclient /system/bin/power_client
    class main
    requires vendor.vivo.hwmon
EOF

  cat > "$T/system/etc/init/vivofingerprint.rc" <<'EOF'
service vendor.vivo.fingerprint /system/bin/hw/vivo_fingerprint
    class hal
EOF

  cat > "$T/system/etc/init/dcdiming.rc" <<'EOF'
service dcdiming /system/bin/dcdiming
    class core
EOF

  cat > "$T/vendor/etc/init/vendor.vivo.hardware.foo.rc" <<'EOF'
service vendor.vivo.hardware.foo /vendor/bin/hw/vendor.vivo.hardware.foo
    class hal
    user system
    group system

on post-fs-data
    exec_start vendor.vivo.hardware.foo
EOF

  cp -a "$T/system/etc/init" "$T/before.init"
  cp -a "$T/vendor/etc/init" "$T/before.vendor"
  echo "=== fake tree: $(find "$T/system/etc/init" "$T/vendor/etc/init" -name '*.rc' | wc -l) .rc files"
  echo "=== allowlist: $ALLOW"
  python3 "$PY" --tree-root "$T" --allowlist "$ALLOW" --apply; local rc=$?
  echo "=== stage exit code: $rc"
  echo "=== before / after"
  diff -ru "$T/before.init" "$T/system/etc/init" | sed 's/^/  /'
  diff -ru "$T/before.vendor" "$T/vendor/etc/init" | sed 's/^/  /'

  local fail=0
  say_ok() { if eval "$2"; then echo "  PASS $1"; else echo "  FAIL $1"; fail=1; fi; }
  say_ok "exit code 0" '[ "$rc" = 0 ]'
  say_ok "AOSP init.rc untouched" 'cmp -s "$T/before.init/init.rc" "$T/system/etc/init/init.rc"'
  say_ok "service line commented" 'grep -qE "^# service vivo_nrt_service" "$T/system/etc/init/vivonrtservice.rc"'
  say_ok "its option commented" 'grep -qE "^[[:space:]]*# class core" "$T/system/etc/init/vivonrtservice.rc"'
  say_ok "its start line commented" 'grep -qE "^[[:space:]]*# start vivo_nrt_service" "$T/system/etc/init/vivonrtservice.rc"'
  say_ok "empty on block commented" 'grep -qE "^# on boot" "$T/system/etc/init/vivonrtservice.rc"'
  say_ok "shared on block kept" 'grep -qE "^on late-init" "$T/system/etc/init/vivo_sealhost.rc"'
  say_ok "kept service still started" 'grep -qE "^[[:space:]]+start system_keep" "$T/system/etc/init/vivo_sealhost.rc"'
  say_ok "neutralised line of the shared block" 'grep -qE "^[[:space:]]*# start vivo_sealhost" "$T/system/etc/init/vivo_sealhost.rc"'
  say_ok "dependency kept" 'grep -qE "^service vendor.vivo.hwmon" "$T/system/etc/init/vivo_power.rc"'
  say_ok "non-vivo service of a vivo file kept" 'grep -qE "^service powerclient" "$T/system/etc/init/vivo_power.rc"'
  say_ok "allowlist kept" 'grep -qE "^service vendor.vivo.fingerprint" "$T/system/etc/init/vivofingerprint.rc"'
  say_ok "no marker kept" 'grep -qE "^service dcdiming" "$T/system/etc/init/dcdiming.rc"'
  say_ok "vendor service commented" 'grep -qE "^# service vendor.vivo.hardware.foo" "$T/vendor/etc/init/vendor.vivo.hardware.foo.rc"'
  say_ok "its exec_start commented" 'grep -qE "^[[:space:]]*# exec_start vendor.vivo.hardware.foo" "$T/vendor/etc/init/vendor.vivo.hardware.foo.rc"'
  say_ok "no active vivo_nrt_service" '! grep -qE "^service vivo_nrt_service" "$T/system/etc/init/vivonrtservice.rc"'
  say_ok "no active vendor.vivo.hardware.foo" '! grep -qE "^service vendor.vivo.hardware.foo" "$T/vendor/etc/init/vendor.vivo.hardware.foo.rc"'
  say_ok "allowlisted fingerprint still active" 'grep -qE "^service vendor.vivo.fingerprint" "$T/system/etc/init/vivofingerprint.rc"'
  [ "$fail" = 0 ] || { echo "SELFTEST FAIL"; return 1; }
  echo "SELFTEST PASS"
  return 0
}

if [ "$MODE" = "--selftest" ]; then
  selftest
  exit $?
fi

# --------------------------------------------------------------------- stage
case "$MODE" in
  --apply)  ARGS="--apply" ;;
  --check)  ARGS="" ;;
esac

{ echo ""; echo "## 13a. Vivo services, by rule"; echo ""; } >> "$R"

if [ ! -d "$ROOT" ]; then
  echo "- ECHEC: no tree at $ROOT" >> "$R"
  echo "ERROR: no tree at $ROOT"; exit 2
fi
if [ ! -f "$PY" ]; then
  echo "- ECHEC: $PY is missing" >> "$R"
  echo "ERROR: $PY is missing"; exit 2
fi

OUT=$(python3 "$PY" --tree-root "$ROOT" --allowlist "$ALLOW" $ARGS 2>&1)
rc=$?
printf '%s\n' "$OUT" | sed 's/^/  /' >> "$R"
echo "- stage exit code: $rc" >> "$R"
echo "- date: $(date -Iseconds)" >> "$R"
echo "VIVO-NEUTRALIZE exit=$rc"
printf '%s\n' "$OUT"
if [ "$rc" != 0 ]; then
  echo "ERROR: vivo services: $rc (1 = a vivo service is still active outside the allowlist, 2 = a file was rewritten in a way init would refuse)"
  exit "$rc"
fi
exit 0
