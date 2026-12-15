#!/usr/bin/env python3
"""Apply a recorded set of corrections to the documentation.

Usage: python3 tools/docs/apply-patches.py tools/docs/patches/<name>.json

The file holds a list of objects, in one of two forms:

  {file, find, replace, count}   exact match, `count` occurrences expected
  {file, regex, replace, count}  line by line `re.subn`, `count` lines changed

`count` defaults to 1. Several entries may target the same file: they apply in
order, each one on the text left by the one before. If one entry does not
match its count, the script prints the file, the expected count and the real
count, and writes nothing.
"""

import json
import pathlib
import re
import sys


def apply_exact(text, item):
    find = item["find"]
    want = int(item.get("count", 1))
    got = text.count(find)
    if got != want:
        return None, f"find found {got} time(s), expected {want}: {find[:70]!r}"
    return text.replace(find, item["replace"]), None


def apply_regex(text, item):
    pattern = re.compile(item["regex"])
    want = int(item.get("count", 1))
    changed = 0
    out = []
    for line in text.splitlines(keepends=True):
        new, hits = pattern.subn(item["replace"], line)
        if hits:
            changed += 1
        out.append(new)
    if changed != want:
        return None, f"regex changed {changed} line(s), expected {want}: {item['regex'][:70]!r}"
    return "".join(out), None


def main(argv):
    if len(argv) != 2:
        sys.exit("usage: apply-patches.py <patch.json>")

    patch = pathlib.Path(argv[1])
    items = json.loads(patch.read_text(encoding="utf-8"))
    if not isinstance(items, list) or not items:
        sys.exit(f"{patch}: expected a non-empty list")

    texts = {}
    errors = []
    applied = 0
    for index, item in enumerate(items, 1):
        if "file" not in item or "replace" not in item:
            errors.append(f"item {index}: needs 'file' and 'replace'")
            continue
        path = pathlib.Path(item["file"])
        if not path.is_file():
            errors.append(f"item {index}: {path} is not a file")
            continue
        text = texts.get(path, path.read_text(encoding="utf-8"))
        if "regex" in item:
            new, error = apply_regex(text, item)
        elif "find" in item:
            new, error = apply_exact(text, item)
        else:
            new, error = None, "needs 'find' or 'regex'"
        if error:
            errors.append(f"item {index}: {path}: {error}")
            continue
        texts[path] = new
        applied += 1

    if errors:
        print("nothing written:", file=sys.stderr)
        for line in errors:
            print("  " + line, file=sys.stderr)
        sys.exit(1)

    for path, new in texts.items():
        path.write_text(new, encoding="utf-8")
    print(f"applied {applied} entr(y/ies) from {patch}")


if __name__ == "__main__":
    main(sys.argv)
