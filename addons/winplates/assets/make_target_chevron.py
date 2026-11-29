#!/usr/bin/env python3
"""Draw Target Info's sign, an outlined >> (two chevrons). Requires Pillow.

Run this, then make_special_sheet.py. The standalone 96x64 PNG is packed at 24x16 into
unused space beside the bar-end masks, without changing existing atlas UVs.
"""
from pathlib import Path
from PIL import Image, ImageDraw

HERE = Path(__file__).resolve().parent
WIDE, HIGH, SCALE = 24, 16, 8
image = Image.new('RGBA', (WIDE * SCALE, HIGH * SCALE))
draw = ImageDraw.Draw(image)
CHEVRONS = [[(x, 3.5), (x + 5.5, 8), (x, 12.5)] for x in (5, 12.5)]

def stroke(points, colour, width):
    points = [(x * SCALE, y * SCALE) for x, y in points]
    draw.line(points, fill=colour, width=int(width * SCALE), joint='curve')
    r = width * SCALE / 2  # round ends
    for x, y in (points[0], points[-1]):
        draw.ellipse((x - r, y - r, x + r, y + r), fill=colour)

for points in CHEVRONS:
    stroke(points, (12, 17, 24, 220), 4.5)
for points in CHEVRONS:
    stroke(points, (255, 255, 255, 255), 2.5)
image.resize((WIDE * 4, HIGH * 4), Image.Resampling.LANCZOS).save(HERE / 'special' / 'target-chevron.png')
