"""Turn a glyph SKELETON into filled TrueType contours.

A skeleton path becomes ONE contour: the pen's left flank walked forward, a
terminal, the right flank walked back, a terminal. A closed skeleton (the ring
of an O, an o, a zero) becomes exactly TWO — the outer wall and the counter,
wound against each other. Joints are mitered, because the apex of A, the vertex
of V and the elbow of Z are POINTED in a geometric sans and a round join
visibly softens them at 18 px; the miter is limited to 4x the pen and falls
back to a bevel beyond that.

WHY NOT THE OBVIOUS THING. The first version of this file stroked by unioning
convex pieces — a quad per segment, a wedge per joint — and leaning on
TrueType's non-zero winding rule to weld them. That is geometrically correct
(a scanline fill of those 99 contours draws a perfect o) and FreeType's
rasteriser unions overlapping contours correctly too. But a glyph made of 99
tiny contours is not something a HINTER can read: FreeType's autohinter looks
for stems and edges, finds ninety-nine slivers instead, and moves their points
independently — which opened a visible radial nick at every single joint of
every round letter, at every size. Proper offsetting gives one contour of ~70
points where the union gave 99 contours of 400, and the nicks are gone.

The lesson, written down because it cost an hour: an outline is not just a
region, it is a THING A HINTER READS, and Godot hints by default.
"""

import math

MITER_LIMIT = 4.0


def _norm(dx, dy):
    d = math.hypot(dx, dy)
    if d < 1e-9:
        return None
    return (dx / d, dy / d)


def _area2(pts):
    a = 0.0
    for i in range(len(pts)):
        x0, y0 = pts[i]
        x1, y1 = pts[(i + 1) % len(pts)]
        a += x0 * y1 - x1 * y0
    return a


def _ccw(pts):
    return pts if _area2(pts) >= 0.0 else pts[::-1]


def _cw(pts):
    return pts if _area2(pts) <= 0.0 else pts[::-1]


def _circle(cx, cy, r, steps=28):
    return [(cx + r * math.cos(2.0 * math.pi * i / steps),
             cy + r * math.sin(2.0 * math.pi * i / steps)) for i in range(steps)]


def _dedupe(pts, closed):
    out = []
    for p in pts:
        if not out or math.hypot(p[0] - out[-1][0], p[1] - out[-1][1]) > 0.25:
            out.append(p)
    if closed and len(out) > 1 and \
            math.hypot(out[0][0] - out[-1][0], out[0][1] - out[-1][1]) < 0.25:
        out.pop()
    return out


def _dirs(pts, closed):
    d = []
    n = len(pts)
    last = n - 1 if not closed else n
    for i in range(last):
        d.append(_norm(pts[(i + 1) % n][0] - pts[i][0],
                       pts[(i + 1) % n][1] - pts[i][1]))
    return [x for x in d if x is not None]


def _offset(pts, dirs, h, closed):
    """One flank of the pen: the skeleton pushed `h` along its left normal.

    `h` may be negative for the other flank. Interior vertices get a miter
    point, or a two-point bevel when the corner is sharper than the limit.
    """
    out = []
    n = len(pts)
    m = len(dirs)
    idx = range(n) if closed else range(n)
    for i in idx:
        if closed:
            d_in = dirs[(i - 1) % m]
            d_out = dirs[i % m]
        else:
            d_in = dirs[i - 1] if i > 0 else None
            d_out = dirs[i] if i < m else None
        if d_in is None:
            d = d_out
            out.append((pts[i][0] - d[1] * h, pts[i][1] + d[0] * h))
            continue
        if d_out is None:
            d = d_in
            out.append((pts[i][0] - d[1] * h, pts[i][1] + d[0] * h))
            continue
        n0 = (-d_in[1], d_in[0])
        n1 = (-d_out[1], d_out[0])
        bx, by = n0[0] + n1[0], n0[1] + n1[1]
        blen = math.hypot(bx, by)
        if blen < 1e-6:
            out.append((pts[i][0] + n0[0] * h, pts[i][1] + n0[1] * h))
            out.append((pts[i][0] + n1[0] * h, pts[i][1] + n1[1] * h))
            continue
        bx, by = bx / blen, by / blen
        dotp = bx * n0[0] + by * n0[1]
        if dotp < 1.0 / MITER_LIMIT:
            out.append((pts[i][0] + n0[0] * h, pts[i][1] + n0[1] * h))
            out.append((pts[i][0] + n1[0] * h, pts[i][1] + n1[1] * h))
        else:
            out.append((pts[i][0] + bx * h / dotp, pts[i][1] + by * h / dotp))
    return out


def _cap_arc(p, d, h, steps=8):
    """Half-turn of the pen at a free end, `d` pointing out of the stroke."""
    a0 = math.atan2(d[0], -d[1])          # from the left normal...
    out = []
    for i in range(1, steps):
        a = a0 - math.pi * i / steps      # ...round to the right normal
        out.append((p[0] + h * math.cos(a), p[1] + h * math.sin(a)))
    return out


def stroke(paths, width, caps=None):
    """`paths` is a list of (points, closed) or (points, closed, kind).

    kind "disc" means the polygon is a filled shape already and must not be
    stroked (the bullet). `caps` is "round" to finish open paths with a
    half-turn of the pen instead of a square cut.
    """
    h = width * 0.5
    out = []
    for entry in paths:
        pts, closed = entry[0], entry[1]
        kind = entry[2] if len(entry) > 2 else ""
        if kind == "disc":
            out.append(_ccw(list(pts)))
            continue
        pts = _dedupe(pts, closed)
        if len(pts) == 1:
            out.append(_ccw(_circle(pts[0][0], pts[0][1], h)))
            continue
        if len(pts) < 2:
            continue
        dirs = _dirs(pts, closed)
        if not dirs:
            continue

        if closed:
            a = _offset(pts, dirs, h, True)
            b = _offset(pts, dirs, -h, True)
            # Whichever flank encloses more is the outer wall; the other is the
            # counter and is wound against it so the fill leaves a hole.
            if abs(_area2(a)) >= abs(_area2(b)):
                out.append(_ccw(a))
                out.append(_cw(b))
            else:
                out.append(_ccw(b))
                out.append(_cw(a))
            continue

        left = _offset(pts, dirs, h, False)
        right = _offset(pts, dirs, -h, False)
        contour = list(left)
        if caps == "round":
            contour += _cap_arc(pts[-1], dirs[-1], h)
        contour += list(reversed(right))
        if caps == "round":
            contour += _cap_arc(pts[0], (-dirs[0][0], -dirs[0][1]), h)
        out.append(_ccw(contour))

    return [c for c in out if len(c) >= 3 and abs(_area2(c)) > 1.0]
