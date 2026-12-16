"""Hive-Flugzeuge und ihre Wracks (User 2026-12-14: „kleinere Flugzeuge abstürzen, die Wracks geben“).

Erzeugt graphics/planes/:
  <art>.png            Flieger von oben, Nase nach Norden (wird im Spiel gedreht), <art>-shadow.png dazu
  <art>-wreck-<n>.png  Wrack mit Krater, Brandspuren und abgerissenen Teilen (2 Fassungen, Späher 1)
Arten: fighter (Jäger), transport (Transporter), scout (großer Späher, Wrack am Spielstart).
Teile werden in eine Höhenkarte gezeichnet, daraus Licht von oben links. Doppelte Auflösung (Prototyp scale 0.5).
"""
import math
import os
import random

from PIL import Image, ImageChops, ImageDraw, ImageFilter

OUT = os.path.join(os.path.dirname(__file__), "..", "..", "graphics", "planes")
SS = 3  # Überabtastung

HULL, DARK, PLATE, RED, GLASS = (92, 94, 102), (48, 50, 57), (122, 122, 126), (150, 38, 30), (255, 90, 50)


# Teile: (Polygon in Feldern × 64 px, Mitte 0/0, Nase −y), Höhe, Rundung, Farbe; "m" = gespiegelt dazu
def ell(cx, cy, rx, ry, n=40):
    return [(cx + math.cos(2 * math.pi * i / n) * rx, cy + math.sin(2 * math.pi * i / n) * ry) for i in range(n)]


SHAPES = {
    "fighter": {"size": 256, "parts": [
        ([(6, -30), (104, 34), (108, 58), (70, 50), (8, 42)], 10, 3, HULL, "m"),
        ([(30, -8), (96, 36), (99, 46), (34, 14)], 13, 1, PLATE, "m"),
        ([(88, 24), (95, 22), (97, 60), (90, 62)], 18, 2, DARK, "m"),
        ([(10, 52), (44, 84), (44, 98), (8, 84)], 11, 2, HULL, "m"),
        ([(24, 4), (38, 8), (38, 70), (24, 74)], 24, 5, DARK, "m"),
        ([(0, -112), (9, -92), (17, -40), (19, 30), (13, 88), (0, 96)], 34, 9, HULL, "m"),
        ([(52, 14), (84, 34), (82, 41), (50, 24)], 15, 1, RED, "m"),
        ([(-4, 34), (4, 34), (3, 92), (-3, 92)], 46, 2, RED, ""),
    ], "glass": [ell(0, -56, 7, 20)], "engines": [(31, 72, 7), (-31, 72, 7)]},
    "transport": {"size": 320, "parts": [
        ([(16, -28), (140, -8), (142, 16), (16, 26)], 12, 3, HULL, "m"),
        ([(40, -18), (132, -4), (132, 2), (40, -8)], 15, 1, PLATE, "m"),
        ([(96, -6), (128, 0), (128, 8), (96, 6)], 16, 1, RED, "m"),
        (ell(64, -8, 13, 34), 30, 6, DARK, "m"),
        (ell(108, 2, 10, 26), 26, 5, DARK, "m"),
        ([(8, 96), (58, 116), (58, 130), (8, 124)], 14, 2, HULL, "m"),
        ([(0, -136), (16, -124), (30, -92), (33, 40), (22, 108), (0, 132)], 44, 14, HULL, "m"),
        ([(8, -64), (24, -60), (24, -4), (8, -4)], 50, 2, PLATE, "m"),
        ([(8, 6), (24, 6), (22, 60), (8, 62)], 50, 2, PLATE, "m"),
        ([(-4, 74), (4, 74), (3, 128), (-3, 128)], 60, 2, RED, ""),
    ], "glass": [ell(0, -112, 11, 9)], "engines": [(64, 26, 8), (-64, 26, 8), (108, 28, 6), (-108, 28, 6)]},
    "scout": {"size": 512, "parts": [
        ([(30, -70), (196, 70), (214, 150), (150, 128), (36, 120)], 20, 5, HULL, "m"),
        ([(60, -20), (182, 78), (192, 112), (66, 40)], 26, 2, PLATE, "m"),
        ([(96, 34), (170, 92), (174, 108), (96, 58)], 30, 1, RED, "m"),
        ([(176, 40), (190, 40), (194, 170), (180, 170)], 34, 3, DARK, "m"),
        ([(62, 60), (104, 72), (104, 188), (62, 194)], 44, 10, DARK, "m"),
        ([(0, -226), (26, -190), (46, -90), (52, 60), (38, 190), (0, 206)], 62, 18, HULL, "m"),
        ([(12, -80), (36, -70), (38, -8), (12, -6)], 70, 2, PLATE, "m"),
        ([(12, 8), (40, 8), (38, 80), (12, 84)], 70, 2, PLATE, "m"),
        (ell(0, 120, 22, 22), 84, 6, DARK, ""),
        ([(-6, -150), (6, -150), (6, -96), (-6, -96)], 76, 2, RED, ""),
        ([(20, 150), (70, 214), (70, 232), (16, 206)], 30, 3, HULL, "m"),
    ], "glass": [ell(0, -176, 12, 18)], "engines": [(83, 190, 14), (-83, 190, 14)]},
}


def blur(im, r):
    return im.filter(ImageFilter.GaussianBlur(r * SS))


def noise(rng, n, scale, lo=0, hi=255):
    """Weiches Rauschen, Fleckgröße `scale` (Pixel nach der Überabtastung)."""
    k = max(2, int(n / (scale * SS)) + 2)
    im = Image.frombytes("L", (k, k), bytes(rng.randrange(256) for _ in range(k * k)))
    return im.resize((n, n), Image.BICUBIC).point(lambda v: int(lo + (hi - lo) * v / 255))


def mul(*ims):
    out = ims[0]
    for im in ims[1:]:
        out = ImageChops.multiply(out, im)
    return out


def scale_pts(poly, c):
    return [(c + x * SS, c + y * SS) for x, y in poly]


def build(kind):
    """Höhenkarte, Farbe (doppelt hell, light() halbiert) und Maske des Fliegers (Überabtastung)."""
    sh = SHAPES[kind]
    n = sh["size"] * SS
    c = n / 2
    top = max(p[1] for p in sh["parts"])
    height, mask = Image.new("L", (n, n), 0), Image.new("L", (n, n), 0)
    col = Image.new("RGB", (n, n), 0)
    for poly, h, rnd, color, mir in sh["parts"]:
        hard = Image.new("L", (n, n), 0)
        d = ImageDraw.Draw(hard)
        for s in ((1, -1) if mir else (1,)):
            d.polygon([(c + s * x * SS, c + y * SS) for x, y in poly], fill=255)
        v = 235 * h / top
        lift = blur(hard, rnd).point(lambda q: int(v * min(1, max(0.12, q / 255 * 2 - 0.9)) ** 0.6))
        height.paste(ImageChops.lighter(lift, height.point(lambda q: int(q * 0.6))), (0, 0), hard)
        col.paste(tuple(min(255, q * 2) for q in color), (0, 0), hard)
        mask.paste(255, (0, 0), hard)
    return sh, n, c, height, col, mask


def light(height, col, rng, n, gain):
    """Licht von oben links: Höhenunterschied zum Nachbarn oben links, dazu Schmutz."""
    h = blur(height, 0.7)
    k = ImageChops.subtract(h, ImageChops.offset(h, SS, SS), scale=1 / gain, offset=118)
    k = blur(k, 0.35)
    grime = ImageChops.add(noise(rng, n, 14, 170, 255), noise(rng, n, 3, 0, 60), scale=1.12)
    return ImageChops.multiply(ImageChops.multiply(col, Image.merge("RGB", (k,) * 3)), Image.merge("RGB", (grime,) * 3))


def panel_lines(sh, n, c, rgb, rng):
    im = Image.new("L", (n, n), 255)
    d = ImageDraw.Draw(im)
    half = sh["size"] // 2
    for y in range(-half, half, 17):
        yy = c + (y + rng.uniform(-3, 3)) * SS
        d.line([(0, yy), (n, yy)], fill=175, width=SS - 1)
    for x in range(20, half, 23):
        for s in (1, -1):
            d.line([(c + s * x * SS, 0), (c + s * x * 1.06 * SS, n)], fill=185, width=SS - 1)
    return ImageChops.multiply(rgb, Image.merge("RGB", (im,) * 3))


def glow(rgba, pts, color, r):
    """Leuchten: heller Kern, weicher Schein."""
    n = rgba.size[0]
    lay = Image.new("RGBA", (n, n), color + (0,))
    core = Image.new("RGBA", (n, n), (255, 220, 190, 0))
    d, e = ImageDraw.Draw(lay), ImageDraw.Draw(core)
    for p in pts:
        d.polygon(p, fill=color + (255,))
        mx, my = sum(q[0] for q in p) / len(p), sum(q[1] for q in p) / len(p)
        e.polygon([(mx + (x - mx) * 0.5, my + (y - my) * 0.5) for x, y in p], fill=(255, 220, 190, 230))
    rgba.alpha_composite(blur(lay, r))
    rgba.alpha_composite(blur(lay, 0.5))
    rgba.alpha_composite(blur(core, 1))


def with_alpha(rgb, mask):
    im = rgb.convert("RGBA")
    im.putalpha(blur(mask, 0.4))
    return im


def flat(size, color, alpha):
    im = Image.new("RGBA", size, color + (0,))
    im.putalpha(alpha)
    return im


GAIN = {"fighter": 5, "transport": 5, "scout": 6}


def flyer(kind, rng):
    sh, n, c, height, col, mask = build(kind)
    im = with_alpha(panel_lines(sh, n, c, light(height, col, rng, n, GAIN[kind]), rng), mask)
    glow(im, [scale_pts(g, c) for g in sh["glass"]], GLASS, 3)
    glow(im, [scale_pts(ell(x, y, r, r * 1.5), c) for x, y, r in sh["engines"]], (255, 120, 40), 6)
    size = sh["size"]
    im.resize((size, size), Image.LANCZOS).save(os.path.join(OUT, kind + ".png"))
    s = flat((n, n), (0, 0, 0), blur(mask.point(lambda q: q * 150 // 255), 4))
    s.resize((size, size), Image.LANCZOS).save(os.path.join(OUT, kind + "-shadow.png"))


def jagged(rng, n, pts, amp):
    """Linienzug mit Zacken (Bruchkante)."""
    out = []
    for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
        for i in range(12):
            t = i / 12
            out.append((x0 + (x1 - x0) * t + rng.uniform(-amp, amp), y0 + (y1 - y0) * t + rng.uniform(-amp, amp)))
    return out + [pts[-1]]


def wreck(kind, num, angle, rng):
    """Zerbrochen: an Bruchkanten geteilt, Teile verschoben und gedreht, verrußt, im Krater."""
    sh, n, c, height, col, mask = build(kind)
    half = sh["size"] / 2
    side = 1 if num % 2 else -1
    amp = half * 0.035 * SS
    # eine Tragfläche und das Heck ab
    edge = jagged(rng, n, [(c + side * half * 0.30 * SS, 0), (c + side * half * 0.40 * SS, n)], amp)
    wing = Image.new("L", (n, n), 0)
    ImageDraw.Draw(wing).polygon(edge + [(c + side * n, n), (c + side * n, 0)], fill=255)
    edge = jagged(rng, n, [(0, c + half * 0.36 * SS), (n, c + half * 0.5 * SS)], amp)
    tail = Image.new("L", (n, n), 0)
    ImageDraw.Draw(tail).polygon(edge + [(n, n), (0, n)], fill=255)
    tail = ImageChops.subtract(tail, wing)
    body = ImageChops.invert(ImageChops.lighter(wing, tail))
    # Löcher in der Haut, darin Spanten
    holes = ImageChops.add(noise(rng, n, 16), noise(rng, n, 5), scale=2).point(lambda v: 255 if v > 172 else 0)
    ribs = Image.new("L", (n, n), 70)
    d = ImageDraw.Draw(ribs)
    for q in range(0, n, 10 * SS):
        d.line([(0, q), (n, q)], fill=170, width=2 * SS)
        d.line([(q, 0), (q, n)], fill=150, width=2 * SS)
    inside = mul(ribs, mask)
    height = Image.composite(height.point(lambda v: v // 3), height, holes)
    col = Image.composite(Image.merge("RGB", (inside,) * 3), col, holes)
    W = int(sh["size"] * 1.35) * SS
    C, pad = W / 2, (W - n) // 2
    th, tc, tm = Image.new("L", (W, W), 0), Image.new("RGB", (W, W), 0), Image.new("L", (W, W), 0)
    for part, dx, dy, rot in ((wing, side * half * 0.17, half * 0.08, side * rng.uniform(-38, -20)),
                              (tail, -side * half * 0.14, half * 0.13, side * rng.uniform(14, 30)),
                              (body, 0, 0, 0)):
        m = mul(mask, part)
        box = m.getbbox()
        if not box:
            continue
        pivot = ((box[0] + box[2]) / 2, (box[1] + box[3]) / 2)
        off = (pad + int(dx * SS), pad + int(dy * SS))

        def place(im):
            big = Image.new(im.mode, (W, W), 0)
            big.paste(im.rotate(rot, Image.BILINEAR, center=pivot), off)
            return big.rotate(-angle, Image.BILINEAR, center=(C, C))
        mb = place(m).point(lambda v: 255 if v > 127 else 0)
        th.paste(place(height), (0, 0), mb)
        tc.paste(place(col), (0, 0), mb)
        tm.paste(255, (0, 0), mb)
    rgb = light(th, tc, rng, W, GAIN[kind])
    soot = ImageChops.add(noise(rng, W, 26), noise(rng, W, 8), scale=2).point(lambda v: max(60, min(245, int(400 - v * 1.6))))
    hull = with_alpha(ImageChops.multiply(rgb, Image.merge("RGB", (soot,) * 3)), tm)
    # Glut an den Bruchkanten
    rim = mul(blur(tm, 2).point(lambda v: max(0, min(255, int((215 - v) * 3)))), tm)
    spots = mul(noise(rng, W, 16).point(lambda v: 255 if v > 165 else 0), noise(rng, W, 5).point(lambda v: 255 if v > 120 else 0))
    ember = blur(mul(rim, spots), 0.8).point(lambda v: int(v * 0.85))
    # Boden: verbrannte Erde, hinter dem Wrack als Schleifspur verlängert
    R = half * SS
    a = math.radians(angle)
    fx, fy = math.sin(a), -math.cos(a)
    g = Image.new("L", (W, W), 0)
    d = ImageDraw.Draw(g)
    for i in range(70):
        u = rng.uniform(-1.12, 0.62) * R
        v = rng.gauss(0, 0.3) * R
        r = rng.uniform(0.12, 0.3) * R * (1 if u > -0.5 * R else 0.6)
        x, y = C + fx * u - fy * v, C + fy * u + fx * v
        d.ellipse([x - r, y - r, x + r, y + r], fill=235)
    g = blur(g, half * 0.07)
    g = mul(g, ImageChops.add(noise(rng, W, 9, 140, 255), noise(rng, W, 22, 90, 200), scale=1.6))
    frame = Image.new("L", (W, W), 0)
    m = int(W * 0.06)
    ImageDraw.Draw(frame).rectangle([m, m, W - m, W - m], fill=255)
    g = mul(g, blur(frame, W / SS * 0.025))
    t = noise(rng, W, 6)
    out = Image.merge("RGBA", (t.point(lambda v: 34 + v // 10), t.point(lambda v: 26 + v // 13), t.point(lambda v: 20 + v // 17), g))
    shadow = flat((W, W), (0, 0, 0), ImageChops.offset(blur(tm.point(lambda v: v * 165 // 255), 3), 9 * SS, 7 * SS))
    out.alpha_composite(shadow)
    out.alpha_composite(hull)
    out.alpha_composite(flat((W, W), (255, 96, 24), ember))
    # Trümmer
    dr = ImageDraw.Draw(out)
    for _ in range(46 if kind == "scout" else 26):
        t, r = rng.uniform(0, 2 * math.pi), rng.uniform(0.5, 0.98) * R
        px, py, q = C + math.cos(t) * r, C + math.sin(t) * r, rng.uniform(1.5, 5) * SS
        pts = [(px + math.cos(t + k * 1.57) * q * rng.uniform(0.4, 1), py + math.sin(t + k * 1.57) * q * rng.uniform(0.4, 1)) for k in range(4)]
        dr.polygon([(x0 + SS * 1.5, y0 + SS * 1.5) for x0, y0 in pts], fill=(0, 0, 0, 110))
        f = int(rng.uniform(45, 105))
        dr.polygon(pts, fill=(f, f, f + 5, 255))
    size = W // SS
    out.resize((size, int(size * 0.82)), Image.LANCZOS).save(os.path.join(OUT, "%s-wreck-%d.png" % (kind, num)))


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    for i, k in enumerate(SHAPES):
        flyer(k, random.Random(100 + i))
    # angle = Flugrichtung des Wracks (0 = Nase oben, im Uhrzeigersinn)
    wreck("fighter", 1, 62, random.Random(1))
    wreck("fighter", 2, -50, random.Random(2))
    wreck("transport", 1, 68, random.Random(3))
    wreck("transport", 2, -58, random.Random(4))
    wreck("scout", 1, 52, random.Random(5))
    icon = Image.open(os.path.join(OUT, "fighter.png")).rotate(-45, Image.BICUBIC).crop((28, 28, 228, 228))
    icon.resize((64, 64), Image.LANCZOS).save(os.path.join(OUT, "icon.png"))
