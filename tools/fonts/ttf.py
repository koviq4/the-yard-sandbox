"""A minimal TrueType (.ttf) writer — pure Python 3, no dependencies.

ART_DIRECTION.md §8 ends with "One clean geometric sans for all UI, shipped in
the project. No default theme font anywhere", and BRIEF.md's hard pipeline rule
1 says every asset in this project is produced by a re-runnable script and that
nothing may be downloaded. A .ttf pulled off a foundry's website satisfies
neither, so the font this game ships is DRAWN by tools/fonts/yard_sans.py and
assembled into a real font file by this module.

WHAT IT WRITES. The eleven tables FreeType and HarfBuzz actually need to shape
and rasterise Latin text:

    head maxp hhea hmtx cmap loca glyf name post OS/2 kern

Outlines are polygons: every point is on-curve, so there is no quadratic
control-point bookkeeping and nothing to get subtly wrong. The design side
(yard_sans.py) flattens its arcs at 12 degrees, which at the sizes §8 asks for
(18/14/12 px) is a deviation of about 0.03 px — well under a rasteriser's own
quantisation.

CONTOURS MAY OVERLAP, ON PURPOSE. TrueType fills with the NON-ZERO winding
rule, so a shape assembled out of many same-wound convex pieces (which is
exactly what stroking a skeleton produces: a quad per segment, a wedge per
joint) unions itself in the rasteriser with no seams and no boolean geometry
code. Every contour this module receives is normalised to counter-clockwise by
the caller for that reason. A counter — the hole in an O — is simply a region
no piece covers.

Not written, and why: no GPOS (the `kern` table below is the legacy format and
HarfBuzz falls back to it when a font has no GPOS `kern` feature), no hinting
programs (the outlines are drawn for a rasteriser with anti-aliasing, and
Godot's is), no `gasp`, no composite glyphs.
"""

import struct


def _pad4(b: bytes) -> bytes:
    return b + b"\0" * ((4 - len(b) % 4) % 4)


def _checksum(b: bytes) -> int:
    b = _pad4(b)
    total = 0
    for i in range(0, len(b), 4):
        total = (total + struct.unpack(">I", b[i:i + 4])[0]) & 0xFFFFFFFF
    return total


class Glyph:
    """One glyph: a name, a unicode codepoint, an advance, and its contours.

    `contours` is a list of point lists, each point an (x, y) pair of ints in
    font units. An empty list is a blank glyph (space), which TrueType encodes
    as zero bytes of outline rather than as an empty box.
    """

    def __init__(self, name, codepoint, advance, contours):
        self.name = name
        self.codepoint = codepoint
        self.advance = int(round(advance))
        self.contours = [[(int(round(x)), int(round(y))) for x, y in c]
                         for c in contours]

    def bbox(self):
        pts = [p for c in self.contours for p in c]
        if not pts:
            return (0, 0, 0, 0)
        xs = [p[0] for p in pts]
        ys = [p[1] for p in pts]
        return (min(xs), min(ys), max(xs), max(ys))

    def lsb(self):
        return self.bbox()[0]

    def n_points(self):
        return sum(len(c) for c in self.contours)

    def to_glyf(self) -> bytes:
        if not self.contours:
            return b""
        x0, y0, x1, y1 = self.bbox()
        out = struct.pack(">hhhhh", len(self.contours), x0, y0, x1, y1)
        end = -1
        ends = []
        for c in self.contours:
            end += len(c)
            ends.append(end)
        out += b"".join(struct.pack(">H", e) for e in ends)
        out += struct.pack(">H", 0)                       # no instructions
        pts = [p for c in self.contours for p in c]
        # Every point on-curve (flag bit 0). No repeat/short compression: the
        # saving is not worth a second encoder to get wrong.
        out += bytes([0x01]) * len(pts)
        px = 0
        xs = b""
        for x, _y in pts:
            xs += struct.pack(">h", x - px)
            px = x
        py = 0
        ys = b""
        for _x, y in pts:
            ys += struct.pack(">h", y - py)
            py = y
        return out + xs + ys


class FontSpec:
    """Everything the tables need that is not a glyph outline."""

    def __init__(self, family, subfamily, version_str, upm, ascent, descent,
                 line_gap, cap_height, x_height, weight_class, is_bold,
                 copyright_str, underline_pos=-110, underline_thick=60):
        self.family = family
        self.subfamily = subfamily
        self.version_str = version_str
        self.upm = upm
        self.ascent = ascent
        self.descent = descent          # negative
        self.line_gap = line_gap
        self.cap_height = cap_height
        self.x_height = x_height
        self.weight_class = weight_class
        self.is_bold = is_bold
        self.copyright = copyright_str
        self.underline_pos = underline_pos
        self.underline_thick = underline_thick

    @property
    def full_name(self):
        return "%s %s" % (self.family, self.subfamily)

    @property
    def ps_name(self):
        return "%s-%s" % (self.family.replace(" ", ""),
                          self.subfamily.replace(" ", ""))


def build(spec: FontSpec, glyphs, kern_pairs=None) -> bytes:
    """Assemble a .ttf. `glyphs[0]` MUST be .notdef.

    `kern_pairs` is {(left_name, right_name): value_in_units}.
    """
    kern_pairs = kern_pairs or {}
    gid = {g.name: i for i, g in enumerate(glyphs)}
    n = len(glyphs)

    # ---------------------------------------------------------------- glyf --
    glyf = b""
    loca = [0]
    for g in glyphs:
        glyf += _pad4(g.to_glyf())
        loca.append(len(glyf))
    loca_t = b"".join(struct.pack(">I", o) for o in loca)   # long format

    # ---------------------------------------------------------------- hmtx --
    hmtx = b""
    for g in glyphs:
        hmtx += struct.pack(">Hh", g.advance, g.lsb())

    # ---------------------------------------------------------------- head --
    boxes = [g.bbox() for g in glyphs if g.contours]
    x0 = min(b[0] for b in boxes)
    y0 = min(b[1] for b in boxes)
    x1 = max(b[2] for b in boxes)
    y1 = max(b[3] for b in boxes)
    # A fixed timestamp: this file must be byte-identical when re-run, or "the
    # asset is regenerable" is a claim nobody can check. 2026-01-01 in
    # LONGDATETIME (seconds since 1904-01-01).
    stamp = 3849984000
    head = struct.pack(
        ">IIIIHHqqhhhhHHh",
        0x00010000, 0x00010000, 0, 0x5F0F3CF5,
        0x000B, spec.upm, stamp, stamp,
        x0, y0, x1, y1,
        0x0020 if spec.is_bold else 0x0000,     # macStyle
        8,                                      # lowestRecPPEM
        2,                                      # fontDirectionHint
    ) + struct.pack(">hh", 1, 0)                # indexToLocFormat=long, format 0

    # ---------------------------------------------------------------- hhea --
    adv_max = max(g.advance for g in glyphs)
    min_lsb = min(g.lsb() for g in glyphs)
    min_rsb = min(g.advance - g.bbox()[2] for g in glyphs if g.contours)
    x_extent = max(b[2] for b in boxes)
    hhea = struct.pack(
        ">IhhhHhhhhhhhhhhhH",
        0x00010000, spec.ascent, spec.descent, spec.line_gap,
        adv_max, min_lsb, min_rsb, x_extent,
        1, 0, 0, 0, 0, 0, 0, 0, n)

    # ---------------------------------------------------------------- maxp --
    maxp = struct.pack(
        ">IHHHHHHHHHHHHHH",
        0x00010000, n,
        max(g.n_points() for g in glyphs),
        max((len(g.contours) for g in glyphs), default=0),
        0, 0, 2, 0, 0, 0, 0, 0, 0, 0, 0)

    # ---------------------------------------------------------------- cmap --
    cmap_sub = _cmap4({g.codepoint: gid[g.name]
                       for g in glyphs if g.codepoint is not None})
    cmap = struct.pack(">HH", 0, 2)
    cmap += struct.pack(">HHI", 3, 1, 4 + 2 * 8)      # windows BMP
    cmap += struct.pack(">HHI", 0, 3, 4 + 2 * 8)      # unicode BMP, same table
    cmap += cmap_sub

    # ---------------------------------------------------------------- name --
    name = _name_table([
        (0, spec.copyright),
        (1, spec.family),
        (2, spec.subfamily),
        (3, "%s;%s" % (spec.version_str, spec.ps_name)),
        (4, spec.full_name),
        (5, "Version " + spec.version_str),
        (6, spec.ps_name),
    ])

    # ---------------------------------------------------------------- post --
    post = struct.pack(">IihhIIIII", 0x00030000, 0,
                       spec.underline_pos, spec.underline_thick,
                       0, 0, 0, 0, 0)

    # ---------------------------------------------------------------- OS/2 --
    avg = int(round(sum(g.advance for g in glyphs) / float(n)))
    codes = [g.codepoint for g in glyphs if g.codepoint]
    sel = 0x0020 if spec.is_bold else 0x0040
    sel |= 0x0080                                   # USE_TYPO_METRICS
    os2 = struct.pack(
        ">HhHHHhhhhhhhhhh", 4, avg, spec.weight_class, 5, 0,
        int(spec.upm * 0.65), int(spec.upm * 0.60),
        0, int(spec.upm * 0.075),
        int(spec.upm * 0.65), int(spec.upm * 0.60),
        0, int(spec.upm * 0.48),
        spec.underline_thick, int(spec.x_height * 0.52))
    os2 += bytes([2, 11, int(spec.weight_class / 100), 3, 2, 2, 2, 2, 2, 4])
    os2 += struct.pack(">IIII", 0x00000003, 0, 0, 0)
    os2 += b"YARD"
    os2 += struct.pack(">HHHhhhHHII",
                       sel, min(codes), max(codes),
                       spec.ascent, spec.descent, spec.line_gap,
                       spec.ascent, -spec.descent, 0x00000001, 0)
    os2 += struct.pack(">hhHHH", spec.x_height, spec.cap_height, 0, 32, 3)

    # ---------------------------------------------------------------- kern --
    tables = {
        b"OS/2": os2, b"cmap": cmap, b"glyf": glyf, b"head": head,
        b"hhea": hhea, b"hmtx": hmtx, b"loca": loca_t, b"maxp": maxp,
        b"name": name, b"post": post,
    }
    pairs = sorted((gid[a], gid[b], v) for (a, b), v in kern_pairs.items()
                   if a in gid and b in gid and v)
    if pairs:
        tables[b"kern"] = _kern_table(pairs)

    return _sfnt(tables)


def _cmap4(mapping) -> bytes:
    """Format 4 segment-mapped subtable. One segment per contiguous run."""
    codes = sorted(mapping)
    segs = []
    start = prev = codes[0]
    for c in codes[1:]:
        if c == prev + 1 and mapping[c] == mapping[prev] + 1:
            prev = c
            continue
        segs.append((start, prev))
        start = prev = c
    segs.append((start, prev))
    segs.append((0xFFFF, 0xFFFF))

    seg_count = len(segs)
    ends, starts, deltas, ranges = [], [], [], []
    for s, e in segs:
        starts.append(s)
        ends.append(e)
        if s == 0xFFFF:
            deltas.append(1)
        else:
            deltas.append((mapping[s] - s) & 0xFFFF)
        ranges.append(0)

    search = 2 * (2 ** (seg_count.bit_length() - 1))
    body = struct.pack(">HHHH", seg_count * 2, search,
                       seg_count.bit_length() - 1, seg_count * 2 - search)
    body += b"".join(struct.pack(">H", e) for e in ends)
    body += struct.pack(">H", 0)
    body += b"".join(struct.pack(">H", s) for s in starts)
    body += b"".join(struct.pack(">H", d) for d in deltas)
    body += b"".join(struct.pack(">H", r) for r in ranges)
    return struct.pack(">HHH", 4, len(body) + 6, 0) + body


def _name_table(records) -> bytes:
    strings = b""
    entries = []
    for name_id, text in records:
        data = text.encode("utf-16-be")
        entries.append((3, 1, 0x0409, name_id, len(data), len(strings)))
        strings += data
        mac = text.encode("mac-roman", "replace")
        entries.append((1, 0, 0, name_id, len(mac), len(strings)))
        strings += mac
    entries.sort()
    out = struct.pack(">HHH", 0, len(entries), 6 + 12 * len(entries))
    for e in entries:
        out += struct.pack(">HHHHHH", *e)
    return out + strings


def _kern_table(pairs) -> bytes:
    n = len(pairs)
    search = 6 * (2 ** (n.bit_length() - 1))
    body = struct.pack(">HHHH", n, search, n.bit_length() - 1, n * 6 - search)
    for left, right, value in pairs:
        body += struct.pack(">HHh", left, right, value)
    sub = struct.pack(">HHH", 0, len(body) + 6, 0x0001) + body
    return struct.pack(">HH", 0, 1) + sub


def _sfnt(tables) -> bytes:
    tags = sorted(tables)
    n = len(tags)
    search = 16 * (2 ** (n.bit_length() - 1))
    header = struct.pack(">IHHHH", 0x00010000, n, search,
                         n.bit_length() - 1, n * 16 - search)
    offset = len(header) + 16 * n
    records = b""
    body = b""
    head_pos = None
    for tag in tags:
        data = tables[tag]
        if tag == b"head":
            head_pos = offset + len(body) - (len(header) + 16 * n)
        records += tag + struct.pack(">III", _checksum(data),
                                     offset + len(body), len(data))
        body += _pad4(data)
    font = header + records + body

    # checkSumAdjustment: 0xB1B0AFBA minus the checksum of the whole file with
    # that field zeroed (which it currently is).
    adj = (0xB1B0AFBA - _checksum(font)) & 0xFFFFFFFF
    abs_head = len(header) + 16 * n + head_pos
    font = font[:abs_head + 8] + struct.pack(">I", adj) + font[abs_head + 12:]
    return font
