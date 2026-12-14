#!/bin/sh
# Case for hw/network/apns/build-apns-conf.sh.
#
# It checks the two behaviours of --check: it names the file it wants when the
# argument is absent (Volet A of the verify task), and it reports the missing
# French APNs of a real base file. Then --base without --apply must write
# nothing.
set -eu
ROOT=${VERIFY_ROOT:?}
T=${VERIFY_TMP:?}
. "$ROOT/tools/verify/fixtures/lib.sh"
mkdir -p "$T"

BASE=$T/apns-conf.xml
cat > "$BASE" <<'EOF'
<?xml version="1.0" encoding="utf-8"?>
<apns version="8">
    <apn carrier="DE-Telekom" mcc="262" mnc="01" apn="internet" type="default,mms"/>
</apns>
EOF

fx_run "$T/check.log" bash "$ROOT/hw/network/apns/build-apns-conf.sh" --check "$BASE"
fx_rc "--check on a base without the FR APNs" 1 "$FX_RC"
fx_has "the fragment is read" "$T/check.log" "APN français"
fx_has "the missing APNs are listed" "$T/check.log" "manquants:"
fx_has "a French APN is named" "$T/check.log" "208-01"
fx_ok "exit 1 means APNs are missing, not that the script broke"

# No argument: a clear message, not a silent exit 1.
fx_run "$T/noarg.log" bash "$ROOT/hw/network/apns/build-apns-conf.sh" --check
fx_rc "--check without a file is a usage error" 2 "$FX_RC"
fx_has "the message names the missing file" "$T/noarg.log" "apns-conf.xml"
fx_has "the message gives the form" "$T/noarg.log" "--check <apns-conf.xml>"

# Merge without --apply: the plan is printed, the file is untouched.
BEFORE=$(sha256sum "$BASE" | cut -d' ' -f1)
fx_run "$T/merge.log" bash "$ROOT/hw/network/apns/build-apns-conf.sh" --base "$BASE"
fx_rc "--base without --apply" 0 "$FX_RC"
fx_has "the merge is simulated" "$T/merge.log" "simulation: rien écrit"
fx_equal "the base file is unchanged" "$BEFORE" "$(sha256sum "$BASE" | cut -d' ' -f1)"

# The marker rule: a marked tree is refused by the other scripts, and this one
# has no tree. A wrong XML is still a clear error.
printf 'not xml\n' > "$T/bad.xml"
fx_run "$T/bad.log" bash "$ROOT/hw/network/apns/build-apns-conf.sh" --check "$T/bad.xml"
fx_rc "an invalid XML is refused" 1 "$FX_RC"
fx_has "the refusal names the file" "$T/bad.log" "n'est pas du XML valide"

fx_end
