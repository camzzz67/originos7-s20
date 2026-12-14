#!/usr/bin/env python3
"""Gen the four sounds of the look pack.

The sounds of OriginOS (vivo) are copyrighted audio and cannot be
redistributed, so this pack ships its own. They are made here, from sine
partials, by this file: no sample, no third-party material. The output is
released with the rest of the repository (MIT, see LICENSE).

Design: a soft attack of about 8 ms (a hard start clicks), an exponential
decay, and at most three partials. That is the shape of a bell or a marimba,
which is the family OriginOS uses for its short tones.

Usage: python3 gen-tones.py --out DIR
"""

import argparse
import math
import os
import struct
import wave

RATE = 22050
AMP = 0.62


def env(n, total, attack=0.008, tau=0.22):
    """Attack then exponential decay, per sample."""
    out = []
    a = max(1, int(attack * RATE))
    for i in range(n):
        t = i / RATE
        if i < a:
            e = i / a
        else:
            e = math.exp(-(t - attack) / tau)
        if i > total - a:
            e *= max(0.0, (total - i) / a)
        out.append(e)
    return out


def tone(freq, dur, partials=((1.0, 1.0),), tau=None, gap=0.0):
    n = int(dur * RATE)
    e = env(n, n, tau=(tau if tau else max(0.08, dur * 0.45)))
    buf = [0.0] * n
    for p, a in partials:
        w = 2.0 * math.pi * freq * p
        for i in range(n):
            buf[i] += a * math.sin(w * i / RATE) * e[i]
    buf.extend([0.0] * int(gap * RATE))
    return buf


def mix(*parts):
    n = max(len(p) for p in parts)
    out = [0.0] * n
    for p in parts:
        for i, v in enumerate(p):
            out[i] += v
    return out


def concat(*parts):
    out = []
    for p in parts:
        out.extend(p)
    return out


def write(path, buf):
    peak = max(1e-9, max(abs(v) for v in buf))
    gain = AMP / peak
    frames = bytearray()
    for v in buf:
        s = int(max(-1.0, min(1.0, v * gain)) * 32767)
        frames += struct.pack("<h", s)
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(bytes(frames))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", default="out", help="output directory")
    args = ap.parse_args()
    os.makedirs(args.out, exist_ok=True)

    bell = ((1.0, 1.0), (2.0, 0.34), (3.01, 0.14))

    # 1. notification: one short bell, E6 then B6.
    write(os.path.join(args.out, "origin-notify.wav"),
          concat(tone(1318.5, 0.13, bell, tau=0.10, gap=0.02),
                 tone(1975.5, 0.20, bell, tau=0.13)))

    # 2. chime: a two-note rise, used as the second notification sound.
    write(os.path.join(args.out, "origin-chime.wav"),
          concat(tone(987.8, 0.16, bell, tau=0.12, gap=0.01),
                 tone(1318.5, 0.16, bell, tau=0.12, gap=0.01),
                 tone(1568.0, 0.34, bell, tau=0.20)))

    # 3. ringtone: a calm four second loop, F#4 A#4 C#5, twice.
    phrase = concat(tone(370.0, 0.42, bell, tau=0.30, gap=0.10),
                    tone(466.2, 0.42, bell, tau=0.30, gap=0.10),
                    tone(554.4, 0.52, bell, tau=0.34, gap=0.30))
    write(os.path.join(args.out, "origin-ring.wav"), concat(phrase, phrase))

    # 4. alarm: two soft beeps, three seconds, meant to loop.
    beep = tone(880.0, 0.22, ((1.0, 1.0), (2.0, 0.22)), tau=0.16, gap=0.16)
    write(os.path.join(args.out, "origin-alarm.wav"),
          concat(beep, beep, beep, beep, beep, beep))

    for name in sorted(os.listdir(args.out)):
        p = os.path.join(args.out, name)
        print("wrote %s (%d bytes)" % (p, os.path.getsize(p)))


if __name__ == "__main__":
    main()
