#!/usr/bin/env python3
"""Build Yard Sans — the project's UI typeface — from tools/fonts/yard_sans.py.

    python3 tools/fonts/build_font.py                 # write assets/fonts/*.ttf
    python3 tools/fonts/build_font.py --proof         # ...and proof sheets

Outputs (ART_DIRECTION.md §8, "one clean geometric sans ... shipped in the
project"):

    assets/fonts/yard_sans_regular.ttf
    assets/fonts/yard_sans_bold.ttf

Both are generated: no font file enters this repository from anywhere else, per
BRIEF.md hard pipeline rule 1. Re-running this script reproduces both files
byte for byte (the only timestamp in a TrueType header is pinned in ttf.py).

--proof renders progress/shots/font_proof_*.png through FreeType, the same
rasteriser Godot uses, so the letterforms can be judged at the sizes §8 asks
for without spending a Godot launch. It needs Pillow; the .ttf build itself
needs nothing but the standard library.
"""

import argparse
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
sys.path.insert(0, HERE)

import ttf                       # noqa: E402
import stroker                   # noqa: E402
import yard_sans as YS           # noqa: E402


# The two weights. `sb` is the base sidebearing, in font units, before the
# per-glyph multipliers in yard_sans.SIDE. The bold is set slightly LOOSER at
# the sidebearing than the regular in proportion to its pen, so the two colours
# of text have the same rhythm rather than the bold clogging.
WEIGHTS = [
    dict(name="Regular", file="yard_sans_regular.ttf", stem=88, sb=52,
         weight_class=400, bold=False),
    dict(name="Bold", file="yard_sans_bold.ttf", stem=132, sb=50,
         weight_class=700, bold=True),
]

# Marks whose stroke ENDS are terminals rather than cuts.
ROUND_CAP = {",", ";"}

# Glyphs spaced off their ABOVE-BASELINE ink, letting the descender hang left
# into the sidebearing. Exactly one glyph needs it and the reason is visible in
# a frame: j's tail sweeps left under the letter before it, so measuring its
# left edge off the tail pushes the whole letter right and prints "Ad just".
ANCHOR_ABOVE = {"j"}

DIGITS = "0123456789"

COPYRIGHT = ("Yard Sans. Original letterforms, drawn parametrically by "
             "tools/fonts/yard_sans.py for the project 'The Yard'. Not derived "
             "from any existing typeface.")


def build_weight(cfg, upm_scale=1.0):
    m = YS.Metrics(cfg["stem"], cfg["sb"])
    designs = YS.GLYPHS(m)

    glyphs = [_notdef(m)]
    natural = {}
    for ch in YS.CHARSET:
        if ch not in designs:
            raise SystemExit("yard_sans.py has no design for %r" % ch)
        paths, decl_w = designs[ch]
        sl, sr = YS.SIDE.get(ch, (1.0, 1.0))
        contours = stroker.stroke(paths, m.w,
                                  "round" if ch in ROUND_CAP else None)
        if not contours:
            natural[ch] = (decl_w + 2.0 * m.sb, [])
            continue
        xs = [p[0] for c in contours for p in c]
        x1 = max(xs)
        if ch in ANCHOR_ABOVE:
            above = [p[0] for c in contours for p in c if p[1] >= 0.0]
            x0 = min(above) if above else min(xs)
        else:
            x0 = min(xs)
        shift = m.sb * sl - x0
        contours = [[(x + shift, y) for x, y in c] for c in contours]
        natural[ch] = (m.sb * sl + (x1 - x0) + m.sb * sr, contours)

    # Tabular figures: one advance for all ten, each centred in it. A UI full
    # of live numbers must not reflow when 9 kg becomes 11 kg.
    fig_adv = max(natural[d][0] for d in DIGITS)
    for d in DIGITS:
        adv, contours = natural[d]
        pad = (fig_adv - adv) * 0.5
        natural[d] = (fig_adv, [[(x + pad, y) for x, y in c] for c in contours])

    for ch in YS.CHARSET:
        adv, contours = natural[ch]
        glyphs.append(ttf.Glyph(YS.NAMES[ch], ord(ch), adv, contours))

    spec = ttf.FontSpec(
        family="Yard Sans", subfamily=cfg["name"], version_str="1.000",
        upm=m.UPM, ascent=800, descent=-220, line_gap=0,
        cap_height=m.CAP, x_height=m.XH,
        weight_class=cfg["weight_class"], is_bold=cfg["bold"],
        copyright_str=COPYRIGHT)
    return spec, glyphs, YS.kern_pairs(m), m


def _notdef(m):
    """A hollow box, the way every font does it: an outer rectangle and an
    inner one wound the other way, so a missing glyph is obviously missing."""
    w = 520.0
    t = m.w * 0.9
    outer = [(60, 0), (60 + w, 0), (60 + w, m.CAP), (60, m.CAP)]
    inner = [(60 + t, t), (60 + t, m.CAP - t), (60 + w - t, m.CAP - t),
             (60 + w - t, t)]
    return ttf.Glyph(".notdef", None, w + 120, [outer, inner])


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--proof", action="store_true")
    ap.add_argument("--out", default=os.path.join(ROOT, "assets", "fonts"))
    args = ap.parse_args()
    os.makedirs(args.out, exist_ok=True)

    made = []
    for cfg in WEIGHTS:
        spec, glyphs, kerns, m = build_weight(cfg)
        data = ttf.build(spec, glyphs, kerns)
        dest = os.path.join(args.out, cfg["file"])
        with open(dest, "wb") as f:
            f.write(data)
        made.append((dest, spec, m))
        print("[font] %-34s %6d glyphs  %7.1f KB  stem %d  cap %d/%d" % (
            os.path.relpath(dest, ROOT), len(glyphs), len(data) / 1024.0,
            m.w, m.CAP, m.UPM))

    if args.proof:
        import proof
        proof.render([d for d, _s, _m in made], ROOT)


if __name__ == "__main__":
    main()
