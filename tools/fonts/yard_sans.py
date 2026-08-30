"""YARD SANS — the geometric sans ART_DIRECTION.md §8 asks for, drawn in code.

    "One clean geometric sans for all UI, shipped in the project. No default
     theme font anywhere."  — ART_DIRECTION.md §8, last bullet

That was the one line of the bible nothing in the game met. Hard pipeline rule
1 ("all assets come from scripts... no downloads") rules out fetching a face,
and so does BRIEF.md's "nothing may copy Facepunch or Valve names, models,
textures, maps, sounds, or UI art". So the letterforms below are DESIGNED here,
from circles and straight lines, and `tools/fonts/build_font.py` assembles them
into two real .ttf files. Re-run it and you get the same two files, byte for
byte.

=====================================================================
 HOW A GLYPH IS DRAWN
=====================================================================

Every glyph is a SKELETON — a handful of centre-lines, each a straight segment
or an elliptical arc — which is then stroked to a fixed width. That is not a
shortcut, it is the definition of the genre: a geometric sans is monolinear by
construction (Futura, Avenir and everything after them are drawn with a
compass and a straight-edge and one pen width), and §8's neighbours here are
calibration grids and an industrial LCD. Consistent stroke weight is a
REQUIREMENT of the brief, not a limitation of the method.

It also buys the thing this project actually needed: **a second weight for
free and honestly**. Regular and Bold are the same skeleton at two pen widths,
so they cannot drift apart, and every advance width recomputes from the pen —
the bold is genuinely wider set, not a smeared regular.

Stroking is a union of convex pieces (one quad per segment, a miter wedge per
joint) relying on TrueType's non-zero winding fill. Counters — the hole in an
O — are the regions no piece covers, so they need no boolean geometry: see the
header of ttf.py.

=====================================================================
 THE METRICS, AND WHY 18 / 14 / 12 FALL OUT OF THEM
=====================================================================

§8 gives three type sizes: 18, 14 and 12. Everything already drawn in this
game (spawn menu, HUD, context menu, toasts, the Multi-Tool's screen) is laid
out in CAP HEIGHTS — 13.0 / 10.1 / 8.6 px — because the monoline alphabet it
grew up on took a cap height. Those two systems have to agree or the whole UI
re-lays-out.

    cap height = 720/1000 em

    13.0 / 0.72 = 18.06 -> 18 px
    10.1 / 0.72 = 14.03 -> 14 px
     8.6 / 0.72 = 11.94 -> 12 px

So the cap height is not a taste decision: it is chosen so that the three cap
heights the UI is already built around round to §8's three type sizes exactly.
`UiFont.font_size_for()` does that division and nothing else.

The rest:

    x-height 525 (0.73 of cap) — LARGE on purpose. The classical geometric
        proportion (Futura's x-height is ~0.62 of its cap) is a disaster at
        12 px; every geometric sans built for screens since has raised it.
    ascender 745, descender -210 — b/d/f/h/k/l clear the cap line slightly,
        g/j/p/q/y have room to be recognised by their descender alone.
    overshoot 11 — round letters break the cap/x/base lines, or O reads
        smaller than H at every size.
    stem 84 regular (0.117 of cap), 128 bold (0.178) — a 1.52x ratio, which
        is the gap between a Book and a Bold rather than between a Regular and
        a Medium. §8's hierarchy must not depend on size and colour alone.

Digits are TABULAR — every one of them has the same advance — because the UI
is full of live numbers (mass chips, a 74.8 kg readout counting down, frame
counters) and a proportional 1 makes them dance.
"""

import math

# =====================================================================
#  geometry helpers
# =====================================================================
ARC_STEP = 11.0     # degrees per flattening segment; see the module header


def arc(cx, cy, rx, ry, a0, a1, step=ARC_STEP):
    """Elliptical arc, angles in DEGREES, 0 = east, positive = counterclockwise.

    Sweeps from a0 to a1 the short way round the number line: pass a1 < a0 for
    a clockwise arc. Flattened to polyline points.
    """
    span = a1 - a0
    n = max(2, int(math.ceil(abs(span) / step)))
    out = []
    for i in range(n + 1):
        a = math.radians(a0 + span * i / n)
        out.append((cx + rx * math.cos(a), cy + ry * math.sin(a)))
    return out


def ln(x0, y0, x1, y1):
    return [(x0, y0), (x1, y1)]


def path(*chunks, **kw):
    """Join chunks into one skeleton path, dropping duplicated joins."""
    closed = kw.get("closed", False)
    pts = []
    for ch in chunks:
        for p in ch:
            if not pts or (abs(pts[-1][0] - p[0]) > 0.4
                           or abs(pts[-1][1] - p[1]) > 0.4):
                pts.append((float(p[0]), float(p[1])))
    return (pts, closed)


def ring(cx, cy, rx, ry):
    return path(arc(cx, cy, rx, ry, 0, 360), closed=True)


def disc(cx, cy, r, steps=28):
    """A solid round mark — the bullet. Marked so the stroker fills it rather
    than treating it as a centre-line and handing back a doughnut."""
    pts = [(cx + r * math.cos(math.tau * i / steps),
            cy + r * math.sin(math.tau * i / steps)) for i in range(steps)]
    return (pts, True, "disc")


def dot(x, y):
    """A round terminal on its own (the tittle of i/j, a full stop)."""
    return ([(x, y)], False)


# =====================================================================
#  the metrics
# =====================================================================
class Metrics:
    UPM = 1000
    CAP = 720
    XH = 525
    ASC = 745
    DESC = -210
    OVS = 11
    CAP_RATIO = CAP / 1000.0          # UiFont.font_size_for() divides by this

    def __init__(self, stem, sidebearing):
        w = float(stem)
        self.w = w
        self.sb = float(sidebearing)
        h = w * 0.5
        # Flat terminals land ON the line; round ones break it by the overshoot.
        self.TF = self.CAP - h          # flat cap top
        self.BF = h                     # flat baseline
        self.TR = self.CAP + self.OVS - h
        self.BR = -self.OVS + h
        self.XF = self.XH - h
        self.XR = self.XH + self.OVS - h
        self.AF = self.ASC - h
        self.DF = self.DESC + h
        # Round-letter radii, sized so the INK lands on cap/x-height + overshoot
        # whatever the pen width is. The bold's skeleton is smaller than the
        # regular's by exactly the extra pen.
        self.ryO = (self.TR - self.BR) * 0.5
        self.cyO = self.CAP * 0.5
        self.rxO = self.ryO * 0.94
        self.ryo = (self.XR - self.BR) * 0.5
        self.cyo = self.XH * 0.5
        self.rxo = self.ryo * 0.94


# =====================================================================
#  the alphabet
# =====================================================================
# Each entry returns (paths, skeleton_width). Side bearings are added by
# build(): `sb` scaled by the per-glyph pair in SIDE, so a round left flank
# tucks in closer than a flat one — the oldest trick in spacing and the one
# that stops "OHO" reading as "O H O".
SIDE = {
    # glyph: (left multiplier, right multiplier)
    "O": (.72, .72), "C": (.72, .60), "G": (.72, .66), "Q": (.72, .72),
    "D": (1.0, .72), "S": (.76, .76), "J": (.62, 1.0), "B": (1.0, .80),
    "P": (1.0, .80), "R": (1.0, .82), "U": (.90, .90), "E": (1.0, .78),
    "F": (1.0, .62), "L": (1.0, .60), "T": (.52, .52), "V": (.56, .56),
    "W": (.56, .56), "Y": (.52, .52), "A": (.56, .56), "X": (.70, .70),
    "K": (1.0, .62), "Z": (.76, .76), "I": (1.0, 1.0), "M": (.94, .94),
    "N": (.94, .94), "H": (.94, .94),
    "o": (.74, .74), "c": (.74, .62), "e": (.74, .66), "b": (1.0, .74),
    "d": (.74, 1.0), "p": (1.0, .74), "q": (.74, 1.0), "g": (.74, .82),
    "a": (.74, 1.0), "s": (.78, .78), "n": (1.0, .94), "m": (1.0, .94),
    "h": (1.0, .94), "u": (.94, 1.0), "r": (1.0, .48), "t": (.62, .58),
    "f": (.62, .52), "i": (1.0, 1.0), "j": (.70, .70), "l": (1.0, 1.0),
    "k": (1.0, .60), "v": (.60, .60), "w": (.60, .60), "x": (.68, .68),
    "y": (.60, .60), "z": (.76, .76),
    "0": (.70, .70), "1": (.70, .70), "2": (.70, .70), "3": (.70, .70),
    "4": (.70, .70), "5": (.70, .70), "6": (.70, .70), "7": (.70, .70),
    "8": (.70, .70), "9": (.70, .70),
}

# Every glyph the game can print: printable ASCII, plus the four non-ASCII
# marks the UI and the walkthrough actually use (a degree sign for the 45 deg
# snap, an en dash, a bullet for the numbered steps, an arrow for A -> B).
CHARSET = [chr(c) for c in range(0x20, 0x7F)] + ["°", "–", "—",
                                                "•", "→"]

NAMES = {
    " ": "space", "!": "exclam", '"': "quotedbl", "#": "numbersign",
    "$": "dollar", "%": "percent", "&": "ampersand", "'": "quotesingle",
    "(": "parenleft", ")": "parenright", "*": "asterisk", "+": "plus",
    ",": "comma", "-": "hyphen", ".": "period", "/": "slash",
    ":": "colon", ";": "semicolon", "<": "less", "=": "equal",
    ">": "greater", "?": "question", "@": "at", "[": "bracketleft",
    "\\": "backslash", "]": "bracketright", "^": "asciicircum",
    "_": "underscore", "`": "grave", "{": "braceleft", "|": "bar",
    "}": "braceright", "~": "asciitilde", "°": "degree",
    "–": "endash", "—": "emdash", "•": "bullet", "→": "arrowright",
}
for _c in "0123456789":
    NAMES[_c] = {"0": "zero", "1": "one", "2": "two", "3": "three",
                 "4": "four", "5": "five", "6": "six", "7": "seven",
                 "8": "eight", "9": "nine"}[_c]
for _c in "ABCDEFGHIJKLMNOPQRSTUVWXYZ":
    NAMES[_c] = _c
for _c in "abcdefghijklmnopqrstuvwxyz":
    NAMES[_c] = _c


def bowl(m, xl, ytop, ybot, xr, flat=0.30):
    """A flat-left, round-right bowl: B, D, P, R. Returns a path from
    (xl, ytop) over the top, round the right and back to (xl, ybot)."""
    cy = (ytop + ybot) * 0.5
    ry = (ytop - ybot) * 0.5
    rx = (xr - xl) * (1.0 - flat)
    xf = xr - rx
    return path(ln(xl, ytop, xf, ytop),
                arc(xf, cy, rx, ry, 90, -90),
                ln(xf, ybot, xl, ybot))


def arch(m, x0, x1, ytop, ybot, up=True):
    """The shoulder of n/m/h/r (up) or the bucket of u (down)."""
    cx = (x0 + x1) * 0.5
    rx = (x1 - x0) * 0.5
    if up:
        ry = ytop - ybot
        return path(arc(cx, ybot, rx, ry, 180, 0))
    ry = ytop - ybot
    return path(arc(cx, ytop, rx, ry, 180, 360))


def spine(m, top, bot, width, tail_top=32.0, tail_bot=-160.0):
    """S and s: two arcs meeting tangentially at the waist. `top`/`bot` are the
    skeleton extremes, `width` the skeleton width."""
    rx = width * 0.5
    ry = (top - bot) * 0.25
    cy_up = top - ry
    cy_lo = bot + ry
    cx = rx
    up = arc(cx, cy_up, rx, ry, tail_top, 270)
    lo = arc(cx, cy_lo, rx, ry, 90, tail_bot)
    return path(up, lo)


def GLYPHS(m):
    """char -> (paths, skeleton width). One dictionary, built per weight."""
    w = m.w
    CAP, XH, OVS = m.CAP, m.XH, m.OVS
    TF, BF, TR, BR = m.TF, m.BF, m.TR, m.BR
    XF, XR, AF, DF = m.XF, m.XR, m.AF, m.DF
    rxO, ryO, cyO = m.rxO, m.ryO, m.cyO
    rxo, ryo, cyo = m.rxo, m.ryo, m.cyo
    g = {}

    # ----------------------------------------------------------- uppercase --
    WA = 620.0
    bar_y = CAP * 0.285
    t = (bar_y - BF) / (TF - BF)
    g["A"] = ([path(ln(0, BF, WA * 0.5, TF), ln(WA * 0.5, TF, WA, BF)),
               path(ln(WA * 0.5 * t, bar_y, WA - WA * 0.5 * t, bar_y))], WA)

    WB = 520.0
    midB = CAP * 0.515
    g["B"] = ([path(ln(0, BF, 0, TF)),
               bowl(m, 0, TF, midB, WB * 0.90, 0.32),
               bowl(m, 0, midB, BF, WB, 0.30)], WB)

    g["C"] = ([path(arc(rxO, cyO, rxO, ryO, 40, 320))], 2 * rxO)

    WD = 560.0
    g["D"] = ([path(ln(0, BF, 0, TF)), bowl(m, 0, TF, BF, WD, 0.26)], WD)

    WE = 470.0
    g["E"] = ([path(ln(WE, TF, 0, TF), ln(0, TF, 0, BF), ln(0, BF, WE, BF)),
               path(ln(0, CAP * 0.505, WE * 0.88, CAP * 0.505))], WE)

    WF = 455.0
    g["F"] = ([path(ln(WF, TF, 0, TF), ln(0, TF, 0, BF)),
               path(ln(0, CAP * 0.505, WF * 0.90, CAP * 0.505))], WF)

    g["G"] = ([path(arc(rxO, cyO, rxO, ryO, 40, 360)),
               path(ln(2 * rxO, cyO, rxO * 0.98, cyO))], 2 * rxO)

    WH = 545.0
    g["H"] = ([path(ln(0, BF, 0, TF)), path(ln(WH, BF, WH, TF)),
               path(ln(0, CAP * 0.50, WH, CAP * 0.50))], WH)

    g["I"] = ([path(ln(0, BF, 0, TF))], 0.0)

    WJ = 390.0
    rj = WJ * 0.5
    g["J"] = ([path(ln(WJ, TF, WJ, BR + rj * 0.94),
                    arc(WJ - rj, BR + rj * 0.94, rj, rj * 0.94, 0, -180))], WJ)

    WK = 530.0
    k_join = CAP * 0.470
    k_jx = WK * (TF - k_join) / (TF - CAP * 0.415)
    g["K"] = ([path(ln(0, BF, 0, TF)),
               path(ln(WK, TF, 0, CAP * 0.415)),
               path(ln(WK - k_jx, k_join, WK, BF))], WK)

    WL = 440.0
    g["L"] = ([path(ln(0, TF, 0, BF), ln(0, BF, WL, BF))], WL)

    WM = 660.0
    g["M"] = ([path(ln(0, BF, 0, TF), ln(0, TF, WM * 0.5, CAP * 0.18),
                    ln(WM * 0.5, CAP * 0.18, WM, TF), ln(WM, TF, WM, BF))], WM)

    WN = 545.0
    g["N"] = ([path(ln(0, BF, 0, TF), ln(0, TF, WN, BF), ln(WN, BF, WN, TF))], WN)

    g["O"] = ([ring(rxO, cyO, rxO, ryO)], 2 * rxO)

    WP = 505.0
    g["P"] = ([path(ln(0, BF, 0, TF)), bowl(m, 0, TF, CAP * 0.435, WP, 0.30)], WP)

    g["Q"] = ([ring(rxO, cyO, rxO, ryO),
               path(ln(rxO * 1.06, CAP * 0.30, 2 * rxO * 0.99, BR - OVS * 1.6))],
              2 * rxO)

    WR = 515.0
    g["R"] = ([path(ln(0, BF, 0, TF)), bowl(m, 0, TF, CAP * 0.455, WR * 0.94, 0.30),
               path(ln(WR * 0.36, CAP * 0.455, WR, BF))], WR)

    WS = 500.0
    g["S"] = ([spine(m, TR, BR, WS)], WS)

    WT = 545.0
    g["T"] = ([path(ln(0, TF, WT, TF)), path(ln(WT * 0.5, TF, WT * 0.5, BF))], WT)

    WU = 530.0
    ru = WU * 0.5
    g["U"] = ([path(ln(0, TF, 0, BR + ru * 0.94),
                    arc(ru, BR + ru * 0.94, ru, ru * 0.94, 180, 360),
                    ln(WU, BR + ru * 0.94, WU, TF))], WU)

    WV = 600.0
    g["V"] = ([path(ln(0, TF, WV * 0.5, BR), ln(WV * 0.5, BR, WV, TF))], WV)

    WW = 855.0
    g["W"] = ([path(ln(0, TF, WW * 0.225, BR), ln(WW * 0.225, BR, WW * 0.5, CAP * 0.60),
                    ln(WW * 0.5, CAP * 0.60, WW * 0.775, BR),
                    ln(WW * 0.775, BR, WW, TF))], WW)

    WX = 555.0
    g["X"] = ([path(ln(0, TF, WX, BF)), path(ln(WX, TF, 0, BF))], WX)

    WY = 560.0
    yj = CAP * 0.455
    g["Y"] = ([path(ln(0, TF, WY * 0.5, yj), ln(WY * 0.5, yj, WY, TF)),
               path(ln(WY * 0.5, yj, WY * 0.5, BF))], WY)

    WZ = 520.0
    g["Z"] = ([path(ln(0, TF, WZ, TF), ln(WZ, TF, 0, BF), ln(0, BF, WZ, BF))], WZ)

    # ----------------------------------------------------------- lowercase --
    g["o"] = ([ring(rxo, cyo, rxo, ryo)], 2 * rxo)
    g["b"] = ([path(ln(0, BF, 0, AF)), ring(rxo, cyo, rxo, ryo)], 2 * rxo)
    g["d"] = ([path(ln(2 * rxo, BF, 2 * rxo, AF)), ring(rxo, cyo, rxo, ryo)], 2 * rxo)
    g["p"] = ([path(ln(0, DF, 0, XF)), ring(rxo, cyo, rxo, ryo)], 2 * rxo)
    g["q"] = ([path(ln(2 * rxo, DF, 2 * rxo, XF)), ring(rxo, cyo, rxo, ryo)], 2 * rxo)
    g["c"] = ([path(arc(rxo, cyo, rxo, ryo, 42, 318))], 2 * rxo)
    g["e"] = ([path(arc(rxo, cyo, rxo, ryo, 0, 303)),
               path(ln(0, cyo, 2 * rxo, cyo))], 2 * rxo)

    # single-storey g: the o, a right stem, and a hook into the descender.
    hr = 148.0
    g["g"] = ([ring(rxo, cyo, rxo, ryo),
               path(ln(2 * rxo, cyo, 2 * rxo, m.DESC + hr * 0.92),
                    arc(2 * rxo - hr, m.DESC + hr * 0.92, hr, hr * 0.92, 0, -168))],
              2 * rxo)

    # double-storey a. A geometric single-storey a is one circle away from an
    # o at 12 px, and this UI prints a lot of 12 px text.
    a_top = XH * 0.700
    rya = (a_top - w * 0.5 - BR) * 0.5
    cya = BR + rya
    rxa = rya * 1.26
    WAA = 2 * rxa
    spring = XH * 0.735
    g["a"] = ([path(ln(WAA, BF, WAA, spring)),
               ring(rxa, cya, rxa, rya),
               path(arc(rxa, spring, rxa, XR - spring, 0, 180))], WAA)

    WN2 = 2 * rxo * 0.88
    g["n"] = ([path(ln(0, BF, 0, XF - (WN2 * 0.5) * 0.02)),
               arch(m, 0, WN2, XR, XR - WN2 * 0.5),
               path(ln(WN2, XR - WN2 * 0.5, WN2, BF))], WN2)
    g["h"] = ([path(ln(0, BF, 0, AF)),
               arch(m, 0, WN2, XR, XR - WN2 * 0.5),
               path(ln(WN2, XR - WN2 * 0.5, WN2, BF))], WN2)
    g["m"] = ([path(ln(0, BF, 0, XF)),
               arch(m, 0, WN2, XR, XR - WN2 * 0.5),
               path(ln(WN2, XR - WN2 * 0.5, WN2, BF)),
               arch(m, WN2, 2 * WN2, XR, XR - WN2 * 0.5),
               path(ln(2 * WN2, XR - WN2 * 0.5, 2 * WN2, BF))], 2 * WN2)
    g["u"] = ([path(ln(0, XF, 0, BR + WN2 * 0.5)),
               arch(m, 0, WN2, BR + WN2 * 0.5, BR, up=False),
               path(ln(WN2, BR + WN2 * 0.5, WN2, XF))], WN2)

    WR2 = 300.0
    g["r"] = ([path(ln(0, BF, 0, XF)),
               path(arc(WR2, XR - WR2 * 0.62, WR2, WR2 * 0.62, 180, 90))], WR2)

    g["i"] = ([path(ln(0, BF, 0, XF)), dot(0, XH + w * 1.35 + 42)], 0.0)

    WJ2 = 200.0
    rj2 = 128.0
    g["j"] = ([path(ln(WJ2, XF, WJ2, m.DESC + rj2 * 0.9),
                    arc(WJ2 - rj2, m.DESC + rj2 * 0.9, rj2, rj2 * 0.9, 0, -170)),
               dot(WJ2, XH + w * 1.35 + 42)], WJ2)

    g["l"] = ([path(ln(0, BF, 0, AF))], 0.0)

    WK2 = 430.0
    k2_join = XH * 0.415
    k2_jx = WK2 * (XF - k2_join) / (XF - XH * 0.335)
    g["k"] = ([path(ln(0, BF, 0, AF)),
               path(ln(WK2, XF, 0, XH * 0.335)),
               path(ln(WK2 - k2_jx, k2_join, WK2, BF))], WK2)

    ft = 130.0
    fr = 152.0
    g["f"] = ([path(ln(ft, BF, ft, AF - fr * 0.94),
                    arc(ft + fr, AF - fr * 0.94, fr, fr * 0.94, 180, 90)),
               path(ln(0, XF, ft + 155, XF))], ft + fr)

    tt = 175.0
    tr = 150.0
    g["t"] = ([path(ln(tt, XH * 1.34, tt, BR + tr * 0.94),
                    arc(tt + tr, BR + tr * 0.94, tr, tr * 0.94, 180, 270)),
               path(ln(22, XF, tt + 148, XF))], tt + tr)

    WS2 = 400.0
    g["s"] = ([spine(m, XR, BR, WS2, 30.0, -158.0)], WS2)

    WV2 = 470.0
    g["v"] = ([path(ln(0, XF, WV2 * 0.5, BR), ln(WV2 * 0.5, BR, WV2, XF))], WV2)

    WW2 = 690.0
    g["w"] = ([path(ln(0, XF, WW2 * 0.225, BR),
                    ln(WW2 * 0.225, BR, WW2 * 0.5, XH * 0.60),
                    ln(WW2 * 0.5, XH * 0.60, WW2 * 0.775, BR),
                    ln(WW2 * 0.775, BR, WW2, XF))], WW2)

    WX2 = 440.0
    g["x"] = ([path(ln(0, XF, WX2, BF)), path(ln(WX2, XF, 0, BF))], WX2)

    WY2 = 470.0
    ytail_x = WY2 * 0.135
    ytail_y = m.DESC + w * 0.5
    yjoin_y = XH * 0.235
    yjoin_x = WY2 + (ytail_x - WY2) * (XF - yjoin_y) / (XF - ytail_y)
    g["y"] = ([path(ln(WY2, XF, ytail_x, ytail_y)),
               path(ln(0, XF, yjoin_x, yjoin_y))], WY2)

    WZ2 = 425.0
    g["z"] = ([path(ln(0, XF, WZ2, XF), ln(WZ2, XF, 0, BF), ln(0, BF, WZ2, BF))], WZ2)

    # -------------------------------------------------------------- digits --
    # Tabular: the advance is forced equal in build(); these are the drawings.
    D_W = 430.0
    dr = D_W * 0.5
    dry = (TR - BR) * 0.5
    g["0"] = ([ring(dr, cyO, dr, dry)], D_W)

    # The one is FOOTED, which no other glyph here is. Two reasons, both about
    # this UI rather than about taste: a bare geometric 1 is a bare vertical
    # and so are l and I, and the figures are tabular, so a narrow 1 would sit
    # marooned in the middle of a slot sized for a zero. The foot fixes both.
    o_x = D_W * 0.55
    g["1"] = ([path(ln(o_x - 195, CAP * 0.775, o_x, TF), ln(o_x, TF, o_x, BF)),
               path(ln(o_x - 172, BF, o_x + 172, BF))], D_W)

    r2 = D_W * 0.5
    cy2 = TR - r2 * 0.94
    g["2"] = ([path(arc(r2, cy2, r2, r2 * 0.94, 178, -18),
                    ln(D_W * 0.95, cy2 - r2 * 0.94 * 0.31, 0, BF),
                    ln(0, BF, D_W, BF))], D_W)

    r3 = D_W * 0.5
    ry3 = (TR - BR) * 0.27
    g["3"] = ([path(arc(r3 * 0.94, TR - ry3, r3 * 0.94, ry3, 172, -80)),
               path(arc(r3, BR + ry3, r3, ry3, 88, -172))], D_W)

    g["4"] = ([path(ln(D_W * 0.74, BF, D_W * 0.74, TF), ln(D_W * 0.74, TF, 0, CAP * 0.245),
                    ln(0, CAP * 0.245, D_W, CAP * 0.245))], D_W)

    ry5 = (CAP * 0.60 - BR) * 0.5
    g["5"] = ([path(ln(D_W * 0.92, TF, D_W * 0.10, TF), ln(D_W * 0.10, TF, 0, CAP * 0.575)),
               path(arc(D_W * 0.5, BR + ry5, D_W * 0.5, ry5, 132, -168))], D_W)

    ry6 = (CAP * 0.545 - BR) * 0.5
    g["6"] = ([path(arc(D_W * 0.5, TR - (TR - BR) * 0.35,
                        D_W * 0.5, (TR - BR) * 0.35, 84, 200)),
               ring(D_W * 0.5, BR + ry6, D_W * 0.5, ry6)], D_W)

    g["7"] = ([path(ln(0, TF, D_W, TF), ln(D_W, TF, D_W * 0.24, BF))], D_W)

    ry8a = (TR - BR) * 0.225
    ry8b = (TR - BR) * 0.275
    g["8"] = ([ring(D_W * 0.5, TR - ry8a, D_W * 0.415, ry8a),
               ring(D_W * 0.5, BR + ry8b, D_W * 0.5, ry8b)], D_W)

    ry9 = (CAP * 0.545 - BR) * 0.5
    g["9"] = ([path(arc(D_W * 0.5, BR + (TR - BR) * 0.35,
                        D_W * 0.5, (TR - BR) * 0.35, 264, 380)),
               ring(D_W * 0.5, TR - ry9, D_W * 0.5, ry9)], D_W)

    # --------------------------------------------------------- punctuation --
    g[" "] = ([], 300.0 - 2 * m.sb)

    g["."] = ([dot(0, BF)], 0.0)
    g[","] = ([path(ln(30, BF + 10, -50, BF - 150))], 0.0)
    g[":"] = ([dot(0, BF), dot(0, XF - w * 0.1)], 0.0)
    g[";"] = ([path(ln(30, BF + 10, -50, BF - 150)), dot(0, XF - w * 0.1)], 0.0)
    g["!"] = ([path(ln(0, CAP * 0.245, 0, TF)), dot(0, BF)], 0.0)
    g["?"] = ([path(arc(150, TR - 150 * 0.94, 150, 150 * 0.94, 190, -30),
                    ln(150 + 150 * 0.866, TR - 150 * 0.94 - 150 * 0.94 * 0.5,
                       150, CAP * 0.315)),
               dot(150, BF)], 300.0)
    g["'"] = ([path(ln(0, CAP * 0.68, 0, TF))], 0.0)
    g['"'] = ([path(ln(0, CAP * 0.68, 0, TF)),
               path(ln(150, CAP * 0.68, 150, TF))], 150.0)
    g["`"] = ([path(ln(0, TF, 120, CAP * 0.80))], 120.0)

    pr_x, pr_y, pr_c = 430.0, 566.0, CAP * 0.415
    g["("] = ([path(arc(pr_x, pr_c, pr_x, pr_y, 130, 230))], pr_x * 0.357)
    g[")"] = ([path(arc(-pr_x * 0.643, pr_c, pr_x, pr_y, 50, -50))], pr_x * 0.357)
    g["["] = ([path(ln(140, TR + 20, 0, TR + 20), ln(0, TR + 20, 0, BR - 20),
                    ln(0, BR - 20, 140, BR - 20))], 140.0)
    g["]"] = ([path(ln(0, TR + 20, 140, TR + 20), ln(140, TR + 20, 140, BR - 20),
                    ln(140, BR - 20, 0, BR - 20))], 140.0)
    g["{"] = ([path(ln(170, TR + 20, 110, TR + 20),
                    arc(110, TR + 20 - 120, 60, 120, 90, 180),
                    ln(50, CAP * 0.62, 50, CAP * 0.44),
                    ln(50, CAP * 0.44, 0, CAP * 0.36),
                    ln(0, CAP * 0.36, 50, CAP * 0.28),
                    ln(50, CAP * 0.28, 50, BR - 20 + 120),
                    arc(110, BR - 20 + 120, 60, 120, 180, 270),
                    ln(110, BR - 20, 170, BR - 20))], 170.0)
    g["}"] = ([path(ln(0, TR + 20, 60, TR + 20),
                    arc(60, TR + 20 - 120, 60, 120, 90, 0),
                    ln(120, CAP * 0.62, 120, CAP * 0.44),
                    ln(120, CAP * 0.44, 170, CAP * 0.36),
                    ln(170, CAP * 0.36, 120, CAP * 0.28),
                    ln(120, CAP * 0.28, 120, BR - 20 + 120),
                    arc(60, BR - 20 + 120, 60, 120, 0, -90),
                    ln(60, BR - 20, 0, BR - 20))], 170.0)

    g["-"] = ([path(ln(0, CAP * 0.375, 250, CAP * 0.375))], 250.0)
    g["–"] = ([path(ln(0, CAP * 0.375, 420, CAP * 0.375))], 420.0)
    g["—"] = ([path(ln(0, CAP * 0.375, 700, CAP * 0.375))], 700.0)
    g["_"] = ([path(ln(0, m.DESC * 0.62, 500, m.DESC * 0.62))], 500.0)
    g["+"] = ([path(ln(0, CAP * 0.375, 400, CAP * 0.375)),
               path(ln(200, CAP * 0.375 - 200, 200, CAP * 0.375 + 200))], 400.0)
    g["="] = ([path(ln(0, CAP * 0.245, 400, CAP * 0.245)),
               path(ln(0, CAP * 0.505, 400, CAP * 0.505))], 400.0)
    g["<"] = ([path(ln(370, CAP * 0.635, 0, CAP * 0.375),
                    ln(0, CAP * 0.375, 370, CAP * 0.115))], 370.0)
    g[">"] = ([path(ln(0, CAP * 0.635, 370, CAP * 0.375),
                    ln(370, CAP * 0.375, 0, CAP * 0.115))], 370.0)
    g["~"] = ([path(arc(105, CAP * 0.375, 105, 78, 180, 0),
                    arc(315, CAP * 0.375, 105, 78, 180, 360))], 420.0)
    g["^"] = ([path(ln(0, CAP * 0.58, 175, TF), ln(175, TF, 350, CAP * 0.58))], 350.0)
    g["|"] = ([path(ln(0, m.DESC + 40, 0, TR + 20))], 0.0)
    g["/"] = ([path(ln(0, m.DESC + 40, 380, TR + 20))], 380.0)
    g["\\"] = ([path(ln(0, TR + 20, 380, m.DESC + 40))], 380.0)

    g["*"] = ([path(ln(175, CAP * 0.56, 175, TF)),
               path(ln(24, CAP * 0.64, 326, CAP * 0.90)),
               path(ln(326, CAP * 0.64, 24, CAP * 0.90))], 350.0)
    g["#"] = ([path(ln(70, BF, 160, TF)), path(ln(300, BF, 390, TF)),
               path(ln(0, CAP * 0.28, 430, CAP * 0.28)),
               path(ln(30, CAP * 0.60, 460, CAP * 0.60))], 460.0)

    g["$"] = ([spine(m, TR - 60, BR + 60, 440.0),
               path(ln(220, BR - 10, 220, TR + 10))], 440.0)

    pr = 128.0
    g["%"] = ([ring(pr, TR - pr * 0.94, pr, pr * 0.94),
               ring(560 - pr, BR + pr * 0.94, pr, pr * 0.94),
               path(ln(560, TR, 0, BR))], 560.0)

    # &: one stroke. Out along the tail, round the lower bowl, up into the
    # small upper loop, and away down the leg — the path an ampersand has
    # always taken, with both bowls made circular because this is a geometric
    # sans and that is the whole argument of the face.
    aw = 600.0
    lcx, lcy, lrx, lry = 245.0, BR + 215.0, 245.0, 215.0
    ucx, ur = 252.0, 142.0
    ucy = TR - ur

    def _pt(cx, cy, rx, ry, deg):
        a = math.radians(deg)
        return (cx + rx * math.cos(a), cy + ry * math.sin(a))

    g["&"] = ([path(ln(aw, CAP * 0.50, *_pt(lcx, lcy, lrx, lry, -18)),
                    arc(lcx, lcy, lrx, lry, -18, -196),
                    ln(*(_pt(lcx, lcy, lrx, lry, -196)
                         + _pt(ucx, ucy, ur, ur, 214))),
                    arc(ucx, ucy, ur, ur, 214, -26),
                    ln(*(_pt(ucx, ucy, ur, ur, -26) + (aw * 0.97, BF))))], aw)

    g["@"] = ([ring(240, cyO, 118, 118),
               path(arc(240, cyO, 330, 330, -35, 300))], 480.0)

    g["°"] = ([ring(110, TF - 110, 110, 110)], 220.0)
    g["•"] = ([disc(105, CAP * 0.375, 105)], 210.0)
    g["→"] = ([path(ln(0, CAP * 0.375, 520, CAP * 0.375)),
                    path(ln(340, CAP * 0.375 + 170, 520, CAP * 0.375),
                         ln(520, CAP * 0.375, 340, CAP * 0.375 - 170))], 520.0)

    return g


# =====================================================================
#  kerning
# =====================================================================
# Hand-set, and short on purpose: the sidebearings above do most of the work,
# and a kern table full of guesses is worse than none. These are the pairs a
# monolinear geometric sans genuinely cannot space out of trouble — an open
# diagonal or an overhanging arm next to a round or a low mark.
def kern_pairs(m):
    u = m.UPM / 1000.0
    K = {}

    def add(lefts, rights, value):
        for a in lefts:
            for b in rights:
                K[(a, b)] = int(round(value * u))

    add("TVWY", "aceosugdq", -52)
    add("TVWY", ".,", -95)
    add("TVWY", "AJ", -58)
    add("AJ", "TVWY", -58)
    add("A", "vwy", -34)
    add("FP", ".,", -105)
    add("FPT", "aeouc", -34)
    add("LT", "TVWY", -60)
    add("L", "y", -38)
    add("rvwy", ".,", -60)
    add("f", ".,", -40)
    add("P", "AJ", -50)
    add("K", "oeuc", -30)
    add("R", "TVWY", -34)
    add("D", "AVWJ", -30)
    add("O", "AVWXTJ", -22)
    add("kv", "o", -20)
    add("o", "vwyx", -18)
    add("–-", "0123456789", -20)
    return K
