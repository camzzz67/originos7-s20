#!/usr/bin/env python3
"""verify-release.py - launcher for tools/audit/verify-release-engine.py.

The engine streams and checks a release archive as before.  This launcher
binds its GoFile step to the shared resolver tools/audit/gofile.py, which
follows the current GoFile API (guest account, X-Website-Token from
/js/wt.obf.js) and falls back to the local publish metadata for the CDN link.
"""

import importlib.util
import os
import sys

_HERE = os.path.dirname(os.path.abspath(__file__))


def _load(name, filename):
    spec = importlib.util.spec_from_file_location(
        name, os.path.join(_HERE, filename))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


gofile = _load("gofile_resolver", "gofile.py")
_engine = _load("verify_release_engine", "verify-release-engine.py")


def resolve_gofile(url, root=None):
    try:
        info = gofile.resolve(url, root=root)
    except gofile.GoFileError as e:
        return None, str(e)
    if info.get("via") != "api":
        api_err = info.get("api_error") or "unknown error"
        src = info.get("metadata_path") or "metadata"
        rel = src
        if root:
            try:
                rel = os.path.relpath(src, root)
            except ValueError:
                rel = src
        print("  GoFile API unavailable (%s); CDN fallback from %s"
              % (api_err, rel))
    return info["link"], None


_engine.resolve_gofile = resolve_gofile

# Keep the engine constants available to tools that load this file as a module
# (tools/audit/fixtures/release-bench.py reads PERMISSIVE_DOMAINS).
for _k, _v in vars(_engine).items():
    if not _k.startswith("__"):
        globals().setdefault(_k, _v)


if __name__ == "__main__":
    sys.exit(_engine.main(sys.argv[1:]))
