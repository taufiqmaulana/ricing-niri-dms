#!/usr/bin/env python3
"""Sample the single pixel row at the top of the window below the bar.

usage: sample.py OUTPUT WINDOW_TOP SCREEN_HEIGHT   (logical pixels)

Prints JSON: {"color": "#rrggbb", "strip": "data:image/png;base64,..."}
  strip  every pixel of the row, as a 1px tall PNG
  color  its dominant color (or the average), for parts of the bar that take one color
"""
import base64
import json
import struct
import subprocess
import sys
import zlib
from collections import Counter

ROW = 1  # logical px below the window's top edge
MIN_SHARE = 0.25


def png_row(rgb, width):
    def chunk(tag, body):
        return struct.pack(">I", len(body)) + tag + body + struct.pack(">I", zlib.crc32(tag + body))
    return (b"\x89PNG\r\n\x1a\n"
            + chunk(b"IHDR", struct.pack(">IIBBBBB", width, 1, 8, 2, 0, 0, 0))
            + chunk(b"IDAT", zlib.compress(b"\0" + rgb))
            + chunk(b"IEND", b""))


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

print(json.dumps({
    "color": "#%02x%02x%02x" % main_color(list(zip(row[0::3], row[1::3], row[2::3]))),
    "strip": "data:image/png;base64," + base64.b64encode(png_row(row, w)).decode(),
}))
