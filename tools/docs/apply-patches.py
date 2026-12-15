#!/usr/bin/env python3
"""Apply a recorded set of exact replacements to the documentation.

Usage: python3 tools/docs/apply-patches.py tools/docs/patches/<name>.json

The file holds a list of objects: {file, find, replace, count}. Every `find`
must occur exactly `count` times (default 1). If one does not, the script
prints the file, the expected count and the real count, and writes nothing.
"""

import json
import pathlib
import sys


def main(argv):
    if len(argv) != 2:
        sys.exit("usage: apply-patches.py <patch.json>")

    patch = pathlib.Path(argv[1])
    items = json.loads(patch.read_text(encoding="utf-8"))
    if not isinstance(items, list) or not items:
        sys.exit(f"{patch}: expected a non-empty list")

    planned = []
    errors = []
    for index, item in enumerate(items, 1):
        for key in ("file", "find", "replace"):
            if key not in item:
                errors.append(f"item {index}: missing key {key!r}")
        if errors:
            continue
        path = pathlib.Path(item["file"])
        if not path.is_file():
            errors.append(f"item {index}: {path} is not a file")
            continue
        text = path.read_text(encoding="utf-8")
        find = item["find"]
        want = int(item.get("count", 1))
        got = text.count(find)
        if got != want:
            errors.append(
                f"item {index}: {path}: find found {got} time(s), expected {want}: "
                f"{find[:70]!r}"
            )
            continue
        planned.append((path, text.replace(find, item["replace"])))

    if errors:
        print("nothing written:", file=sys.stderr)
        for line in errors:
            print("  " + line, file=sys.stderr)
        sys.exit(1)

    for path, new in planned:
        path.write_text(new, encoding="utf-8")
    print(f"applied {len(planned)} replacement(s) from {patch}")


if __name__ == "__main__":
    main(sys.argv)
