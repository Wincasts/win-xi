#!/usr/bin/env python3
"""Makes glow.png, the one picture Target Lines draws with (lines_draw.lua, lines_d3d.lua).

    python3 make_line_textures.py

Two cells of 64 pixels square, side by side: the tip's orb on the left, a slice of the band on the
right. Each pixel's grey is how far toward white the line's colour goes there (the device adds it
smoothly to the colour: colour + grey - colour x grey), and its alpha how solid it is, so one picture
serves every colour.

- The orb: a round glow, white at the middle, the colour round that, clear at its rim.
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


def orb(r):
    """Grey and alpha at r, 0 at the middle to 1 at the rim."""
    core = math.exp(-(r / 0.22) ** 2)
    glow = math.exp(-(r / 0.50) ** 2)
    alpha = min(1.0, 0.9 * core + 0.6 * glow) * (1 - smoothstep(0.75, 1.0, r))
    white = math.exp(-(r / 0.30) ** 2)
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
        white, alpha = orb(min(1.0, math.hypot(u, v)))
        g = byte(white)
        pixels[x, y] = (g, g, g, byte(alpha))
        white, alpha = band(u)
        g = byte(white)
        pixels[CELL + x, y] = (g, g, g, byte(alpha))

sheet.save(os.path.join(HERE, 'glow.png'))
