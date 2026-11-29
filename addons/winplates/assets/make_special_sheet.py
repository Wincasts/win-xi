#!/usr/bin/env python3
"""Gathers the signs in special/ into the one sheet the addon draws them from, special.png.

    python3 make_special_sheet.py

Run it after changing any of them. The plugin has eight textures for the names and they are all
taken, so the tracked notorious monster's sign, a vendor's coin and the party and alliance roles share
one: 64 pixels square each, four to a row, in the order of SIGNS. special.lua numbers them the same.
The eighth cell holds the bars' ends for Bar Shape (healthbar.lua reads the same places, SHAPES):
a disc for Rounded and the two halves of a slanted end for Slanted, at 32, 16 and 8 pixels tall,
because the plugin samples without mipmaps and an end drawn much smaller than its copy would be
jagged. Each is drawn eight times larger and averaged down, for its edge. Needs Pillow.
"""

import os

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
CELL = 64
ACROSS, DOWN = 4, 2
SIGNS = ('hunt.png', 'vendor.png', 'alliance-leader.png', 'party-leader.png',
         'alliance-party-leader.png', 'alliance-member.png', 'party-member.png')

sheet = Image.new('RGBA', (CELL * ACROSS, CELL * DOWN), (0, 0, 0, 0))
for place, name in enumerate(SIGNS):
    sign = Image.open(os.path.join(HERE, 'special', name)).convert('RGBA')
    if sign.size != (CELL, CELL):
        sign = sign.resize((CELL, CELL), Image.LANCZOS)
    sheet.paste(sign, ((place % ACROSS) * CELL, (place // ACROSS) * CELL))

# The bars' ends in the last cell: (x, y, size) of each copy's disc; each copy's two slanted halves
# follow it on the row, a pixel apart, as wide as tan(24 degrees) of its height, rounded.
SLANT = 0.4452
SHAPES = ((1, 0, 32), (1, 34, 16), (34, 34, 8))
SUPER = 8

def mask(width, height, inside):
    big = Image.new('L', (width * SUPER, height * SUPER), 0)
    pixels = big.load()
    for y in range(height * SUPER):
        for x in range(width * SUPER):
            if inside((x + 0.5) / (width * SUPER), (y + 0.5) / (height * SUPER)):
                pixels[x, y] = 255
    return big.resize((width, height), Image.BOX)

def solid(alpha):
    piece = Image.new('RGBA', alpha.size, (255, 255, 255, 0))
    piece.putalpha(alpha)
    return piece

cell = (7 % ACROSS * CELL, 7 // ACROSS * CELL)
for x, y, size in SHAPES:
    slant = int(round(size * SLANT))
    disc = mask(size, size, lambda u, v: (u - 0.5) ** 2 + (v - 0.5) ** 2 <= 0.25)
    lower = mask(slant, size, lambda u, v: u >= 1 - v)   # the left end: below the slope
    upper = mask(slant, size, lambda u, v: u <= 1 - v)   # the right end: above it
    sheet.paste(solid(disc), (cell[0] + x, cell[1] + y))
    sheet.paste(solid(lower), (cell[0] + x + size + 1, cell[1] + y))
    sheet.paste(solid(upper), (cell[0] + x + size + slant + 2, cell[1] + y))
# Chevron callout in unused space below/right of the bar masks. Existing
# signs and mask UVs remain unchanged. special.TargetChevron documents this region.
chevron = Image.open(os.path.join(HERE, 'special', 'target-chevron.png')).convert('RGBA')
chevron = chevron.resize((24, 16), Image.Resampling.LANCZOS)   # the >> sign, 24 by 16
sheet.paste(chevron, (cell[0] + 36, cell[1] + 46))
sheet.save(os.path.join(HERE, 'special.png'))
print('special.png: %d signs and the bars\' ends' % len(SIGNS))
