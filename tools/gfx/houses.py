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
    "depot": dict(w=4, d=4, H=0.7, roof="depot"),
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


def windows(dr, x0, x1, y0, y1, count, rng, rows=1, door=True, glass=(70, 96, 128)):
    """Fenster (und Tür in der Mitte) auf der Vorderwand x0..x1, y0..y1."""
    s = T * SS
    wh = (y1 - y0)
    for r in range(rows):
        ry0 = y0 + wh * (0.18 + r / rows * 0.8)
        ry1 = ry0 + min(wh * 0.55 / rows, s * 0.32)
        for i in range(count):
            cx = x0 + (x1 - x0) * (i + 0.5) / count
            if door and r == rows - 1 and i == count // 2:
                dw = s * 0.36
                dr.rectangle([cx - dw / 2, y1 - wh * 0.78, cx + dw / 2, y1], fill=(96, 62, 38), outline=(50, 34, 22), width=SS)
                dr.ellipse([cx + dw * 0.18, y1 - wh * 0.4, cx + dw * 0.32, y1 - wh * 0.32], fill=(210, 180, 90))
                continue
            ww = min(s * 0.36, (x1 - x0) / count * 0.6)
            lit = rng.random() < 0.25
            dr.rectangle([cx - ww / 2, ry0, cx + ww / 2, ry1], fill=(232, 204, 120) if lit else glass,
                          outline=(240, 238, 230), width=SS * 2)
            dr.line([cx, ry0, cx, ry1], fill=(240, 238, 230), width=SS)


def draw_body(kind, k, rng, roof_c, wall_c):
    s = T * SS
    w, d, H = k["w"], k["d"], k["H"]
    extra_h = 2.2 if k.get("tower") else (0.5 if k.get("chimney") else 0)
    cw = int((w + 2 * PAD) * s)
    ch = int((d + H + extra_h + 2 * PAD) * s)
    img = Image.new("RGBA", (cw, ch), (0, 0, 0, 0))
    dr = ImageDraw.Draw(img)
    ox, oy = PAD * s, (PAD + extra_h) * s           # linke obere Ecke der Dachfläche
    rx0, rx1 = ox, ox + w * s
    ry0, ry1 = oy, oy + d * s                        # Dach (Grundfläche um H nach oben)
    fy1 = ry1 + H * s                                # Unterkante Vorderwand = Boden
    roof = k["roof"]

    # Vorderwand
    if roof != "depot":
        dr.rectangle([rx0, ry1, rx1, fy1], fill=wall_c, outline=shade(wall_c, 0.55), width=SS)
        speckle(img, (rx0, ry1, rx1, fy1), rng, 0.05)
        dr.rectangle([rx0, fy1 - s * 0.12, rx1, fy1], fill=shade(wall_c, 0.7))  # Sockel

    if roof == "gable":
        ridge = ry0 + d * s * 0.42
        back, front = shade(roof_c, 0.78), roof_c
        dr.rectangle([rx0 - SS * 3, ry0, rx1 + SS * 3, ridge], fill=back)
        dr.rectangle([rx0 - SS * 3, ridge, rx1 + SS * 3, ry1 + SS * 6], fill=front)
        # Ziegelreihen
        step = s * 0.22
        y = ry0 + step
        while y < ry1:
            dr.line([rx0 - SS * 3, y, rx1 + SS * 3, y], fill=shade(roof_c, 0.68 if y < ridge else 0.82), width=SS)
            y += step
        dr.line([rx0 - SS * 3, ridge, rx1 + SS * 3, ridge], fill=shade(roof_c, 1.25), width=SS * 3)
        dr.rectangle([rx0 - SS * 3, ry0, rx1 + SS * 3, ry1 + SS * 6], outline=shade(roof_c, 0.45), width=SS)
        speckle(img, (rx0, ry0, rx1, ry1), rng, 0.12)
        n = max(1, int(w * 0.8))
        windows(dr, rx0 + s * 0.1, rx1 - s * 0.1, ry1 + SS * 6, fy1 - s * 0.12, n if n % 2 else n + 1, rng)
        if k.get("chimney"):
            cx = rx0 + w * s * rng.choice([0.22, 0.75])
            dr.rectangle([cx, ridge - s * 0.9, cx + s * 0.4, ridge - s * 0.1], fill=(140, 80, 60), outline=(60, 36, 28), width=SS)
            dr.rectangle([cx - SS * 2, ridge - s * 0.95, cx + s * 0.4 + SS * 2, ridge - s * 0.8], fill=(90, 90, 90))
    elif roof == "flat":
        dr.rectangle([rx0, ry0, rx1, ry1], fill=(150, 150, 146), outline=(90, 90, 88), width=SS * 2)
        dr.rectangle([rx0 + s * 0.15, ry0 + s * 0.15, rx1 - s * 0.15, ry1 - s * 0.15], outline=(120, 120, 116), width=SS)
        speckle(img, (rx0, ry0, rx1, ry1), rng, 0.08)
        for _ in range(rng.randint(2, 4)):  # Lüfter, Klimakästen
            x = rng.uniform(rx0 + s * 0.4, rx1 - s * 1.0)
            y = rng.uniform(ry0 + s * 0.4, ry1 - s * 1.0)
            dr.rectangle([x, y, x + s * 0.6, y + s * 0.45], fill=(176, 178, 180), outline=(80, 80, 80), width=SS)
            dr.ellipse([x + s * 0.12, y + s * 0.06, x + s * 0.42, y + s * 0.36], outline=(70, 70, 70), width=SS)
        dr.rectangle([rx0, ry1 - SS * 4, rx1, ry1], fill=shade(roof_c, 0.9))  # Gesims in Dachfarbe
        windows(dr, rx0 + s * 0.1, rx1 - s * 0.1, ry1, fy1 - s * 0.12, w + 1 if w % 2 == 0 else w, rng, rows=2)
    elif roof == "metal":
        base = (160, 166, 170)
        dr.rectangle([rx0, ry0, rx1, ry1], fill=base, outline=(80, 84, 88), width=SS * 2)
        x = rx0
        while x < rx1:
            dr.line([x, ry0, x, ry1], fill=(128, 134, 138), width=SS)
            x += s * 0.16
        for fx in (0.28, 0.62):  # Oberlichter
            dr.rectangle([rx0 + w * s * fx, ry0 + s * 0.4, rx0 + w * s * (fx + 0.1), ry1 - s * 0.4], fill=(170, 192, 206), outline=(90, 90, 90), width=SS)
        speckle(img, (rx0, ry0, rx1, ry1), rng, 0.06)
        # Rolltor + zwei kleine Fenster
        gx0, gx1 = rx0 + w * s * 0.3, rx0 + w * s * 0.7
        dr.rectangle([gx0, ry1 + H * s * 0.2, gx1, fy1], fill=(120, 124, 128), outline=(60, 60, 60), width=SS)
        y = ry1 + H * s * 0.2
        while y < fy1:
            dr.line([gx0, y, gx1, y], fill=(96, 100, 104), width=SS)
            y += s * 0.1
        dr.rectangle([gx0, ry1 + H * s * 0.12, gx1, ry1 + H * s * 0.2], fill=(220, 180, 40))
        windows(dr, rx0 + s * 0.2, gx0 - s * 0.2, ry1, fy1 - s * 0.12, 1, rng, door=False)
        windows(dr, gx1 + s * 0.2, rx1 - s * 0.2, ry1, fy1 - s * 0.12, 1, rng, door=False)
    elif roof == "cap":
        dr.rectangle([rx0, ry0, rx1, ry1], fill=shade(roof_c, 0.9), outline=shade(roof_c, 0.5), width=SS)
        dr.polygon([(rx0 - SS * 6, ry1 + SS * 4), (rx1 + SS * 6, ry1 + SS * 4), ((rx0 + rx1) / 2, ry0 - s * 0.7)],
                   fill=roof_c, outline=shade(roof_c, 0.5))
        dr.rectangle([rx0 + s * 0.6, ry1 + s * 0.3, rx1 - s * 0.6, ry1 + s * 0.7], fill=(40, 40, 46))  # Schießscharte
        dr.rectangle([rx0, ry1 + s * 1.2, rx1, ry1 + s * 1.35], fill=shade(wall_c, 0.75))
    elif roof == "depot":
        # Rampe (Beton), Kisten, Schild – flach, eher Platz als Haus
        dr.rectangle([rx0, ry0 + H * s * 0.3, rx1, fy1], fill=(176, 172, 160), outline=(110, 106, 96), width=SS * 2)
        dr.rectangle([rx0, fy1 - H * s, rx1, fy1], fill=(140, 136, 126))
        for y in range(3):
            dr.line([rx0, ry0 + (y + 1) * d * s / 4, rx1, ry0 + (y + 1) * d * s / 4], fill=(150, 146, 136), width=SS)
        for _ in range(rng.randint(5, 8)):
            bx = rng.uniform(rx0 + s * 0.2, rx1 - s * 0.8)
            by = rng.uniform(ry0 + s * 0.5, ry1 - s * 0.3)
            col = rng.choice([(150, 108, 62), (126, 90, 50), (90, 110, 140), (170, 140, 60)])
            dr.rectangle([bx, by - s * 0.35, bx + s * 0.55, by + s * 0.2], fill=col, outline=shade(col, 0.5), width=SS)
            dr.rectangle([bx, by - s * 0.35, bx + s * 0.55, by - s * 0.2], fill=shade(col, 1.2))
        # Schild mit Pfeil
        sx = rx0 + s * 0.3
        dr.rectangle([sx + s * 0.25, ry0 - s * 0.2, sx + s * 0.33, ry0 + s * 0.9], fill=(70, 70, 70))
        dr.rectangle([sx, ry0 - s * 0.6, sx + s * 1.3, ry0 - s * 0.05], fill=(240, 200, 40), outline=(60, 50, 10), width=SS)
        dr.polygon([(sx + s * 0.25, ry0 - s * 0.33), (sx + s * 0.95, ry0 - s * 0.33), (sx + s * 0.95, ry0 - s * 0.48),
                    (sx + s * 1.18, ry0 - s * 0.3), (sx + s * 0.95, ry0 - s * 0.12), (sx + s * 0.95, ry0 - s * 0.27),
                    (sx + s * 0.25, ry0 - s * 0.27)], fill=(40, 40, 40))
    if roof in ("gable", "flat", "metal"):
        light(img, (rx0 - SS * 3, ry0, rx1 + SS * 3, ry1 + SS * 6), 1.15, 0.92)
        light(img, (rx0, ry1 + SS * 6, rx1, fy1), 0.95, 1.05, 1.0, 0.9)
        ov = Image.new("RGBA", img.size, (0, 0, 0, 0))
        ImageDraw.Draw(ov).rectangle([rx0, ry1 + SS * 6, rx1, ry1 + SS * 6 + s * 0.14], fill=(0, 0, 0, 90))
        img.alpha_composite(ov)
    if k.get("tower"):
        # Uhrturm mitten auf dem Dach
        tx0, tx1 = rx0 + w * s * 0.4, rx0 + w * s * 0.6
        ty1 = ry0 + d * s * 0.55
        ty0 = ty1 - s * 2.6
        dr.rectangle([tx0, ty0, tx1, ty1], fill=wall_c, outline=shade(wall_c, 0.5), width=SS)
        dr.polygon([(tx0 - SS * 6, ty0), (tx1 + SS * 6, ty0), ((tx0 + tx1) / 2, ty0 - s * 1.0)], fill=roof_c, outline=shade(roof_c, 0.5))
        cx, cy, r = (tx0 + tx1) / 2, ty0 + s * 0.6, s * 0.38
        dr.ellipse([cx - r, cy - r, cx + r, cy + r], fill=(246, 240, 220), outline=(50, 40, 30), width=SS * 2)
        dr.line([cx, cy, cx, cy - r * 0.7], fill=(30, 30, 30), width=SS * 2)
        dr.line([cx, cy, cx + r * 0.5, cy + r * 0.2], fill=(30, 30, 30), width=SS * 2)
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
            img, extra_h = draw_body(kind, k, rng, roof_c, wall_c)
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
