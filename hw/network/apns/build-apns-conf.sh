#!/usr/bin/env bash
# Build the APN file that goes into the image, so the French APNs exist at the
# very first boot.
#
# TelephonyProvider reads apns-conf.xml once, when it creates its database on
# the first boot. A file added later is ignored until the database is reset.
# That is why this runs before the images are built, not after.
#
# Usage:
#   ./build-apns-conf.sh --base <apns-conf.xml> [--out <file>] [--apply]
#   ./build-apns-conf.sh --standalone <file> [--apply]
#   ./build-apns-conf.sh --check <apns-conf.xml>
#
#   --base FILE        the apns-conf.xml already in the tree
#                      (product/etc/apns-conf.xml, else system/etc/apns-conf.xml)
#   --out FILE         write the result here instead of over --base
#   --standalone FILE  write a complete file from apns-fr.xml alone. Loses the
#                      roaming APNs: only for a test, not for the image
#   --apply            write. Without it, everything is checked and nothing is
#                      written
#   --check FILE       report which French APNs the file already has
#
# Merge rule: blocks whose carrier name starts with "FR-" are removed, then the
# blocks of apns-fr.xml are inserted before </apns>. Everything else stays, so
# the roaming APNs and the other countries survive.
#
# Exit code: 0 ok, 1 a check failed, 2 a usage or file error.

set -euo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
FRAG="$HERE/apns-fr.xml"

MODE=""
BASE=""
OUT=""
APPLY=0

while [ $# -gt 0 ]; do
    case "$1" in
        # `shift 2` with one argument left made bash exit 1 with no message,
        # so an option that lost its file said nothing at all.
        --base) MODE=merge; BASE=${2:-}; shift; if [ $# -gt 0 ]; then shift; fi ;;
        --out) OUT=${2:-}; shift; if [ $# -gt 0 ]; then shift; fi ;;
        --standalone) MODE=standalone; OUT=${2:-}; shift; if [ $# -gt 0 ]; then shift; fi ;;
        --check) MODE=check; BASE=${2:-}; shift; if [ $# -gt 0 ]; then shift; fi ;;
        --apply) APPLY=1; shift ;;
        -h|--help) sed -n '2,29p' "$0"; exit 0 ;;
        *) echo "erreur: option inconnue: $1" >&2; exit 2 ;;
    esac
done

[ -n "$MODE" ] || { echo "erreur: --base, --standalone ou --check est requis" >&2; exit 2; }
[ -f "$FRAG" ] || { echo "erreur: $FRAG introuvable" >&2; exit 2; }

# The file each mode works on. Without this test --check fell into python3 with
# an empty path and exited 1 without a word: name what is missing instead.
case "$MODE" in
    check)
        [ -n "$BASE" ] || {
            echo "erreur: --check demande le fichier apns-conf.xml a examiner" >&2
            echo "usage: $0 --check <apns-conf.xml>" >&2
            exit 2
        }
        ;;
    merge)
        [ -n "$BASE" ] || {
            echo "erreur: --base demande le fichier apns-conf.xml de la tree" >&2
            echo "usage: $0 --base <apns-conf.xml> [--out <file>] [--apply]" >&2
            exit 2
        }
        ;;
    standalone)
        [ -n "$OUT" ] || {
            echo "erreur: --standalone demande un chemin de sortie" >&2
            echo "usage: $0 --standalone <file> [--apply]" >&2
            exit 2
        }
        ;;
esac

exec python3 - "$MODE" "$BASE" "$OUT" "$APPLY" "$FRAG" <<'PY'
import re
import sys
import shutil
from pathlib import Path
import xml.etree.ElementTree as ET

mode, base_s, out_s, apply_s, frag_s = sys.argv[1:6]
apply = apply_s == "1"
frag_path = Path(frag_s)
base = Path(base_s) if base_s else None
out = Path(out_s) if out_s else None

BLOCK = re.compile(r"<apn\b[^>]*?/>", re.S)
ATTR = re.compile(r'(\w+)="([^"]*)"')


def blocks(text):
    return BLOCK.findall(text)


def attrs(block):
    return dict(ATTR.findall(block))


def compact(block):
    # One <apn> per line, attributes kept as written.
    return re.sub(r"\s+", " ", block).strip()


def fr_blocks(text):
    out = []
    for b in blocks(text):
        a = attrs(b)
        if a.get("carrier", "").startswith("FR-"):
            out.append(b)
    return out


def key(block):
    a = attrs(block)
    return (a.get("mcc", ""), a.get("mnc", ""), a.get("apn", ""), a.get("type", ""))


def parse(path):
    text = path.read_text(encoding="utf-8", errors="replace")
    try:
        ET.fromstring(text)
    except ET.ParseError as e:
        sys.exit(f"erreur: {path} n'est pas du XML valide: {e}")
    if "</apns>" not in text:
        sys.exit(f"erreur: {path} n'a pas de balise </apns>")
    return text


frag_text = parse(frag_path)
frag_own = fr_blocks(frag_text)
if not frag_own:
    sys.exit(f"erreur: aucun bloc FR- dans {frag_path}")
# Keep the comments of each block? No: only the <apn> elements are merged, the
# fragment keeps the comments that document the sources.
frag_lines = []
seen = set()
for b in frag_own:
    k = key(b)
    if k in seen:
        sys.exit(f"erreur: bloc en double dans {frag_path}: {k}")
    seen.add(k)
    frag_lines.append(compact(b))

print(f"fragment : {len(frag_lines)} APN français dans {frag_path.name}")

if mode == "check":
    text = parse(base)
    have = {key(b) for b in fr_blocks(text)}
    missing = [l for l in frag_lines if key(l) not in have]
    extra = have - {key(l) for l in frag_lines}
    print(f"fichier  : {base}")
    print(f"présents : {len(have & {key(l) for l in frag_lines})} sur {len(frag_lines)}")
    if missing:
        print("manquants:")
        for l in missing:
            a = attrs(l)
            print(f"  - {a.get('mcc')}-{a.get('mnc')} {a.get('apn')} ({a.get('type')})")
    if extra:
        print("en trop (blocs FR- qui ne sont pas dans le fragment):")
        for k in sorted(extra):
            print(f"  - {k[0]}-{k[1]} {k[2]} ({k[3]})")
    sys.exit(0 if not missing else 1)

if mode == "standalone":
    if not out:
        sys.exit("erreur: --standalone demande un chemin de sortie")
    lines = [
        '<?xml version="1.0" encoding="utf-8"?>',
        "<!-- Built from hw/network/apns/apns-fr.xml by build-apns-conf.sh.",
        "     French APNs only. Roaming APNs are absent: test file, not the image. -->",
        '<apns version="8">',
        "",
    ]
    lines += ["    " + l for l in frag_lines]
    lines += ["", "</apns>", ""]
    text = "\n".join(lines)
    ET.fromstring(text)
    print(f"sortie   : {out} ({len(frag_lines)} APN)")
    if apply:
        Path(out).parent.mkdir(parents=True, exist_ok=True)
        Path(out).write_text(text, encoding="utf-8")
        print("écrit.")
    else:
        print("simulation: rien écrit. Ajouter --apply.")
    sys.exit(0)

# ------------------------------------------------------------------ merge
if base is None or not base.is_file():
    sys.exit(f"erreur: {base} introuvable")
original = parse(base)
kept = []
removed = 0
for b in blocks(original):
    if attrs(b).get("carrier", "").startswith("FR-"):
        removed += 1
    else:
        kept.append(b)

# Rebuild by cutting the old FR- blocks out of the original text, then inserting
# the new ones. A full re-serialisation would reorder the file and lose the
# comments of the vendor file.
text = original
for b in fr_blocks(original):
    text = text.replace(b, "")
before = text.split("</apns>")[0].rstrip()
after = "</apns>"
insert = "\n".join("    " + l for l in frag_lines)
text = before + "\n\n" + insert + "\n\n" + after + text.split("</apns>", 1)[1]

# The merge must not change any block that is not ours.
new_blocks = [compact(b) for b in blocks(text) if not attrs(b).get("carrier", "").startswith("FR-")]
old_blocks = [compact(b) for b in blocks(original) if not attrs(b).get("carrier", "").startswith("FR-")]
if new_blocks != old_blocks:
    sys.exit("erreur: la fusion a modifié un bloc étranger. Rien n'a été écrit.")
try:
    ET.fromstring(text)
except ET.ParseError as e:
    sys.exit(f"erreur: le résultat n'est pas du XML valide: {e}")

# Warn about data APNs already in the file for the same network. The framework
# takes the user's choice, else the first match: an old vivo APN can win over
# ours, and that failure looks like "data connected but no internet".
others = {}
for b in blocks(text):
    a = attrs(b)
    if a.get("carrier", "").startswith("FR-") or a.get("mcc") != "208":
        continue
    t = a.get("type", "")
    if "default" in t or t == "":
        others.setdefault((a.get("mcc"), a.get("mnc")), []).append(a.get("carrier", "?"))
if others:
    print("attention: le fichier contient déjà des APN data pour ces réseaux:")
    for k in sorted(others):
        names = ", ".join(others[k][:3])
        more = "…" if len(others[k]) > 3 else ""
        print(f"  - {k[0]}-{k[1]}: {names}{more}")
    print("  le framework prend l'APN choisi par l'utilisateur, sinon le premier.")
    print("  vérifier sur l'appareil, docs/NETWORK.md section 1.5.")

target = out if out else base
print(f"base     : {base} ({len(old_blocks)} blocs hors FR-, {removed} bloc(s) FR- remplacé(s))")
print(f"résultat : {target} ({len(new_blocks) + len(frag_lines)} blocs)")
for l in frag_lines:
    a = attrs(l)
    print(f"  + {a.get('mcc')}-{a.get('mnc')} {a.get('carrier')} apn={a.get('apn')} type={a.get('type')}")

if not apply:
    print("simulation: rien écrit. Ajouter --apply.")
    sys.exit(0)

if out and out.resolve() == base.resolve():
    target = base
    bak = base.with_suffix(base.suffix + ".orig")
    if not bak.exists():
        shutil.copy2(base, bak)
        print(f"sauvegarde: {bak}")
tmp = target.with_suffix(target.suffix + ".tmp")
tmp.write_text(text, encoding="utf-8")
tmp.replace(target)
print("écrit.")
print("prochaine étape: reconstruire product (ou system) et flasher. L'APN n'est")
print("lu qu'au premier démarrage; si le téléphone a déjà démarré, voir")
print("docs/NETWORK.md section 1.5 pour réinitialiser la base téléphonie.")
PY
