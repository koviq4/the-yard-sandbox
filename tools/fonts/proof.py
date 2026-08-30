"""Proof sheets for Yard Sans, rendered through FreeType (Pillow).

Godot rasterises text with FreeType too, so what these PNGs show is what the
game will show — which means the letterforms can be judged, and fixed, without
spending a Godot launch. (NOTES.md: every launch on this machine leaks a
process corpse, so the cost is per launch, not per check.)

Everything is drawn on ART_DIRECTION.md §3's UI colours — `#2b2e33` slate,
`#e8eaed` text, `#3db8f2` accent — at §8's three sizes, because "is this
legible" is a question about the real pairing and not about black on white.
"""

import os

SLATE = (43, 46, 51)
TEXT = (232, 234, 237)
ACCENT = (61, 184, 242)
DIM = (150, 154, 160)

SIZES = [(18, "18 px / cap 13.0 - the title size"),
         (14, "14 px / cap 10.1 - the body size"),
         (12, "12 px / cap 8.6 - the small size")]

PARA = ("Grip Beam. Hold left mouse to carry a prop; the heavier it is, the "
        "further it lags behind the crosshair. Press Shift+E the moment you "
        "pick something up and it rounds to the nearest 45 degrees on every "
        "axis, so a crate lands flat instead of on its corner. Right-click "
        "while holding to freeze it, even mid-fall; press R to unfreeze "
        "whatever you are pointing at.")

UI_STRINGS = [
    "SPAWN MENU", "Crates & Totes", "Wooden Crate  74.8 kg",
    "[Q] CLOSE   [WHEEL] SCROLL   [TYPE] FILTER",
    "1 -> 4 WHEELS      2 -> 2 THRUSTERS      5 -> 1 CHARGE",
    "0123456789  0.00 m  1,149 kg  16.85 m/s  45°  99%",
    "Illegible? Ill 1l0O rn m — vvw", "the quick brown fox jumps over 13 lazy dogs",
]


def render(paths, root):
    from PIL import Image, ImageDraw, ImageFont
    out_dir = os.path.join(root, "progress", "shots")
    os.makedirs(out_dir, exist_ok=True)

    for path in paths:
        base = os.path.splitext(os.path.basename(path))[0]

        # ---------------------------------------------- 1. the whole charset -
        img = Image.new("RGB", (1180, 560), SLATE)
        d = ImageDraw.Draw(img)
        big = ImageFont.truetype(path, 46)
        lab = ImageFont.truetype(path, 13)
        d.text((24, 14), base + "  —  every glyph, 46 px", font=lab, fill=ACCENT)
        rows = ["ABCDEFGHIJKLM", "NOPQRSTUVWXYZ", "abcdefghijklm",
                "nopqrstuvwxyz", "0123456789 &@#$%",
                ".,:;!?'\"()[]{}", "+-=*/\\<>^~_|`", "°–•→"]
        y = 46
        for r in rows:
            d.text((24, y), r, font=big, fill=TEXT)
            y += 62
        img.save(os.path.join(out_dir, "font_proof_%s_glyphs.png" % base))

        # ------------------------------------------- 2. the three §8 sizes ---
        img = Image.new("RGB", (960, 700), SLATE)
        d = ImageDraw.Draw(img)
        y = 18
        for px, caption in SIZES:
            f = ImageFont.truetype(path, px)
            d.text((22, y), caption, font=lab, fill=ACCENT)
            y += 22
            for line in _wrap(d, PARA, f, 900):
                d.text((22, y), line, font=f, fill=TEXT)
                y += int(px * 1.45)
            y += 10
            for s in UI_STRINGS:
                d.text((22, y), s, font=f, fill=TEXT if "SPAWN" in s else DIM)
                y += int(px * 1.4)
            y += 20
        img.save(os.path.join(out_dir, "font_proof_%s_sizes.png" % base))
        print("[proof] %s" % base)

    # ------------------------------------------ 3. the two weights together --
    if len(paths) >= 2:
        from PIL import Image, ImageDraw, ImageFont
        img = Image.new("RGB", (960, 420), SLATE)
        d = ImageDraw.Draw(img)
        lab = ImageFont.truetype(paths[0], 13)
        y = 16
        for px in (18, 14, 12):
            reg = ImageFont.truetype(paths[0], px)
            bold = ImageFont.truetype(paths[1], px)
            d.text((22, y), "%d px — Regular then Bold" % px, font=lab, fill=ACCENT)
            y += 22
            d.text((22, y), "Build your first cart — spawn a chassis, weld it, "
                            "four wheels, bind them, drive.", font=reg, fill=TEXT)
            y += int(px * 1.5)
            d.text((22, y), "Build your first cart — spawn a chassis, weld it, "
                            "four wheels, bind them, drive.", font=bold, fill=TEXT)
            y += int(px * 1.5) + 26
        img.save(os.path.join(os.path.join(root, "progress", "shots"),
                              "font_proof_weights.png"))
        print("[proof] weights")


def _wrap(draw, text, font, width):
    words = text.split()
    lines, line = [], ""
    for w in words:
        trial = w if not line else line + " " + w
        if draw.textlength(trial, font=font) <= width or not line:
            line = trial
        else:
            lines.append(line)
            line = w
    if line:
        lines.append(line)
    return lines
