#!/usr/bin/env python3
"""Draws the app icon (a night sky with two neon waves) as a PNG with the standard library only.

    python3 tools/make_icon.py app/LanguageOwl/Resources/Assets.xcassets/AppIcon.appiconset/icon-1024.png
"""
import math, struct, sys, zlib

N = 1024
night, night2 = (0x0B, 0x06, 0x20), (0x15, 0x0A, 0x33)
pink, cyan = (0xFF, 0x3D, 0x9A), (0x22, 0xE0, 0xFF)


def mix(a, b, t):
    return tuple(round(x + (y - x) * t) for x, y in zip(a, b))


def wave_y(x, base, amp=70, length=420):
    return base + amp * math.sin(x / length * 2 * math.pi)


rows = []
for y in range(N):
    row = bytearray([0])
    for x in range(N):
        c = mix(night2, night, y / N)
        for base, col in ((470, pink), (590, cyan)):
            d = abs(y - wave_y(x, base))
            if d < 26:
                c = col
            elif d < 70:
                c = mix(c, col, 0.35 * (1 - (d - 26) / 44))
        row += bytes(c)
    rows.append(bytes(row))

raw = zlib.compress(b"".join(rows), 9)


def chunk(kind, data):
    return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data) & 0xFFFFFFFF)


png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", N, N, 8, 2, 0, 0, 0)) + chunk(b"IDAT", raw) + chunk(b"IEND", b"")
open(sys.argv[1], "wb").write(png)
print(f"wrote {sys.argv[1]} ({len(png)} bytes)")
