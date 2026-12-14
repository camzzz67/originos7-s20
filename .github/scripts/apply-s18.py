#!/usr/bin/env python3
"""Insert section 18 into docs/BOOT-DIAG.md and link it from the first-boot
page. Run by .github/workflows/s18-apply.yml; no state kept outside the tree."""
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
sec_path = os.path.join(ROOT, "docs", "boot-section-18.md")
diag_path = os.path.join(ROOT, "docs", "BOOT-DIAG.md")
first_path = os.path.join(ROOT, "docs", "FIRST-BOOT-CHECK.md")

sec = open(sec_path, encoding="utf-8").read()
diag = open(diag_path, encoding="utf-8").read()
if "## 18. When the start fails" in diag:
    print("section 18 already present")
    sys.exit(0)
marker = "## Voir aussi"
if marker not in diag:
    print("anchor not found")
    sys.exit(1)
i = diag.index(marker)
open(diag_path, "w", encoding="utf-8").write(diag[:i] + sec + diag[i:])

first = open(first_path, encoding="utf-8").read()
if "When the phone does not start at all" not in first:
    add = (
        "\n## When the phone does not start at all\n\n"
        "Two tools do the work, and neither guesses:\n\n"
        "```sh\n"
        "sh tools/device/first-boot-capture.sh     # collects the cause, writes a zip\n"
        "sh tools/device/boot-restore.sh --dry-run # checks the saved boot, writes nothing\n"
        "```\n\n"
        "Read `resume.txt` of the capture first: it says what was found and what was\n"
        "missing. Then send the zip. Section 18 of `docs/BOOT-DIAG.md` gives the order,\n"
        "the exit codes and the limits.\n"
    )
    open(first_path, "w", encoding="utf-8").write(first.rstrip() + "\n" + add)
print("section 18 in place")
