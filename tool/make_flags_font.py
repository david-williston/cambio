"""Cuts Noto Color Emoji down to the flags in lib/data/currencies.dart.

Browsers can't be relied on to have flag emoji, so the web version carries this small font
instead of fetching Google's. Run it again after adding a currency:

    python3 tool/make_flags_font.py NotoColorEmoji-Regular.ttf

It needs fontTools and the font from https://github.com/google/fonts (ofl/notocoloremoji).
"""

import re
import sys
from pathlib import Path

from fontTools import subset, ttLib

root = Path(__file__).resolve().parent.parent
flags = re.findall(r"flag: '(.+?)'", (root / "lib/data/currencies.dart").read_text())

font = ttLib.TTFont(sys.argv[1])
if "SVG " in font:
    del font["SVG "]  # a second copy of every picture; Flutter draws the COLR one

# A flag is two letters joined by a ligature. Name ours, and turn off the search for more:
# the letters alone would keep every flag they can spell.
letters = font.getBestCmap()
pairs = {tuple(letters[ord(c)] for c in flag) for flag in flags}
glyphs = {
    ligature.LigGlyph
    for lookup in font["GSUB"].table.LookupList.Lookup
    for table in lookup.SubTable
    for first, ligatures in getattr(getattr(table, "ExtSubTable", table), "ligatures", {}).items()
    for ligature in ligatures
    if (first, *ligature.Component) in pairs
}
assert len(glyphs) == len(flags), "a flag is missing from the font"

options = subset.Options()
options.layout_closure = False
options.layout_features = ["*"]
options.name_IDs = ["*"]
cutter = subset.Subsetter(options)
cutter.populate(text="".join(flags), glyphs=glyphs)
cutter.subset(font)

# A name of its own, as this is a modified copy.
for record in font["name"].names:
    if record.nameID in (1, 3, 4, 16):
        record.string = "Cambio Flags"
    elif record.nameID == 6:
        record.string = "CambioFlags"

out = root / "assets/fonts/CambioFlags.ttf"
font.save(out)
print(f"{len(flags)} flags, {out.stat().st_size // 1024} KB: {out}")
