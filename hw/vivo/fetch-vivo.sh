#!/usr/bin/env bash
# Download payload.bin from the vivo OTA by HTTP ranges, then check it.
#
# Usage:
#   bash hw/vivo/fetch-vivo.sh --ota-url URL --out DIR [options]
#
# Options:
#   --ota-url URL   the vivo OTA zip. Required.
#   --out DIR       where payload.bin and the temporary ranges go. Required.
#   --name NAME     the entry to fetch. Default: payload.bin.
#   --part NAME     after the download, rebuild this partition image with
#                   hw/vivo/extract-ota.py, into DIR/NAME.img.
#   --continue      resume an existing NAME.part from its size.
#   --sha256 HEX    expected SHA-256 of the payload. Default: the measured
#                   value of the vivo OTA of 2026-09-19.
#   --chunk SIZE    bytes per range request, default 67108864 (64 MiB).
#
# The zip is never downloaded whole: it is 13 GB and only payload.bin is
# needed. The script reads the end of the file to find the central directory,
# reads that, finds the entry, reads its local header, then fetches exactly the
# entry's bytes, in chunks, appending to NAME.part.
#
# A stored entry (compression method 0) is required: a compressed entry cannot
# be fetched by ranges, because the range does not fall on a block boundary.
# The vivo payload is stored, at offset 61 of the zip.
#
# Checked before the file is kept:
#   1. the payload header: magic CrAU, version, manifest size, signature size;
#   2. the size: the entry size and the bytes received must agree;
#   3. the SHA-256 of the finished file against --sha256;
#   4. the range support of the server: every range must come back at the
#      exact length, so a server that ignores Range is refused, not trusted.
#
# Measured on the vivo OTA of 2026-09-19 (PD2609, Android 17):
#   OTA zip        13 180 678 179 bytes
#   payload.bin    12 971 539 606 bytes, stored, at offset 61
#   header         CrAU, version 2, manifest 36 153 bytes, signature 267 bytes,
#                  data at 36 444
#   sha256         f45eab6e4d5cde6cc899faa0f1febcc0b3d7e06c1296d0c36cdd8dc87c223ca1
#
# The payload is not in the repository: it is 12.1 GiB. This script fetches it.
#
# Exit codes: 0 done, 1 a check failed, 2 bad usage, 3 a tool is missing.

set -euo pipefail

URL=""
OUT=""
NAME=payload.bin
PART=""
RESUME=0
SHA256_EXPECT="f45eab6e4d5cde6cc899faa0f1febcc0b3d7e06c1296d0c36cdd8dc87c223ca1"
CHUNK=67108864
OTA_SIZE_EXPECT=13180678179
PAYLOAD_SIZE_EXPECT=12971539606

say() { printf '%s\n' "$*"; }
warn() { printf 'AVERTISSEMENT: %s\n' "$*" >&2; }
die() { printf 'ERREUR: %s\n' "$*" >&2; exit 2; }

usage() { awk 'NR>1 && /^#/ {sub(/^# ?/, ""); print; next} NR>1 {exit}' "$0"; }

while [ $# -gt 0 ]; do
    case "$1" in
        --ota-url) URL=${2:-}; shift 2 ;;
        --out) OUT=${2:-}; shift 2 ;;
        --name) NAME=${2:-}; shift 2 ;;
        --part) PART=${2:-}; shift 2 ;;
        --continue) RESUME=1; shift ;;
        --sha256) SHA256_EXPECT=${2:-}; shift 2 ;;
        --chunk) CHUNK=${2:-}; shift 2 ;;
        -h|--help) usage; exit 0 ;;
        *) die "option inconnue: $1 (essayer --help)" ;;
    esac
done

[ -n "$URL" ] || die "--ota-url est obligatoire"
[ -n "$OUT" ] || die "--out est obligatoire"
case "$CHUNK" in
    ''|*[!0-9]*) die "--chunk attend un nombre d'octets" ;;
esac
[ "$CHUNK" -ge 4096 ] || die "--chunk doit valoir au moins 4096 octets"

for tool in curl python3 sha256sum stat; do
    command -v "$tool" >/dev/null 2>&1 || {
        printf 'ERREUR: %s est absent.\n' "$tool" >&2
        exit 3
    }
done

HERE=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$OUT" || die "impossible de créer $OUT"
WORK="$OUT/.fetch-vivo"
mkdir -p "$WORK" || die "impossible de créer $WORK"
PART_FILE="$OUT/$NAME.part"
FINAL="$OUT/$NAME"

# ------------------------------------------------------------------ zi p helper
# One Python block, three modes, all on local files:
#   locate  TAIL_FILE TOTAL      -> "cd OFFSET SIZE" or "zip64 OFFSET"
#   entry   CD_FILE NAME         -> "LOCAL_OFFSET SIZE METHOD NAME"
#   local   HEADER_FILE NAME     -> "DATA_OFFSET_IN_LOCAL_HEADER"
#   zip64   RECORD_FILE          -> "cd OFFSET SIZE"
#   payload FILE                 -> header fields of the payload
py_zip() {
    python3 - "$@" <<'PY'
import struct
import sys


def u2(buf, off):
    return struct.unpack_from("<H", buf, off)[0]


def u4(buf, off):
    return struct.unpack_from("<I", buf, off)[0]


def u8(buf, off):
    return struct.unpack_from("<Q", buf, off)[0]


def zip64_sizes(extra, usize, csize, loff):
    off = 0
    while off + 4 <= len(extra):
        tag = u2(extra, off)
        size = u2(extra, off + 2)
        if tag == 1:
            body = extra[off + 4:off + 4 + size]
            pos = 0
            if usize == 0xFFFFFFFF and pos + 8 <= len(body):
                usize = u8(body, pos)
                pos += 8
            if csize == 0xFFFFFFFF and pos + 8 <= len(body):
                csize = u8(body, pos)
                pos += 8
            if loff == 0xFFFFFFFF and pos + 8 <= len(body):
                loff = u8(body, pos)
            return usize, csize, loff
        off += 4 + size
    return usize, csize, loff


mode = sys.argv[1]

if mode == "locate":
    block = open(sys.argv[2], "rb").read()
    pos = block.rfind(b"PK\x05\x06")
    if pos < 0 or pos + 22 > len(block):
        sys.exit("pas d'enregistrement EOCD à la fin du fichier: ce n'est pas un zip")
    cd_size = u4(block, pos + 12)
    cd_off = u4(block, pos + 16)
    if cd_off != 0xFFFFFFFF and cd_size != 0xFFFFFFFF:
        print("cd %d %d" % (cd_off, cd_size))
        sys.exit(0)
    loc = block.rfind(b"PK\x06\x07", 0, pos)
    if loc < 0:
        sys.exit("zip64: le localisateur EOCD zip64 est absent")
    z_off = u8(block, loc + 8)
    print("zip64 %d" % z_off)

elif mode == "zip64":
    record = open(sys.argv[2], "rb").read()
    if record[:4] != b"PK\x06\x06":
        sys.exit("zip64: l'enregistrement EOCD zip64 est absent à cet offset")
    print("cd %d %d" % (u8(record, 48), u8(record, 40)))

elif mode == "entry":
    cd = open(sys.argv[2], "rb").read()
    want = sys.argv[3]
    off = 0
    while off + 46 <= len(cd) and cd[off:off + 4] == b"PK\x01\x02":
        method = u2(cd, off + 10)
        csize = u4(cd, off + 20)
        usize = u4(cd, off + 24)
        nlen = u2(cd, off + 28)
        elen = u2(cd, off + 30)
        clen = u2(cd, off + 32)
        loff = u4(cd, off + 42)
        name = cd[off + 46:off + 46 + nlen].decode("utf-8", "replace")
        extra = cd[off + 46 + nlen:off + 46 + nlen + elen]
        if 0xFFFFFFFF in (csize, usize, loff):
            usize, csize, loff = zip64_sizes(extra, usize, csize, loff)
        if name == want:
            print("%d %d %d %s" % (loff, csize, method, name))
            sys.exit(0)
        off += 46 + nlen + elen + clen
    sys.exit("entrée %s absente du répertoire central" % want)

elif mode == "local":
    head = open(sys.argv[2], "rb").read()
    want = sys.argv[3]
    if head[:4] != b"PK\x03\x04":
        sys.exit("pas d'en-tête local à cet offset")
    nlen = u2(head, 26)
    elen = u2(head, 28)
    name = head[30:30 + nlen].decode("utf-8", "replace")
    if name != want:
        sys.exit("l'en-tête local nomme %r, pas %r" % (name, want))
    print(30 + nlen + elen)

elif mode == "payload":
    head = open(sys.argv[2], "rb").read(24)
    if len(head) < 24:
        sys.exit("payload trop court pour son en-tête")
    magic = head[:4]
    version = struct.unpack_from(">Q", head, 4)[0]
    manifest = struct.unpack_from(">Q", head, 12)[0]
    signature = struct.unpack_from(">I", head, 20)[0]
    print("%s %d %d %d %d" % (magic.decode("latin-1"), version, manifest,
                              signature, 24 + manifest + signature))

else:
    sys.exit("mode inconnu: %s" % mode)
PY
}

# --------------------------------------------------------------- HTTP ranges
# Fetch [start, end) into dest. The length must come back exact: a server that
# ignores Range answers 200 and the whole file, which is refused here.
range_get() {
    local start=$1 end=$2 dest=$3 want=$(( $2 - $1 )) got=""
    got=$(curl -fsSL --retry 3 --retry-delay 2 -r "${start}-$((end - 1))" \
              -o "$dest" -w '%{size_download}' "$URL" 2>/dev/null) || return 1
    [ "$got" = "$want" ] || {
        if [ "$got" -gt "$want" ]; then
            warn "plage $start-$((end - 1)): $got octets reçus, $want attendus."
            warn "Le serveur a répondu le fichier entier (HTTP 200): il ignore Range."
            warn "Un tel serveur ne permet pas de télécharger par plages."
        else
            warn "plage $start-$((end - 1)): $got octets reçus, $want attendus"
        fi
        return 1
    }
    return 0
}

say "OTA:   $URL"
TOTAL=""
TOTAL=$(curl -fsSLI --retry 3 --retry-delay 2 "$URL" 2>/dev/null \
        | tr -d '\r' \
        | awk 'tolower($1) == "content-length:" {n = $2} END {print n}') || true
[ -n "$TOTAL" ] || die "le serveur ne donne pas Content-Length: pas de plage possible"
case "$TOTAL" in ''|*[!0-9]*) die "Content-Length illisible: $TOTAL" ;; esac
say "taille: $TOTAL octets"
[ "$TOTAL" = "$OTA_SIZE_EXPECT" ] || \
    warn "taille $TOTAL au lieu de $OTA_SIZE_EXPECT: autre version de l'OTA ?"

# --------------------------------------------------- central directory
SAY_TAIL=$(mktemp -p "$WORK" tail.XXXXXX) || die "mktemp a échoué"
TAIL_LEN=131072
[ "$TOTAL" -lt "$TAIL_LEN" ] && TAIL_LEN=$TOTAL
range_get $((TOTAL - TAIL_LEN)) "$TOTAL" "$SAY_TAIL" || \
    die "le serveur ne répond pas aux requêtes Range (ou la fin du zip est illisible)"
LOC=$(py_zip locate "$SAY_TAIL" "$TOTAL") || die "lecture de la fin du zip impossible"
rm -f "$SAY_TAIL"

if [ "${LOC%% *}" = "zip64" ]; then
    ZOFF=${LOC#zip64 }
    ZREC="$WORK/zip64.bin"
    range_get "$ZOFF" $((ZOFF + 56)) "$ZREC" || die "lecture de l'enregistrement zip64 impossible"
    LOC=$(py_zip zip64 "$ZREC") || die "enregistrement zip64 illisible"
fi
CD_OFF=${LOC#cd }
CD_SIZE=${CD_OFF#* }
CD_OFF=${CD_OFF%% *}
say "répertoire central: $CD_OFF + $CD_SIZE octets"

CD_FILE="$WORK/central-directory.bin"
range_get "$CD_OFF" $((CD_OFF + CD_SIZE)) "$CD_FILE" || \
    die "répertoire central illisible. Si l'avertissement ci-dessus parle du
  fichier entier, le serveur ignore Range et aucune plage n'est fiable."
ENTRY=$(py_zip entry "$CD_FILE" "$NAME") || die "$NAME est absent de l'OTA"
LOCAL_OFF=${ENTRY%% *}
rest=${ENTRY#* }
ENTRY_SIZE=${rest%% *}
rest=${rest#* }
METHOD=${rest%% *}
say "entrée:   $NAME, $ENTRY_SIZE octets, méthode $METHOD, offset local $LOCAL_OFF"

[ "$METHOD" = "0" ] || die "l'entrée $NAME est compressée (méthode $METHOD).
  Une entrée compressée ne se télécharge pas par plages: le début de la plage
  ne tombe pas sur un bloc. Extraire le zip entier, ou demander une OTA dont
  payload.bin est stocké."
[ "$ENTRY_SIZE" = "$PAYLOAD_SIZE_EXPECT" ] || \
    warn "taille du payload $ENTRY_SIZE au lieu de $PAYLOAD_SIZE_EXPECT"

LH="$WORK/local-header.bin"
range_get "$LOCAL_OFF" $((LOCAL_OFF + 4096)) "$LH" || die "en-tête local illisible"
DATA_IN_LH=$(py_zip local "$LH" "$NAME") || die "en-tête local illisible"
DATA_OFF=$((LOCAL_OFF + DATA_IN_LH))
rm -f "$LH" "$CD_FILE"
say "données:  offset $DATA_OFF, $ENTRY_SIZE octets"

# ------------------------------------------------------------------ download
HAVE=0
if [ -f "$PART_FILE" ]; then
    HAVE=$(stat -c '%s' "$PART_FILE")
    if [ "$RESUME" = "1" ]; then
        say "reprise:  $HAVE octets déjà présents"
        [ "$HAVE" -le "$ENTRY_SIZE" ] || die "$PART_FILE fait $HAVE octets, plus que l'entrée"
    else
        say "reprise:  $PART_FILE supprimé (ajouter --continue pour reprendre)"
        rm -f "$PART_FILE"
        HAVE=0
    fi
fi
: >> "$PART_FILE"

CHUNK_FILE="$WORK/chunk.bin"
while [ "$HAVE" -lt "$ENTRY_SIZE" ]; do
    END=$((HAVE + CHUNK))
    [ "$END" -gt "$ENTRY_SIZE" ] && END=$ENTRY_SIZE
    range_get $((DATA_OFF + HAVE)) $((DATA_OFF + END)) "$CHUNK_FILE" || \
        die "plage $HAVE-$END échouée. Relancer avec --continue."
    cat "$CHUNK_FILE" >> "$PART_FILE" || die "écriture dans $PART_FILE impossible"
    HAVE=$END
    printf '  %s / %s octets (%s%%)\n' "$HAVE" "$ENTRY_SIZE" \
        "$((HAVE * 100 / ENTRY_SIZE))"
done
rm -f "$CHUNK_FILE"

# --------------------------------------------------------------- checks
GOT_SIZE=$(stat -c '%s' "$PART_FILE")
[ "$GOT_SIZE" = "$ENTRY_SIZE" ] || die "$PART_FILE fait $GOT_SIZE octets, $ENTRY_SIZE attendus"

HEADER=$(py_zip payload "$PART_FILE") || die "en-tête payload illisible: fichier incomplet ?"
set -- $HEADER
MAGIC=$1
VERSION=$2
MANIFEST=$3
SIGNATURE=$4
DATA_AT=$5
say "en-tête:  $MAGIC version $VERSION, manifeste $MANIFEST octets, signature $SIGNATURE octets, données à $DATA_AT"
[ "$MAGIC" = "CrAU" ] || die "magie $MAGIC au lieu de CrAU: ce n'est pas un payload A/B"
[ "$VERSION" = "2" ] || warn "version $VERSION du payload au lieu de 2"
[ "$MANIFEST" = "36153" ] && [ "$SIGNATURE" = "267" ] && [ "$DATA_AT" = "36444" ] || \
    warn "manifeste/signature différents des valeurs mesurées (36 153 / 267 / 36 444)"

GOT_SHA=$(sha256sum "$PART_FILE" | cut -d' ' -f1)
say "sha256:   $GOT_SHA"
say "attendu:  $SHA256_EXPECT"
if [ "$GOT_SHA" != "$SHA256_EXPECT" ]; then
    printf 'ERREUR: empreinte différente. Le fichier est gardé sous %s pour inspection.\n' \
        "$PART_FILE" >&2
    exit 1
fi

mv -f "$PART_FILE" "$FINAL" || die "impossible de renommer $PART_FILE"
say "écrit:    $FINAL"

if [ -n "$PART" ]; then
    IMAGE="$OUT/$PART.img"
    say
    say "partition $PART -> $IMAGE"
    python3 "$HERE/extract-ota.py" --payload "$FINAL" --partition "$PART" --out "$IMAGE" || {
        printf 'ERREUR: extraction de %s échouée.\n' "$PART" >&2
        exit 1
    }
fi

say
say "FETCH-VIVO: OK - $FINAL, $ENTRY_SIZE octets, sha256 vérifié"
