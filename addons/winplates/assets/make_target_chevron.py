#!/usr/bin/env python3
"""Draw the compact callout's outlined chevron. Requires Pillow.

Run this, then make_special_sheet.py. The standalone 64x64 PNG is packed into
unused space beside the bar-end masks, without changing existing atlas UVs.
"""
from pathlib import Path
from PIL import Image, ImageDraw

HERE = Path(__file__).resolve().parent
SCALE = 8
image = Image.new('RGBA', (16 * SCALE, 16 * SCALE))
draw = ImageDraw.Draw(image)
points = [(4 * SCALE, 3 * SCALE), (11 * SCALE, 8 * SCALE), (4 * SCALE, 13 * SCALE)]
draw.line(points, fill=(12, 17, 24, 220), width=5 * SCALE, joint='curve')
draw.line(points, fill=(255, 255, 255, 255), width=3 * SCALE, joint='curve')
image.resize((64, 64), Image.Resampling.LANCZOS).save(HERE / 'special' / 'target-chevron.png')
