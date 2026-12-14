#!/usr/bin/env python3
"""List every app in the built trees that answers a camera intent.

Why this exists: the port has no default-app role, no preferred activity and no
overlay that names a camera app. The intents `IMAGE_CAPTURE`,
`STILL_IMAGE_CAMERA` and `VIDEO_CAPTURE` go to the app that declares them, and
when two apps declare one at the same priority Android asks the user instead of
opening a camera. The one guaranteed way to send these intents to Open Camera
without touching another package is to be the only app in the tree that declares
them, or to declare them at a higher priority. This script measures that on the
tree the build carries.

It reads the binary manifest of every .apk under the trees, keeps the activities
whose intent filter declares one of the actions, and prints them. It fails when:
  * the app we ship does not declare one of the actions;
  * another package declares one of the actions with a priority equal to or
    higher than ours, and that package is not named by --accept.

A package named by --accept is a known co-handler: the build carries two camera
apps on purpose (GCam and Open Camera), and Android then shows a chooser. The
line `ACCEPTED handler:` names it. Any other package is still a fault.

Usage:
  python3 hw/camera/opencamera/scan-intents.py --system TREE [--more TREE ...]
      --package net.sourceforge.opencamera [--accept PACKAGE ...]

Exit: 0 only our app, or our app and the accepted co-handlers, answer the three
intents; 1 a fault; 2 bad usage.
"""

import argparse
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import apkcheck  # noqa: E402  (same folder, plain module)

ACTIONS = (
    "android.media.action.IMAGE_CAPTURE",
    "android.media.action.STILL_IMAGE_CAMERA",
    "android.media.action.VIDEO_CAPTURE",
)


def handlers_in(apk_path):
    """Yield (package, component, action, priority) for the camera actions."""
    root = apkcheck.manifest_tree(apk_path)
    package = root["attrs"].get("package")
    for node in apkcheck.walk(root):
        if node["tag"] not in ("activity", "activity-alias"):
            continue
        for f in node["children"]:
            if f["tag"] != "intent-filter":
                continue
            priority = f["attrs"].get("priority", 0)
            for action in f["children"]:
                if action["tag"] != "action":
                    continue
                name = action["attrs"].get("name")
                if name in ACTIONS:
                    yield package, node["attrs"].get("name"), name, priority


def main():
    ap = argparse.ArgumentParser(description="who answers the camera intents")
    ap.add_argument("--system", required=True)
    ap.add_argument("--more", action="append", default=[],
                    help="another tree to read (product, system_ext, odm)")
    ap.add_argument("--package", required=True,
                    help="the package we ship")
    ap.add_argument("--accept", action="append", default=[],
                    help="another package allowed to answer the same intents; "
                         "the build then shows a chooser, by decision")
    ap.add_argument("--verbose", action="store_true")
    args = ap.parse_args()
    accepted = [p for p in args.accept if p and p != args.package]

    trees = [args.system] + args.more
    for t in trees:
        if not os.path.isdir(t):
            print("FAIL tree: %s is not a directory" % t, file=sys.stderr)
            return 2

    found = []
    skipped = []
    read = 0
    for tree in trees:
        for dirpath, dirnames, filenames in os.walk(tree):
            # An APK is a file, never a directory: there is nothing to read in
            # lib/ or oat/ of a package, and no APK lives there.
            if "/lib/" in dirpath or "/oat/" in dirpath:
                continue
            for name in filenames:
                if not name.endswith(".apk"):
                    continue
                path = os.path.join(dirpath, name)
                try:
                    entries = list(handlers_in(path))
                except Exception as exc:  # not a zip, no manifest, truncated
                    skipped.append((path, str(exc)))
                    continue
                read += 1
                for package, component, action, priority in entries:
                    found.append((action, package, component, priority, path))

    for path, why in skipped:
        print("skip %s: %s" % (path, why.splitlines()[0] if why else "?"))
    print("read %d apk(s), %d skipped" % (read, len(skipped)))

    if not found:
        print("FAIL: no app in these trees answers a camera intent")
        return 1

    ours = {}
    for action, package, component, priority, path in sorted(found):
        mark = "ours" if package == args.package else "OTHER"
        if package == args.package:
            ours[action] = max(ours.get(action, priority), priority)
        print("%-5s %-52s %-40s prio=%s  %s" %
              (mark, action.replace("android.media.action.", ""),
               package or "?", priority,
               component.split(".")[-1] if component else "?"))

    bad = 0
    taken = 0
    for action in ACTIONS:
        if action not in ours:
            print("FAIL action: %s is not declared by %s" % (action, args.package),
                  file=sys.stderr)
            bad += 1
    for action, package, component, priority, path in found:
        if package == args.package:
            continue
        mine = ours.get(action)
        if mine is None or priority >= mine:
            if package in accepted:
                print("ACCEPTED handler: %s answers %s at priority %s, ours is %s (%s)"
                      % (package, action.replace("android.media.action.", ""),
                         priority, mine, path))
                taken += 1
                continue
            print("FAIL handler: %s answers %s at priority %s, ours is %s (%s)" %
                  (package, action.replace("android.media.action.", ""),
                   priority, mine, path), file=sys.stderr)
            bad += 1

    if bad:
        print("INTENTS FAIL (%d fault(s))" % bad)
        return 1
    if taken:
        print("INTENTS PASS: %s answers the three camera intents; %d line(s) of "
              "accepted co-handler(s) %s: Android shows a chooser"
              % (args.package, taken, " ".join(accepted)))
        return 0
    print("INTENTS PASS: %s is the only app that answers the three camera intents"
          % args.package)
    return 0


if __name__ == "__main__":
    sys.exit(main())
