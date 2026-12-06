"""Icon im Farbton drehen (QoL 2026-12-06: eigene Drohne blau statt rot wie die Hive-Drohne).

Factorio-Tint multipliziert nur: ein rotes Bild wird mit Blau-Tint fast schwarz. Deshalb hier den Farbton (Hue)
der farbigen Pixel drehen, Graustufen und Alpha bleiben. Mipmaps (nebeneinander) bleiben erhalten.

    python tools/gfx/hue_icon.py <quelle.png> <ziel.png> <grad> [sättigung-min]
"""
import colorsys
import sys

from PIL import Image, ImageChops


def shift(src, dst, degrees, sat_min=0.15):
    im = Image.open(src).convert("RGBA")
    px = im.load()
    d = degrees / 360.0
    for y in range(im.height):
        for x in range(im.width):
            r, g, b, a = px[x, y]
            if a == 0:
                continue
            h, s, v = colorsys.rgb_to_hsv(r / 255, g / 255, b / 255)
            if s < sat_min:
                continue
            r2, g2, b2 = colorsys.hsv_to_rgb((h + d) % 1.0, s, v)
            px[x, y] = (round(r2 * 255), round(g2 * 255), round(b2 * 255), a)
    im.save(dst)



def tech_from_sprite(src, glow, dst, size=256, pad=10, tint=(0.45, 0.7, 1.0)):
    """Forschungsbild (256 px) aus einem stehenden Gebäude-Bild + erstem Leucht-Bild (QoL 2026-12-06:
    Schild-Forschungen zeigten das persönliche Schild statt des Schildgenerators)."""
    im = Image.open(src).convert("RGBA")
    if glow:
        g = Image.open(glow).convert("RGBA").crop((0, 0, im.width, im.height))
        add = Image.new("RGBA", im.size)
        add.paste(g, (0, 0))
        r1, g1, b1, a1 = im.split()
        r2, g2, b2, a2 = add.split()
        # Leuchten wie im Spiel getönt (dort per tint, hier fest)
        gray = ImageChops.lighter(ImageChops.lighter(r2, g2), b2)
        r2, g2, b2 = (gray.point(lambda v, t=t: round(v * t)) for t in tint)
        im = Image.merge("RGBA", (ImageChops.add(r1, r2), ImageChops.add(g1, g2), ImageChops.add(b1, b2), a1))
    im = im.crop(im.getbbox())
    k = (size - 2 * pad) / max(im.width, im.height)
    im = im.resize((max(1, round(im.width * k)), max(1, round(im.height * k))), Image.LANCZOS)
    out = Image.new("RGBA", (size, size))
    out.paste(im, ((size - im.width) // 2, (size - im.height) // 2), im)
    out.save(dst)


if __name__ == "__main__":
    shift(sys.argv[1], sys.argv[2], float(sys.argv[3]), float(sys.argv[4]) if len(sys.argv) > 4 else 0.15)
