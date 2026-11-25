#!/usr/bin/env python3
"""Makes glow.png, the one picture Target Lines draws with (lines_draw.lua, lines_d3d.lua).

    python3 make_line_textures.py

Two cells of 64 pixels square, side by side: the tip's arrow on the left (pointing right), a slice of
the band on the right. Each pixel's grey is how far toward white the line's colour goes there (the device adds it
smoothly to the colour: colour + grey - colour x grey), and its alpha how solid it is, so one picture
serves every colour.

- The arrow: a barbed arrowhead, its point 0.62 of the way from the cell's middle to its right edge
  (ARROW_TIP in lines_draw.lua), white within, the colour at its edge, a soft glow round it, clear at
  the cell's rim.
- The band: across the cell (left to right) a bright core going to white, a softer glow either side,
  and clear at both edges; every row the same, so the band is stretched along the line however long it
  is. Its ends are made soft by the vertices, not here.

Run it after changing a profile. Needs Pillow.
"""

import math
import os

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
CELL = 64


def smoothstep(edge0, edge1, x):
    t = max(0.0, min(1.0, (x - edge0) / (edge1 - edge0)))
    return t * t * (3 - 2 * t)


def band(s):
    """Grey (whiteness) and alpha at s, -1 to 1 across the band."""
    a = abs(s)
    core = math.exp(-(a / 0.30) ** 2)
    glow = math.exp(-(a / 0.55) ** 2)
    alpha = min(1.0, 0.95 * core + 0.55 * glow) * (1 - smoothstep(0.80, 1.0, a))
    white = 0.90 * math.exp(-(a / 0.22) ** 2)
    return white, alpha


ARROW = [(0.62, 0.0), (-0.55, 0.60), (-0.28, 0.0), (-0.55, -0.60)]


def arrow_distance(x, y):
    """How far (x, y) is outside the arrowhead (below 0: that far inside)."""
    nearest, inside = 1e9, False
    for i, (ax, ay) in enumerate(ARROW):
        bx, by = ARROW[(i + 1) % len(ARROW)]
        ex, ey = bx - ax, by - ay
        t = max(0.0, min(1.0, ((x - ax) * ex + (y - ay) * ey) / (ex * ex + ey * ey)))
        nearest = min(nearest, math.hypot(x - ax - ex * t, y - ay - ey * t))
        if (ay > y) != (by > y) and x < ax + (y - ay) / (by - ay) * ex:
            inside = not inside
    return -nearest if inside else nearest


def arrow(x, y):
    """Grey and alpha at (x, y), each -1 to 1 across the cell."""
    d = arrow_distance(x, y)
    body = 1 - smoothstep(-0.03, 0.05, d)
    glow = math.exp(-(max(d, 0.0) / 0.13) ** 2)
    alpha = min(1.0, 0.95 * body + 0.55 * glow) * (1 - smoothstep(0.80, 1.0, max(abs(x), abs(y))))
    white = 0.90 * smoothstep(0.0, 0.14, -d)
    return white, alpha


def byte(v):
    return max(0, min(255, int(round(v * 255))))


sheet = Image.new('RGBA', (CELL * 2, CELL), (0, 0, 0, 0))
pixels = sheet.load()
for y in range(CELL):
    for x in range(CELL):
        # pixel centres, -1 to 1 across the cell
        u = (x + 0.5) / CELL * 2 - 1
        v = (y + 0.5) / CELL * 2 - 1
        white, alpha = arrow(u, v)
        g = byte(white)
        pixels[x, y] = (g, g, g, byte(alpha))
        white, alpha = band(u)
        g = byte(white)
        pixels[CELL + x, y] = (g, g, g, byte(alpha))

sheet.save(os.path.join(HERE, 'glow.png'))
