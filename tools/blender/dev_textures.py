"""Generate the calibration ("dev texture") family — ART_DIRECTION.md hard rule 3.

Exact grid math, never freehand:
  * 128 px/m throughout, so every member of the family has IDENTICAL line
    weight and unit spacing in world units — that is what makes it a family.
  * minor gridlines every 0.25 m, major gridlines every 1.00 m
  * registration crosses at the FOUR CORNERS OF THE PANEL and nowhere else
  * a 5x7 bitmap-font label in every 1 m cell giving its (x, y) metre index,
    counted from the panel's bottom-left corner
  * one "1m" caption per panel

ONE TEXTURE PER PANEL SIZE. The previous version was a single 4 m tile repeated
over each wall by world-space triplanar UVs, which had two hard-rule problems:

  * triplanar mirrors albedo on -X faces, so every unit label on the
    PLAZA-FACING side of every test wall read back to front; and
  * a 4 m tile on an 8 m wall face put corner registration crosses and a second
    "1m" caption in the middle of the wall, which is not what a registration
    mark means (hard rule 3).

The test walls are 8 m wide and 2 / 4 / 8 m tall (ART_DIRECTION.md §6), so the
family is those three panel shapes in both bases. Each is mapped to its wall
face with explicit per-face UVs (Yard._dev_wall_mesh), one texture per face, no
tiling — so the crosses land on the wall's real corners and the labels read the
right way round from the plaza.

Output: assets/textures/dev_grid_{a,b}_{8x2,8x4,8x8}.png
Run:  tools/bin/blend.sh tools/blender/dev_textures.py
"""
import sys, os
sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import _common as C
import bpy
import numpy as np

root = C.root_arg()
C.wipe()

PX_PER_M = 128
MINOR_M = 0.25
MAJOR_M = 1.0

MINOR_PX = 2                            # line widths are derived, not eyeballed
MAJOR_PX = 5
REG_ARM_PX = 40                         # registration cross arm, 0.31 m
REG_PX = 5
GLYPH_SCALE = 3                         # 5x7 font -> 15x21 px labels
LABEL_INSET = 12

# 8 m wide is every test wall; 2 / 4 / 8 m are the three heights of §6.
PANELS = [(8.0, 2.0), (8.0, 4.0), (8.0, 8.0)]

# 5x7 bitmap font, MSB-left. Exact table, so labels are never freehand.
FONT = {
    "0": ["01110", "10001", "10011", "10101", "11001", "10001", "01110"],
    "1": ["00100", "01100", "00100", "00100", "00100", "00100", "01110"],
    "2": ["01110", "10001", "00001", "00010", "00100", "01000", "11111"],
    "3": ["11111", "00010", "00100", "00010", "00001", "10001", "01110"],
    "4": ["00010", "00110", "01010", "10010", "11111", "00010", "00010"],
    "5": ["11111", "10000", "11110", "00001", "00001", "10001", "01110"],
    "6": ["00110", "01000", "10000", "11110", "10001", "10001", "01110"],
    "7": ["11111", "00001", "00010", "00100", "01000", "01000", "01000"],
    "8": ["01110", "10001", "10001", "01110", "10001", "10001", "01110"],
    "9": ["01110", "10001", "10001", "01111", "00001", "00010", "01100"],
    ".": ["00000", "00000", "00000", "00000", "00000", "01100", "01100"],
    "m": ["00000", "00000", "11010", "10101", "10101", "10101", "10101"],
}


def _hex_rgb(h):
    h = h.lstrip("#")
    return np.array([int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4)], dtype=np.float32)


def _stamp_text(mask, text, ox, oy, scale=GLYPH_SCALE):
    """Blit `text` into a boolean mask with its top-left at (ox, oy)."""
    h, w = mask.shape
    cx = ox
    for ch in text:
        rows = FONT.get(ch)
        if rows is None:
            cx += 6 * scale
            continue
        for ry, row in enumerate(rows):
            for rx, bit in enumerate(row):
                if bit != "1":
                    continue
                x0, y0 = cx + rx * scale, oy + ry * scale
                if 0 <= x0 < w - scale and 0 <= y0 < h - scale:
                    mask[y0:y0 + scale, x0:x0 + scale] = True
        cx += 6 * scale


def build(base_hex, line_hex, reg_hex, panel_w_m, panel_h_m, out_name):
    W = int(round(panel_w_m * PX_PER_M))
    H = int(round(panel_h_m * PX_PER_M))
    X, Y = np.meshgrid(np.arange(W, dtype=np.float32), np.arange(H, dtype=np.float32))

    base = _hex_rgb(base_hex)
    line = _hex_rgb(line_hex)
    reg = _hex_rgb(reg_hex)

    img = np.empty((H, W, 3), dtype=np.float32)
    img[:] = base

    def lines(step_m, width_px, colour):
        mask = np.zeros((H, W), dtype=bool)
        half = width_px * 0.5
        step = step_m * PX_PER_M
        n = int(round(panel_w_m / step_m))
        for i in range(n + 1):
            # clamp so the two border lines sit fully inside the panel
            c = min(max(i * step, half), W - half)
            mask |= np.abs(X - c) < half
        n = int(round(panel_h_m / step_m))
        for i in range(n + 1):
            c = min(max(i * step, half), H - half)
            mask |= np.abs(Y - c) < half
        img[mask] = colour

    lines(MINOR_M, MINOR_PX, line * 0.55 + base * 0.45)   # minors are a hairline
    lines(MAJOR_M, MAJOR_PX, line)

    # --- registration crosses: THE FOUR PANEL CORNERS, nothing else ---------
    mask = np.zeros((H, W), dtype=bool)
    half = REG_PX * 0.5
    for cx in (half, W - half):
        for cy in (half, H - half):
            dx = np.abs(X - cx)
            dy = np.abs(Y - cy)
            mask |= (dx < REG_PX) & (dy < REG_ARM_PX)
            mask |= (dy < REG_PX) & (dx < REG_ARM_PX)
    img[mask] = reg

    # --- unit labels: metre index of each 1 m cell, counted from bottom-left -
    major_px = int(MAJOR_M * PX_PER_M)
    cols = int(round(panel_w_m / MAJOR_M))
    rows = int(round(panel_h_m / MAJOR_M))
    mask = np.zeros((H, W), dtype=bool)
    for ry in range(rows):
        for cxi in range(cols):
            # ry counts image rows from the top; the label counts metres up
            _stamp_text(mask, "%d.%d" % (cxi, rows - 1 - ry),
                        cxi * major_px + LABEL_INSET,
                        ry * major_px + LABEL_INSET)
    # one "1m" caption, in the bottom-left cell, under its label
    _stamp_text(mask, "1m", LABEL_INSET,
                H - LABEL_INSET - 7 * GLYPH_SCALE)
    img[mask] = reg * 0.75 + base * 0.25

    # Byte-buffer Blender images take sRGB values straight through to the PNG.
    rgba = np.ones((H, W, 4), dtype=np.float32)
    rgba[:, :, :3] = np.clip(img, 0.0, 1.0)
    rgba = np.flipud(rgba)               # Blender buffers are bottom-row-first

    out_rel = os.path.join("assets", "textures", out_name)
    out = os.path.join(root, out_rel)
    os.makedirs(os.path.dirname(out), exist_ok=True)

    im = bpy.data.images.new(out_name, width=W, height=H, alpha=False,
                             float_buffer=False)
    im.pixels.foreach_set(rgba.ravel())
    im.file_format = "PNG"
    im.filepath_raw = out
    im.save()
    print("DEV_TEX_OK", out_rel, W, "x", H, os.path.getsize(out))


for tag, base, ln in (("a", "dev_a", "dev_line_a"), ("b", "dev_b", "dev_line_b")):
    for pw, ph in PANELS:
        build(C.PALETTE[base], C.PALETTE[ln], C.PALETTE["dev_reg"], pw, ph,
              "dev_grid_%s_%dx%d.png" % (tag, int(pw), int(ph)))
print("DEV_TEXTURES_DONE")
