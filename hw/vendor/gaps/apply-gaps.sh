#!/usr/bin/env bash
# apply-gaps.sh - carry out boot-services.tsv on a vendor tree or a vendor image.
#
# The list, not this script, decides: one line per required matrix entry, the
# action (serve, replace, remove), the version for a replacement, and the
# reason with the file it comes from. This script only writes what the list
# says, and writes nothing else.
#
#   ./apply-gaps.sh --check  --tree <vendor tree>       read only, exit 3 if a change is needed
#   ./apply-gaps.sh --apply  --tree <vendor tree>       write, keep <matrix>.orig, write the state
#   ./apply-gaps.sh --revert --tree <vendor tree>       put the original back, check its sha256
#
#   ./apply-gaps.sh --check  --vendor-img vendor.img    read the matrix out of the image
#   ./apply-gaps.sh --apply  --vendor-img vendor.img --out <dir>
#                                                      write the matrix to <dir>: an erofs image
#                                                      is not writable in place
#
#   --system-img IMG     optional, repeatable. Every "serve" line is then checked
#                        against the manifests of that image, and a line the
#                        image does not serve is reported as a failure.
#
# Exit codes: 0 nothing to do or done, 1 usage or file error, 2 verification
# failed, 3 a change is needed (--check only).
#
# It is idempotent: a second --apply writes nothing and says so.
#
# Run it from the repository root:
#   bash hw/vendor/gaps/apply-gaps.sh --check --tree work/vendor/root
set -eu

here=$(cd "$(dirname "$0")" && pwd)
export GAPS_DIR="$here"

exec python3 - "$@" <<'PY'
import hashlib
import json
import os
import re
import shutil
import sys
import tempfile

GAPS = os.environ["GAPS_DIR"]
sys.path.insert(0, GAPS)

import importlib.util


def load(name, filename):
    spec = importlib.util.spec_from_file_location(name, os.path.join(GAPS, filename))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


serve = load("serve_required", "serve-required.py")
vm = serve.vm

MATRIX_REL = "etc/vintf/compatibility_matrix.xml"
LABEL = re.compile(r"^([\w.]+)@([\d.]+)::(\w+)/(.+)$")

USAGE = """usage: apply-gaps.sh --check|--apply|--revert
                       --tree DIR | --vendor-img IMG [--out DIR]
                       [--system-img IMG ...] [--data FILE]

  --check       read only (default), exit 3 when a change is needed
  --apply       write the matrix, keep <matrix>.orig, write <matrix>.boot-services.json
  --revert      put <matrix>.orig back and verify its sha256
  --tree DIR    extracted vendor tree, the matrix is DIR/etc/vintf/compatibility_matrix.xml
  --vendor-img  erofs vendor image, the matrix is read from it
  --out DIR     with --vendor-img --apply: where the patched matrix is written
  --system-img  erofs system image, repeatable: checks every "serve" line
  --data FILE   the list, default hw/vendor/gaps/boot-services.tsv"""


def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as fh:
        for chunk in iter(lambda: fh.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def complain(msg, code=1):
    print("ERROR: %s" % msg)
    sys.exit(code)


def read_rows(path):
    rows = []
    try:
        with open(path, "r", encoding="utf-8") as fh:
            lines = fh.readlines()
    except OSError as exc:
        complain("liste illisible: %s" % exc)
    for number, line in enumerate(lines, 1):
        text = line.rstrip("\n")
        if not text.strip() or text.lstrip().startswith("#"):
            continue
        parts = text.split("\t")
        if len(parts) < 4:
            complain("%s:%d: 4 colonnes attendues (action, entree, version, raison)"
                     % (path, number))
        action, entry, version, reason = parts[0].strip(), parts[1].strip(), \
            parts[2].strip(), parts[3].strip()
        if action not in ("serve", "replace", "remove"):
            complain("%s:%d: action inconnue %r" % (path, number, action))
        m = LABEL.match(entry)
        if not m:
            complain("%s:%d: entree illisible %r" % (path, number, entry))
        if action == "replace" and not re.fullmatch(r"\d+\.\d+", version):
            complain("%s:%d: version attendue pour replace, %r" % (path, number, version))
        rows.append({"action": action, "label": entry,
                     "key": (m.group(1), m.group(3), m.group(4)),
                     "version": version, "reason": reason})
    if not rows:
        complain("%s: aucune ligne" % path)
    return rows


def system_offers(paths):
    """Offers declared by the manifests of the system images."""
    tmp = tempfile.mkdtemp(prefix="apply-gaps-sys-")
    manifests = []
    for path in paths:
        image = serve.ErofsImage(path)
        for rel in ("etc/vintf/manifest.xml", "system/etc/vintf/manifest.xml"):
            try:
                ino = image.lookup(rel)
            except (FileNotFoundError, ValueError):
                continue
            folder = os.path.join(tmp, "%d-%s" % (len(manifests),
                                                 rel.replace("/", "_")))
            os.makedirs(folder, exist_ok=True)
            out = os.path.join(folder, "manifest.xml")
            with open(out, "wb") as fh:
                fh.write(image.readfile(ino))
            manifests.append(out)
            try:
                sub = image.dirents(image.lookup(os.path.dirname(rel) + "/manifest"))
            except (FileNotFoundError, ValueError):
                sub = []
            if sub:
                os.makedirs(os.path.join(folder, "manifest"), exist_ok=True)
                for name, nid, _ftype in sub:
                    if not name.endswith(".xml"):
                        continue
                    with open(os.path.join(folder, "manifest", name), "wb") as fh:
                        fh.write(image.readfile(image.inode_at(nid)))
        image.close()
    if not manifests:
        complain("les images systeme ne contiennent aucun manifeste")
    offers, _files = vm.filter_manifest_levels(manifests, None)
    return offers


def main():
    tree = vendor_img = out = None
    system_imgs = []
    data = os.path.join(GAPS, "boot-services.tsv")
    action = "check"
    argv = sys.argv[1:]
    i = 0
    while i < len(argv):
        a = argv[i]
        if a in ("--check", "--apply", "--revert"):
            action = a[2:]
        elif a in ("--tree", "--vendor-img", "--out", "--data", "--system-img"):
            if i + 1 >= len(argv):
                complain("%s veut une valeur" % a)
            value = argv[i + 1]
            i += 1
            if a == "--tree":
                tree = value
            elif a == "--vendor-img":
                vendor_img = value
            elif a == "--out":
                out = value
            elif a == "--data":
                data = value
            else:
                system_imgs.append(value)
        elif a in ("-h", "--help"):
            print(USAGE)
            return 0
        else:
            complain("option inconnue: %s\n\n%s" % (a, USAGE))
        i += 1

    if bool(tree) == bool(vendor_img):
        complain("--tree ou --vendor-img, un seul\n\n%s" % USAGE)
    if action == "apply" and vendor_img and not out:
        complain("--apply sur une image ecrit dans un dossier: donnez --out DIR")

    rows = read_rows(data)
    plan = {row["key"]: row for row in rows}

    tmp = None
    image = None
    if tree:
        matrix = os.path.join(tree, MATRIX_REL)
        if not os.path.exists(matrix):
            complain("%s introuvable: %s n'est pas un arbre vendor" % (matrix, tree))
    else:
        image = serve.ErofsImage(vendor_img)
        try:
            raw = image.readfile(image.lookup(MATRIX_REL))
        except (FileNotFoundError, ValueError) as exc:
            complain("matrice illisible dans %s: %s" % (vendor_img, exc))
        tmp = tempfile.mkdtemp(prefix="apply-gaps-")
        matrix = os.path.join(tmp, "compatibility_matrix.xml")
        with open(matrix, "wb") as fh:
            fh.write(raw)

    if action == "revert":
        if not tree:
            complain("--revert demande --tree")
        orig = matrix + ".orig"
        if not os.path.exists(orig):
            complain("pas de sauvegarde: %s" % orig)
        shutil.copy2(orig, matrix)
        got = sha256(matrix)
        want = got
        state_path = matrix + ".boot-services.json"
        if os.path.exists(state_path):
            try:
                with open(state_path, "r", encoding="utf-8") as fh:
                    want = json.load(fh).get("sha256_before", got)
            except (OSError, ValueError):
                want = got
        print("REVERT %s" % matrix)
        print("  sha256 %s" % got)
        if got != want:
            print("VERIFY FAILED: attendu %s" % want)
            return 2
        print("VERIFY OK")
        return 0

    with open(matrix, "r", encoding="utf-8") as fh:
        text = fh.read()
    before_sha = sha256(matrix)
    lines = text.splitlines(True)
    present = {}
    for entry in serve.entries_of(matrix):
        present[(entry.name, entry.interface, entry.instance)] = entry

    # A "remove" line whose entry is already gone is the normal state after a
    # first run: that is what makes the script idempotent. A "serve" or
    # "replace" line must still find its entry, or the list and the matrix have
    # drifted apart.
    missing = [row for key, row in plan.items()
               if key not in present and row["action"] != "remove"]
    if missing:
        for row in missing:
            print("ERREUR  la matrice ne contient pas %s" % row["label"])
        complain("%d ligne(s) de la liste ne correspondent a aucune entree de la matrice\n"
                 "        le fichier n'est pas touche" % len(missing))
    gone = [row["label"] for key, row in plan.items()
            if key not in present and row["action"] == "remove"]

    # one pass to decide, one pass to write: the blocks keep their order
    ops = {}
    for start, end, block in serve.hal_blocks(lines):
        for entry in serve.block_entries(block):
            key = (entry.name, entry.interface, entry.instance)
            row = plan.get(key)
            if not row or row["action"] == "serve":
                continue
            if row["action"] == "remove":
                ops[start] = ("remove", end, None, row)
                continue
            current = "%d.%d" % (entry.versions[0][0], entry.versions[0][1]) \
                if entry.versions else ""
            if current == row["version"]:
                continue                    # already at the wanted version
            try:
                ops[start] = ("replace", end,
                              serve.set_version(block, row["version"]), row)
            except ValueError as exc:
                complain("%s: %s" % (row["label"], exc), 2)

    kept = []
    i = 0
    while i < len(lines):
        if i in ops:
            kind, end, new_text, row = ops[i]
            if kind == "replace":
                kept.append(new_text)
            elif kept and not kept[-1].strip() and end + 1 < len(lines) \
                    and not lines[end + 1].strip():
                i += 1                      # drop the blank line the block leaves
            i = end + 1
            continue
        kept.append(lines[i])
        i += 1
    after = "".join(kept)

    changes = [ops[k] for k in sorted(ops)]
    checked = 0
    if system_imgs:
        offers = system_offers(system_imgs)
        for row in rows:
            if row["action"] != "serve":
                continue
            entry = present[row["key"]]
            checked += 1
            if not any(vm.satisfies(entry, off) for off in offers):
                print("ERREUR  %s est marquee serve, l'image systeme ne l'offre pas"
                      % row["label"])
                return 2

    print("liste      %s (%d lignes)" % (data, len(rows)))
    print("matrice    %s" % matrix)
    for label in gone:
        print("  deja     %s" % label)
    for kind, _end, _new, row in changes:
        print("  %-8s %s" % ("retirer" if kind == "remove" else "version",
                             row["label"]))
    if checked:
        print("verifie    %d ligne(s) serve contre %d image(s) systeme: offertes"
              % (checked, len(system_imgs)))

    if after == text:
        print("\nRIEN A CHANGER la matrice correspond deja a la liste")
        return 0
    if action == "check":
        print("\nA CHANGER %d entree(s) sur %d requises"
              % (len(changes), len(present)))
        return 3

    if tree:
        if not os.path.exists(matrix + ".orig"):
            shutil.copy2(matrix, matrix + ".orig")
        with open(matrix, "w", encoding="utf-8") as fh:
            fh.write(after)
    else:
        os.makedirs(out, exist_ok=True)
        target = os.path.join(out, "compatibility_matrix.xml")
        with open(target, "w", encoding="utf-8") as fh:
            fh.write(after)
        matrix = target

    after_sha = sha256(matrix)
    state = {
        "script": "apply-gaps.sh",
        "list": os.path.abspath(data),
        "matrix": os.path.abspath(matrix),
        "sha256_before": before_sha,
        "sha256_after": after_sha,
        "removed": [row["label"] for kind, _e, _n, row in changes if kind == "remove"],
        "replaced": [row["label"] for kind, _e, _n, row in changes if kind == "replace"],
        "served": [row["label"] for row in rows if row["action"] == "serve"],
        "reasons": {row["label"]: row["reason"] for row in rows},
    }
    state_path = matrix + ".boot-services.json"
    with open(state_path, "w", encoding="utf-8") as fh:
        json.dump(state, fh, indent=2, ensure_ascii=False)
        fh.write("\n")

    print("\nECRIT %s" % matrix)
    if tree:
        print("  sauvegarde  %s" % (matrix + ".orig"))
    print("  etat        %s" % state_path)
    print("  sha256      %s -> %s" % (before_sha[:16], after_sha[:16]))
    print("  entrees     %d -> %d (%d retiree(s), %d remplacee(s))"
          % (len(present), len(serve.entries_of(matrix)),
             sum(1 for c in changes if c[0] == "remove"),
             sum(1 for c in changes if c[0] == "replace")))
    if not tree:
        print("  l'image %s n'est pas modifiee: reconstruisez-la avec cette matrice"
              % vendor_img)
    print("VERIFY OK")
    return 0


sys.exit(main())
PY
