#!/usr/bin/env python3
"""g31: the Arabic UI cut of Noto Sans Arabic (godot/fonts/NotoSansArabic-UI-*.woff2) — the same glyphs with Barlow-like
line metrics (ascent 1.0 em, descent 0.25 em). Godot sizes a line by the tallest font of the fallback chain, so the stock
cut (1.37 + 0.74 em) made every Latin line of the menus ~1.8x as tall. Needs: pip install fonttools brotli"""
import os
from fontTools.ttLib import TTFont

D = os.path.join(os.path.dirname(__file__), "..", "godot", "fonts")
for w in ["Regular", "Bold"]:
    f = TTFont(os.path.join(D, f"NotoSansArabic-{w}.woff2"))
    upm = f["head"].unitsPerEm
    asc, desc = int(upm * 1.0), int(upm * 0.25)
    h, o = f["hhea"], f["OS/2"]
    h.ascent, h.descent, h.lineGap = asc, -desc, 0
    o.sTypoAscender, o.sTypoDescender, o.sTypoLineGap = asc, -desc, 0
    o.usWinAscent, o.usWinDescent = asc, desc
    f.flavor = "woff2"
    f.save(os.path.join(D, f"NotoSansArabic-UI-{w}.woff2"))
