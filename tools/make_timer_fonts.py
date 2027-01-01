"""Makes the tiny fonts that animate the widgets. Needs fontTools: pip install fonttools

Widgets can't run animations, but iOS keeps a timer's text ticking. In each of these fonts some digits are a solid
block and the rest are blank, so a timer set in one works as a mask that opens and closes by itself.
"""
from fontTools.fontBuilder import FontBuilder
from fontTools.pens.ttGlyphPen import TTGlyphPen

FONTS = {"Tick18": "18", "Tick07": "07", "Tick456": "456", "Tick03": "03", "Tick14": "14", "Tick25": "25"}
ZEROS = [0x30, 0x660, 0x6F0, 0x966, 0x9E6]  # Western, Arabic, Persian, Devanagari and Bengali digits

for name, solid in FONTS.items():
    block = TTGlyphPen(None)
    block.moveTo((0, -200)); block.lineTo((0, 800)); block.lineTo((1000, 800)); block.lineTo((1000, -200)); block.closePath()
    empty = TTGlyphPen(None).glyph()
    f = FontBuilder(1000, isTTF=True)
    f.setupGlyphOrder([".notdef", "blank", "block"])
    chars = {c: "blank" for c in [0x20, 0x2E, 0x3A, 0x2236, 0xA0, 0x200E, 0x200F]}
    for z in ZEROS:
        for d in range(10): chars[z + d] = "block" if str(d) in solid else "blank"
    f.setupCharacterMap(chars)
    f.setupGlyf({".notdef": empty, "blank": empty, "block": block.glyph()})
    f.setupHorizontalMetrics({g: (1000, 0) for g in (".notdef", "blank", "block")})
    f.setupHorizontalHeader(ascent=800, descent=-200)
    f.setupNameTable({"familyName": name, "styleName": "Regular", "psName": name, "fullName": name, "uniqueFontIdentifier": name})
    f.setupOS2(sTypoAscender=800, sTypoDescender=-200, sTypoLineGap=0, usWinAscent=800, usWinDescent=200)
    f.setupPost()
    f.save(f"HabiscusWidgets/Fonts/{name}.ttf")
