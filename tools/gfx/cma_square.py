"""Quadratische CMA-Bilder (User, 2026-12-04: „mach alles 4-eckig“, „das rote Feld sollte ganz ausgefüllt sein“).

Die Bodenplatten der CMA-Graphics-Bilder (graphics/cma/, CC0) sind breiter als tief: die Kaserne (4x4) füllt nur
4 x 2,9 Felder, das Satelliten-Silo (3x3) nur 3 x 2,4. Dieses Werkzeug streckt jedes Bild senkrecht, bis die
Bodenplatte (alle Zeilen, die mindestens PLATE der größten Breite haben) quadratisch ist, und legt sie genau auf die
Grundfläche; hohe Teile (Masten, Antenne) ragen wie üblich nach oben heraus. Es schreibt:
  graphics/cma/<name>/<name>-<tag>-sq-hr-{animation,emission,idle,shadow}.png
  prototypes/cma-sprites/square.lua   (Maße, Verschiebung und Maßstab je Feld, von prototypes/cma.lua gelesen)
Die Originale bleiben unverändert liegen. Nur Pillow nötig:  python tools/gfx/cma_square.py
"""
import os
import re

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
GFX = os.path.join(ROOT, "graphics", "cma")
SPRITES = os.path.join(ROOT, "prototypes", "cma-sprites")

# (Name, Sprite-Satz) – alle, die die Mod benutzt
SETS = [
    ("orbital-receiver", "mk2"),
    ("logistics-hub", "mk1"),
    ("field-emitter", "mk2-north"),
    ("capacitor-bank", "mk1"),
    ("capacitor-bank", "mk3"),
    ("signal-mast", "mk2"),
]
ALPHA = 40    # ab dieser Deckkraft zählt ein Pixel als Inhalt
PLATE = 0.85  # Zeilen ab diesem Anteil der größten Breite gehören zur Bodenplatte


def section(block, key):
    m = re.search(key + r" = \{width = (\d+), height = (\d+)(?:, frame_count = (\d+), line_length = (\d+))?, "
                        r"shift = \{([-\d.]+), ([-\d.]+)\}\}", block)
    if not m:
        return None
    return {"width": int(m[1]), "height": int(m[2]), "frame_count": int(m[3]) if m[3] else 1,
            "line_length": int(m[4]) if m[4] else 1, "shift": (float(m[5]), float(m[6]))}


def metrics(name, tag):
    src = open(os.path.join(SPRITES, name + ".lua"), encoding="utf-8").read()
    key = '["%s"] = {' % tag if "-" in tag else "%s = {" % tag
    i = src.index(key)
    depth, j = 0, src.index("{", i)
    for j in range(j, len(src)):
        if src[j] == "{":
            depth += 1
        elif src[j] == "}":
            depth -= 1
            if depth == 0:
                break
    block = src[i:j + 1]
    return {k: section(block, k) for k in ("main", "emission", "idle", "shadow")}


def frames(sheet, m):
    out = []
    for f in range(m["frame_count"]):
        x = (f % m["line_length"]) * m["width"]
        y = (f // m["line_length"]) * m["height"]
        out.append(sheet.crop((x, y, x + m["width"], y + m["height"])))
    return out


def plate(im):
    """Bodenplatte: (x0, y0, x1, y1) über alle Zeilen mit mindestens PLATE der größten Breite."""
    a = im.getchannel("A").load()
    w, h = im.size
    spans = []
    for y in range(h):
        xs = [x for x in range(w) if a[x, y] > ALPHA]
        spans.append((xs[0], xs[-1] + 1) if xs else None)
    wmax = max(s[1] - s[0] for s in spans if s)
    rows = [y for y, s in enumerate(spans) if s and s[1] - s[0] >= PLATE * wmax]
    x0 = min(spans[y][0] for y in rows)
    x1 = max(spans[y][1] for y in rows)
    return x0, rows[0], x1, rows[-1] + 1


def sheet_of(frame_list, m, height):
    cols = m["line_length"]
    rows = (len(frame_list) + cols - 1) // cols
    out = Image.new("RGBA", (m["width"] * cols, height * rows))
    for f, im in enumerate(frame_list):
        out.paste(im, ((f % cols) * m["width"], (f // cols) * height))
    return out


def lua(v):
    if isinstance(v, dict):
        return "{" + ", ".join("%s = %s" % (k, lua(x)) for k, x in v.items()) + "}"
    if isinstance(v, (list, tuple)):
        return "{" + ", ".join(lua(x) for x in v) + "}"
    if isinstance(v, float):
        return ("%.6f" % v).rstrip("0").rstrip(".")
    return str(v)


def main():
    result = {}
    for name, tag in SETS:
        M = metrics(name, tag)
        prefix = "%s-%s" % (name, tag)
        d = os.path.join(GFX, name)
        load = lambda kind: Image.open(os.path.join(d, "%s-hr-%s.png" % (prefix, kind))).convert("RGBA")
        anim = frames(load("animation"), M["main"])
        emis = frames(load("emission"), M["emission"])
        idle = load("idle")
        shadow = load("shadow")
        x0, y0, x1, y1 = plate(idle)
        pw, ph = x1 - x0, y1 - y0
        fy = pw / ph
        w, h = M["main"]["width"], M["main"]["height"]
        h2 = round(h * fy)
        resize = lambda im, hh: im.resize((im.width, hh), Image.LANCZOS)
        sheet_of([resize(f, h2) for f in anim], M["main"], h2).save(os.path.join(d, prefix + "-sq-hr-animation.png"))
        sheet_of([resize(f, h2) for f in emis], M["emission"], h2).save(os.path.join(d, prefix + "-sq-hr-emission.png"))
        resize(idle, h2).save(os.path.join(d, prefix + "-sq-hr-idle.png"))
        sh2 = round(shadow.height * fy)
        resize(shadow, sh2).save(os.path.join(d, prefix + "-sq-hr-shadow.png"))
        # Je Feld Gebäudegröße: Plattenbreite pw Pixel = 1 Feld → Maßstab 32 / pw; Platte mittig auf der Grundfläche.
        cx, cy = (x0 + x1) / 2, (y0 + y1) / 2 * fy
        main_shift = ((w / 2 - cx) / pw, (h2 / 2 - cy) / pw)
        # Schatten: Abstand zum Hauptbild (hr-Pixel, 64 je Feld bei Maßstab 0,5), senkrecht mitgestreckt
        ox = (M["shadow"]["shift"][0] - M["main"]["shift"][0]) * 64
        oy = (M["shadow"]["shift"][1] - M["main"]["shift"][1]) * 64 * fy
        shadow_shift = (main_shift[0] + ox / pw, main_shift[1] + oy / pw)
        mm = M["main"]
        result["%s/%s" % (name, tag)] = {
            "scale": 32 / pw,
            "main": {"width": w, "height": h2, "frame_count": mm["frame_count"], "line_length": mm["line_length"],
                     "shift": main_shift},
            "idle": {"width": idle.width, "height": h2, "shift": main_shift},
            "shadow": {"width": shadow.width, "height": sh2, "shift": shadow_shift},
        }
        print("%-28s Platte %dx%d px -> senkrecht x%.3f (%d -> %d px)" % (prefix, pw, ph, fy, h, h2))
    with open(os.path.join(SPRITES, "square.lua"), "w", encoding="utf-8", newline="\n") as fh:
        fh.write("-- erzeugt von tools/gfx/cma_square.py – nicht von Hand ändern\n")
        fh.write("-- je Satz: scale und shift für ein 1x1-Gebäude (prototypes/cma.lua multipliziert mit der Feldgröße)\n")
        fh.write("return {\n")
        for k, v in result.items():
            fh.write('  ["%s"] = %s,\n' % (k, lua(v)))
        fh.write("}\n")


if __name__ == "__main__":
    main()
