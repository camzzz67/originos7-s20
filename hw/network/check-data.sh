#!/usr/bin/env bash
# One command that says whether mobile data works on the phone.
#
# Six questions, in the order the phone answers them:
#   1. is the phone reachable over adb?
#   2. does the framework see the SIM card?
#   3. is the phone registered on a network?
#   4. is mobile data switched on?
#   5. is there an APN for this operator?
#   6. is there an IP address, and does the internet answer?
#
# Every failure prints the probable cause and the action to take.
# The script reads only. One exception, opt-in: --wifi-off turns Wi-Fi off for
# the duration of the test and turns it back on at the end. Without that, the
# internet test can pass through Wi-Fi while mobile data is dead.
#
# Usage:
#   ./check-data.sh [-s <serial>] [--wifi-off]
#
# Exit code: 0 all checks pass, 1 one check fails, 2 usage error.

set -uo pipefail

SERIAL=""
WIFI_OFF=0
WIFI_CHANGED=0

while [ $# -gt 0 ]; do
    case "$1" in
        -s) SERIAL=${2:-}; shift 2 ;;
        --wifi-off) WIFI_OFF=1; shift ;;
        -h|--help) sed -n '2,17p' "$0"; exit 0 ;;
        *) echo "erreur: option inconnue: $1 (voir --help)" >&2; exit 2 ;;
    esac
done

TOTAL=6
STEP=0
FAILED=0
SKIP=""

say() { printf '%s\n' "$*"; }

adbx() {
    if [ -n "$SERIAL" ]; then adb -s "$SERIAL" "$@"; else adb "$@"; fi
}
shx() { adbx shell "$@" 2>/dev/null | tr -d '\r'; }
prop() { shx getprop "$1"; }
setget() { shx settings get "$1" "$2"; }

cleanup() {
    if [ "$WIFI_CHANGED" = "1" ]; then
        adbx shell svc wifi enable >/dev/null 2>&1 || true
    fi
}
trap cleanup EXIT

# Status words are plain ASCII on purpose: printf pads bytes, not characters,
# so an accented word would shift the column by one.
step() { STEP=$((STEP + 1)); TITLE=$1; }
ok() {
    printf '[%d/%d] OK        %s : %s\n' "$STEP" "$TOTAL" "$TITLE" "$1"
}
note() {
    printf '        note : %s\n' "$1"
    [ -n "${2:-}" ] && printf '        ->     %s\n' "$2"
    return 0
}
warn() {
    printf '[%d/%d] ATTENTION %s : %s\n' "$STEP" "$TOTAL" "$TITLE" "$1"
    [ -n "${2:-}" ] && printf '        action : %s\n' "$2"
    return 0
}
fail() {
    FAILED=1
    printf '[%d/%d] ECHEC     %s : %s\n' "$STEP" "$TOTAL" "$TITLE" "$1"
    printf '        cause probable : %s\n' "$2"
    printf '        action         : %s\n' "$3"
}
skip() {
    printf '[%d/%d] NON TESTE %s : %s\n' "$STEP" "$TOTAL" "$TITLE" "$1"
}

operator_name() {
    case "$1" in
        20801|20802) echo "Orange France" ;;
        20809|20810|20811|20813) echo "SFR" ;;
        20815|20816) echo "Free Mobile" ;;
        20820|20821|20888) echo "Bouygues Telecom" ;;
        208*) echo "opérateur 208 non répertorié" ;;
        "") echo "inconnu" ;;
        *) echo "réseau $1 (hors France)" ;;
    esac
}

# ---------------------------------------------------------------- 0. device
if ! command -v adb >/dev/null 2>&1; then
    say "erreur: adb est introuvable."
    say "action: installer les platform-tools Android, puis relancer."
    exit 2
fi

MODEL=$(prop ro.product.model)
BUILD=$(prop ro.build.version.release)
if [ -z "$MODEL" ]; then
    say "erreur: aucun téléphone ne répond à adb."
    say "cause probable: câble USB de charge seule, débogage USB coupé, ou fenêtre"
    say "                d'autorisation non acceptée sur l'écran."
    say "action: brancher le câble d'origine, activer Options développeur >"
    say "        Débogage USB, accepter la fenêtre, puis 'adb devices'."
    exit 1
fi

say "contrôle des données mobiles"
say "appareil : $MODEL, Android $BUILD"
say ""

# ------------------------------------------------------------------- 1. SIM
step "Carte SIM"
SIM_STATE=$(prop gsm.sim.state)
SIM_STATE=${SIM_STATE%%,*}          # dual SIM: keep slot 1
SIM_STATE=${SIM_STATE:-UNKNOWN}
SIM_NUM=$(prop gsm.sim.operator.numeric)
SIM_ALPHA=$(prop gsm.sim.operator.alpha)

case "$SIM_STATE" in
    READY)
        if [ -n "$SIM_NUM" ]; then
            SIM_TXT="$SIM_STATE, $(operator_name "$SIM_NUM") ($SIM_NUM)"
            [ -n "$SIM_ALPHA" ] && [ "$SIM_ALPHA" != "$(operator_name "$SIM_NUM")" ] \
                && SIM_TXT="$SIM_TXT, $SIM_ALPHA"
            ok "$SIM_TXT"
        else
            warn "$SIM_STATE, mais aucun MCC/MNC lu" \
                 "attendre 30 s et relancer; si cela persiste: adb shell dumpsys telephony.registry | grep -i sim"
        fi
        ;;
    ABSENT)
        fail "gsm.sim.state=ABSENT" \
             "la carte n'est pas vue: SIM mal insérée, ou HAL SIM non liée (IRadioSim)" \
             "vérifier la SIM dans un autre téléphone, puis adb shell logcat -b radio -d | grep -i sim_info"
        SKIP="pas de SIM"
        ;;
    PIN_REQUIRED|PUK_REQUIRED|PIN2_REQUIRED)
        fail "$SIM_STATE" "la carte est verrouillée par un code" \
             "déverrouiller sur l'écran du téléphone, puis relancer ce script"
        SKIP="SIM verrouillée"
        ;;
    NOT_READY|UNKNOWN)
        fail "$SIM_STATE" \
             "lecture en cours, ou HAL SIM non liée" \
             "attendre 30 s et relancer; sinon lancer hw/ims/probe.sh et lire summary.txt"
        SKIP="SIM pas prête"
        ;;
    *)
        fail "$SIM_STATE" "état SIM inattendu" "relever l'état exact et le joindre à un rapport"
        SKIP="état SIM inattendu"
        ;;
esac

# ---------------------------------------------------------------- 2. réseau
step "Réseau accroché"
if [ -n "$SKIP" ]; then
    skip "dépend de la carte SIM"
else
    NET_NUM=$(prop gsm.operator.numeric)
    NET_TYPE=$(prop gsm.network.type)
    if [ -z "$NET_NUM" ]; then
        fail "aucun MCC/MNC, type réseau « ${NET_TYPE:-vide} »" \
             "aucun enregistrement: HAL radio non liée, bandes non supportées, ou pas de couverture" \
             "adb shell lshal | grep -i radio ; puis recherche manuelle des réseaux dans les réglages"
    else
        OPNAME=$(operator_name "$NET_NUM")
        case "$NET_TYPE" in
            GPRS|EDGE|GSM|"")
                warn "$OPNAME ($NET_NUM), ${NET_TYPE:-type inconnu}" \
                     "en France la 2G est fermée; forcer LTE/3G dans Réglages > Réseau"
                ;;
            *)
                ok "$OPNAME ($NET_NUM), $NET_TYPE"
                ;;
        esac
        case "$NET_NUM" in
            208*) : ;;
            *) warn "réseau hors France ($NET_NUM)" "normal en roaming; les APN français ne s'appliquent pas" ;;
        esac
    fi
fi

# --------------------------------------------------------- 3. données actives
step "Données activées"
AIRPLANE=$(setget global airplane_mode_on)
MOBILE=$(setget global mobile_data)
if [ "$AIRPLANE" = "1" ]; then
    fail "mode avion actif" "le mode avion coupe la radio" \
         "adb shell cmd connectivity airplane-mode disable"
elif [ "$MOBILE" != "1" ]; then
    fail "mobile_data=${MOBILE:-vide}" "les données mobiles sont coupées" \
         "adb shell svc data enable   (ou Réglages > Réseau > Données mobiles)"
else
    SAVER=$(setget global data_saver_mode)
    if [ "$SAVER" = "1" ]; then
        warn "mobile_data=1, économiseur de données actif" \
             "certaines applis n'auront pas accès au réseau; couper l'économiseur pour le test"
    else
        ok "mobile_data=1, mode avion off"
    fi
fi

# ------------------------------------------------------------------- 4. APN
step "APN de l'opérateur"
if [ -n "$SKIP" ]; then
    skip "dépend de la carte SIM"
elif [ -z "${SIM_NUM:-}" ]; then
    skip "aucun MCC/MNC de SIM"
else
    ROWS=$(shx content query --uri content://telephony/carriers \
        --projection name:apn:mcc:mnc:type:numeric 2>/dev/null)
    if [ -z "$ROWS" ]; then
        warn "la liste des APN n'a pas pu être lue" \
             "vérifier à la main: adb shell content query --uri content://telephony/carriers"
    else
        MINE=$(printf '%s\n' "$ROWS" | grep -c "numeric=$SIM_NUM" || true)
        DATA=$(printf '%s\n' "$ROWS" | grep "numeric=$SIM_NUM" \
            | grep -vE 'type=mms(,|$| )' | head -3)
        if [ "$MINE" = "0" ]; then
            fail "aucun APN pour $SIM_NUM" \
                 "l'APN n'est pas dans la base: apns-conf.xml absent ou non lu au premier démarrage" \
                 "hw/network/apns/build-apns-conf.sh --base <arbre>/product/etc/apns-conf.xml --apply, reconstruire l'image; si le téléphone a déjà démarré: Réglages > Réseau > APN > Réinitialiser"
        elif [ -z "$DATA" ]; then
            fail "APN présent mais aucun de type default pour $SIM_NUM" \
                 "seul un APN MMS a été trouvé: la data n'a pas de passerelle" \
                 "ajouter l'APN data de hw/network/apns/apns-fr.xml, puis réinitialiser les APN"
        else
            FIRST=$(printf '%s' "$DATA" | head -1 | sed 's/.*apn=\([^,]*\).*/\1/')
            ok "$MINE APN pour $SIM_NUM, premier: $FIRST"
        fi
    fi
fi

# --------------------------------------------------- 5. session data et IP
step "Adresse IP mobile"
CELL_IF=""
CELL_IP=""
if [ -n "$SKIP" ]; then
    skip "dépend de la carte SIM"
else
    DATA_STATE=$(shx dumpsys telephony.registry 2>/dev/null | grep -m1 -o 'mDataConnectionState=[0-9]*')
    ADDRS=$(shx ip -4 addr show 2>/dev/null)
    # First IPv4 address of a mobile interface. rmnet* is AOSP, ccmni* is MTK,
    # pdp* is some Samsung bases: accept all three.
    CELL_LINE=$(printf '%s\n' "$ADDRS" | awk '
        /^[0-9]+: / { i = $2; gsub(/:/, "", i) }
        /inet / && i ~ /^(rmnet|ccmni|pdp)/ { print i, $2; exit }')
    CELL_IF=${CELL_LINE%% *}
    CELL_IP=${CELL_LINE#* }
    [ "$CELL_IP" = "$CELL_IF" ] && CELL_IP=""
    if [ -z "$CELL_IP" ]; then
        fail "aucune adresse IPv4 sur une interface mobile (${DATA_STATE:-état inconnu})" \
             "la session PDP n'est pas montée: APN refusé, protocole incompatible, ou données suspendues" \
             "adb shell logcat -b radio -d | grep -i -E 'apn|pdp|setup_data'; essayer l'APN de secours de hw/network/apns/OPERATORS.md"
    else
        ok "$CELL_IF = $CELL_IP${DATA_STATE:+, $DATA_STATE}"
    fi
fi

# --------------------------------------------------------------- 6. internet
step "Internet"
if [ -n "$SKIP" ] || [ -z "$CELL_IP" ]; then
    skip "dépend de l'adresse IP mobile"
else
    WIFI=$(setget global wifi_on)
    if [ "$WIFI_OFF" = "1" ] && [ "$WIFI" = "1" ]; then
        adbx shell svc wifi disable >/dev/null 2>&1 && WIFI_CHANGED=1
        sleep 3
    fi

    ROUTE=$(shx ip route get 1.1.1.1 2>/dev/null | head -1)
    ROUTE_DEV=$(printf '%s' "$ROUTE" | sed -n 's/.* dev \([^ ]*\).*/\1/p')
    ICMP=1
    DNS=1
    shx timeout 12 ping -c 2 1.1.1.1 >/dev/null 2>&1 && ICMP=0
    shx timeout 12 ping -c 1 fr.wikipedia.org >/dev/null 2>&1 && DNS=0

    if [ "$ICMP" != "0" ]; then
        if printf '%s' "$ROUTE_DEV" | grep -qE '^wlan'; then
            fail "pas de réponse à 1.1.1.1, route sortante $ROUTE_DEV" \
                 "le trafic part par le Wi-Fi, pas par la 4G: la data mobile n'est pas testée" \
                 "relancer avec --wifi-off, ou couper le Wi-Fi"
        else
            fail "pas de réponse à 1.1.1.1 (route: ${ROUTE_DEV:-inconnue})" \
                 "une IP existe mais rien ne sort: APN incomplet, données suspendues, ou réseau qui bloque" \
                 "adb shell dumpsys connectivity | grep -i mobile ; adb shell logcat -b radio -d | grep -i -E 'pdp|apn'"
        fi
    elif [ "$DNS" != "0" ]; then
        fail "1.1.1.1 répond, un nom ne se résout pas" \
             "DNS indisponible: serveur absent ou DNS privé mal réglé" \
             "adb shell getprop net.dns1 ; désactiver DNS privé (Réglages > Réseau > DNS privé > Automatique)"
    else
        ok "ping 1.1.1.1 et résolution DNS OK${ROUTE_DEV:+, sortie $ROUTE_DEV}"
    fi
    if [ "$WIFI" = "1" ] && [ "$WIFI_OFF" = "0" ]; then
        note "Wi-Fi actif: le test internet a pu passer par le Wi-Fi" \
             "relancer avec --wifi-off pour être sûr que le trafic passe par la 4G"
    fi
fi

# ------------------------------------------------------------------ verdict
say ""
if [ "$FAILED" = "0" ]; then
    say "Données mobiles : OK — les $TOTAL contrôles passent."
    say "Reste à prouver à l'usage: un SMS sortant, un SMS entrant, un appel."
    exit 0
fi
say "Données mobiles : ÉCHEC — commencer par le premier contrôle en échec."
say "Contexte à joindre à un rapport: hw/ims/probe.sh (dossier probe-report/)."
exit 1
