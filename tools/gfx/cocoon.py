"""Zerg-Brutkokon (User 2026-12-06: organische Landekapsel für die Fraktions-Brut).

Erzeugt graphics/pods/:
  cocoon-closed.png  geschlossener Kokon im Flug (Eisack mit Adern, Glanz, Stacheln)
  cocoon-open.png    aufgeplatzter Kokon (Schalen-Lappen, Schleim)
  creep.png          Kriechfleck am Boden (wird nach kurzer Zeit ausgeblendet)
Alle in doppelter Auflösung (Prototyp scale 0.5).
"""
import math
import os
import random

from PIL import Image, ImageDraw, ImageFilter

OUT = os.path.join(os.path.dirname(__file__), "..", "..", "graphics", "pods")
SS = 4  # Überabtastung


def blob(rng, cx, cy, rx, ry, n=48, jitter=0.08):
    pts = []
    for i in range(n):
        a = 2 * math.pi * i / n
        r = 1 + rng.uniform(-jitter, jitter)
        pts.append((cx + math.cos(a) * rx * r, cy + math.sin(a) * ry * r))
    return pts


def shade(img, cx, cy, rx, ry, inner, outer):
    """Radialer Verlauf in einer Ellipse (Licht von oben links)."""
    px = img.load()
    w, h = img.size
    lx, ly = cx - rx * 0.35, cy - ry * 0.4
    for y in range(h):
        for x in range(w):
            r, g, b, a = px[x, y]
            if a == 0:
                continue
            d = math.hypot((x - lx) / (rx * 1.5), (y - ly) / (ry * 1.5))
            d = max(0.0, min(1.0, d))
            c = tuple(int(inner[k] * (1 - d) + outer[k] * d) for k in range(3))
            px[x, y] = c + (a,)


def closed(rng):
    W, H = 128 * SS, 160 * SS
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    cx, cy, rx, ry = W / 2, H * 0.52, W * 0.36, H * 0.4
    # Stacheln / Knorpel
    for i in range(9):
        a = -math.pi / 2 + (i - 4) * 0.42 + rng.uniform(-0.1, 0.1)
        bx, by = cx + math.cos(a) * rx * 0.85, cy + math.sin(a) * ry * 0.85
        tx, ty = cx + math.cos(a) * rx * 1.28, cy + math.sin(a) * ry * 1.22
        nx, ny = -math.sin(a) * 9 * SS, math.cos(a) * 9 * SS
        d.polygon([(bx + nx, by + ny), (tx, ty), (bx - nx, by - ny)], fill=(70, 30, 55, 255))
    d.polygon(blob(rng, cx, cy, rx, ry), fill=(150, 60, 110, 255))
    shade(img, cx, cy, rx, ry, (205, 120, 160), (55, 18, 45))
    d = ImageDraw.Draw(img)
    # Adern
    for _ in range(7):
        x, y = cx + rng.uniform(-rx * 0.6, rx * 0.6), cy + rng.uniform(-ry * 0.7, ry * 0.7)
        a = rng.uniform(0, 2 * math.pi)
        pts = [(x, y)]
        for _ in range(8):
            a += rng.uniform(-0.6, 0.6)
            x += math.cos(a) * 9 * SS
            y += math.sin(a) * 9 * SS
            if ((x - cx) / rx) ** 2 + ((y - cy) / ry) ** 2 > 0.85:
                break
            pts.append((x, y))
        if len(pts) > 1:
            d.line(pts, fill=(80, 10, 40, 200), width=3 * SS)
            d.line(pts, fill=(230, 90, 140, 120), width=1 * SS)
    # Platz-Naht (hier bricht er auf)
    d.line([(cx - rx * 0.1, cy - ry * 0.9), (cx + rx * 0.05, cy - ry * 0.3), (cx - rx * 0.08, cy + ry * 0.2),
            (cx + rx * 0.04, cy + ry * 0.8)], fill=(170, 235, 100, 220), width=3 * SS)
    # Glanz
    d.ellipse([cx - rx * 0.55, cy - ry * 0.7, cx - rx * 0.15, cy - ry * 0.35], fill=(255, 190, 220, 140))
    img = img.filter(ImageFilter.GaussianBlur(SS * 0.6))
    return img.resize((W // SS, H // SS), Image.LANCZOS)


def opened(rng):
    W, H = 160 * SS, 160 * SS
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    cx, cy = W / 2, H * 0.58
    # Schleimpfütze
    d.polygon(blob(rng, cx, cy + 8 * SS, W * 0.42, H * 0.22, jitter=0.18), fill=(120, 170, 60, 150))
    d.polygon(blob(rng, cx, cy + 8 * SS, W * 0.3, H * 0.15, jitter=0.15), fill=(150, 200, 80, 170))
    # Innenraum (dunkel, feucht)
    d.ellipse([cx - 30 * SS, cy - 20 * SS, cx + 30 * SS, cy + 18 * SS], fill=(40, 8, 25, 255))
    d.ellipse([cx - 20 * SS, cy - 10 * SS, cx + 20 * SS, cy + 10 * SS], fill=(90, 25, 50, 255))
    # aufgeplatzte Lappen
    for i in range(6):
        a = i * math.pi / 3 + rng.uniform(-0.2, 0.2)
        L = rng.uniform(42, 56) * SS
        base = 24 * SS
        p1 = (cx + math.cos(a - 0.45) * base, cy + math.sin(a - 0.45) * base * 0.75)
        p2 = (cx + math.cos(a + 0.45) * base, cy + math.sin(a + 0.45) * base * 0.75)
        tip = (cx + math.cos(a) * L, cy + math.sin(a) * L * 0.7)
        mid1 = (cx + math.cos(a - 0.3) * L * 0.8, cy + math.sin(a - 0.3) * L * 0.6)
        mid2 = (cx + math.cos(a + 0.3) * L * 0.8, cy + math.sin(a + 0.3) * L * 0.6)
        d.polygon([p1, mid1, tip, mid2, p2], fill=(150, 60, 110, 255), outline=(60, 15, 40, 255))
        d.line([(cx + math.cos(a) * base, cy + math.sin(a) * base * 0.75), tip], fill=(90, 20, 55, 255), width=2 * SS)
        d.polygon([p1, mid1, ((p1[0] + tip[0]) / 2, (p1[1] + tip[1]) / 2)], fill=(200, 110, 150, 200))
    # Fäden
    for _ in range(5):
        a = rng.uniform(0, 2 * math.pi)
        d.line([(cx, cy), (cx + math.cos(a) * 34 * SS, cy + math.sin(a) * 22 * SS)], fill=(170, 220, 110, 160),
               width=SS)
    img = img.filter(ImageFilter.GaussianBlur(SS * 0.6))
    return img.resize((W // SS, H // SS), Image.LANCZOS)


def creep(rng):
    W, H = 256 * SS, 192 * SS
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    cx, cy = W / 2, H / 2
    for k in range(14):
        x = cx + rng.uniform(-W * 0.25, W * 0.25)
        y = cy + rng.uniform(-H * 0.2, H * 0.2)
        r = rng.uniform(0.12, 0.24)
        d.polygon(blob(rng, x, y, W * r, H * r, jitter=0.25), fill=(85, 30, 75, 170))
    for k in range(10):
        x = cx + rng.uniform(-W * 0.3, W * 0.3)
        y = cy + rng.uniform(-H * 0.25, H * 0.25)
        d.ellipse([x - 4 * SS, y - 3 * SS, x + 4 * SS, y + 3 * SS], fill=(150, 70, 120, 160))
    img = img.filter(ImageFilter.GaussianBlur(SS * 3))
    return img.resize((W // SS, H // SS), Image.LANCZOS)


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    rng = random.Random(7)
    closed(rng).save(os.path.join(OUT, "cocoon-closed.png"))
    opened(rng).save(os.path.join(OUT, "cocoon-open.png"))
    creep(rng).save(os.path.join(OUT, "creep.png"))
    print("ok")
