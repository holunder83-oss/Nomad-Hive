"""Häuser für Dörfer und Städte (User 2026-12-07: „Dörfer und Städte … eigene Häuser-Grafiken“).

Factorio hat keine Wohnhäuser. Dieses Werkzeug zeichnet sie mit Pillow im Factorio-Blickwinkel (von Süden, schräg
oben): Dach = Grundfläche um die Wandhöhe H nach oben verschoben, darunter die Vorderwand, Schatten nach rechts.
64 px je Feld (hr, scale 0.5), gezeichnet doppelt so groß und verkleinert (Kantenglättung).

Arten (Name: Breite x Tiefe Felder, Wandhöhe):
  hut         3x3  Hütte, Satteldach
  house       4x3  Wohnhaus, Satteldach mit Schornstein
  apartment   5x4  Wohnblock, Flachdach mit Lüftern, viele Fenster
  warehouse   6x4  Lagerhalle, Wellblech, Rolltor
  hall        7x6  Rathaus mit Uhrturm
  tower       2x2  Wachturm
  depot       4x4  Annahmestelle (Liefervertrag): Rampe, Kisten, Schild
Je Art VARIANTS Farbvarianten. Ausgabe: graphics/town/<art>-<n>.png, <art>-shadow-<n>.png, Icons graphics/town/icons/,
Maße prototypes/town-sprites.lua (Größe, Verschiebung je Art). Nur Pillow nötig:  python tools/gfx/houses.py
"""
import os
import random

from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "graphics", "town")
LUA = os.path.join(ROOT, "prototypes", "town-sprites.lua")
T = 64          # Pixel je Feld (hr)
SS = 2          # Überabtastung
PAD = 0.25      # Rand in Feldern
VARIANTS = 4

KINDS = {
    "hut": dict(w=3, d=3, H=1.1, roof="gable"),
    "house": dict(w=4, d=3, H=1.4, roof="gable", chimney=True),
    "apartment": dict(w=5, d=4, H=2.3, roof="flat"),
    "warehouse": dict(w=6, d=4, H=1.7, roof="metal"),
    "hall": dict(w=7, d=6, H=2.0, roof="gable", tower=True),
    "tower": dict(w=2, d=2, H=3.4, roof="cap"),
    "depot": dict(w=4, d=4, H=1.0, roof="depot"),
}
ROOFS = [(168, 72, 52), (122, 78, 58), (82, 92, 108), (78, 104, 70), (150, 110, 70), (110, 60, 60)]
WALLS = [(222, 208, 180), (236, 232, 222), (200, 186, 160), (190, 196, 200), (214, 190, 160)]


def shade(c, f):
    return tuple(max(0, min(255, int(v * f))) for v in c[:3]) + ((c[3],) if len(c) > 3 else (255,))


def speckle(img, box, rng, amount=0.08, n=None):
    """Feine Körnung in einer Fläche (Ziegel/Putz wirken nicht wie Plastik)."""
    x0, y0, x1, y1 = [int(v) for v in box]
    px = img.load()
    n = n or max(1, (x1 - x0) * (y1 - y0) // 6)
    for _ in range(n):
        x, y = rng.randrange(x0, max(x0 + 1, x1)), rng.randrange(y0, max(y0 + 1, y1))
        if 0 <= x < img.width and 0 <= y < img.height:
            r, g, b, a = px[x, y]
            if a:
                f = 1 + rng.uniform(-amount, amount)
                px[x, y] = (min(255, int(r * f)), min(255, int(g * f)), min(255, int(b * f)), a)


SHUTTERS = [(64, 104, 72), (60, 84, 120), (140, 52, 44), (96, 76, 52), (70, 110, 110)]
BEAM = (74, 50, 34)
FLOWERS = [(220, 60, 70), (240, 120, 160), (250, 210, 70), (240, 240, 240), (180, 90, 200)]


def tiles(img, box, base, rng, rowh, tw, dark=0.66):
    """Ziegel-/Schindelreihen: je Reihe versetzt, jeder Ziegel leicht anders hell, Unterkante dunkel."""
    dr = ImageDraw.Draw(img)
    x0, y0, x1, y1 = box
    y, r = y0, 0
    while y < y1 - 1:
        yb = min(y1, y + rowh)
        x = x0 - (tw / 2 if r % 2 else 0)
        while x < x1:
            a, b = max(x0, x), min(x1, x + tw)
            if b - SS > a:
                dr.rectangle([a, y, b - SS, yb], fill=shade(base, rng.uniform(0.86, 1.08)))
                dr.line([a, yb - SS, b, yb - SS], fill=shade(base, dark), width=SS)
            x += tw
        y += rowh
        r += 1


def bricks(img, box, base, rng, bh=None, bw=None, mortar=None):
    """Mauerwerk: versetzte Steine mit Fugen."""
    s = T * SS
    bh, bw = bh or s * 0.09, bw or s * 0.22
    x0, y0, x1, y1 = box
    dr = ImageDraw.Draw(img)
    dr.rectangle([x0, y0, x1, y1], fill=mortar or shade(base, 0.62))
    y, r = y0, 0
    while y < y1:
        x = x0 - (bw / 2 if r % 2 else 0)
        while x < x1:
            a, b = max(x0, x), min(x1, x + bw - SS)
            if b > a and min(y1, y + bh - SS) > y:
                dr.rectangle([a, y, b, min(y1, y + bh - SS)], fill=shade(base, rng.uniform(0.85, 1.1)))
            x += bw
        y += bh
        r += 1


def window(dr, cx, y0, y1, ww, rng, shutter=None, box=False, glass=(70, 96, 128), arch=False):
    """Fenster mit Rahmen, Sprosse, Spiegelung, Sims; wahlweise Läden und Blumenkasten."""
    s = T * SS
    lit = rng.random() < 0.22
    g = (236, 206, 120) if lit else glass
    x0, x1 = cx - ww / 2, cx + ww / 2
    if shutter:
        sw = ww * 0.42
        for sx in (x0 - sw - SS, x1 + SS):
            dr.rectangle([sx, y0, sx + sw, y1], fill=shutter, outline=shade(shutter, 0.55), width=SS)
            for k in range(1, 4):
                yy = y0 + (y1 - y0) * k / 4
                dr.line([sx + SS, yy, sx + sw - SS, yy], fill=shade(shutter, 0.75), width=SS)
    if arch:
        dr.pieslice([x0, y0 - ww / 2, x1, y0 + ww / 2], 180, 360, fill=(236, 232, 222))
        dr.pieslice([x0 + SS * 2, y0 - ww / 2 + SS * 2, x1 - SS * 2, y0 + ww / 2 - SS * 2], 180, 360, fill=g)
    dr.rectangle([x0, y0, x1, y1], fill=(236, 232, 222))
    dr.rectangle([x0 + SS * 2, y0 + SS * 2, x1 - SS * 2, y1 - SS * 2], fill=g)
    if not lit:  # Spiegelung
        dr.polygon([(x0 + SS * 2, y1 - SS * 2), (x0 + SS * 2, y0 + (y1 - y0) * 0.55), (x0 + ww * 0.45, y0 + SS * 2),
                    (x0 + ww * 0.7, y0 + SS * 2)], fill=shade(g, 1.35))
    dr.line([cx, y0, cx, y1], fill=(236, 232, 222), width=SS)
    dr.line([x0, (y0 + y1) / 2, x1, (y0 + y1) / 2], fill=(236, 232, 222), width=SS)
    dr.rectangle([x0 - SS * 2, y1, x1 + SS * 2, y1 + SS * 3], fill=(200, 196, 186), outline=(120, 116, 108), width=1)
    if box:
        dr.rectangle([x0, y1 + SS * 3, x1, y1 + SS * 7], fill=(110, 74, 44))
        for _ in range(int(ww / SS / 2)):
            fx = rng.uniform(x0, x1)
            dr.ellipse([fx - SS * 1.5, y1 - SS * 1.5, fx + SS * 1.5, y1 + SS * 3.5], fill=rng.choice(FLOWERS))
            dr.ellipse([fx - SS, y1 + SS, fx + SS, y1 + SS * 4], fill=(60, 110, 50))


def door(dr, cx, y1, h, wd, color=(104, 66, 40)):
    """Haustür mit Rahmen, Füllungen, Griff, Stufe und Lampe."""
    x0, x1 = cx - wd / 2, cx + wd / 2
    dr.rectangle([x0 - SS * 2, y1 - h - SS * 2, x1 + SS * 2, y1], fill=(220, 214, 200))
    dr.rectangle([x0, y1 - h, x1, y1], fill=color, outline=shade(color, 0.5), width=SS)
    for fy in (0.12, 0.55):
        dr.rectangle([x0 + wd * 0.18, y1 - h * (1 - fy), x1 - wd * 0.18, y1 - h * (1 - fy - 0.3)], outline=shade(color, 0.7), width=SS)
    dr.ellipse([x1 - wd * 0.3, y1 - h * 0.5, x1 - wd * 0.15, y1 - h * 0.42], fill=(220, 190, 90))
    dr.rectangle([x0 - SS * 4, y1 - SS * 3, x1 + SS * 4, y1 + SS], fill=(160, 156, 148))
    dr.rectangle([x1 + SS * 5, y1 - h * 0.85, x1 + SS * 8, y1 - h * 0.7], fill=(250, 220, 140), outline=(40, 40, 40), width=1)


def front(img, rng, k, box, wall_c, roof_c, style, n_win, rows=1, door_ok=True, shutter=None, boxes=0.0):
    """Vorderwand: Putz (mit Fachwerk), Ziegel oder Quader; Fenster, Tür."""
    s = T * SS
    x0, y0, x1, y1 = box
    dr = ImageDraw.Draw(img)
    if style == "brick":
        bricks(img, (x0, y0, x1, y1), wall_c, rng)
    elif style == "stone":
        bricks(img, (x0, y0, x1, y1), wall_c, rng, bh=s * 0.2, bw=s * 0.42, mortar=shade(wall_c, 0.75))
    else:
        dr.rectangle([x0, y0, x1, y1], fill=wall_c)
        speckle(img, (x0, y0, x1, y1), rng, 0.05)
    sock = s * 0.14
    bricks(img, (x0, y1 - sock, x1, y1), (128, 124, 118), rng, bh=sock / 2, bw=s * 0.3)
    wy0, wy1 = y0 + SS * 2, y1 - sock
    xs = [x0 + (x1 - x0) * (i + 0.5) / n_win for i in range(n_win)]
    di = n_win // 2 if door_ok else -1
    if style == "timber":
        bw = SS * 3
        for x in [x0 + bw / 2, x1 - bw / 2] + [x0 + (x1 - x0) * i / n_win for i in range(1, n_win)]:
            dr.line([x, wy0, x, wy1], fill=BEAM, width=bw)
        for yy in [wy0 + bw / 2, wy0 + (wy1 - wy0) * 0.62, wy1 - bw / 2]:
            dr.line([x0, yy, x1, yy], fill=BEAM, width=bw)
        for i in range(n_win):  # Streben unter den Fenstern
            if i == di:
                continue
            a = x0 + (x1 - x0) * i / n_win
            b = x0 + (x1 - x0) * (i + 1) / n_win
            ym = wy0 + (wy1 - wy0) * 0.62
            dr.line([a, wy1, (a + b) / 2, ym], fill=BEAM, width=SS * 2)
            dr.line([b, wy1, (a + b) / 2, ym], fill=BEAM, width=SS * 2)
    wh = (wy1 - wy0)
    for r in range(rows):
        top = wy0 + wh * (0.14 + r / rows * 0.86)
        bot = top + min(wh * 0.5 / rows, s * 0.36)
        for i, cx in enumerate(xs):
            if r == rows - 1 and i == di:
                door(dr, cx, wy1, min(wh * 0.82, s * 0.62), s * 0.3)
                continue
            ww = min(s * 0.3, (x1 - x0) / n_win * 0.45)
            window(dr, cx, top, bot, ww, rng, shutter=shutter, box=rng.random() < boxes, arch=style == "stone")


def gable(img, rng, rx0, rx1, ry0, ry1, roof_c, w, d, dormer=False, chimney=False):
    s = T * SS
    dr = ImageDraw.Draw(img)
    ov = SS * 5
    ridge = ry0 + (ry1 - ry0) * 0.42
    tiles(img, (rx0 - ov, ry0, rx1 + ov, ridge), shade(roof_c, 0.72), rng, s * 0.13, s * 0.17, 0.6)
    tiles(img, (rx0 - ov, ridge, rx1 + ov, ry1 + ov), roof_c, rng, s * 0.15, s * 0.19)
    speckle(img, (rx0, ry0, rx1, ry1), rng, 0.12)
    for _ in range(int(w * d * 0.6)):  # Moos
        mx, my = rng.uniform(rx0, rx1), rng.uniform(ry0, ry1)
        dr.ellipse([mx, my, mx + SS * 3, my + SS * 2], fill=(84, 104, 60, 130))
    dr.rectangle([rx0 - ov, ridge - SS * 3, rx1 + ov, ridge + SS * 2], fill=shade(roof_c, 0.55))  # First
    dr.line([rx0 - ov, ridge - SS * 3, rx1 + ov, ridge - SS * 3], fill=shade(roof_c, 1.3), width=SS)
    for x in (rx0 - ov, rx1 + ov - SS * 3):  # Ortgang
        dr.rectangle([x, ry0, x + SS * 3, ry1 + ov], fill=shade(roof_c, 0.5))
    dr.rectangle([rx0 - ov, ry1 + ov - SS * 2, rx1 + ov, ry1 + ov], fill=shade(roof_c, 0.45))  # Traufe
    if dormer:
        for fx in ([0.3, 0.7] if w >= 5 else [rng.choice([0.3, 0.65])]):
            gx = rx0 + (rx1 - rx0) * fx
            gw, gh = s * 0.55, s * 0.5
            gy = ridge + (ry1 - ridge) * 0.25
            dr.rectangle([gx - gw / 2, gy, gx + gw / 2, gy + gh], fill=(236, 232, 222), outline=(90, 80, 70), width=SS)
            window(dr, gx, gy + gh * 0.2, gy + gh * 0.85, gw * 0.55, rng)
            dr.polygon([(gx - gw / 2 - SS * 3, gy + SS), (gx + gw / 2 + SS * 3, gy + SS), (gx, gy - gh * 0.45)],
                       fill=shade(roof_c, 0.9), outline=shade(roof_c, 0.45))
    if chimney:
        cx = rx0 + (rx1 - rx0) * rng.choice([0.2, 0.78])
        top = ridge - s * 0.85
        bricks(img, (cx, top, cx + s * 0.38, ridge + SS * 2), (150, 84, 62), rng, bh=s * 0.07, bw=s * 0.13)
        dr.rectangle([cx - SS * 2, top - SS * 4, cx + s * 0.38 + SS * 2, top], fill=(90, 88, 86))
        light(img, (cx + s * 0.2, top, cx + s * 0.38, ridge), 0.85, 0.85, 1, 1)
    return ridge


def draw_body(kind, k, rng, roof_c, wall_c, n=1):
    s = T * SS
    w, d, H = k["w"], k["d"], k["H"]
    extra_h = 2.2 if k.get("tower") else (0.5 if k.get("chimney") else (0.6 if k["roof"] == "cap" else 0))
    cw = int((w + 2 * PAD) * s)
    ch = int((d + H + extra_h + 2 * PAD) * s)
    img = Image.new("RGBA", (cw, ch), (0, 0, 0, 0))
    dr = ImageDraw.Draw(img)
    ox, oy = PAD * s, (PAD + extra_h) * s           # linke obere Ecke der Dachfläche
    rx0, rx1 = ox, ox + w * s
    ry0, ry1 = oy, oy + d * s                        # Dach (Grundfläche um H nach oben)
    fy1 = ry1 + H * s                                # Unterkante Vorderwand = Boden
    roof = k["roof"]
    shutter = SHUTTERS[(n + len(kind)) % len(SHUTTERS)]
    timber = n % 2 == 1

    if roof == "gable" and not k.get("tower"):
        nw = max(2, int(w * 0.8))
        nw = nw if nw % 2 else nw + 1
        front(img, rng, k, (rx0, ry1, rx1, fy1), wall_c, roof_c, "timber" if timber else "plaster", nw,
              shutter=None if timber else shutter, boxes=0.5)
        gable(img, rng, rx0, rx1, ry0, ry1, roof_c, w, d, dormer=kind == "house", chimney=k.get("chimney"))
    elif roof == "gable":  # Rathaus: Quader, Rundbögen, Portal mit Säulen, Fahnen
        front(img, rng, k, (rx0, ry1, rx1, fy1), wall_c, roof_c, "stone", 7, door_ok=False)
        gable(img, rng, rx0, rx1, ry0, ry1, roof_c, w, d, dormer=True)
        cx = (rx0 + rx1) / 2
        pw, ph = s * 1.6, H * s * 0.82
        dr.rectangle([cx - pw / 2, fy1 - ph, cx + pw / 2, fy1], fill=(206, 200, 186))
        dr.polygon([(cx - pw / 2 - SS * 6, fy1 - ph), (cx + pw / 2 + SS * 6, fy1 - ph), (cx, fy1 - ph - s * 0.45)],
                   fill=(214, 208, 194), outline=(120, 114, 104))
        for fx in (-0.42, -0.15, 0.15, 0.42):
            px_ = cx + pw * fx
            dr.rectangle([px_ - SS * 4, fy1 - ph, px_ + SS * 4, fy1 - SS * 6], fill=(236, 232, 222), outline=(150, 146, 136), width=SS)
        door(dr, cx, fy1 - SS * 6, ph * 0.6, s * 0.42, (90, 56, 34))
        for st in range(3):
            dr.rectangle([cx - pw / 2 - st * SS * 4, fy1 - SS * 6 + st * SS * 2, cx + pw / 2 + st * SS * 4, fy1 - SS * 4 + st * SS * 2],
                         fill=(176 - st * 10, 172 - st * 10, 164 - st * 10))
        for fx, col in ((0.12, (180, 40, 40)), (0.88, (40, 70, 160))):
            fx_ = rx0 + (rx1 - rx0) * fx
            dr.line([fx_, ry1 - s * 0.2, fx_, ry1 + H * s * 0.5], fill=(60, 60, 60), width=SS * 2)
            dr.rectangle([fx_ + SS, ry1 - s * 0.2, fx_ + s * 0.45, ry1 + s * 0.15], fill=col)
            dr.line([fx_ + SS, ry1 - s * 0.03, fx_ + s * 0.45, ry1 - s * 0.03], fill=(240, 220, 90), width=SS * 2)
    elif roof == "flat":
        front(img, rng, k, (rx0, ry1, rx1, fy1), wall_c, roof_c, "brick" if n % 2 == 0 else "plaster",
              w + 1 if w % 2 == 0 else w, rows=2, shutter=shutter if n % 2 else None, boxes=0.3)
        # Balkone im oberen Stock
        for i in range(w if w % 2 else w + 1):
            if i % 2 == 1:
                cx = rx0 + (rx1 - rx0) * (i + 0.5) / (w if w % 2 else w + 1)
                by = ry1 + (fy1 - ry1) * 0.47
                dr.rectangle([cx - s * 0.32, by, cx + s * 0.32, by + SS * 3], fill=(160, 156, 150))
                for bx in range(7):
                    xx = cx - s * 0.3 + bx * s * 0.1
                    dr.line([xx, by - s * 0.14, xx, by], fill=(60, 60, 64), width=SS)
                dr.line([cx - s * 0.32, by - s * 0.14, cx + s * 0.32, by - s * 0.14], fill=(60, 60, 64), width=SS * 2)
        dr.rectangle([rx0, ry0, rx1, ry1], fill=(146, 144, 138))
        speckle(img, (rx0, ry0, rx1, ry1), rng, 0.2, n=(w * d) * 900)  # Kies
        dr.rectangle([rx0, ry0, rx1, ry1], outline=(108, 106, 100), width=SS * 4)  # Brüstung
        dr.rectangle([rx0, ry1 - SS * 5, rx1, ry1], fill=shade(wall_c, 0.8))
        # Treppenhaus-Aufbau, Wassertank, Lüfter
        hx, hy = rx0 + s * 0.4, ry0 + s * 0.4
        dr.rectangle([hx, hy, hx + s * 0.9, hy + s * 0.7], fill=(184, 180, 172), outline=(90, 88, 84), width=SS)
        dr.rectangle([hx + s * 0.3, hy + s * 0.35, hx + s * 0.6, hy + s * 0.7], fill=(80, 70, 60))
        tx, ty = rx1 - s * 1.2, ry0 + s * 0.5
        dr.ellipse([tx, ty, tx + s * 0.7, ty + s * 0.7], fill=(120, 140, 150), outline=(60, 70, 76), width=SS)
        dr.ellipse([tx + s * 0.15, ty + s * 0.15, tx + s * 0.55, ty + s * 0.55], outline=(90, 104, 112), width=SS)
        for _ in range(rng.randint(1, 3)):
            x = rng.uniform(rx0 + s * 1.5, rx1 - s * 1.6)
            y = rng.uniform(ry0 + s * 1.2, ry1 - s * 0.8)
            dr.rectangle([x, y, x + s * 0.5, y + s * 0.35], fill=(176, 178, 180), outline=(80, 80, 80), width=SS)
            dr.ellipse([x + s * 0.1, y + s * 0.04, x + s * 0.36, y + s * 0.3], outline=(70, 70, 70), width=SS)
    elif roof == "metal":
        bricks(img, (rx0, ry1, rx1, fy1), (150, 74, 56), rng)
        for fx in (0.0, 0.25, 0.75, 1.0):  # Pfeiler
            x = rx0 + (rx1 - rx0) * fx
            dr.rectangle([min(rx1 - s * 0.16, max(rx0, x - s * 0.08)), ry1, min(rx1, max(rx0 + s * 0.16, x + s * 0.08)), fy1], fill=(126, 62, 48))
        base = (150, 158, 164)
        dr.rectangle([rx0 - SS * 3, ry0, rx1 + SS * 3, ry1 + SS * 4], fill=base)
        x, i = rx0, 0
        while x < rx1:  # Wellblech: helle und dunkle Streifen
            dr.rectangle([x, ry0, x + s * 0.08, ry1 + SS * 4], fill=shade(base, 1.12 if i % 2 else 0.86))
            x += s * 0.08
            i += 1
        for fx in (0.22, 0.6):  # Oberlichter
            a, b = rx0 + w * s * fx, rx0 + w * s * (fx + 0.14)
            dr.rectangle([a, ry0 + s * 0.4, b, ry1 - s * 0.4], fill=(150, 184, 204), outline=(80, 84, 88), width=SS * 2)
            dr.polygon([(a + SS * 3, ry1 - s * 0.6), (a + SS * 3, ry0 + s * 1.0), (b - SS * 3, ry0 + s * 0.5), (b - SS * 3, ry0 + s * 0.7)],
                       fill=(196, 220, 232))
        gx0, gx1 = rx0 + w * s * 0.32, rx0 + w * s * 0.68
        gy0 = ry1 + H * s * 0.22
        dr.rectangle([gx0, gy0, gx1, fy1], fill=(128, 132, 136), outline=(60, 60, 60), width=SS)
        y = gy0
        while y < fy1:
            dr.line([gx0, y, gx1, y], fill=(100, 104, 108), width=SS)
            y += s * 0.07
        for xx in (gx0, gx1 - s * 0.1):
            dr.rectangle([xx, gy0 - SS * 4, xx + s * 0.1, fy1], fill=(220, 180, 40))
            for yy in range(int(gy0), int(fy1), int(s * 0.12)):
                dr.line([xx, yy, xx + s * 0.1, yy + s * 0.06], fill=(30, 30, 30), width=SS)
        dr.rectangle([gx0 + s * 0.2, gy0 - s * 0.16, gx0 + s * 0.34, gy0 - s * 0.06], fill=(250, 200, 90))
        window(dr, (rx0 + gx0) / 2, ry1 + H * s * 0.25, ry1 + H * s * 0.55, s * 0.4, rng)
        window(dr, (gx1 + rx1) / 2, ry1 + H * s * 0.25, ry1 + H * s * 0.55, s * 0.4, rng)
        for _ in range(rng.randint(1, 3)):  # Fässer, Paletten vor dem Tor
            bx = rng.choice([rx0 + s * 0.2, rx1 - s * 0.6])
            dr.rectangle([bx, fy1 - s * 0.36, bx + s * 0.3, fy1 - SS], fill=rng.choice([(70, 110, 160), (170, 60, 50), (90, 120, 70)]),
                         outline=(40, 40, 40), width=SS)
    elif roof == "cap":
        # Wachturm: Steinsockel, Holzkanzel mit Brüstung, spitzes Dach (Licht links, Schatten rechts)
        bricks(img, (rx0 + s * 0.1, ry1, rx1 - s * 0.1, fy1), (150, 146, 136), rng, bh=s * 0.18, bw=s * 0.36,
               mortar=(112, 108, 100))
        dr.rectangle([rx0 + s * 0.6, ry1 + s * 1.6, rx1 - s * 0.6, ry1 + s * 2.1], fill=(40, 36, 34))
        ky0, ky1 = ry0 + s * 0.2, ry1 + s * 0.9
        dr.rectangle([rx0 - SS * 4, ky0, rx1 + SS * 4, ky1], fill=(120, 82, 52), outline=(60, 40, 26), width=SS)
        for i in range(9):
            xx = rx0 - SS * 4 + (rx1 - rx0 + SS * 8) * i / 8
            dr.line([xx, ky0, xx, ky1], fill=(92, 62, 40), width=SS)
        dr.rectangle([rx0 + s * 0.2, ky0 + s * 0.35, rx1 - s * 0.2, ky0 + s * 0.75], fill=(36, 34, 36))
        dr.rectangle([rx0 - SS * 6, ky1 - SS * 4, rx1 + SS * 6, ky1 + SS * 2], fill=(90, 60, 40))
        peak = ry0 - s * 0.95
        cx = (rx0 + rx1) / 2
        dr.polygon([(rx0 - SS * 10, ky0 + SS * 6), (cx, peak), (cx, ky0 + SS * 6)], fill=shade(roof_c, 1.1))
        dr.polygon([(cx, ky0 + SS * 6), (cx, peak), (rx1 + SS * 10, ky0 + SS * 6)], fill=shade(roof_c, 0.75))
        for t in range(1, 6):
            yy = peak + (ky0 + SS * 6 - peak) * t / 6
            half = (rx1 - rx0 + SS * 20) / 2 * t / 6
            dr.line([cx - half, yy, cx + half, yy], fill=shade(roof_c, 0.6), width=SS)
        dr.line([cx, peak - s * 0.4, cx, peak], fill=(50, 50, 50), width=SS * 2)
        dr.polygon([(cx, peak - s * 0.4), (cx + s * 0.35, peak - s * 0.3), (cx, peak - s * 0.2)], fill=(200, 50, 50))
    elif roof == "depot":
        # Marktstand: Holzboden, hinten gestreiftes Vordach auf Pfosten, Theke, Kisten/Säcke/Fässer vorn
        stripe = [(196, 52, 48), (60, 96, 160), (60, 130, 80), (210, 150, 40)][(n - 1) % 4]
        aw1 = ry0 + d * s * 0.6                       # Vorderkante des Vordachs (oben)
        gy0 = ry0 + H * s                              # hintere Bodenkante
        dr.rectangle([rx0, gy0, rx1, fy1], fill=(150, 112, 74))
        y = gy0
        while y < fy1:
            dr.line([rx0, y, rx1, y], fill=(116, 84, 54), width=SS)
            y += s * 0.18
        speckle(img, (rx0, gy0, rx1, fy1), rng, 0.12)
        dr.rectangle([rx0 + s * 0.2, aw1, rx1 - s * 0.2, aw1 + H * s], fill=(52, 40, 32))  # Inneres
        dr.rectangle([rx0 + s * 0.2, aw1 + H * s * 0.55, rx1 - s * 0.2, aw1 + H * s], fill=(130, 92, 60),
                     outline=(70, 48, 30), width=SS)  # Theke
        for i in range(6):
            gx = rx0 + s * 0.5 + i * (rx1 - rx0 - s * 1.0) / 5
            dr.ellipse([gx - SS * 4, aw1 + H * s * 0.4, gx + SS * 4, aw1 + H * s * 0.58], fill=rng.choice(FLOWERS))
        for x in (rx0 + s * 0.12, rx1 - s * 0.2):
            dr.rectangle([x, aw1, x + s * 0.08, aw1 + H * s], fill=(96, 66, 42))
        sw = s * 0.32
        x, i = rx0 - SS * 4, 0
        while x < rx1 + SS * 4:
            dr.rectangle([x, ry0, min(rx1 + SS * 4, x + sw), aw1], fill=stripe if i % 2 == 0 else (238, 234, 224))
            x += sw
            i += 1
        x, i = rx0 - SS * 4, 0
        while x < rx1 + SS * 4:  # gezackter Saum
            dr.polygon([(x, aw1), (x + sw, aw1), (x + sw / 2, aw1 + s * 0.14)], fill=stripe if i % 2 == 0 else (238, 234, 224))
            x += sw
            i += 1
        light(img, (rx0 - SS * 4, ry0, rx1 + SS * 4, aw1), 1.12, 0.9)
        for _ in range(rng.randint(4, 7)):
            bx = rng.uniform(rx0 + s * 0.15, rx1 - s * 0.7)
            by = rng.uniform(aw1 + H * s + s * 0.5, fy1 - s * 0.1)
            kind_ = rng.random()
            if kind_ < 0.45:
                col = rng.choice([(150, 108, 62), (126, 90, 50), (170, 130, 70)])
                dr.rectangle([bx, by - s * 0.42, bx + s * 0.5, by], fill=col, outline=shade(col, 0.5), width=SS)
                dr.rectangle([bx, by - s * 0.42, bx + s * 0.5, by - s * 0.3], fill=shade(col, 1.2))
                dr.line([bx, by - s * 0.3, bx + s * 0.5, by], fill=shade(col, 0.6), width=SS)
            elif kind_ < 0.75:
                dr.ellipse([bx, by - s * 0.34, bx + s * 0.4, by], fill=(206, 190, 150), outline=(130, 116, 90), width=SS)
            else:
                dr.rectangle([bx, by - s * 0.46, bx + s * 0.34, by], fill=(110, 76, 44), outline=(50, 34, 20), width=SS)
                for fy in (0.25, 0.75):
                    dr.line([bx, by - s * 0.46 * fy, bx + s * 0.34, by - s * 0.46 * fy], fill=(70, 70, 70), width=SS)
        sx = rx1 - s * 1.0
        dr.rectangle([sx + s * 0.38, fy1 - s * 0.9, sx + s * 0.44, fy1], fill=(70, 70, 70))
        dr.rectangle([sx, fy1 - s * 1.2, sx + s * 0.85, fy1 - s * 0.8], fill=(240, 200, 40), outline=(60, 50, 10), width=SS)
        dr.polygon([(sx + s * 0.12, fy1 - s * 1.03), (sx + s * 0.55, fy1 - s * 1.03), (sx + s * 0.55, fy1 - s * 1.12),
                    (sx + s * 0.75, fy1 - s * 1.0), (sx + s * 0.55, fy1 - s * 0.88), (sx + s * 0.55, fy1 - s * 0.97),
                    (sx + s * 0.12, fy1 - s * 0.97)], fill=(40, 40, 40))
    if roof in ("gable", "flat", "metal"):
        light(img, (rx0 - SS * 5, ry0, rx1 + SS * 5, ry1 + SS * 5), 1.1, 0.94)
        light(img, (rx0, ry1 + SS * 5, rx1, fy1), 0.96, 1.04, 1.0, 0.9)
        ov = Image.new("RGBA", img.size, (0, 0, 0, 0))
        ImageDraw.Draw(ov).rectangle([rx0, ry1 + SS * 5, rx1, ry1 + SS * 5 + s * 0.16], fill=(0, 0, 0, 80))
        img.alpha_composite(ov)
    if roof not in ("depot",):  # Büsche an der Hauswand
        for _ in range(rng.randint(0, 2) if roof != "cap" else 0):
            bx = rng.uniform(rx0 + s * 0.1, rx1 - s * 0.5)
            col = (64, 104, 52)
            dr.ellipse([bx, fy1 - s * 0.32, bx + s * 0.42, fy1 + SS * 2], fill=col, outline=shade(col, 0.6), width=SS)
            dr.ellipse([bx + s * 0.08, fy1 - s * 0.28, bx + s * 0.22, fy1 - s * 0.16], fill=shade(col, 1.35))
    if k.get("tower"):
        # Uhrturm mitten auf dem Dach
        tx0, tx1 = rx0 + w * s * 0.4, rx0 + w * s * 0.6
        ty1 = ry0 + d * s * 0.55
        ty0 = ty1 - s * 2.6
        bricks(img, (tx0, ty0, tx1, ty1), wall_c, rng, bh=s * 0.2, bw=s * 0.42, mortar=shade(wall_c, 0.75))
        light(img, (tx0, ty0, tx1, ty1), 1.0, 0.95, 1.05, 0.8)
        cx = (tx0 + tx1) / 2
        dr.polygon([(tx0 - SS * 8, ty0), (cx, ty0 - s * 1.1), (cx, ty0)], fill=shade(roof_c, 1.1))
        dr.polygon([(cx, ty0), (cx, ty0 - s * 1.1), (tx1 + SS * 8, ty0)], fill=shade(roof_c, 0.72))
        dr.line([cx, ty0 - s * 1.5, cx, ty0 - s * 1.1], fill=(200, 170, 60), width=SS * 2)
        dr.ellipse([cx - SS * 3, ty0 - s * 1.55, cx + SS * 3, ty0 - s * 1.45], fill=(220, 190, 70))
        cy, r = ty0 + s * 0.6, s * 0.38
        dr.ellipse([cx - r - SS * 2, cy - r - SS * 2, cx + r + SS * 2, cy + r + SS * 2], fill=(200, 170, 60))
        dr.ellipse([cx - r, cy - r, cx + r, cy + r], fill=(246, 240, 220), outline=(50, 40, 30), width=SS * 2)
        for a in range(12):
            import math
            ang = a / 12 * 2 * math.pi
            dr.line([cx + math.cos(ang) * r * 0.8, cy + math.sin(ang) * r * 0.8, cx + math.cos(ang) * r * 0.95,
                     cy + math.sin(ang) * r * 0.95], fill=(40, 40, 40), width=SS)
        dr.line([cx, cy, cx, cy - r * 0.7], fill=(30, 30, 30), width=SS * 2)
        dr.line([cx, cy, cx + r * 0.5, cy + r * 0.2], fill=(30, 30, 30), width=SS * 2)
        window(dr, cx, ty0 + s * 1.3, ty0 + s * 2.0, s * 0.3, rng, arch=True)
    return img, extra_h


def draw_shadow(kind, k, img_size, extra_h):
    s = T * SS
    w, d, H = k["w"], k["d"], k["H"]
    tall = H + extra_h * 0.8
    cw = int((w + 2 * PAD + tall * 0.9) * s)
    ch = img_size[1]
    sh = Image.new("RGBA", (cw, ch), (0, 0, 0, 0))
    dr = ImageDraw.Draw(sh)
    ox = PAD * s
    gy1 = ch - PAD * s
    gy0 = gy1 - d * s
    off = tall * s * 0.9
    dr.polygon([(ox, gy0), (ox + w * s, gy0), (ox + w * s + off, gy0 + s * 0.2), (ox + w * s + off, gy1),
                (ox + w * s, gy1), (ox, gy1)], fill=(0, 0, 0, 160))
    return sh.filter(ImageFilter.GaussianBlur(SS * 3))


def light(img, box, top=1.12, bottom=0.88, left=1.0, right=0.86):
    """Lichtverlauf (Licht von oben links) in einer Fläche."""
    x0, y0, x1, y1 = [int(v) for v in box]
    px = img.load()
    for y in range(max(0, y0), min(img.height, y1)):
        fy = top + (bottom - top) * (y - y0) / max(1, y1 - y0)
        for x in range(max(0, x0), min(img.width, x1)):
            r, g, b, a = px[x, y]
            if a:
                f = fy * (left + (right - left) * (x - x0) / max(1, x1 - x0))
                px[x, y] = (min(255, int(r * f)), min(255, int(g * f)), min(255, int(b * f)), a)


def down(img):
    return img.resize((img.width // SS, img.height // SS), Image.LANCZOS)


def main():
    os.makedirs(os.path.join(OUT, "icons"), exist_ok=True)
    lua = ["-- Erzeugt von tools/gfx/houses.py – nicht von Hand ändern.",
           "-- Je Art: Bildgröße (hr), Verschiebung in Feldern, Schatten; Grundfläche w x d Felder.", "return {"]
    for kind, k in KINDS.items():
        rng = random.Random(sum(map(ord, kind)) * 31 + 7)
        entry = None
        for n in range(1, VARIANTS + 1):
            roof_c = ROOFS[(n * 2 + len(kind)) % len(ROOFS)] + (255,)
            wall_c = WALLS[(n + len(kind)) % len(WALLS)] + (255,)
            img, extra_h = draw_body(kind, k, rng, roof_c, wall_c, n)
            sh = draw_shadow(kind, k, img.size, extra_h)
            img, sh = down(img), down(sh)
            img.save(os.path.join(OUT, f"{kind}-{n}.png"))
            sh.save(os.path.join(OUT, f"{kind}-shadow-{n}.png"))
            if n == 1:
                icon = img.copy()
                icon.thumbnail((64, 64), Image.LANCZOS)
                canvas = Image.new("RGBA", (64, 64), (0, 0, 0, 0))
                canvas.paste(icon, ((64 - icon.width) // 2, (64 - icon.height) // 2), icon)
                canvas.save(os.path.join(OUT, "icons", f"{kind}.png"))
                # Verschiebung: Bildmitte gegen Mitte der Grundfläche (Felder)
                w, d, H = k["w"], k["d"], k["H"]
                ch_t = img.height / T
                foot_c = (PAD + extra_h + H) + d / 2   # von oben gemessen
                sy = ch_t / 2 - foot_c
                sh_dx = (sh.width - img.width) / T / 2
                entry = (f'  ["{kind}"] = {{w = {w}, d = {d}, width = {img.width}, height = {img.height}, '
                         f'shift = {{0, {sy:.3f}}}, shadow = {{width = {sh.width}, height = {sh.height}, '
                         f'shift = {{{sh_dx:.3f}, {sy:.3f}}}}}}},')
        lua.append(entry)
    lua.append("}")
    with open(LUA, "w", encoding="utf-8", newline="\n") as f:
        f.write("\n".join(lua) + "\n")
    print("ok", len(KINDS), "Arten x", VARIANTS)


if __name__ == "__main__":
    main()
