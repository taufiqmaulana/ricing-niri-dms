#!/usr/bin/env python3
"""Sample the single pixel row at the top of the window below the bar.

usage: sample.py OUTPUT WINDOW_TOP SCREEN_HEIGHT   (logical pixels)

Prints JSON: {"color": "#rrggbb", "strip": "data:image/png;base64,..."}
  strip  the row with its fine noise smoothed out, as a 1px tall PNG
  color  its dominant color (or the average), for parts of the bar that take one color
"""
import base64
import json
import struct
import subprocess
import sys
import zlib
from collections import Counter
from itertools import accumulate

ROW = 1  # logical px below the window's top edge
MIN_SHARE = 0.25
SOFTEN = 24  # logical px averaged on each side; 0 keeps the raw pixels
EDGE = 12  # a jump this big between neighbours is a real edge, never blurred across


def png_row(rgb, width):
    def chunk(tag, body):
        return struct.pack(">I", len(body)) + tag + body + struct.pack(">I", zlib.crc32(tag + body))
    return (b"\x89PNG\r\n\x1a\n"
            + chunk(b"IHDR", struct.pack(">IIBBBBB", width, 1, 8, 2, 0, 0, 0))
            + chunk(b"IDAT", zlib.compress(b"\0" + rgb))
            + chunk(b"IEND", b""))


def soften(row, radius):
    """Smooth the row: stretched down the bar, single-pixel noise would show as streaks."""
    n = len(row) // 3
    channels = [row[c::3] for c in range(3)]
    edges = [0] + [x for x in range(1, n)
                   if any(abs(c[x] - c[x - 1]) >= EDGE for c in channels)] + [n]
    # The averaging window of each pixel, cut off at the edges around it.
    spans = [(max(a, x - radius), min(b, x + radius + 1))
             for a, b in zip(edges, edges[1:]) for x in range(a, b)]
    out = bytearray(len(row))
    for i, values in enumerate(channels):
        for _ in range(2):  # two box passes give a rounded falloff
            total = list(accumulate(values, initial=0))
            values = [(total[b] - total[a]) / (b - a) for a, b in spans]
        out[i::3] = bytes(round(v) for v in values)
    return bytes(out)


def main_color(pixels):
    # Group near-identical shades so dithering still counts as one color.
    buckets = Counter(tuple(c >> 3 for c in p) for p in pixels)
    bucket, count = buckets.most_common(1)[0]
    if count / len(pixels) >= MIN_SHARE:
        return Counter(p for p in pixels if tuple(c >> 3 for c in p) == bucket).most_common(1)[0][0]
    return tuple(sum(channel) // len(pixels) for channel in zip(*pixels))


output, top, screen_h = sys.argv[1], float(sys.argv[2]), float(sys.argv[3])
ppm = subprocess.run(
    ["dms", "screenshot", "output", "-o", output, "--stdout", "--no-file",
     "--no-clipboard", "--no-notify", "-f", "ppm"],
    stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, timeout=5, check=True).stdout

magic, size, _maxval, data = ppm.split(b"\n", 3)
if magic != b"P6":
    sys.exit("unexpected image format")
w, h = map(int, size.split())
y = min(h - 1, round((top + ROW) * h / screen_h))
row = data[y * w * 3:(y + 1) * w * 3]
soft = soften(row, round(SOFTEN * h / screen_h)) if SOFTEN else row

print(json.dumps({
    "color": "#%02x%02x%02x" % main_color(list(zip(row[0::3], row[1::3], row[2::3]))),
    "strip": "data:image/png;base64," + base64.b64encode(png_row(soft, w)).decode(),
}))
