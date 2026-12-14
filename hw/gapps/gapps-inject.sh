#!/usr/bin/env bash
# gapps-inject.sh - put Google apps into an extracted product tree, before the
# first boot.
#
# Why before the first boot: system_server reads the privileged permission
# allowlists at boot. An app installed later never gets those permissions, so
# Play Store either crashes or cannot update itself.
#
# This script does not build an image and does not touch ci/. It writes into a
# tree the build already extracted, before mkfs.erofs runs on it.
#
# Usage:
#   bash hw/gapps/gapps-inject.sh --zip <gapps.zip> --sha256 <hash> \
#        --tree <product tree> [options]
#
# Options:
#   --zip FILE          MindTheGapps or NikGapps zip for Android 17 arm64
#   --sha256 HASH       expected SHA256 of the zip (or a .sha256 sidecar, or a
#                       name match in hw/gapps/known-sha256.txt). Required.
#   --tree DIR          extracted tree to write (default: work/vivo/root/product).
#                       A nested ".../product/product" is detected.
#   --system DIR        extracted system tree, for conflict checks only
#   --system-ext DIR    extracted system_ext tree, for conflict checks only
#   --partition NAME    product (default) or system_ext
#   --profile NAME      playstore (default), core, full
#   --app NAME          force one package module in (repeatable)
#   --exclude NAME      drop one package module (repeatable)
#   --on-conflict MODE  skip (default), replace, keep. keep is refused for two
#                       copies of the same package.
#   --skip-gms          never install the GMS apex
#   --replace-gms       replace an existing GMS apex (off by default)
#   --free-mib N        free room in super, in MiB (default 336, measured)
#   --reserve-mib N     room to leave free after writing (default 48)
#   --ignore-sdk        do not compare the GApps SDK with the tree SDK
#   --backup-dir DIR    where replaced files go (default: next to the tree)
#   --report FILE       also write the output to FILE
#   --list              list the modules in the zip and exit
#   --apply             write. Without it, every run is a dry run.
#
# Exit codes: 0 ok, 2 usage, 3 hash, 4 space, 5 conflict, 6 validation.
#
# Rules this script follows:
#   - one home partition only (product by default); system_ext payload is
#     relocated to product, because ci/build7.sh rebuilds product only;
#   - Google APKs are copied byte for byte: never re-signed, never modified;
#   - no file is written when the size check fails;
#   - a missing privileged permission is reported before the build, not at boot.

set -euo pipefail
export LC_ALL=C

HERE=$(cd "$(dirname "$0")" && pwd)
ROOT=$(cd "$HERE/../.." && pwd)

ZIP=""
EXPECT_SHA=""
TREE=""
SYSTREE=""
SYSX=""
PARTITION="product"
PROFILE="playstore"
ON_CONFLICT="skip"
FREE_MIB=${SUPER_FREE_MIB:-336}
RESERVE_MIB=48
BACKUP=""
REPORT=""
APPLY=0
LIST=0
IGNORE_SDK=0
SKIP_GMS=0
REPLACE_GMS=0
declare -a EXTRA_APPS=()
declare -a EXCLUDES=()

LOG=$(mktemp)
TMP=$(mktemp -d)
trap 'rm -rf "$TMP" "$LOG"' EXIT

say()  { printf '%s\n' "$*" | tee -a "$LOG"; }
warn() { printf 'WARN: %s\n' "$*" | tee -a "$LOG" >&2; }
die()  { local code=${2:-1}; printf 'gapps-inject: %s\n' "$1" | tee -a "$LOG" >&2; exit "$code"; }

usage() {
    sed -n '2,50p' "$0"
}

while [ $# -gt 0 ]; do
    case "$1" in
        --zip) ZIP=${2:?}; shift 2 ;;
        --sha256) EXPECT_SHA=${2:?}; shift 2 ;;
        --tree) TREE=${2:?}; shift 2 ;;
        --system) SYSTREE=${2:?}; shift 2 ;;
        --system-ext) SYSX=${2:?}; shift 2 ;;
        --partition) PARTITION=${2:?}; shift 2 ;;
        --profile) PROFILE=${2:?}; shift 2 ;;
        --app) EXTRA_APPS+=("${2:?}"); shift 2 ;;
        --exclude) EXCLUDES+=("${2:?}"); shift 2 ;;
        --on-conflict) ON_CONFLICT=${2:?}; shift 2 ;;
        --free-mib) FREE_MIB=${2:?}; shift 2 ;;
        --reserve-mib) RESERVE_MIB=${2:?}; shift 2 ;;
        --backup-dir) BACKUP=${2:?}; shift 2 ;;
        --report) REPORT=${2:?}; shift 2 ;;
        --apply) APPLY=1; shift ;;
        --dry-run) APPLY=0; shift ;;
        --list) LIST=1; shift ;;
        --ignore-sdk) IGNORE_SDK=1; shift ;;
        --skip-gms) SKIP_GMS=1; shift ;;
        --replace-gms) REPLACE_GMS=1; shift ;;
        -h|--help) usage; exit 0 ;;
        *) die "unknown option: $1" 2 ;;
    esac
done

[ -n "$ZIP" ] || die "--zip is required" 2
[ -s "$ZIP" ] || die "no such zip: $ZIP" 2
case "$PARTITION" in product|system_ext) ;; *) die "--partition must be product or system_ext" 2 ;; esac
case "$PROFILE" in playstore|core|full) ;; *) die "--profile must be playstore, core or full" 2 ;; esac
case "$ON_CONFLICT" in skip|replace|keep) ;; *) die "--on-conflict must be skip, replace or keep" 2 ;; esac

# ---------------------------------------------------------------- 1. zip hash

ZIP_SHA=$(sha256sum "$ZIP" | awk '{print $1}')
if [ -z "$EXPECT_SHA" ]; then
    for f in "$ZIP.sha256sum" "$ZIP.sha256" "${ZIP%.zip}.sha256" "${ZIP%.zip}.sha256sum"; do
        if [ -s "$f" ]; then
            EXPECT_SHA=$(grep -oE '^[0-9a-fA-F]{64}' "$f" | head -1 | tr 'A-F' 'a-f' || true)
            [ -n "$EXPECT_SHA" ] && break
        fi
    done
fi
if [ -z "$EXPECT_SHA" ] && [ -s "$HERE/known-sha256.txt" ]; then
    EXPECT_SHA=$(awk -v n="$(basename "$ZIP")" '$2==n {print $1}' "$HERE/known-sha256.txt" | head -1)
fi
case "$EXPECT_SHA" in
    *[!0-9a-fA-F]*|'') die "no valid SHA256 for this zip. Pass --sha256, or add a line to hw/gapps/known-sha256.txt. Computed: $ZIP_SHA" 3 ;;
esac
EXPECT_SHA=$(printf '%s' "$EXPECT_SHA" | tr 'A-F' 'a-f')
[ "$ZIP_SHA" = "$EXPECT_SHA" ] || die "SHA256 mismatch. expected $EXPECT_SHA, got $ZIP_SHA" 3
unzip -tq "$ZIP" >/dev/null || die "zip is damaged: $ZIP" 6

# ------------------------------------------------------------ 2. tree checks

if [ -z "$TREE" ] && [ "$LIST" = 0 ]; then
    TREE="$ROOT/work/vivo/root/product"
fi

# fsck.erofs --extract may leave the mount point as a directory inside the
# extraction directory. Walk down while there is no app, priv-app or etc.
normalize_tree() {
    local d=$1 n=0
    while [ -d "$d/product" ] && [ ! -d "$d/app" ] && [ ! -d "$d/priv-app" ] && [ ! -d "$d/etc" ] && [ "$n" -lt 3 ]; do
        d="$d/product"; n=$((n + 1))
    done
    printf '%s' "$d"
}

if [ "$LIST" = 0 ]; then
    [ -d "$TREE" ] || die "no such tree: $TREE" 2
    TREE=$(normalize_tree "$TREE")
    if [ -z "$SYSTREE" ]; then
        SYSTREE="${TREE%/product}/system"
        [ -d "$SYSTREE/system" ] && [ ! -d "$SYSTREE/app" ] && [ ! -d "$SYSTREE/priv-app" ] && [ ! -d "$SYSTREE/etc" ] && SYSTREE="$SYSTREE/system"
    fi
    if [ -z "$SYSX" ]; then
        SYSX="${TREE%/product}/system_ext"
        [ -d "$SYSX/system_ext" ] && [ ! -d "$SYSX/app" ] && [ ! -d "$SYSX/priv-app" ] && [ ! -d "$SYSX/etc" ] && SYSX="$SYSX/system_ext"
    fi
    [ -d "$TREE" ] || die "tree missing after normalisation: $TREE" 6
    if [ ! -d "$TREE/app" ] && [ ! -d "$TREE/priv-app" ] && [ ! -d "$TREE/etc" ]; then
        die "$TREE does not look like a product tree (no app/, priv-app/ or etc/)" 6
    fi
    # A tree made by tools/verify carries FIXTURE-MARKER. Only a dry run of
    # the verification may read it: --apply on a fake tree is always refused.
    if [ -e "$TREE/FIXTURE-MARKER" ]; then
        if [ "${ORIGINOS_FIXTURE:-0}" != "1" ] || [ "$APPLY" = "1" ]; then
            die "refus: $TREE is a verification fixture (FIXTURE-MARKER), not a product tree. Nothing was written." 2
        fi
    fi
    if [ "$PARTITION" = "system_ext" ]; then
        [ -n "$SYSX" ] && [ -d "$SYSX" ] || die "no system_ext tree: pass --system-ext DIR" 2
        say "target    : $SYSX"
        TREE="$SYSX"
    fi
fi

# ---------------------------------------------------------- 3. sdk and arch

zip_prop() {
    unzip -p "$ZIP" build.prop 2>/dev/null | awk -F= -v k="$1" '$1==k {print $2; exit}' || true
}
tree_prop() {
    local key=$1 f
    for f in "${SYSTREE:-}/build.prop" "${SYSTREE:-}/system/build.prop" \
             "$TREE/etc/build.prop" "$TREE/build.prop" \
             "${TREE%/product}/system/system/build.prop"; do
        [ -n "$f" ] || continue
        [ -s "$f" ] || continue
        grep -m1 -E "^${key}=" "$f" 2>/dev/null | cut -d= -f2- && return 0
    done
    return 0
}

GAPPS_SDK=$(zip_prop version)
GAPPS_ARCH=$(zip_prop arch)
TREE_SDK=$(tree_prop ro.build.version.sdk)
ABILIST=$(tree_prop ro.product.cpu.abilist)

say "gapps zip : $(basename "$ZIP") ($(stat -c%s "$ZIP") bytes)"
say "sha256    : $ZIP_SHA (matches)"
say "gapps     : Android SDK ${GAPPS_SDK:-unknown}, arch ${GAPPS_ARCH:-unknown}"
[ -n "$TREE" ] && say "tree      : $TREE"
[ -n "$SYSTREE" ] && [ -d "$SYSTREE" ] && say "system    : $SYSTREE (conflict checks only)"
[ -n "$SYSX" ] && [ -d "$SYSX" ] && say "system_ext: $SYSX (conflict checks only)"

if [ -n "$GAPPS_SDK" ] && [ -n "$TREE_SDK" ] && [ "$GAPPS_SDK" != "$TREE_SDK" ]; then
    if [ "$IGNORE_SDK" = 1 ]; then
        warn "GApps SDK $GAPPS_SDK != ROM SDK $TREE_SDK (ignored by --ignore-sdk)"
    else
        die "GApps are for SDK $GAPPS_SDK, the ROM is SDK $TREE_SDK. Wrong Android version: GMS and Play Store will not work. Use --ignore-sdk to bypass." 6
    fi
fi
if [ -n "$GAPPS_ARCH" ] && [ "$GAPPS_ARCH" != "arm64" ]; then
    die "this package is $GAPPS_ARCH, the S20 needs arm64" 6
fi
if [ -n "$ABILIST" ] && ! printf '%s' "$ABILIST" | grep -q 'arm64-v8a'; then
    warn "ro.product.cpu.abilist does not list arm64-v8a: [$ABILIST]"
fi

# Known modules: MindTheGapps names, plus the NikGapps equivalents.
module_class() {
    case "${1,,}" in
        apex:com.google.android.gmssystem.prodvic.apex|gmscore|phonesky|googleplaystore|googleservicesframework|config) echo required ;;
        googlecalendarsyncadapter|googlecontactssyncadapter|googlepartnersetup) echo core ;;
        setupwizard) echo setupwizard ;;
        *) echo optional ;;
    esac
}

# ------------------------------------------------------ 4. modules in the zip

# size<TAB>path, for file entries only.
unzip -Z -l "$ZIP" | awk '$1 ~ /^-/ {print $4 "\t" $NF}' > "$TMP/entries.tsv"
[ -s "$TMP/entries.tsv" ] || die "cannot list the zip (need unzip -Z)" 6

printf 'sel\tmodule\tkind\tsrc\tdest\tsize\n' > "$TMP/plan.tsv"
UNSUPPORTED=""

while IFS=$'\t' read -r size src; do
    case "$src" in
        META-INF/*|build.prop|toybox|system/addon.d/*) continue ;;
        system/product/*) rel=${src#system/product/} ;;
        product/*) rel=${src#product/} ;;
        system/system_ext/*) rel=${src#system/system_ext/} ;;
        system_ext/*) rel=${src#system_ext/} ;;
        *)  # A payload outside product/system_ext cannot go into this tree.
            UNSUPPORTED="$UNSUPPORTED $src"
            continue ;;
    esac
    case "$rel" in
        priv-app/*|app/*) module=${rel#*/}; module=${module%%/*} ;;
        apex/*) module="apex:${rel#apex/}" ;;
        *) module=config ;;
    esac
    kind=${rel%%/*}
    class=$(module_class "$module")
    sel=0
    case "$PROFILE" in
        playstore) [ "$class" = required ] && sel=1 ;;
        core) { [ "$class" = required ] || [ "$class" = core ]; } && sel=1 ;;
        full) [ "$class" = setupwizard ] || sel=1 ;;
    esac
    for a in "${EXTRA_APPS[@]:-}"; do
        [ -n "$a" ] || continue
        [ "${a,,}" = "${module,,}" ] && sel=1
    done
    for x in "${EXCLUDES[@]:-}"; do
        [ -n "$x" ] || continue
        if [ "${x,,}" = "${module,,}" ]; then
            if [ "$class" = required ] && [ "${module,,}" != "googleservicesframework" ]; then
                die "cannot exclude required module $module" 2
            fi
            sel=0
        fi
    done
    printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$sel" "$module" "$kind" "$src" "$rel" "$size" >> "$TMP/plan.tsv"
done < "$TMP/entries.tsv"

[ -s "$TMP/plan.tsv" ] || die "the zip has no product/system_ext payload" 6
[ -z "$UNSUPPORTED" ] || warn "files outside product/system_ext were ignored:$UNSUPPORTED"

if [ "$PARTITION" = "system_ext" ]; then
    warn "system_ext is not rebuilt by this build: ci/build7.sh builds product only and ci/build12.sh takes the stock system_ext.img. Using system_ext needs a new mkfs step in ci/."
fi

# -------------------------------------------------------- 5. module helpers

mark_module() { # module, value
    awk -F'\t' -v m="$1" -v v="$2" 'BEGIN{OFS="\t"} NR>1 && $2==m {$1=v} {print}' "$TMP/plan.tsv" > "$TMP/plan2.tsv"
    mv "$TMP/plan2.tsv" "$TMP/plan.tsv"
}
module_selected() { awk -F'\t' -v m="$1" 'NR>1 && $2==m && $1==1 {f=1} END{exit !f}' "$TMP/plan.tsv"; }
module_size() { awk -F'\t' -v m="$1" 'NR>1 && $2==m {s+=$6} END{print s+0}' "$TMP/plan.tsv"; }
module_pkg() {
    case "$1" in
        apex:com.google.android.gmssystem.prodvic.apex|GmsCore) echo com.google.android.gms ;;
        Phonesky|GooglePlayStore) echo com.android.vending ;;
        GoogleServicesFramework) echo com.google.android.gsf ;;
        GoogleCalendarSyncAdapter) echo com.google.android.syncadapters.calendar ;;
        GoogleContactsSyncAdapter) echo com.google.android.syncadapters.contacts ;;
        GooglePartnerSetup) echo com.google.android.partnersetup ;;
        SetupWizard) echo com.google.android.setupwizard ;;
        Velvet|VelvetTitan) echo com.google.android.googlequicksearchbox ;;
        Wellbeing) echo com.google.android.apps.wellbeing ;;
        GoogleRestore) echo com.google.android.apps.restore ;;
        talkback) echo com.google.android.marvin.talkback ;;
        SpeechServicesByGoogle) echo com.google.android.tts ;;
        FamilyLinkParentalControls) echo com.google.android.apps.kids.familylinkhelper ;;
        AndroidAutoStub) echo com.google.android.projection.gearhead ;;
        PrebuiltExchange3Google) echo com.google.android.gm.exchange ;;
        GoogleFeedback) echo com.google.android.feedback ;;
        *) echo "" ;;
    esac
}
module_role() {
    case "${1,,}" in
        googledialer|dialergoogle|googlephone|googlephonego) echo dialer ;;
        googlecontacts|googlecontactsgo) echo contacts ;;
        googlecalendar) echo calendar ;;
        googledeskclock|deskclockgoogle|googleclock) echo clock ;;
        chrome) echo browser ;;
        googlemessages|messages) echo messages ;;
        *) echo "" ;;
    esac
}
vivo_dirs_for_role() {
    case "$1" in
        dialer) echo "NewCall Dialer VivoPhone VivoDialer" ;;
        contacts) echo "Contacts VivoContacts" ;;
        calendar) echo "VivoCalendar BBKCalendar Calendar" ;;
        clock) echo "BBKClock DeskClock Clock VivoClock" ;;
        browser) echo "VivoBrowser Browser" ;;
        messages) echo "Mms VivoMessages Messages" ;;
    esac
}

except_apk() { # print the first apk under a directory
    find "$1" -maxdepth 2 -type f -name '*.apk' 2>/dev/null | head -1
}

zip_apk_for_module() { # module -> first apk name in the zip
    awk -F'\t' -v m="$1" 'NR>1 && $2==m && $5 ~ /\.apk$/ {print $4; exit}' "$TMP/plan.tsv"
}

# --------------------------------------------------- 6. package conflicts

# Existing GMS: an apex file, or a GmsCore priv-app. The vivo product tree
# already carries apex/com.google.android.gmssystem.prodvic.apex.
REMOVALS=""
GMS_FOUND=""
for d in "$TREE" "${SYSTREE:-}" "${SYSX:-}"; do
    [ -n "$d" ] && [ -d "$d" ] || continue
    if [ -d "$d/apex" ]; then
        f=$(find "$d/apex" -maxdepth 1 -type f \( -name 'com.google.android.gms*.apex' -o -name '*gmssystem*.apex' \) 2>/dev/null | head -1)
        [ -n "$f" ] && GMS_FOUND="$f"
    fi
    [ -z "$GMS_FOUND" ] && [ -d "$d/priv-app/GmsCore" ] && GMS_FOUND="$d/priv-app/GmsCore"
done

if [ "$SKIP_GMS" = 1 ]; then
    for m in apex:com.google.android.gmssystem.prodvic.apex GmsCore; do mark_module "$m" 0; done
    say "GMS       : skipped (--skip-gms)"
elif [ -n "$GMS_FOUND" ] && [ "$REPLACE_GMS" = 0 ]; then
    for m in apex:com.google.android.gmssystem.prodvic.apex GmsCore; do mark_module "$m" 0; done
    say "GMS       : already present, kept: ${GMS_FOUND#$ROOT/}"
    say "            Play Store will use it. If Play Store refuses to start, re-run with --replace-gms."
elif [ -n "$GMS_FOUND" ] && [ "$REPLACE_GMS" = 1 ]; then
    say "GMS       : will be replaced (--replace-gms): ${GMS_FOUND#$ROOT/}"
    case "$GMS_FOUND" in "$TREE"/*) REMOVALS="$REMOVALS $GMS_FOUND" ;; esac
fi

for m in $(awk -F'\t' 'NR>1 {print $2}' "$TMP/plan.tsv" | sort -u); do
    [ "$m" = "config" ] && continue
    module_selected "$m" || continue
    kind=$(awk -F'\t' -v m="$m" 'NR>1 && $2==m {print $3; exit}' "$TMP/plan.tsv")

    # Same package already in the tree: two copies are never valid.
    if [ "$kind" = "priv-app" ] || [ "$kind" = "app" ]; then
        EXIST=""
        for d in "$TREE" "${SYSTREE:-}" "${SYSX:-}"; do
            [ -n "$d" ] && [ -d "$d/$kind/$m" ] && EXIST="$d/$kind/$m" && break
        done
        if [ -n "$EXIST" ]; then
            SRC_APK=$(zip_apk_for_module "$m")
            OLD_APK=$(except_apk "$EXIST")
            SAME=0
            if [ -n "$SRC_APK" ] && [ -n "$OLD_APK" ]; then
                a=$(sha256sum "$OLD_APK" | awk '{print $1}')
                b=$(unzip -p "$ZIP" "$SRC_APK" | sha256sum | awk '{print $1}')
                [ "$a" = "$b" ] && SAME=1
            fi
            if [ "$SAME" = 1 ]; then
                mark_module "$m" 0
                say "conflict  : $m already present with the same APK, skipped"
            else
                case "$ON_CONFLICT" in
                    replace) REMOVALS="$REMOVALS $EXIST"; say "conflict  : $m replaced, old copy saved" ;;
                    skip) mark_module "$m" 0; say "conflict  : $m already present with another build, kept. --on-conflict replace overwrites it." ;;
                    keep) die "two copies of package $m cannot live in one image. Use replace or skip." 5 ;;
                esac
            fi
        fi
    fi

    # Two apps for one job: the vivo framework keeps its default, and two
    # content providers with one authority break sync.
    role=$(module_role "$m")
    if [ -n "$role" ]; then
        for d in "$TREE" "${SYSTREE:-}" "${SYSX:-}"; do
            [ -n "$d" ] && [ -d "$d" ] || continue
            for vd in $(vivo_dirs_for_role "$role"); do
                for k in app priv-app; do
                    [ -d "$d/$k/$vd" ] || continue
                    case "$ON_CONFLICT" in
                        skip) mark_module "$m" 0; say "conflict  : $role already provided by $k/$vd, Google $m not installed" ;;
                        replace) REMOVALS="$REMOVALS $d/$k/$vd"; say "conflict  : $role -> remove $k/$vd, install Google $m" ;;
                        keep) say "WARN: $role will exist twice ($k/$vd and Google $m); the vivo app stays the default" ;;
                    esac
                done
            done
        done
    fi
done

# ------------------------------------------------------------------- 7. plan

if [ "$LIST" = 1 ]; then
    say ""
    say "modules in the zip:"
    awk -F'\t' 'NR>1 {s[$2]+=$6; k[$2]=$3; p[$2]=($1==1?"selected":"-")} END{for (m in s) printf "  %-42s %-9s %7.1f MiB  %s\n", m, k[m], s[m]/1048576, p[m]}' "$TMP/plan.tsv" | sort
    exit 0
fi

# --------------------------------------------------------------- 8. size check

PAYLOAD=$(awk -F'\t' 'NR>1 && $1==1 {s+=$6} END{print s+0}' "$TMP/plan.tsv")
PAYLOAD_MIB=$(( (PAYLOAD + 1048575) / 1048576 ))
TOTAL_MIB=$(( PAYLOAD_MIB + RESERVE_MIB ))

say ""
say "profile   : $PROFILE, partition $PARTITION, conflict policy $ON_CONFLICT"
say "payload   : $PAYLOAD_MIB MiB to write"
say "budget    : $FREE_MIB MiB free in super, reserve $RESERVE_MIB MiB -> $TOTAL_MIB MiB needed"

if [ "$PAYLOAD_MIB" -eq 0 ]; then
    warn "nothing selected: no GApps file would be written"
fi

if [ "$TOTAL_MIB" -gt "$FREE_MIB" ]; then
    say ""
    say "selected modules and sizes (MiB):"
    awk -F'\t' 'NR>1 && $1==1 {s[$2]+=$6} END{for (m in s) printf "  %8.1f  %s\n", s[m]/1048576, m}' "$TMP/plan.tsv" | sort -rn | tee -a "$LOG"
    say ""
    die "the selection needs ${PAYLOAD_MIB} MiB but only ${FREE_MIB} MiB are free (${RESERVE_MIB} MiB kept). It will not fit. Use --profile playstore, remove vivo apps, or ship fewer Google apps. Nothing was written." 4
fi

if [ "$LIST" = 0 ] && [ "$APPLY" = 1 ]; then
    if [ ! -w "$TREE" ]; then
        [ "$(id -u)" -eq 0 ] || die "run as root: $TREE is not writable by this user" 6
    fi
    AVAIL_KB=$(df -Pk "$TREE" | awk 'NR==2 {print $4}')
    NEED_KB=$(( PAYLOAD / 1024 + 65536 ))
    if [ "$AVAIL_KB" -lt "$NEED_KB" ]; then
        die "the filesystem of the tree has ${AVAIL_KB} KiB free, ${NEED_KB} KiB needed. Nothing was written." 4
    fi
fi

say ""
say "files to write:"
awk -F'\t' 'NR>1 && $1==1 {printf "  %7.1f MiB  %s\n", $6/1048576, $5}' "$TMP/plan.tsv" | sort -rn | tee -a "$LOG"

if [ -n "$REMOVALS" ]; then
    say ""
    say "vivo files to move out (backup, then removed):"
    for d in $REMOVALS; do say "  ${d#$ROOT/}"; done
fi

# Privileged permission allowlist: check the files that will exist after the
# copy. A missing entry stops the boot when ro.control_privapp_permissions is
# enforce (the default on user builds).
ENFORCE=$(tree_prop ro.control_privapp_permissions)
say ""
say "privileged permission check (enforcement: ${ENFORCE:-absent, default enforce on user builds}):"
EFFECTIVE_PERMS="$TMP/perms"
mkdir -p "$EFFECTIVE_PERMS"
if [ -d "$TREE/etc/permissions" ]; then
    for f in "$TREE/etc/permissions"/*.xml; do [ -f "$f" ] && cp -f "$f" "$EFFECTIVE_PERMS/" 2>/dev/null || true; done
fi
while IFS=$'\t' read -r sel module kind src dest size; do
    [ "$sel" = 1 ] || continue
    case "$dest" in etc/permissions/*.xml) unzip -p "$ZIP" "$src" > "$EFFECTIVE_PERMS/$(basename "$dest")" ;; esac
done < <(tail -n +2 "$TMP/plan.tsv")

MISSING_PRIV=0
for m in $(awk -F'\t' 'NR>1 && $1==1 {print $2}' "$TMP/plan.tsv" | sort -u); do
    [ "$m" = "config" ] && continue
    pkg=$(module_pkg "$m")
    [ -n "$pkg" ] || continue
    if grep -rqs "package=\"$pkg\"" "$EFFECTIVE_PERMS"; then
        say "  ok      $pkg"
    else
        case "$m" in
            Phonesky|GooglePlayStore|GoogleServicesFramework|GooglePartnerSetup|apex:com.google.android.gmssystem.prodvic.apex|GmsCore)
                say "  MISSING $pkg (required)"
                MISSING_PRIV=$((MISSING_PRIV + 1)) ;;
            *) say "  absent  $pkg (no privileged permission requested, or allowlist in system_ext)" ;;
        esac
    fi
done
if [ "$MISSING_PRIV" -gt 0 ]; then
    warn "$MISSING_PRIV required package(s) have no allowlist entry in product. If the ROM enforces privapp permissions, the boot will stop. Do not disable the enforcement; fix the XML."
fi

say ""
if [ "$APPLY" = 0 ]; then
    say "dry run: nothing was written. Add --apply to write."
    [ -n "$REPORT" ] && cp "$LOG" "$REPORT"
    exit 0
fi

# -------------------------------------------------------------- 9. apply

STAMP=$(date +%Y%m%d-%H%M%S)
[ -n "$BACKUP" ] || BACKUP="$(dirname "$TREE")/gapps-backup-$STAMP"
INSTALLED=0

backup_item() {
    local p=$1 rel=${1#"$TREE"/}
    [ "$rel" = "$p" ] && rel=${p#/}
    mkdir -p "$BACKUP/$(dirname "$rel")"
    mv "$p" "$BACKUP/$rel"
}

if [ -n "$REMOVALS" ]; then
    mkdir -p "$BACKUP"
    for d in $REMOVALS; do
        [ -e "$d" ] || continue
        backup_item "$d"
        say "removed   ${d#$ROOT/} (saved in ${BACKUP#$ROOT/})"
    done
fi

while IFS=$'\t' read -r sel module kind src dest size; do
    [ "$sel" = 1 ] || continue
    target="$TREE/$dest"
    if [ -e "$target" ]; then
        unzip -p "$ZIP" "$src" > "$TMP/one"
        if [ "$(sha256sum "$TMP/one" | awk '{print $1}')" = "$(sha256sum "$target" | awk '{print $1}')" ]; then
            continue
        fi
        if [ "$ON_CONFLICT" = "replace" ]; then
            backup_item "$target"
            say "replaced  $dest"
        else
            say "kept      $dest (already present, different content)"
            continue
        fi
    fi
    mkdir -p "$(dirname "$target")"
    unzip -p "$ZIP" "$src" > "$TMP/one"
    install -m 0644 "$TMP/one" "$target"
    got=$(stat -c%s "$target")
    [ "$got" = "$size" ] || die "size mismatch after writing $dest ($got != $size)" 6
    INSTALLED=$((INSTALLED + 1))
done < <(tail -n +2 "$TMP/plan.tsv")

# Read the APKs back: the file in the tree must be the file in the zip.
say ""
say "read-back:"
for m in $(awk -F'\t' 'NR>1 && $1==1 {print $2}' "$TMP/plan.tsv" | sort -u); do
    [ "$m" = "config" ] && continue
    src=$(zip_apk_for_module "$m")
    [ -n "$src" ] || continue
    dest=$(awk -F'\t' -v m="$m" -v s="$src" 'NR>1 && $2==m && $4==s {print $5; exit}' "$TMP/plan.tsv")
    [ -f "$TREE/$dest" ] || { warn "missing after write: $dest"; continue; }
    a=$(unzip -p "$ZIP" "$src" | sha256sum | awk '{print $1}')
    b=$(sha256sum "$TREE/$dest" | awk '{print $1}')
    [ "$a" = "$b" ] && say "  ok      $dest" || die "APK changed while copying: $dest" 6
done

say ""
say "written   : $INSTALLED file(s)"
if [ -d "$BACKUP" ]; then say "backup    : ${BACKUP#$ROOT/}"; fi
say ""
if [ "$PARTITION" = "product" ]; then
    MP=/product; CTX=product_file_contexts
else
    MP=/system_ext; CTX=system_ext_file_contexts
fi
say "next, in the build (not here):"
say "  1. rebuild the $PARTITION image with its contexts, paths unchanged:"
say "     sudo mkfs.erofs -zlz4hc --mount-point=$MP \\"
say "       --file-contexts=$TREE/etc/selinux/$CTX out/$PARTITION.img $TREE"
say "  2. after a mount, check a GApps file is labeled (u:object_r:system_file:s0):"
say "     sudo getfattr -n security.selinux --only-values /mnt/prod/priv-app/Phonesky/Phonesky.apk"
say "  3. do not add ro.control_privapp_permissions=disable."

[ -n "$REPORT" ] && cp "$LOG" "$REPORT"
exit 0
