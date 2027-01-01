"""Draws the Thai baht sign into assets/fonts/Nunito.ttf, which Nunito doesn't have.

    python3 tool/add_baht_sign.py

It is Nunito's own B with a tick above and below, as its $ has: the ticks take their
thickness, reach and round ends from the $, at every weight. Nunito is under the OFL
(assets/fonts/OFL-Nunito.txt) and declares no Reserved Font Name, so the modified font keeps
its name. Running it again does nothing. It needs fontTools.
"""

import sys
from array import array
from pathlib import Path

from fontTools import ttLib
from fontTools.ttLib.tables._g_l_y_f import Glyph, GlyphCoordinates, flagOnCurve, flagOverlapSimple
from fontTools.ttLib.tables.TupleVariation import TupleVariation
from fontTools.varLib.iup import iup_delta

BAHT = 0x0E3F
NAME = "uni0E3F"

path = Path(__file__).resolve().parent.parent / "assets/fonts/Nunito.ttf"
font = ttLib.TTFont(path, recalcTimestamp=False)
if BAHT in font.getBestCmap():
    print("already there: nothing to do")
    sys.exit()

glyf, gvar, hmtx = font["glyf"], font["gvar"], font["hmtx"]
cmap = font.getBestCmap()
b, dollar, s = (cmap[ord(c)] for c in "B$S")


def outline(name):
    """The points at the default weight, with the four "phantom" points gvar moves too."""
    coords, ends, flags = glyf[name].getCoordinates(glyf)
    advance, lsb = hmtx[name]
    left = glyf[name].xMin - lsb
    phantom = [(left, 0), (left + advance, 0), (0, 0), (0, 0)]
    return list(coords) + phantom, list(ends), list(flags)


def masters(name):
    """The default points, and the points at the peak of each of the glyph's variations."""
    coords, ends, _ = outline(name)
    found = {(): coords}
    for variation in gvar.variations[name]:
        # Points left out of a variation are interpolated from their neighbours.
        deltas = iup_delta(variation.coordinates, coords, ends)
        axes = tuple(sorted(variation.axes.items()))
        found[axes] = [(x + dx, y + dy) for (x, y), (dx, dy) in zip(coords, deltas)]
    return found


letters = {name: masters(name) for name in (b, dollar, s)}
regions = list(letters[b])
assert all(list(m) == regions for m in letters.values()), "B, $ and S vary differently"


def box(points):
    xs, ys = zip(*points[:-4])
    return min(xs), min(ys), max(xs), max(ys)


def tick(x, width, inner, outer):
    """A stem from [inner], inside the letter, to a round end at [outer], drawn clockwise."""
    up = 1 if outer > inner else -1
    first, last = x - up * width / 2, x + up * width / 2
    round_from = outer - up * width / 2
    near = outer - up * width * 0.2
    inward = up * width * 0.3
    return [
        ((first, inner), 1),
        ((first, round_from), 1),
        ((first, near), 0),
        ((first + inward, outer), 0),
        ((x, outer), 1),
        ((last - inward, outer), 0),
        ((last, near), 0),
        ((last, round_from), 1),
        ((last, inner), 1),
    ]


def baht(region):
    """The sign's points at one weight."""
    letter = letters[b][region]
    left, bottom, right, top = box(letter)
    sign, curve = box(letters[dollar][region]), box(letters[s][region])
    # The $'s own stroke: all that stands higher than an S is the round end of its top tick.
    end_x = [x for x, y in letters[dollar][region][:-4] if y > curve[3]]
    width = max(end_x) - min(end_x)
    above, below = sign[3] - curve[3], curve[1] - sign[1]
    # Between the B's left side and its upper bowl, which is narrower than the lower one.
    upper = max(x for x, y in letter[:-4] if y > (top + bottom) * 0.6)
    middle = (left + upper) / 2
    # Each tick starts halfway into the B's top or bottom bar, so no seam shows.
    _, ends, _ = outline(b)
    upper_counter = max(y for _, y in letter[ends[1] + 1 : ends[2] + 1])
    lower_counter = min(y for _, y in letter[ends[0] + 1 : ends[1] + 1])
    ticks = tick(middle, width, (top + upper_counter) / 2, top + above) + tick(
        middle, width, (bottom + lower_counter) / 2, bottom - below
    )
    points = letter[:-4] + [p for p, _ in ticks] + letter[-4:]
    return [(round(x), round(y)) for x, y in points], [on for _, on in ticks]


points, on_curve = baht(())
_, b_ends, b_flags = outline(b)
count = len(b_flags)

glyph = Glyph()
glyph.numberOfContours = len(b_ends) + 2
glyph.coordinates = GlyphCoordinates(points[:-4])
glyph.endPtsOfContours = b_ends + [count + 8, count + 17]
glyph.flags = array("B", [f & flagOnCurve for f in b_flags] + on_curve)
glyph.flags[0] |= flagOverlapSimple  # the ticks overlap the letter
glyph.program = ttLib.tables.ttProgram.Program()
glyph.program.fromBytecode(b"")

order = font.getGlyphOrder() + [NAME]
font.setGlyphOrder(order)
glyf.glyphOrder = order
glyf[NAME] = glyph
glyph.recalcBounds(glyf)
hmtx[NAME] = (hmtx[b][0], glyph.xMin)
gvar.variations[NAME] = [
    TupleVariation(
        dict(region),
        [(x - x0, y - y0) for (x, y), (x0, y0) in zip(baht(region)[0], points)],
    )
    for region in regions
    if region
]
if "HVAR" in font:
    widths = font["HVAR"].table.AdvWidthMap
    widths.mapping[NAME] = widths.mapping[b]  # as wide as the B, at every weight
for table in font["cmap"].tables:
    if table.isUnicode():
        table.cmap[BAHT] = NAME

font.save(path)
print(f"added {NAME} to {path}")
