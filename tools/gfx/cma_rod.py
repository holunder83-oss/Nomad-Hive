"""Schildgenerator als Blitzableiter-Turm (User, 2026-12-05: „dünner und höher, mehr blitzableiterig, aber mit unserem
Sprite“, Variante 3 = hoch).

Aus dem CMA-Bild Field Emitter Mk2 (Norden, graphics/cma/, CC0): Sockel bleibt, die Spule wird um N_SEG Stücke
nahtlos verlängert (Kuppel obenauf, Ringe behalten ihre Form), das ganze Bild auf SX der Breite verschmälert.
Der Schatten bekommt einen langen Turm-Schatten nach rechts. Schreibt:
  graphics/cma/field-emitter/field-emitter-mk2-north-rod-hr-{animation,emission,idle,shadow}.png
  prototypes/cma-sprites/rod.lua   (Maße, Verschiebung, Maßstab je Feld; prototypes/cma.lua liest sie bei opts.rod)
Der Sockel (Bodenplatte) wird so skaliert, dass seine Tiefe genau die Grundfläche füllt.
Nur Pillow nötig:  python tools/gfx/cma_rod.py
"""
import os

from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
DIR = os.path.join(ROOT, "graphics", "cma", "field-emitter")
PREFIX = "field-emitter-mk2-north"
OUT = os.path.join(ROOT, "prototypes", "cma-sprites", "rod.lua")

FRAME = (190, 196)       # Bildgröße je Frame (Hauptbild, Leuchten, Standbild)
COLS, FRAMES = 8, 32
SHADOW_SHIFT = (0.484375, 0.875)  # laut cma-sprites/field-emitter.lua, Hauptbild (0, 0)
N_SEG, SX = 7, 0.72
# Pixel im Original: Kuppel (Spalten d0..d1, Zeilen 0..DOME), Spulenstück (Spalten c0..c1, Zeilen S0..S1 = 1 Periode)
D0, D1, DOME = 52, 134, 58
C0, C1, S0, S1 = 70, 124, 68, 87
TOWER_X = 97             # Mitte der Spule im Original
ALPHA, PLATE = 40, 0.85


def tower(im):
    W, H = im.size
    seg = im.crop((C0, S0, C1, S1))
    sh = S1 - S0
    extra = N_SEG * sh
    out = Image.new("RGBA", (W, H + extra))
    out.alpha_composite(im, (0, extra))
    out.paste(Image.new("RGBA", (D1 - D0, DOME + extra)), (D0, 0))
    y, i = S0 + extra, 1
    while y - (i - 1) * sh > DOME - 2:
        out.alpha_composite(seg, (C0, y - i * sh))
        i += 1
    out.alpha_composite(im.crop((D0, 0, D1, DOME)), (D0, 0))
    return out.resize((round(W * SX), out.height), Image.LANCZOS)


def frames(path):
    sheet = Image.open(path).convert("RGBA")
    w, h = FRAME
    return [sheet.crop(((f % COLS) * w, (f // COLS) * h, (f % COLS + 1) * w, (f // COLS + 1) * h))
            for f in range(FRAMES)]


def sheet_of(frame_list):
    w, h = frame_list[0].size
    rows = (len(frame_list) + COLS - 1) // COLS
    out = Image.new("RGBA", (w * COLS, h * rows))
    for f, im in enumerate(frame_list):
        out.paste(im, ((f % COLS) * w, (f // COLS) * h))
    return out


def plate(im):
    a = im.getchannel("A").load()
    w, h = im.size
    spans = []
    for y in range(h):
        xs = [x for x in range(w) if a[x, y] > ALPHA]
        spans.append((xs[0], xs[-1] + 1) if xs else None)
    wmax = max(s[1] - s[0] for s in spans if s)
    rows = [y for y, s in enumerate(spans) if s and s[1] - s[0] >= PLATE * wmax]
    return min(spans[y][0] for y in rows), rows[0], max(spans[y][1] for y in rows), rows[-1] + 1


def fmt(v):
    return ("%.6f" % v).rstrip("0").rstrip(".")


def main():
    load = lambda kind: os.path.join(DIR, "%s-hr-%s.png" % (PREFIX, kind))
    save = lambda im, kind: im.save(os.path.join(DIR, "%s-rod-hr-%s.png" % (PREFIX, kind)))
    sheet_of([tower(f) for f in frames(load("animation"))]).save(
        os.path.join(DIR, "%s-rod-hr-animation.png" % PREFIX))
    sheet_of([tower(f) for f in frames(load("emission"))]).save(
        os.path.join(DIR, "%s-rod-hr-emission.png" % PREFIX))
    idle = tower(Image.open(load("idle")).convert("RGBA"))
    save(idle, "idle")
    w2, h2 = idle.size
    extra = h2 - FRAME[1]

    # Schatten: verschmälert, nach rechts um den Turm-Schatten verlängert
    sh = Image.open(load("shadow")).convert("RGBA")
    sw = round(sh.width * SX)
    sh = sh.resize((sw, sh.height), Image.LANCZOS)
    ext = extra + 70  # Turm-Schatten etwa so lang wie der ganze Turm
    shadow = Image.new("RGBA", (sw + ext, sh.height))
    shadow.alpha_composite(sh, (0, 0))
    # Lage der Shadow-Mitte im Rod-Bild (Pixel): Original-Mitte des Schattens relativ zum Original-Hauptbild
    ox, oy = FRAME[0] / 2 + SHADOW_SHIFT[0] * 64, FRAME[1] / 2 + SHADOW_SHIFT[1] * 64
    sc_x, sc_y = ox * SX, oy + extra                     # Mitte des verschmälerten Schattens (ohne Verlängerung)
    left, top = sc_x - sw / 2, sc_y - sh.height / 2      # linke obere Ecke des Schattens im Rod-Bild
    bx, by = TOWER_X * SX - left, (S0 + 20) + extra - top  # Turmfuß im Schattenbild
    d = ImageDraw.Draw(shadow)
    half = round((C1 - C0) * SX * 0.35)
    d.polygon([(bx, by - half), (bx + ext - 20, by - half * 0.8), (bx + ext - 20, by + half * 0.8), (bx, by + half)],
              fill=(0, 0, 0, 255))
    rx, ry = round((D1 - D0) * SX * 0.45), round(DOME * 0.35)
    d.ellipse((bx + ext - 20 - rx, by - ry, bx + ext - 20 + rx, by + ry), fill=(0, 0, 0, 255))
    save(shadow, "shadow")
    shadow_center = (left + shadow.width / 2, top + shadow.height / 2)

    # Maßstab: Tiefe der Bodenplatte = 1 Feld (je Größeneinheit), Platte mittig auf der Grundfläche
    x0, y0, x1, y1 = plate(idle)
    ph = y1 - y0
    pcx, pcy = (x0 + x1) / 2, (y0 + y1) / 2
    main_shift = ((w2 / 2 - pcx) / ph, (h2 / 2 - pcy) / ph)
    shadow_shift = ((shadow_center[0] - pcx) / ph, (shadow_center[1] - pcy) / ph)
    with open(OUT, "w", encoding="utf-8", newline="\n") as fh:
        fh.write("-- erzeugt von tools/gfx/cma_rod.py – nicht von Hand ändern\n")
        fh.write("-- Schildgenerator als Turm: scale und shift für ein 1x1-Gebäude (prototypes/cma.lua × Feldgröße)\n")
        fh.write("return {\n")
        fh.write('  ["field-emitter/mk2-north"] = {scale = %s, main = {width = %d, height = %d, frame_count = %d, '
                 'line_length = %d, shift = {%s, %s}}, idle = {width = %d, height = %d, shift = {%s, %s}}, '
                 'shadow = {width = %d, height = %d, shift = {%s, %s}}},\n'
                 % (fmt(32 / ph), w2, h2, FRAMES, COLS, fmt(main_shift[0]), fmt(main_shift[1]), w2, h2,
                    fmt(main_shift[0]), fmt(main_shift[1]), shadow.width, shadow.height,
                    fmt(shadow_shift[0]), fmt(shadow_shift[1])))
        fh.write("}\n")
    print("Turm %dx%d px, Platte %dx%d px, Schatten %dx%d px" % (w2, h2, x1 - x0, ph, shadow.width, shadow.height))


if __name__ == "__main__":
    main()
