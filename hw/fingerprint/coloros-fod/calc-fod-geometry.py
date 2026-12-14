#!/usr/bin/env python3
"""Recompute the under-display fingerprint circle for another panel.

The ColorOS 16 hotfix for the S20 Ultra (z3s) carries these values:

    ro.vendor.fingerprint.sensor_location      "540|1792|113"
    persist.vendor.fingerprint.optical.iconlocation   811
    persist.vendor.fingerprint.optical.iconsize       226

This script explains what they mean and gives the values for another phone,
for example the Galaxy S20 (x1s). It prints the calculation, line by line.

What the numbers mean
---------------------
sensor_location is "x|y|radius", in pixels of the resolution the running
system uses. On the z3s the port runs at 1080x2400 (x = 540 = centre), so
y = 1792 and r = 113 are in that 1080x2400 space.

iconlocation is the distance from the bottom edge, in pixels of the native
panel (1440x3200). Check: 3200 - 1792 * (3200/2400) = 811. That is exactly the
value in the hotfix, which confirms that the two props use different spaces.

iconsize is the diameter of the circle in the same space as the radius:
2 * 113 = 226.

How the target values are computed
----------------------------------
The sensor is a physical part of the phone and the finger has a physical size.
So this script keeps two physical quantities from the anchor phone:

1. the distance from the bottom edge of the panel, in millimetres;
2. the radius of the target, in millimetres (a finger-sized circle).

Pixels are then recomputed with the pixel pitch of the target panel:

    pitch_mm      = diagonal_mm * H / sqrt(W^2 + H^2) / H
    y_from_bottom = (H - y * H/Hlogical) * pitch_anchor / pitch_target
    y_target      = H - y_from_bottom
    r_target      = r * H/Hlogical * pitch_anchor / pitch_target

This is an estimate, not a measurement. The real sensor position is fixed by
the hardware and can only be read on the phone:

    wm size
    wm density
    dumpsys fingerprint | grep -i -A2 location
    cmd overlay lookup android android:array/config_udfps_sensor_props

If the phone reports a different working resolution, pass --target-logical.

Usage
-----
    python3 calc-fod-geometry.py
    python3 calc-fod-geometry.py --target-diagonal 6.2 --target-native 1440x3200
    python3 calc-fod-geometry.py --anchor-y 1792 --anchor-r 113 --target-diagonal 6.2
"""

import argparse
import math


def parse_size(text):
    w, h = text.lower().split("x")
    return int(w), int(h)


def panel_height_mm(diagonal_in, w, h):
    diagonal_mm = diagonal_in * 25.4
    return diagonal_mm * h / math.hypot(w, h)


def main():
    p = argparse.ArgumentParser(description=__doc__,
                                formatter_class=argparse.RawDescriptionHelpFormatter)
    # Anchor: the S20 Ultra values found in the ColorOS 16 hotfix.
    p.add_argument("--anchor-native", default="1440x3200",
                   help="native panel size of the anchor phone (default 1440x3200)")
    p.add_argument("--anchor-logical", default="1080x2400",
                   help="resolution the anchor system reports (default 1080x2400)")
    p.add_argument("--anchor-diagonal", type=float, default=6.9,
                   help="anchor panel diagonal in inches (default 6.9, S20 Ultra)")
    p.add_argument("--anchor-y", type=int, default=1792,
                   help="anchor sensor y in logical pixels (default 1792)")
    p.add_argument("--anchor-r", type=int, default=113,
                   help="anchor sensor radius in logical pixels (default 113)")
    p.add_argument("--anchor-iconlocation", type=int, default=811,
                   help="anchor iconlocation (default 811)")
    # Target: the phone to compute for.
    p.add_argument("--target-native", default="1440x3200",
                   help="target native panel size (default 1440x3200, S20)")
    p.add_argument("--target-logical", default="1080x2400",
                   help="target working resolution (default 1080x2400)")
    p.add_argument("--target-diagonal", type=float, default=6.2,
                   help="target panel diagonal in inches (default 6.2, S20)")
    args = p.parse_args()

    aw, ah = parse_size(args.anchor_native)
    alw, alh = parse_size(args.anchor_logical)
    tw, th = parse_size(args.target_native)
    tlw, tlh = parse_size(args.target_logical)

    a_height = panel_height_mm(args.anchor_diagonal, aw, ah)
    t_height = panel_height_mm(args.target_diagonal, tw, th)
    a_pitch = a_height / ah
    t_pitch = t_height / th

    a_y_native = args.anchor_y * ah / alh
    a_from_bottom = ah - a_y_native
    a_mm = a_from_bottom * a_pitch
    a_r_native = args.anchor_r * ah / alh
    a_r_mm = a_r_native * a_pitch

    t_from_bottom = a_mm / t_pitch
    t_y_native = th - t_from_bottom
    t_y_logical = t_y_native * tlh / th
    t_r_native = a_r_mm / t_pitch
    t_r_logical = t_r_native * tlh / th

    check_icon = ah - a_y_native

    print("ANCHOR  z3s, from the ColorOS 16 hotfix")
    print(f"  panel            {aw}x{ah} native, {alw}x{alh} logical, {args.anchor_diagonal} in")
    print(f"  panel height     {a_height:.2f} mm")
    print(f"  pixel pitch      {a_pitch:.5f} mm/px  ({25.4 / a_pitch:.0f} ppi)")
    print(f"  sensor           x={args.anchor_y and 540} y={args.anchor_y} r={args.anchor_r} (logical)")
    print(f"  sensor native    x={aw // 2} y={a_y_native:.1f} r={a_r_native:.1f}")
    print(f"  from bottom      {a_from_bottom:.1f} native px = {check_icon:.0f}  <-- iconlocation")
    print(f"                   {a_mm:.2f} mm from the bottom edge")
    print(f"  radius physical  {a_r_mm:.2f} mm")
    print(f"  iconsize         {2 * args.anchor_r} logical = {2 * a_r_native:.1f} native")
    print()

    print("TARGET  x1s, recomputed")
    print(f"  panel            {tw}x{th} native, {tlw}x{tlh} logical, {args.target_diagonal} in")
    print(f"  panel height     {t_height:.2f} mm")
    print(f"  pixel pitch      {t_pitch:.5f} mm/px  ({25.4 / t_pitch:.0f} ppi)")
    print(f"  sensor location  {tlw // 2}|{round(t_y_logical)}|{round(t_r_logical)} (logical)")
    print(f"                   {tw // 2}|{round(t_y_native)}|{round(t_r_native)} (native)")
    print(f"  iconlocation     {round(t_from_bottom)}  (distance from the bottom, native px)")
    print(f"  iconsize         {round(2 * t_r_logical)} (logical)")
    print()

    print(f"  pitch ratio      {a_pitch / t_pitch:.4f}  (physical size of one pixel)")
    print()
    print("Both phones are 1440x3200. If the system really reports 1440x3200")
    print("instead of 1080x2400, use the native line above and note that")
    print("iconlocation stays a native distance from the bottom.")


if __name__ == "__main__":
    main()
