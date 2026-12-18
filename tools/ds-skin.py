#!/usr/bin/env python3
"""g31 design system skin (owner's pick #19: A "Jet & Gold" + B "Carbon & Saudi green").
Makes the 9-slice textures in textures/hud/ (48x48, 14 px corners) that every card, HUD panel, icon key and the gold
primary button use. One shape everywhere: JET fill, CUT corners (45° chamfer), a GRADIENT edge (bright at the top-left,
fading to the bottom-right) and, on cards, a thicker accent stroke on the top-left cut (the motorsport tick).

    pip install cairocffi; python3 tools/ds-skin.py

card_gold  card_cyan(=neutral info: steel edge, gold tick)  card_green  card_amber  card_red
panel      HUD panels: jet, steel gradient edge
btn        HUD icon keys: jet, steel edge          btn_on   pressed / on: gold edge, lifted fill
ds_gold    the one gold PRIMARY action per screen  ds_gold_h  hover / focus      ds_gold_p  pressed
"""
import os
import cairocffi as cairo

OUT = os.path.join(os.path.dirname(__file__), "..", "textures", "hud")
W = 48
CUT = 9.0

GOLD = (0.95, 0.80, 0.45)
STEEL = (0.62, 0.66, 0.70)
GREEN = (0.24, 0.86, 0.50)
AMBER = (1.00, 0.72, 0.28)
RED = (1.00, 0.36, 0.32)


def path(cr, x0, y0, x1, y1, c):
    cr.new_path()
    cr.move_to(x0 + c, y0)
    cr.line_to(x1 - c, y0)
    cr.line_to(x1, y0 + c)
    cr.line_to(x1, y1 - c)
    cr.line_to(x1 - c, y1)
    cr.line_to(x0 + c, y1)
    cr.line_to(x0, y1 - c)
    cr.line_to(x0, y0 + c)
    cr.close_path()


def make(name, edge, fill_top=(0.05, 0.055, 0.06), fill_bot=(0.0, 0.0, 0.0), tick=None, bw=1.6, fill_grad=None):
    s = cairo.ImageSurface(cairo.FORMAT_ARGB32, W, W)
    cr = cairo.Context(s)
    cr.set_antialias(cairo.ANTIALIAS_BEST)
    h = bw / 2.0
    path(cr, h, h, W - h, W - h, CUT)
    g = cairo.LinearGradient(0, 0, 0, W)
    if fill_grad:
        for st, c in fill_grad:
            g.add_color_stop_rgba(st, *c, 1.0)
    else:
        g.add_color_stop_rgba(0, *fill_top, 1.0)
        g.add_color_stop_rgba(0.5, *fill_bot, 1.0)
        g.add_color_stop_rgba(1, *fill_bot, 1.0)
    cr.set_source(g)
    cr.fill_preserve()
    eg = cairo.LinearGradient(0, 0, W, W)
    eg.add_color_stop_rgba(0.0, *edge, 1.0)
    eg.add_color_stop_rgba(0.55, *edge, 0.55)
    eg.add_color_stop_rgba(1.0, *edge, 0.28)
    cr.set_source(eg)
    cr.set_line_width(bw)
    cr.set_line_join(cairo.LINE_JOIN_MITER)
    cr.stroke()
    if tick:
        cr.set_source_rgba(*tick, 1.0)
        cr.set_line_width(3.2)
        cr.set_line_cap(cairo.LINE_CAP_BUTT)
        cr.move_to(h + 0.4, h + CUT + 3.0)
        cr.line_to(h + 0.4, h + CUT)
        cr.line_to(h + CUT, h + 0.4)
        cr.line_to(h + CUT + 3.0, h + 0.4)
        cr.stroke()
    s.write_to_png(os.path.join(OUT, name + ".png"))


def main():
    os.makedirs(OUT, exist_ok=True)
    make("card_gold", GOLD, tick=GOLD)
    make("card_cyan", STEEL, tick=GOLD)
    make("card_green", GREEN, tick=GREEN)
    make("card_amber", AMBER, tick=AMBER)
    make("card_red", RED, tick=RED)
    make("panel", STEEL)
    make("btn", STEEL, fill_top=(0.10, 0.105, 0.11), fill_bot=(0.02, 0.022, 0.025))
    make("btn_on", GOLD, fill_top=(0.26, 0.21, 0.10), fill_bot=(0.10, 0.08, 0.035), bw=2.2)
    make("ds_gold", (1.0, 0.93, 0.72), fill_grad=[(0, (1.0, 0.88, 0.58)), (1, (0.84, 0.67, 0.33))])
    make("ds_gold_h", (1.0, 0.97, 0.86), fill_grad=[(0, (1.0, 0.93, 0.68)), (1, (0.92, 0.76, 0.40))])
    make("ds_gold_p", (1.0, 0.88, 0.60), fill_grad=[(0, (0.78, 0.62, 0.30)), (1, (0.66, 0.51, 0.22))])


if __name__ == "__main__":
    main()
