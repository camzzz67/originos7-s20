#!/usr/bin/env python3
"""Read the vivo biometric contract from an extracted system image.

Two inputs, both read on a build machine:
  framework-res.apk  -> the current config_biometric_sensors and whether the
                        resource is overlayable
  services.jar       -> whether the vivo framework still has the HIDL
                        fingerprint client

Output: a short report and one plan:
  A       no fingerprint entry, HIDL client present  -> build the overlay
  A-patch no entry and the resource is not overlayable -> patch framework-res
  B       entry present                              -> overlay is not needed
  C       no HIDL client                             -> the bridge is needed

Exit codes:
  0  contract read, plan printed
  3  the contract is not the expected one (unreadable, no biometrics array,
     no dex in services.jar). The message names what to send.

Usage:
  python3 read-contract.py --tree out/fp [--report out/fp/contract.md]
  python3 read-contract.py --framework-res a.apk --services services.jar
"""

import argparse
import os
import re
import sys
import zipfile

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import arsc  # noqa: E402

RESOURCE = "array/config_biometric_sensors"

# Tokens that prove the vivo framework still carries the AOSP HIDL path.
HIDL_TOKENS = [
    b"IBiometricsFingerprint",
    b"android.hardware.biometrics.fingerprint",
    b"HidlToAidl",
]
AOSP_TOKENS = [
    b"BiometricService",
    b"FingerprintService",
    b"config_biometric_sensors",
]
VIVO_TOKENS = [
    b"vendor.vivo.hardware.biometrics.fingerprint",
]


def dex_tokens(jar_path, tokens):
    """Raw byte search in classes*.dex. Names are ASCII in dex, so this holds."""
    found = set()
    with zipfile.ZipFile(jar_path) as z:
        dexes = [n for n in z.namelist() if re.fullmatch(r"classes\d*\.dex", n)]
        if not dexes:
            return None, []
        for name in dexes:
            data = z.read(name)
            for token in tokens:
                if token in data:
                    found.add(token.decode())
    return found, dexes


def fingerprint_entries(values):
    entries = []
    for value in values:
        parts = value.split(":")
        if len(parts) >= 2 and parts[1] == "2":
            entries.append(value)
    return entries


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--tree", help="directory holding framework-res.apk and services.jar")
    ap.add_argument("--framework-res")
    ap.add_argument("--services")
    ap.add_argument("--report", help="write a markdown report here")
    args = ap.parse_args()

    framework_res = args.framework_res
    services = args.services
    if args.tree:
        tree = args.tree
        for name in ("framework-res.apk", "services.jar"):
            for cand in (os.path.join(tree, name),
                         os.path.join(tree, "system", "framework", name)):
                if os.path.isfile(cand):
                    if name == "framework-res.apk":
                        framework_res = framework_res or cand
                    else:
                        services = services or cand
    if not framework_res or not os.path.isfile(framework_res):
        sys.exit("CONTRACT FAIL: framework-res.apk not found. "
                 "Pass --tree with the extracted system image, or --framework-res.")
    if not services or not os.path.isfile(services):
        sys.exit("CONTRACT FAIL: services.jar not found. "
                 "Pass --tree with the extracted system image, or --services.")

    # ------------------------------------------------------- framework-res
    try:
        table = arsc.load(framework_res)
    except Exception as exc:  # noqa: BLE001 - any parse error is a contract error
        sys.exit("CONTRACT FAIL: cannot read %s: %s" % (framework_res, exc))

    res = table.resource("array", "config_biometric_sensors")
    if res is None:
        sys.exit("CONTRACT FAIL: framework-res.apk has no array/config_biometric_sensors. "
                 "This is not the audio/biometric framework we expect. Send the "
                 "build fingerprint of the image (ro.build.fingerprint) with this report.")

    overlayable, ov = table.overlayable_status(res["id_int"])
    entries = fingerprint_entries(res["values"])

    # ------------------------------------------------------------ services
    hidl, dexes = dex_tokens(services, HIDL_TOKENS)
    if hidl is None:
        sys.exit("CONTRACT FAIL: %s has no classes.dex. It is not a jar. "
                 "Send the real services.jar from system/framework." % services)
    aosp, _ = dex_tokens(services, AOSP_TOKENS)
    vivo, _ = dex_tokens(services, VIVO_TOKENS)

    # -------------------------------------------------------------- verdict
    if not hidl:
        plan = "C"
        headline = ("The vivo framework has no HIDL fingerprint client. "
                    "The overlay alone cannot work. The bridge is the only path.")
    elif entries:
        plan = "B"
        headline = ("The framework already declares a fingerprint sensor. "
                    "Do not build the overlay. Check VINTF and SELinux.")
    elif overlayable == "no":
        plan = "A-patch"
        headline = ("No fingerprint entry, and vivo does not mark "
                    "config_biometric_sensors as overlayable. Patch framework-res.apk.")
    else:
        plan = "A"
        headline = ("No fingerprint entry and the HIDL client is present. "
                    "Build the overlay and add 0:2:15.")

    lines = []
    w = lines.append
    w("# vivo biometric contract")
    w("")
    w("| Fact | Value |")
    w("|---|---|")
    w("| framework-res.apk | `%s` |" % framework_res)
    w("| services.jar | `%s` |" % services)
    w("| dex files in services.jar | %s |" % ", ".join(dexes))
    w("| `config_biometric_sensors` id | `%s` |" % res["id"])
    w("| current entries | %s |" % (", ".join("`%s`" % v for v in res["values"]) or "none"))
    w("| fingerprint entries (modality 2) | %s |" % (", ".join(entries) or "none"))
    w("| resource overlayable | **%s** |" % overlayable)
    if ov["policy_flags"]:
        w("| overlayable policy flags | %s |" % ", ".join("0x%x" % f for f in ov["policy_flags"]))
    w("| HIDL fingerprint client in services.jar | **%s** |" % ("yes" if hidl else "no"))
    w("| AOSP biometric service names | %s |" % (", ".join(sorted(aosp)) or "none"))
    w("| vivo HAL names | %s |" % (", ".join(sorted(vivo)) or "none"))
    w("")
    w("## Plan: **%s**" % plan)
    w("")
    w(headline)
    w("")
    if plan == "A":
        w("Next: `hw/fingerprint/framework/build-overlay.sh`, then `inject/inject.sh --overlay`.")
    elif plan == "A-patch":
        w("Next: `hw/fingerprint/framework/README.md` option B (apktool). "
          "The RRO is rejected with `not overlayable` in logcat.")
    elif plan == "B":
        w("Next: `hw/fingerprint/vintf/` and `hw/fingerprint/sepolicy/`, then `probe.sh`.")
    else:
        w("Next: `hw/fingerprint/bridge/README.md`. The bridge replaces the vivo HAL jar "
          "`vendor.vivo.hardware.biometrics.fingerprint-V2.0-java.jar`.")
    w("")

    text = "\n".join(lines)
    print(text)
    if args.report:
        os.makedirs(os.path.dirname(os.path.abspath(args.report)), exist_ok=True)
        with open(args.report, "w", encoding="utf-8") as fh:
            fh.write(text + "\n")

    out = os.environ.get("GITHUB_OUTPUT")
    if out:
        with open(out, "a", encoding="utf-8") as fh:
            fh.write("plan=%s\n" % plan)
            fh.write("has_entry=%s\n" % ("yes" if entries else "no"))
            fh.write("hidl=%s\n" % ("yes" if hidl else "no"))
            fh.write("overlayable=%s\n" % overlayable)
    return 0


if __name__ == "__main__":
    sys.exit(main())
