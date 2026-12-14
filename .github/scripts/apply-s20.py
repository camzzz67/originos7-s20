#!/usr/bin/env python3
"""Insert section 20 into docs/BOOT-DIAG.md from its four carrier parts."""
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
docs = os.path.join(ROOT, "docs")
diag_path = os.path.join(docs, "BOOT-DIAG.md")
parts = ["a", "b", "c", "d"]

body = ""
for p in parts:
    with open(os.path.join(docs, "boot-section-20-%s.md" % p), encoding="utf-8") as f:
        body += f.read()

with open(diag_path, encoding="utf-8") as f:
    diag = f.read()

if "## 20. The two camera fixes" in diag:
    print("section 20 already present")
    sys.exit(0)

anchor = "## Voir aussi"
if anchor not in diag:
    print("anchor not found")
    sys.exit(1)

i = diag.index(anchor)
with open(diag_path, "w", encoding="utf-8") as f:
    f.write(diag[:i] + body.rstrip() + "\n\n" + diag[i:])

for p in parts:
    os.remove(os.path.join(docs, "boot-section-20-%s.md" % p))

print("section 20 in place, carriers removed")
