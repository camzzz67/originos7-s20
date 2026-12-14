#!/usr/bin/env python3
"""Insert section 19 into docs/BOOT-DIAG.md from its six carrier parts.
Run by .github/workflows/s19-apply.yml; leaves no carrier behind."""
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
docs = os.path.join(ROOT, "docs")
diag_path = os.path.join(docs, "BOOT-DIAG.md")
parts = ["a", "b", "c", "d", "e", "f"]

body = ""
for p in parts:
    path = os.path.join(docs, "boot-section-19-%s.md" % p)
    with open(path, encoding="utf-8") as f:
        body += f.read()

with open(diag_path, encoding="utf-8") as f:
    diag = f.read()

head = "## 19. Camera: what the system asks for"
if head in diag:
    print("section 19 already present")
    sys.exit(0)

anchor = "## Voir aussi"
if anchor not in diag:
    print("anchor not found")
    sys.exit(1)

i = diag.index(anchor)
with open(diag_path, "w", encoding="utf-8") as f:
    f.write(diag[:i] + body.rstrip() + "\n\n" + diag[i:])

for p in parts:
    os.remove(os.path.join(docs, "boot-section-19-%s.md" % p))

print("section 19 in place, carriers removed")
