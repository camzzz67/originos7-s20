#!/usr/bin/env python3
"""Gen the two wallpapers of the look pack.

The wallpapers of OriginOS are vivo artwork and cannot be redistributed, and a
phone-sized photo is a large binary in git. So the pack draws its own: two
soft backgrounds made of a vertical gradient, three radial glows and a light
vignette, at the exact size of the S20 panel (1440x3200).

Everything here is Python standard library: zlib for the compression, no
image library. The glows are computed on a small grid and interpolated, so the
run takes about a second and the result is smooth.

The output belongs to this project (MIT, see LICENSE). Nothing is sampled
from anywhere.

Usage: python3 gen-wallpapers.py --out DIR [--width 1440 --height 3200]
"""

import argparse
import math
import os
import struct
import zlib

# A wallpaper is a base gradient plus a list of glows:
#   (x, y, radius, colour, strength)   x and y are 0..1 on the panel.
LIGHT = dict(
    name="originos7-light.png",
    top=(247, 250, 249),
    bottom=(126, 164, 205),
    glows=[
        (0.88, 0.06, 0.36, (255, 226, 190), 0.80),
        (0.10, 0.30, 0.40, (110, 208, 200), 0.80),
        (0.72, 0.66, 0.38, (232, 186, 196), 0.45),
        (0.34, 0.98, 0.40, (86, 122, 190), 0.55),
    ],
    sheet=(0.20, (255, 255, 255)),
    vignette=0.16,
)

DARK = dict(
    name="originos7-dark.png",
    top=(8, 12, 26),
    bottom=(30, 40, 74),
    glows=[
        (0.14, 0.20, 0.40, (24, 148, 158), 0.78),
        (0.86, 0.52, 0.44, (96, 70, 176), 0.72),
        (0.40, 0.72, 0.30, (196, 132, 74), 0.28),
        (0.55, 1.02, 0.40, (26, 70, 132), 0.55),
    ],
    sheet=(0.12, (190, 226, 240)),
    vignette=0.28,
)

STEP = 6            # grid step of the glow field, in pixels


def lerp(a, b, t):
    return a + (b - a) * t


def build_field(preset, gw, gh):
    """Colour of every point of a gw x gh grid, as floats 0..255."""
    top = preset["top"]
    bottom = preset["bottom"]
    glows = preset["glows"]
    sheet = preset["sheet"]
    field = []
    for j in range(gh):
        v = j / (gh - 1)
        row = []
        base = [lerp(top[i], bottom[i], v) for i in range(3)]
        for i in range(gw):
            u = i / (gw - 1)
            r, g, b = base
            for (gx, gy, gr, col, st) in glows:
                dx = (u - gx) * 1.0
                dy = (v - gy) * 1.0
                d2 = dx * dx + dy * dy
                a = st * math.exp(-d2 / (gr * gr))
                if a > 0.001:
                    r += (col[0] - r) * a
                    g += (col[1] - g) * a
                    b += (col[2] - b) * a
            # A soft diagonal sheet, like a pane of glass laid on the glow.
            sa, scol = sheet
            band = 1.0 - abs((u * 0.7 + (1.0 - v) * 0.3) - 0.58) / 0.42
            if band > 0:
                a = sa * band * band
                r += (scol[0] - r) * a
                g += (scol[1] - g) * a
                b += (scol[2] - b) * a
            row.append((r, g, b))
        field.append(row)
    return field


def sample(field, gw, gh, u, v):
    """Bilinear read of the grid at u, v in 0..1."""
    x = u * (gw - 1)
    y = v * (gh - 1)
    x0 = int(x)
    y0 = int(y)
    x1 = min(x0 + 1, gw - 1)
    y1 = min(y0 + 1, gh - 1)
    fx = x - x0
    fy = y - y0
    p00 = field[y0][x0]
    p10 = field[y0][x1]
    p01 = field[y1][x0]
    p11 = field[y1][x1]
    out = []
    for c in range(3):
        a = lerp(p00[c], p10[c], fx)
        b = lerp(p01[c], p11[c], fx)
        out.append(lerp(a, b, fy))
    return out


def render(preset, width, height):
    gw = max(8, width // STEP)
    gh = max(8, height // STEP)
    field = build_field(preset, gw, gh)
    vig = preset["vignette"]
    rows = []
    for y in range(height):
        v = y / (height - 1)
        dy = (v - 0.5) * 2.0
        row = bytearray()
        for x in range(width):
            u = x / (width - 1)
            dx = (u - 0.5) * 2.0
            col = sample(field, gw, gh, u, v)
            # Vignette: the corners lose a little light.
            d = math.sqrt(dx * dx + dy * dy) / math.sqrt(2.0)
            k = 1.0 - vig * d * d
            r = int(max(0, min(255, col[0] * k)))
            g = int(max(0, min(255, col[1] * k)))
            b = int(max(0, min(255, col[2] * k)))
            row += bytes((r, g, b))
        rows.append(bytes(row))
    return rows


def write_png(path, width, height, rows):
    raw = bytearray()
    for row in rows:
        raw.append(0)          # filter: none, the gradients compress well
        raw += row
    def chunk(tag, data):
        return (struct.pack(">I", len(data)) + tag + data
                + struct.pack(">I", zlib.crc32(tag + data) & 0xFFFFFFFF))
    ihdr = struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0)
    png = (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr)
           + chunk(b"IDAT", zlib.compress(bytes(raw), 9))
           + chunk(b"IEND", b""))
    with open(path, "wb") as f:
        f.write(png)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default="out")
    ap.add_argument("--width", type=int, default=1440)
    ap.add_argument("--height", type=int, default=3200)
    args = ap.parse_args()
    os.makedirs(args.out, exist_ok=True)
    for preset in (LIGHT, DARK):
        rows = render(preset, args.width, args.height)
        path = os.path.join(args.out, preset["name"])
        write_png(path, args.width, args.height, rows)
        print("wrote %s (%dx%d, %d bytes)"
              % (path, args.width, args.height, os.path.getsize(path)))


if __name__ == "__main__":
    main()
