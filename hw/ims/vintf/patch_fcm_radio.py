#!/usr/bin/env python3
"""Relax the radio HAL requirement in a framework compatibility matrix.

An Android 17 framework matrix (FCM 202604) requires AIDL
android.hardware.radio.{data,messaging,modem,network,sim,voice} in version 3 to
5, and android.hardware.radio.config in version 3 to 5. A Samsung x1s vendor
built on One UI 5 exposes HIDL radio@1.4/1.5 instead. checkvintf then reports an
incompatibility, and system_server refuses the undeclared HAL.

This script does two things on a COPY of the matrix:
  1. removes the AIDL radio entries from the required list;
  2. adds the HIDL 1.4/1.2 and radio.config 1.1 entries.

It does NOT prove the vivo framework keeps its HIDL client. AOSP Android 17 does
(RIL.java tries 1.6, 1.5, 1.4). A vendor fork may not.

Usage:
    ./patch_fcm_radio.py --matrix <path> [--apply]

Default is a dry run: it prints what it would change and writes nothing.
With --apply it saves <path>.orig, then writes the patched file.
"""

import argparse
import re
import shutil
import sys

RADIO_PREFIXES = (
    "android.hardware.radio.data",
    "android.hardware.radio.messaging",
    "android.hardware.radio.modem",
    "android.hardware.radio.network",
    "android.hardware.radio.sim",
    "android.hardware.radio.voice",
    "android.hardware.radio.ims",
    "android.hardware.radio.config",
)

HIDL_BLOCK = """    <hal format="hidl">
        <name>android.hardware.radio</name>
        <version>1.4</version>
        <interface>
            <name>IRadio</name>
            <instance>slot1</instance>
        </interface>
    </hal>
    <hal format="hidl">
        <name>android.hardware.radio</name>
        <version>1.4</version>
        <interface>
            <name>IRadio</name>
            <instance>slot2</instance>
        </interface>
    </hal>
    <hal format="hidl">
        <name>android.hardware.radio</name>
        <version>1.2</version>
        <interface>
            <name>ISap</name>
            <instance>slot1</instance>
        </interface>
    </hal>
    <hal format="hidl">
        <name>android.hardware.radio.config</name>
        <version>1.1</version>
        <interface>
            <name>IRadioConfig</name>
            <instance>default</instance>
        </interface>
    </hal>
"""

HAL_BLOCK = re.compile(r"[ \t]*<hal\b[^>]*>.*?</hal>[ \t]*\n?", re.S)
HAL_NAME = re.compile(r"<name>\s*([^<\s]+)\s*</name>")
HAL_FORMAT = re.compile(r'format\s*=\s*"([^"]+)"')


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--matrix", required=True, help="compatibility_matrix.xml to patch")
    ap.add_argument("--apply", action="store_true", help="write the result")
    args = ap.parse_args()

    try:
        text = open(args.matrix, encoding="utf-8").read()
    except OSError as exc:
        print(f"error: {exc}", file=sys.stderr)
        return 1

    removed = []

    def drop(match: re.Match) -> str:
        block = match.group(0)
        fmt = HAL_FORMAT.search(block)
        name = HAL_NAME.search(block)
        if fmt is None or name is None:
            return block
        if fmt.group(1) != "aidl":
            return block
        if not name.group(1).startswith(RADIO_PREFIXES):
            return block
        removed.append(name.group(1))
        return ""

    patched = HAL_BLOCK.sub(drop, text)

    if not removed:
        print("no AIDL radio entry found: nothing to remove")
    for name in removed:
        print(f"remove AIDL requirement: {name}")

    if "android.hardware.radio" in patched and "<version>1.4</version>" in patched:
        print("a HIDL radio entry is already present: not adding")
    else:
        if "</compatibility-matrix>" not in patched:
            print("error: no </compatibility-matrix> in the file", file=sys.stderr)
            return 1
        patched = patched.replace(
            "</compatibility-matrix>", HIDL_BLOCK + "</compatibility-matrix>", 1
        )
        print("add HIDL radio 1.4 (slot1, slot2), ISap 1.2, radio.config 1.1")

    if not args.apply:
        print("\ndry run: nothing written. Add --apply to write.")
        return 0

    backup = args.matrix + ".orig"
    shutil.copy2(args.matrix, backup)
    with open(args.matrix, "w", encoding="utf-8") as handle:
        handle.write(patched)
    print(f"\nwritten: {args.matrix}")
    print(f"backup:  {backup}")
    print("check:   xmllint --noout " + args.matrix)
    return 0


if __name__ == "__main__":
    sys.exit(main())
