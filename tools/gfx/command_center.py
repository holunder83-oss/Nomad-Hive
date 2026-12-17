"""Bodenplatte und Icon der Einsatzzentrale (User 2026-12-14, docs/plan-einsatzzentrale.md).

Zeichnet die 8x8-Startplattform (Stahlplatte, Warnstreifen, drei Startringe) selbst und baut daraus mit den
CMA-Graphics-Bildern (CC0, graphics/cma/) das Icon. Im Spiel kommen Funkzentrale, Bunker (CMA) und die
Landekapseln des Grundspiels als eigene Ebenen darüber (prototypes/command-center.lua). Schreibt:
  graphics/command/command-center-plate.png   (8x8 Felder, 64 px je Feld, unten 24 px Plattenrand)
  graphics/command/command-center-icon.png    (64 px) und command-center-tech.png (256 px, Forschungen)
  graphics/command/pod-icon.png               (64 px, landende Kapsel; das Icon "cargo-pod" des Spiels zeigt einen Satelliten)
Nur Pillow nötig:  python tools/gfx/command_center.py            Vorschau dazu: ... command_center.py <datei.png>
"""
import math
import os
import random
import sys

from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
CMA = os.path.join(ROOT, "graphics", "cma")
OUT = os.path.join(ROOT, "graphics", "command")
PX = 64           # Pixel je Feld
SIZE = 8 * PX
EDGE = 24         # sichtbare Plattendicke unten
SS = 2            # Überabtastung
PADS = [(-2.35, 2.2), (0.0, 2.2), (2.35, 2.2)]   # Startringe (Felder ab Mitte), auch in command-center.lua
ORANGE = (226, 132, 38)


def plate():
    rnd = random.Random(7)
    w, h = SIZE * SS, (SIZE + EDGE) * SS
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    m, r = 10 * SS, 26 * SS
    d.rounded_rectangle((m, m + EDGE * SS, w - m, h - 2 * SS), r, fill=(34, 36, 40, 255))          # Seite
    d.rounded_rectangle((m, m, w - m, SIZE * SS - m // 2), r, fill=(84, 88, 94, 255))               # Deckplatte
    # Warnstreifen ringsum
    stripe = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    sd = ImageDraw.Draw(stripe)
    for x in range(-h, w + h, 36 * SS):
        sd.polygon([(x, 0), (x + 18 * SS, 0), (x + 18 * SS - h, h), (x - h, h)], fill=ORANGE + (255,))
    mask = Image.new("L", (w, h), 0)
    md = ImageDraw.Draw(mask)
    md.rounded_rectangle((m + 5 * SS, m + 5 * SS, w - m - 5 * SS, SIZE * SS - m // 2 - 5 * SS), r - 5 * SS, fill=235)
    md.rounded_rectangle((m + 17 * SS, m + 17 * SS, w - m - 17 * SS, SIZE * SS - m // 2 - 17 * SS), r - 14 * SS, fill=0)
    dark = Image.new("RGBA", (w, h), (30, 30, 32, 255))
    dark.alpha_composite(stripe)
    im.paste(dark, (0, 0), mask)
    d = ImageDraw.Draw(im)
    # Plattenfugen und Nieten
    lo, hi = m + 22 * SS, w - m - 22 * SS
    for k in range(1, 4):
        p = lo + (hi - lo) * k // 4
        for a in ((p, lo, p, hi), (lo, p, hi, p)):
            d.line(a, fill=(52, 55, 60, 255), width=3 * SS)
            b = (a[0] + 2 * SS, a[1], a[2] + 2 * SS, a[3]) if a[0] == a[2] else (a[0], a[1] + 2 * SS, a[2], a[3] + 2 * SS)
            d.line(b, fill=(112, 117, 124, 255), width=SS)
    for _ in range(260):                                                                           # Gebrauchsspuren
        x, y = rnd.randint(lo, hi), rnd.randint(lo, hi)
        ln = rnd.randint(4, 26) * SS
        g = rnd.choice((66, 72, 98, 104))
        d.line((x, y, min(hi, x + ln), y + rnd.randint(-2, 2) * SS), fill=(g, g + 3, g + 8, 110), width=SS)
    # Startringe
    for fx, fy in PADS:
        cx, cy = w / 2 + fx * PX * SS, SIZE * SS / 2 + fy * PX * SS
        for rad, col in ((66, (40, 42, 46, 255)), (60, ORANGE + (255,)), (53, (46, 48, 52, 255)), (32, (30, 31, 34, 255))):
            rr = rad * SS
            d.ellipse((cx - rr, cy - rr * 0.92, cx + rr, cy + rr * 0.92), fill=col)
        for i in range(8):
            a = i * math.pi / 4 + math.pi / 8
            d.line((cx + math.cos(a) * 34 * SS, cy + math.sin(a) * 31 * SS, cx + math.cos(a) * 51 * SS,
                    cy + math.sin(a) * 47 * SS), fill=(96, 100, 106, 255), width=3 * SS)
    # Ruß um die Ringe
    soot = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    s = ImageDraw.Draw(soot)
    for fx, fy in PADS:
        cx, cy = w / 2 + fx * PX * SS, SIZE * SS / 2 + fy * PX * SS
        s.ellipse((cx - 46 * SS, cy - 40 * SS, cx + 46 * SS, cy + 44 * SS), fill=(8, 8, 10, 120))
    soot = soot.filter(ImageFilter.GaussianBlur(14 * SS))
    alpha = im.getchannel("A")
    im.alpha_composite(soot)
    im.putalpha(alpha)
    return im.resize((SIZE, SIZE + EDGE), Image.LANCZOS)


def put(canvas, name, tiles, cx, cy, k):
    """CMA-Standbild (quadratische Fassung) mit `tiles` Feldern Breite, Plattenmitte bei (cx, cy) in Feldern."""
    im = Image.open(os.path.join(CMA, name + "-sq-hr-idle.png")).convert("RGBA")
    f = tiles * k / im.width
    im = im.resize((round(im.width * f), round(im.height * f)), Image.LANCZOS)
    canvas.alpha_composite(im, (round(canvas.width / 2 + cx * k - im.width / 2), round(canvas.width / 2 + 12 + (cy + tiles / 2) * k - im.height)))


def capsule(size, flame):
    """Landekapsel von vorn: Kegelstumpf mit runder Kuppe, orangem Ring, Luke, Hitzeschild; optional Triebwerksflamme."""
    n = size * 4
    im = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    k = n / 100
    if flame:
        fl = Image.new("RGBA", (n, n), (0, 0, 0, 0))
        f = ImageDraw.Draw(fl)
        for wd, ln, col in ((17, 99, (255, 110, 20, 230)), (11, 93, (255, 190, 60, 255)), (5, 86, (255, 250, 220, 255))):
            f.polygon([((50 - wd) * k, 72 * k), ((50 + wd) * k, 72 * k), (50 * k, ln * k)], fill=col)
        im.alpha_composite(fl.filter(ImageFilter.GaussianBlur(1.2 * k)))
    lift = 0 if flame else 14
    mask = Image.new("L", (n, n), 0)
    m = ImageDraw.Draw(mask)
    m.polygon([(36 * k, (14 + lift) * k), (64 * k, (14 + lift) * k), (76 * k, (68 + lift) * k), (24 * k, (68 + lift) * k)], fill=255)
    m.ellipse((36 * k, (4 + lift) * k, 64 * k, (26 + lift) * k), fill=255)
    body = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    b = ImageDraw.Draw(body)
    for x in range(n):                                              # Rundung: Licht von links oben
        t = (x / k - 24) / 52
        g = 235 - 150 * max(0.0, abs(t - 0.34)) ** 1.1 * 1.35
        g = int(max(60, min(235, g)))
        b.line((x, 0, x, n), fill=(g, g, min(255, g + 6), 255))
    shade = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    s = ImageDraw.Draw(shade)
    s.rectangle((0, (50 + lift) * k, n, (58 + lift) * k), fill=(240, 120, 10, 190))
    for y in (27, 49, 59):
        s.line((0, (y + lift) * k, n, (y + lift) * k), fill=(30, 32, 36, 170), width=round(1.3 * k))
    s.rounded_rectangle((43 * k, (32 + lift) * k, 57 * k, (46 + lift) * k), 3 * k, fill=(24, 44, 60, 255), outline=(40, 42, 46, 255), width=round(1.5 * k))
    s.polygon([(45 * k, (34 + lift) * k), (51 * k, (34 + lift) * k), (45 * k, (41 + lift) * k)], fill=(120, 190, 220, 255))
    body.alpha_composite(shade)
    im.paste(body, (0, 0), mask)
    d = ImageDraw.Draw(im)
    d.rounded_rectangle((21 * k, (66 + lift) * k, 79 * k, (74 + lift) * k), 3 * k, fill=(48, 46, 46, 255))
    d.line((24 * k, (68 + lift) * k, 70 * k, (68 + lift) * k), fill=(120, 116, 112, 255), width=round(1.2 * k))
    outline = im.getchannel("A").filter(ImageFilter.MaxFilter(2 * round(k) + 1))
    out = Image.new("RGBA", (n, n), (14, 15, 18, 255))
    out.putalpha(outline.point(lambda v: v if v > 200 else 0))
    if flame:
        out.paste((0, 0, 0, 0), (0, round(76 * k), n, n))
    out.alpha_composite(im)
    return out.resize((size, size), Image.LANCZOS)


def main():
    os.makedirs(OUT, exist_ok=True)
    p = plate()
    p.save(os.path.join(OUT, "command-center-plate.png"))
    icon = Image.new("RGBA", (600, 600), (0, 0, 0, 0))
    icon.alpha_composite(p, (44, 64))
    put(icon, "logistics-hub/logistics-hub-mk1", 3.9, -1.75, -1.55, 64)
    put(icon, "orbital-receiver/orbital-receiver-mk2", 3.3, 2.0, -1.6, 64)
    for fx, fy in PADS:
        c = capsule(170, False)
        icon.alpha_composite(c, (round(300 + fx * 64 - 85), round(64 + 256 + fy * 64 - 140)))
    capsule(64, True).save(os.path.join(OUT, "pod-icon.png"))
    square = icon.crop((46, 20, 556, 530))
    square.resize((64, 64), Image.LANCZOS).save(os.path.join(OUT, "command-center-icon.png"))
    square.resize((256, 256), Image.LANCZOS).save(os.path.join(OUT, "command-center-tech.png"))
    if len(sys.argv) > 1:
        bg = Image.new("RGBA", (700, 600), (92, 104, 70, 255))
        bg.alpha_composite(icon)
        pod = Image.open("C:/Program Files (x86)/Steam/steamapps/common/Factorio/data/base/graphics/entity/cargo-pod/"
                         "pod-static-detached.png").convert("RGBA")
        for fx, fy in PADS:
            bg.alpha_composite(pod, (round(300 + fx * 64 - pod.width / 2), round(64 + 256 + (fy - 0.75) * 64 - pod.height / 2)))
        bg.alpha_composite(Image.open(os.path.join(OUT, "command-center-icon.png")), (620, 20))
        bg.save(sys.argv[1])


main()
