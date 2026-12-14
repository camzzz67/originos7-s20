#!/usr/bin/env bash
# Test check-data.sh and build-apns-conf.sh without a phone.
#
# A fake adb answers the commands, so each verdict of the check script can be
# exercised: all green, no SIM, data off, no APN, no IP, no internet. The APN
# merge is tested on a small base file that also holds a foreign block, to prove
# the merge keeps it.
#
# This proves the logic and the wording. It does not prove that the phone works.
#
# Usage: bash hw/network/selftest.sh
# Exit code: 0 all cases pass, 1 one case fails.

set -uo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
CHECK="$HERE/check-data.sh"
BUILD="$HERE/apns/build-apns-conf.sh"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

PASS=0
FAIL=0

begin() { CASE=$1; CASE_OUT=""; CASE_RC=0; }
end() {
    # end <expected rc> <pattern that must appear>
    local rc=$1 pat=$2
    local bad=""
    [ "$CASE_RC" = "$rc" ] || bad="code $CASE_RC, attendu $rc"
    if [ -n "$pat" ] && ! printf '%s' "$CASE_OUT" | grep -q -- "$pat"; then
        bad="${bad:+$bad; }texte « $pat » absent"
    fi
    if [ -z "$bad" ]; then
        printf 'ok   %s\n' "$CASE"
        PASS=$((PASS + 1))
    else
        printf 'ÉCHEC %s : %s\n' "$CASE" "$bad"
        printf '%s\n' "$CASE_OUT" | sed 's/^/     | /'
        FAIL=$((FAIL + 1))
    fi
}

# ------------------------------------------------------------- fake adb
mkdir -p "$TMP/bin"
cat >"$TMP/bin/adb" <<'FAKE'
#!/usr/bin/env bash
cmd="$*"
case "$cmd" in
    "get-state") echo device ;;
    *"getprop ro.product.model"*) echo "SM-G980F" ;;
    *"getprop ro.build.version.release"*) echo "17" ;;
    *"getprop gsm.sim.state"*) echo "${F_SIM_STATE:-READY}" ;;
    *"getprop gsm.sim.operator.numeric"*) echo "${F_SIM_OPER:-20815}" ;;
    *"getprop gsm.sim.operator.alpha"*) echo "${F_SIM_ALPHA:-Free}" ;;
    *"getprop gsm.operator.numeric"*) echo "${F_NET_OPER:-20815}" ;;
    *"getprop gsm.network.type"*) echo "${F_NET_TYPE:-LTE}" ;;
    *"getprop gsm.operator.alpha"*) echo "${F_NET_ALPHA:-Free}" ;;
    *"settings get global airplane_mode_on"*) echo "${F_AIRPLANE:-0}" ;;
    *"settings get global mobile_data"*) echo "${F_MOBILE_DATA:-1}" ;;
    *"settings get global data_saver_mode"*) echo "0" ;;
    *"settings get global wifi_on"*) echo "${F_WIFI:-0}" ;;
    *"content query"*)
        if [ -n "${F_APN_ROWS+x}" ]; then
            printf '%s\n' "$F_APN_ROWS"
        else
            echo "Row: 0 name=FR-Free, apn=free, mcc=208, mnc=15, type=default,supl, numeric=20815"
        fi
        ;;
    *"dumpsys telephony.registry"*) echo "mServiceState=0 mDataConnectionState=${F_DATA_STATE:-2}" ;;
    *"ip -4 addr show"*)
        if [ -n "${F_IP+x}" ]; then
            printf '%s\n' "$F_IP"
        else
            printf '%s\n' \
                "1: lo: <LOOPBACK> mtu 65536" \
                "    inet 127.0.0.1/8 scope host lo" \
                "2: rmnet_data0: <POINTOPOINT,UP> mtu 1500" \
                "    inet 10.1.2.3/24 scope global rmnet_data0"
        fi
        ;;
    *"ip route get"*) echo "1.1.1.1 via 10.1.2.1 dev ${F_IFACE:-rmnet_data0} src 10.1.2.3" ;;
    *"ping -c 2 1.1.1.1"*) exit "${F_PING_IP:-0}" ;;
    *"ping -c 1 fr.wikipedia.org"*) exit "${F_PING_DNS:-0}" ;;
    *"svc wifi"*) exit 0 ;;
    *) exit 0 ;;
esac
FAKE
chmod +x "$TMP/bin/adb"
PATH="$TMP/bin:$PATH"
export PATH

run_check() {
    CASE_OUT=$(bash "$CHECK" "$@" 2>&1)
    CASE_RC=$?
}

# --------------------------------------------------------- check-data cases
begin "tous les contrôles passent"
run_check
end 0 "Données mobiles : OK"

begin "SIM absente"
F_SIM_STATE=ABSENT run_check
end 1 "cause probable"

begin "données mobiles coupées"
F_MOBILE_DATA=0 run_check
end 1 "svc data enable"

begin "aucun APN pour l'opérateur"
F_APN_ROWS="Row: 0 name=Other, apn=x, mcc=999, mnc=99, type=default, numeric=99999" run_check
end 1 "aucun APN pour 20815"

begin "pas d'adresse IP mobile"
F_IP="1: lo: <LOOPBACK> mtu 65536
    inet 127.0.0.1/8 scope host lo" run_check
end 1 "aucune adresse IPv4 sur une interface mobile"

begin "IP mais internet mort"
F_PING_IP=1 run_check
end 1 "pas de réponse à 1.1.1.1"

begin "IP et ping OK, DNS mort"
F_PING_DNS=1 run_check
end 1 "un nom ne se résout pas"

begin "2G seulement"
F_NET_TYPE=EDGE run_check
end 0 "2G est fermée"

mkdir -p "$TMP/nobin"
printf '#!/usr/bin/env bash\nexit 0\n' >"$TMP/nobin/adb"
chmod +x "$TMP/nobin/adb"
begin "adb répond mais aucun téléphone"
CASE_OUT=$(PATH="$TMP/nobin:$PATH" "$BASH" "$CHECK" 2>&1); CASE_RC=$?
end 1 "aucun téléphone ne répond à adb"

begin "adb absent du PATH"
CASE_OUT=$(PATH=/nonexistent "$BASH" "$CHECK" 2>&1); CASE_RC=$?
end 2 "adb est introuvable"

# ------------------------------------------------------ build-apns cases
BASE="$TMP/apns-conf.xml"
cat >"$BASE" <<'XML'
<?xml version="1.0" encoding="utf-8"?>
<apns version="8">
    <apn carrier="Roaming Other" mcc="999" mnc="99" apn="other" type="default,supl" />
    <apn carrier="FR-Old" mcc="208" mnc="15" apn="old" type="default,supl" />
</apns>
XML

begin "fusion: APN français ajoutés, bloc étranger gardé"
bash "$BUILD" --base "$BASE" --apply >"$TMP/merge.txt" 2>&1
MRC=$?
if [ "$MRC" != "0" ]; then
    CASE_OUT=$(cat "$TMP/merge.txt"); CASE_RC=1
    end 0 "écrit."
else
    CASE_OUT=$(cat "$TMP/merge.txt"); CASE_RC=0
    if grep -q 'carrier="Roaming Other"' "$BASE" \
        && ! grep -q 'carrier="FR-Old"' "$BASE" \
        && grep -q 'carrier="FR-Free"' "$BASE" \
        && grep -q 'mmsc="http://mms.free.fr"' "$BASE"; then
        end 0 "écrit."
    else
        CASE_OUT="fusion incorrecte du fichier de base"; CASE_RC=1
        end 0 "écrit."
    fi
fi

begin "contrôle: fichier fusionné complet"
CASE_OUT=$(bash "$BUILD" --check "$BASE" 2>&1); CASE_RC=$?
end 0 "sur 20"

begin "contrôle: fichier incomplet signalé"
cat >"$TMP/bad.xml" <<'XML'
<?xml version="1.0" encoding="utf-8"?>
<apns version="8">
    <apn carrier="Roaming Other" mcc="999" mnc="99" apn="other" type="default,supl" />
</apns>
XML
CASE_OUT=$(bash "$BUILD" --check "$TMP/bad.xml" 2>&1); CASE_RC=$?
end 1 "manquants"

begin "fichier de base invalide refusé"
printf '<apns><apn carrier="x"</apns>' >"$TMP/broken.xml"
CASE_OUT=$(bash "$BUILD" --base "$TMP/broken.xml" 2>&1); CASE_RC=$?
end 1 "pas du XML valide"

printf '\n%d ok, %d échec(s)\n' "$PASS" "$FAIL"
[ "$FAIL" = "0" ] || exit 1
