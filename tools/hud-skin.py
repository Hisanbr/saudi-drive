#!/usr/bin/env python3
"""g10 HUD skin: makes the pre-made HUD textures in textures/hud/ (solid, high-contrast panels with real backgrounds,
crisp edges, cyan accent, no glow). Drawn at 2x and scaled down (clean anti-aliased edges). Needs Pillow.

    python3 tools/hud-skin.py

panel.png   48x48  9-slice (16 px margins): slate gradient, steel edge, light top lip, cyan line along the bottom
btn.png     48x48  9-slice (16): the same, no cyan line (icon buttons)
btn_on.png  48x48  9-slice (16): pressed / on: cyan edge, lifted fill
key.png     48x48  9-slice (16): solid metal key matching the pedals (brushed grey, dark base, light inner rim)
strip.png   16x64  bottom strip: solid dark band, cyan line + light lip on top (stretched sideways)
notch.png   192x80 the strip's raised centre for the speedometer: sloped shoulders (9-slice 48 px left / right)
gauge.png   128x128 the speedometer disc: solid dark face, steel bezel, inner shade ring
"""
import os
from PIL import Image, ImageDraw

OUT = os.path.join(os.path.dirname(__file__), "..", "textures", "hud")
S = 2  # supersampling

CYAN = (34, 211, 238)
STEEL = (74, 88, 100)
LIP = (255, 255, 255, 34)


def vgrad(w, h, top, bot):
    im = Image.new("RGBA", (w, h))
    px = im.load()
    for y in range(h):
        t = y / max(h - 1, 1)
        c = tuple(int(top[i] + (bot[i] - top[i]) * t) for i in range(3)) + (255,)
        for x in range(w):
            px[x, y] = c
    return im


def rounded_mask(w, h, r):
    m = Image.new("L", (w, h), 0)
    ImageDraw.Draw(m).rounded_rectangle([0, 0, w - 1, h - 1], r, fill=255)
    return m


def dgrad(w, h, c0, c1):
    """diagonal gradient, c0 at the top-left corner -> c1 at the bottom-right"""
    im = Image.new("RGBA", (w, h))
    px = im.load()
    for y in range(h):
        for x in range(w):
            t = (x / max(w - 1, 1) * 0.45 + y / max(h - 1, 1) * 0.55)
            px[x, y] = tuple(int(c0[i] + (c1[i] - c0[i]) * t) for i in range(3)) + (255,)
    return im


def ring(W, H, R, bw):
    m = rounded_mask(W, H, R)
    inner = Image.new("L", (W, H), 0)
    ImageDraw.Draw(inner).rounded_rectangle([bw, bw, W - 1 - bw, H - 1 - bw], max(R - bw, 1), fill=255)
    return Image.composite(Image.new("L", (W, H), 0), m, inner)


def panel(w, h, r, top, bot, edge, edge_w, accent=None, lip=True, inner=None, edge2=None):
    """First Hour (owner): jet-black fills with character and a DISTINCT, properly gradiented outline: when `edge2` is
    given the edge runs edge (top-left) -> edge2 (bottom-right) instead of one flat colour"""
    W, H, R = w * S, h * S, r * S
    base = vgrad(W, H, top, bot)
    m = rounded_mask(W, H, R)
    out = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    out.paste(base, (0, 0), m)
    d = ImageDraw.Draw(out)
    if edge2 is None:
        d.rounded_rectangle([0, 0, W - 1, H - 1], R, outline=edge + (255,), width=edge_w * S)
    else:
        out.paste(dgrad(W, H, edge, edge2), (0, 0), ring(W, H, R, edge_w * S))
    if inner:
        d.rounded_rectangle([edge_w * S + S, edge_w * S + S, W - 1 - edge_w * S - S, H - 1 - edge_w * S - S], max(R - 3 * S, 2), outline=inner, width=S)
    if lip:
        ov = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        ImageDraw.Draw(ov).line([(R, edge_w * S + S), (W - R, edge_w * S + S)], fill=LIP, width=S)
        out = Image.alpha_composite(out, ov)
    if accent:
        d = ImageDraw.Draw(out)
        y = H - edge_w * S - 3 * S
        d.line([(R * 0.7, y), (W - R * 0.7, y)], fill=accent + (255,), width=2 * S)
    return out.resize((w, h), Image.LANCZOS)


def main():
    os.makedirs(OUT, exist_ok=True)
    # First Hour (owner, 8 Dec): every black is JET black (a faint sheen at the top, true black at the bottom), and every
    # outline is a distinct gradient (bright accent top-left -> deep accent bottom-right), never a flat grey line
    jet_t, jet_b = (16, 17, 19), (0, 0, 0)
    panel(48, 48, 12, jet_t, jet_b, (128, 236, 250), 2, accent=CYAN, edge2=(8, 70, 92)).save(os.path.join(OUT, "panel.png"))
    panel(48, 48, 12, jet_t, jet_b, (150, 162, 176), 2, edge2=(30, 36, 44)).save(os.path.join(OUT, "btn.png"))
    panel(48, 48, 12, (14, 44, 52), (0, 10, 14), (150, 245, 255), 2, edge2=(10, 110, 130)).save(os.path.join(OUT, "btn_on.png"))
    # cards (story cards, objective line, toasts): jet black, a gradient edge in the card's colour
    for nm, c0, c1 in [("cyan", (140, 238, 252), (6, 72, 94)), ("gold", (252, 226, 150), (110, 76, 18)),
                       ("red", (255, 140, 120), (120, 14, 10)), ("amber", (255, 206, 120), (128, 70, 6)),
                       ("green", (150, 250, 170), (12, 96, 40))]:
        panel(48, 48, 12, jet_t, jet_b, c0, 2, edge2=c1).save(os.path.join(OUT, "card_%s.png" % nm))
    # metal key: brushed light grey -> darker, dark base edge, light inner rim (same family as the pedal plates)
    panel(48, 48, 10, (168, 172, 178), (92, 95, 101), (20, 22, 25), 2, lip=False, inner=(226, 230, 236, 150)).save(os.path.join(OUT, "key.png"))
    # bottom strip
    W, H = 16 * S, 64 * S
    st = vgrad(W, H, (14, 15, 17), (0, 0, 0))
    d = ImageDraw.Draw(st)
    d.line([(0, S), (W, S)], fill=CYAN + (255,), width=2 * S)
    d.line([(0, 3 * S + S), (W, 3 * S + S)], fill=(255, 255, 255, 30), width=S)
    st.resize((16, 64), Image.LANCZOS).save(os.path.join(OUT, "strip.png"))
    # raised notch: trapezoid, shoulders 48 px wide, same band colours, cyan edge along its top
    W, H = 192 * S, 80 * S
    sh = 48 * S
    g = vgrad(W, H, (16, 17, 19), (0, 0, 0))
    m = Image.new("L", (W, H), 0)
    poly = [(0, H), (sh * 0.92, 2 * S), (W - sh * 0.92, 2 * S), (W, H)]
    ImageDraw.Draw(m).polygon(poly, fill=255)
    no = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    no.paste(g, (0, 0), m)
    d = ImageDraw.Draw(no)
    d.line([(0, H), (sh * 0.92, 2 * S), (W - sh * 0.92, 2 * S), (W, H)], fill=CYAN + (255,), width=2 * S, joint="curve")
    no.resize((192, 80), Image.LANCZOS).save(os.path.join(OUT, "notch.png"))
    # gauge disc
    W = 128 * S
    gd = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    d = ImageDraw.Draw(gd)
    d.ellipse([0, 0, W - 1, W - 1], fill=(64, 76, 88, 255))                  # steel bezel
    d.ellipse([3 * S, 3 * S, W - 1 - 3 * S, W - 1 - 3 * S], fill=(0, 0, 0, 255))
    face = vgrad(W, W, (16, 17, 19), (0, 0, 0))
    fm = Image.new("L", (W, W), 0)
    ImageDraw.Draw(fm).ellipse([5 * S, 5 * S, W - 1 - 5 * S, W - 1 - 5 * S], fill=255)
    gd.paste(face, (0, 0), fm)
    d = ImageDraw.Draw(gd)
    d.ellipse([5 * S, 5 * S, W - 1 - 5 * S, W - 1 - 5 * S], outline=(255, 255, 255, 28), width=S)
    gd.resize((128, 128), Image.LANCZOS).save(os.path.join(OUT, "gauge.png"))
    print("hud-skin: textures written to", os.path.normpath(OUT))


if __name__ == "__main__":
    main()
