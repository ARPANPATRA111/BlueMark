"""BlueMark mark v2. One geometry, rendered to PNG (exact stroke outlines) and
emitted as Android VectorDrawable / Flutter painter numbers.
Canvas: 108 x 108 (adaptive icon); safe circle r=33 around (54,54)."""
import math
from PIL import Image, ImageDraw

ARC_C = (54.0, 52.0)
ARCS = [12.5, 22.0]          # radii
SPAN = (-140.0, -40.0)       # degrees, y-down (−90 = straight up)
AW = 6.2                     # arc stroke width
CHECK = [(39.5, 66.5), (50.0, 77.0), (69.5, 57.5)]
CW = 8.8                     # check stroke width
TOP, BOTTOM = (0x2F, 0x8C, 0xFF), (0x00, 0x52, 0xC2)
WHITE = (255, 255, 255, 255)

def P(a, r, c=ARC_C):
    return (c[0] + r * math.cos(math.radians(a)), c[1] + r * math.sin(math.radians(a)))

def _circle(d, c, r, s, fill):
    d.ellipse(((c[0] - r) * s, (c[1] - r) * s, (c[0] + r) * s, (c[1] + r) * s), fill=fill)

def _capsule(d, a, b, w, s, fill):
    dx, dy = b[0] - a[0], b[1] - a[1]; L = math.hypot(dx, dy); nx, ny = -dy / L * w / 2, dx / L * w / 2
    d.polygon([((a[0] + nx) * s, (a[1] + ny) * s), ((b[0] + nx) * s, (b[1] + ny) * s),
               ((b[0] - nx) * s, (b[1] - ny) * s), ((a[0] - nx) * s, (a[1] - ny) * s)], fill=fill)
    _circle(d, a, w / 2, s, fill); _circle(d, b, w / 2, s, fill)

def _band(d, r, w, s, fill, n=160):
    a0, a1 = SPAN
    outer = [P(a0 + (a1 - a0) * i / n, r + w / 2) for i in range(n + 1)]
    inner = [P(a1 - (a1 - a0) * i / n, r - w / 2) for i in range(n + 1)]
    d.polygon([(x * s, y * s) for x, y in outer + inner], fill=fill)
    _circle(d, P(a0, r), w / 2, s, fill); _circle(d, P(a1, r), w / 2, s, fill)

def draw_mark(img, fill=WHITE, unit=None, origin=(0, 0)):
    """Draw the 108-unit mark onto img; unit = pixels per unit."""
    s = unit or img.size[0] / 108
    layer = Image.new('RGBA', img.size, (0, 0, 0, 0)); d = ImageDraw.Draw(layer)
    ox, oy = origin
    def sh(p): return (p[0] + ox / s, p[1] + oy / s)
    for r in ARCS:
        _band(d, r, AW, s, fill) if origin == (0, 0) else None
    for a, b in zip(CHECK, CHECK[1:]):
        _capsule(d, a, b, CW, s, fill)
    img.alpha_composite(layer)

def gradient(size):
    g = Image.new('RGB', (size, size)); px = g.load()
    for y in range(size):
        for x in range(size):
            t = min(1, max(0, (x * 0.35 + y) / (size * 1.35)))
            px[x, y] = tuple(int(TOP[i] + (BOTTOM[i] - TOP[i]) * t) for i in range(3))
    return g

def render_icon(size, ss=4, background=True):
    big = size * ss
    img = gradient(big).convert('RGBA') if background else Image.new('RGBA', (big, big), (0, 0, 0, 0))
    draw_mark(img)
    return img.resize((size, size), Image.LANCZOS)

def render_mark(size, ss=4, fill=WHITE, content_frac=1.0):
    """Transparent image with the mark; content_frac shrinks the 108 canvas inside size."""
    big = size * ss
    canvas = Image.new('RGBA', (big, big), (0, 0, 0, 0))
    inner = int(big * content_frac); tmp = Image.new('RGBA', (inner, inner), (0, 0, 0, 0))
    draw_mark(tmp, fill=fill)
    canvas.alpha_composite(tmp, ((big - inner) // 2, (big - inner) // 2))
    return canvas.resize((size, size), Image.LANCZOS)

def mask(img, kind='squircle'):
    s = img.size[0]; m = Image.new('L', (s * 4, s * 4), 0); d = ImageDraw.Draw(m)
    if kind == 'circle': d.ellipse((0, 0, s * 4 - 1, s * 4 - 1), fill=255)
    else: d.rounded_rectangle((0, 0, s * 4 - 1, s * 4 - 1), radius=int(s * 4 * 0.2237), fill=255)
    out = img.copy(); out.putalpha(m.resize((s, s), Image.LANCZOS)); return out

# ---- vector path data (same geometry) ----
def f(v): return ('%.2f' % v).rstrip('0').rstrip('.')
def arc_path(r):
    (x0, y0), (x1, y1) = P(SPAN[0], r), P(SPAN[1], r)
    return f'M{f(x0)},{f(y0)} A{f(r)},{f(r)} 0 0,1 {f(x1)},{f(y1)}'
def check_path():
    (a, b, c) = CHECK
    return f'M{f(a[0])},{f(a[1])} L{f(b[0])},{f(b[1])} L{f(c[0])},{f(c[1])}'
