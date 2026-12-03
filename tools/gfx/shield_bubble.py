"""Schild-Grafiken für Nomad Hive selbst erzeugen (User, 2026-12-03: „Schildblase ausbauen“, eigene Grafik statt
fremder Lizenzen). Alles weiß/grau, das Spiel färbt per Tint (blau eigenes Schild, orange Hive, rot Ausfall).

  python tools/gfx/shield_bubble.py

Schreibt nach graphics/shield/:
  bubble.png    16 Bilder je 512 px (4x4): Blase mit Wabenmuster, Fresnel-Rand, Reflex; Waben schimmern umlaufend
  ripple.png    12 Bilder je 256 px (4x3): Treffer – Wabenfeld leuchtet auf und läuft als Ring nach außen
  collapse.png  16 Bilder je 512 px (4x4): Ausfall – Rand flackert, Waben fallen zufällig aus, Blase verblasst
Nur Pillow nötig.
"""
import math, random
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter, ImageChops

OUT = Path(__file__).resolve().parents[2] / "graphics" / "shield"
N = 512
R = N // 2 - 8
C = N / 2
HEX = 18


def circle_mask(n, r, c):
    m = Image.new("L", (n, n), 0)
    ImageDraw.Draw(m).ellipse((c - r, c - r, c + r, c + r), fill=255)
    return m


def body_alpha():
    """Innen fast durchsichtig, zum Rand stark (Fresnel), dazu Rand-Glühen und Reflex."""
    a = Image.new("L", (N, N), 0)
    px = a.load()
    for y in range(N):
        for x in range(N):
            d = math.hypot(x - C, y - C) / R
            if d <= 1:
                px[x, y] = int(255 * (0.05 + 0.8 * d ** 6))
    rim = Image.new("L", (N, N), 0)
    ImageDraw.Draw(rim).ellipse((C - R, C - R, C + R, C + R), outline=255, width=5)
    a = ImageChops.add(a, rim.filter(ImageFilter.GaussianBlur(4)))
    hl = Image.new("L", (N, N), 0)
    ImageDraw.Draw(hl).ellipse((C - R * 0.62, C - R * 0.72, C - R * 0.05, C - R * 0.38), fill=80)
    return ImageChops.add(a, ImageChops.multiply(hl.filter(ImageFilter.GaussianBlur(18)), circle_mask(N, R, C)))


def cells():
    """Wabenzellen der Blase: Mittelpunkt (gewölbt), Abstand zur Mitte (0..1), Ecken."""
    out = []
    w = math.sqrt(3) * HEX
    for row in range(-2, int(N / (1.5 * HEX)) + 3):
        for col in range(-2, int(N / w) + 3):
            cx = col * w + (w / 2 if row % 2 else 0)
            cy = row * 1.5 * HEX
            d = math.hypot(cx - C, cy - C) / R
            if d > 1.02:
                continue
            k = 1 - 0.35 * d ** 2
            qx, qy = C + (cx - C) * (0.8 + 0.2 * k), C + (cy - C) * (0.8 + 0.2 * k)
            pts = [(qx + HEX * k * math.cos(math.pi / 6 + i * math.pi / 3),
                    qy + HEX * k * math.sin(math.pi / 6 + i * math.pi / 3)) for i in range(6)]
            out.append((qx, qy, d, pts, cx, cy))
    return out


def sheet(frames, cols):
    n = frames[0].width
    rows = math.ceil(len(frames) / cols)
    s = Image.new("RGBA", (n * cols, n * rows), (255, 255, 255, 0))
    for i, f in enumerate(frames):
        s.paste(f, ((i % cols) * n, (i // cols) * n))
    return s


def white(alpha):
    img = Image.new("RGBA", alpha.size, (255, 255, 255, 0))
    img.putalpha(alpha)
    return img


def bubble_frames(body, cs, count=16):
    mask = circle_mask(N, R, C)
    frames = []
    for f in range(count):
        phase = 2 * math.pi * f / count
        hexes = Image.new("L", (N, N), 0)
        dr = ImageDraw.Draw(hexes)
        for qx, qy, d, pts, cx, cy in cs:
            # Schimmer läuft schräg über die Blase und einmal ringsum
            wave = 0.5 + 0.5 * math.sin(phase - (cx + cy) / 70 + d * 6)
            a = int(35 + 120 * d ** 3 * (0.35 + 0.65 * wave))
            dr.polygon(pts, outline=a)
        frames.append(white(ImageChops.add(body, ImageChops.multiply(hexes, mask))))
    return frames


def ripple_frames(count=12):
    n = 256
    c = n / 2
    s = 13
    w = math.sqrt(3) * s
    grid = []
    for row in range(-1, int(n / (1.5 * s)) + 2):
        for col in range(-1, int(n / w) + 2):
            cx = col * w + (w / 2 if row % 2 else 0)
            cy = row * 1.5 * s
            grid.append((cx, cy, math.hypot(cx - c, cy - c) / (n / 2)))
    frames = []
    for f in range(count):
        t = f / (count - 1)
        ring = 0.12 + 0.85 * t
        a = Image.new("L", (n, n), 0)
        dr = ImageDraw.Draw(a)
        for cx, cy, d in grid:
            if d > 1:
                continue
            hit = math.exp(-((d - ring) / 0.12) ** 2) * (1 - t) ** 1.2
            core = math.exp(-(d / 0.18) ** 2) * (1 - t) ** 2
            v = min(255, int(255 * (hit + core * 0.8)))
            if v < 6:
                continue
            pts = [(cx + s * math.cos(math.pi / 6 + i * math.pi / 3), cy + s * math.sin(math.pi / 6 + i * math.pi / 3))
                   for i in range(6)]
            dr.polygon(pts, fill=v // 3, outline=v)
        glow = Image.new("L", (n, n), 0)
        rr = ring * n / 2
        ImageDraw.Draw(glow).ellipse((c - rr, c - rr, c + rr, c + rr), outline=int(200 * (1 - t)), width=6)
        frames.append(white(ImageChops.add(a, glow.filter(ImageFilter.GaussianBlur(5)))))
    return frames


def collapse_frames(body, cs, count=16):
    rnd = random.Random(7)
    death = [rnd.random() for _ in cs]
    mask = circle_mask(N, R, C)
    frames = []
    for f in range(count):
        t = f / (count - 1)
        flicker = 1.0 if f % 3 else 0.45
        hexes = Image.new("L", (N, N), 0)
        dr = ImageDraw.Draw(hexes)
        for (qx, qy, d, pts, cx, cy), die in zip(cs, death):
            if die < t * 1.1:
                continue
            near = max(0.0, 1 - (die - t * 1.1) * 6)  # kurz vor dem Ausfall hell aufblitzen
            a = int((50 + 150 * d ** 3) * flicker + 160 * near)
            dr.polygon(pts, outline=min(255, a), fill=int(60 * near))
        fade = Image.new("L", (N, N), int(255 * (1 - t) ** 1.5 * flicker))
        a = ImageChops.add(ImageChops.multiply(body, fade), ImageChops.multiply(hexes, mask))
        frames.append(white(a))
    return frames


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    body = body_alpha()
    cs = cells()
    sheet(bubble_frames(body, cs), 4).save(OUT / "bubble.png", optimize=True)
    sheet(ripple_frames(), 4).save(OUT / "ripple.png", optimize=True)
    sheet(collapse_frames(body, cs), 4).save(OUT / "collapse.png", optimize=True)
    for p in sorted(OUT.glob("*.png")):
        print(p.name, Image.open(p).size, round(p.stat().st_size / 1e6, 2), "MB")


if __name__ == "__main__":
    main()
