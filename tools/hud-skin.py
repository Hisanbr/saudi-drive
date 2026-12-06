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


def panel(w, h, r, top, bot, edge, edge_w, accent=None, lip=True, inner=None):
    W, H, R = w * S, h * S, r * S
    base = vgrad(W, H, top, bot)
    m = rounded_mask(W, H, R)
    out = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    out.paste(base, (0, 0), m)
    d = ImageDraw.Draw(out)
    d.rounded_rectangle([0, 0, W - 1, H - 1], R, outline=edge + (255,), width=edge_w * S)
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
    slate_t, slate_b = (30, 38, 46), (14, 18, 23)
    panel(48, 48, 12, slate_t, slate_b, STEEL, 1, accent=CYAN).save(os.path.join(OUT, "panel.png"))
    panel(48, 48, 12, slate_t, slate_b, STEEL, 1).save(os.path.join(OUT, "btn.png"))
    panel(48, 48, 12, (36, 72, 82), (18, 40, 48), CYAN, 2).save(os.path.join(OUT, "btn_on.png"))
    # metal key: brushed light grey -> darker, dark base edge, light inner rim (same family as the pedal plates)
    panel(48, 48, 10, (168, 172, 178), (92, 95, 101), (20, 22, 25), 2, lip=False, inner=(226, 230, 236, 150)).save(os.path.join(OUT, "key.png"))
    # bottom strip
    W, H = 16 * S, 64 * S
    st = vgrad(W, H, (20, 26, 32), (8, 11, 14))
    d = ImageDraw.Draw(st)
    d.line([(0, S), (W, S)], fill=CYAN + (255,), width=2 * S)
    d.line([(0, 3 * S + S), (W, 3 * S + S)], fill=(255, 255, 255, 30), width=S)
    st.resize((16, 64), Image.LANCZOS).save(os.path.join(OUT, "strip.png"))
    # raised notch: trapezoid, shoulders 48 px wide, same band colours, cyan edge along its top
    W, H = 192 * S, 80 * S
    sh = 48 * S
    g = vgrad(W, H, (22, 29, 36), (8, 11, 14))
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
    d.ellipse([3 * S, 3 * S, W - 1 - 3 * S, W - 1 - 3 * S], fill=(10, 13, 17, 255))
    face = vgrad(W, W, (24, 31, 38), (9, 12, 15))
    fm = Image.new("L", (W, W), 0)
    ImageDraw.Draw(fm).ellipse([5 * S, 5 * S, W - 1 - 5 * S, W - 1 - 5 * S], fill=255)
    gd.paste(face, (0, 0), fm)
    d = ImageDraw.Draw(gd)
    d.ellipse([5 * S, 5 * S, W - 1 - 5 * S, W - 1 - 5 * S], outline=(255, 255, 255, 28), width=S)
    gd.resize((128, 128), Image.LANCZOS).save(os.path.join(OUT, "gauge.png"))
    print("hud-skin: textures written to", os.path.normpath(OUT))


if __name__ == "__main__":
    main()
