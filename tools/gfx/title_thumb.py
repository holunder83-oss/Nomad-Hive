# Schriftzug "NOMAD HIVE" auf das Titelbild setzen (User 2026-12-11): python tools/gfx/title_thumb.py <bild> <ausgabe-ordner>
import sys
from PIL import Image, ImageDraw, ImageFont, ImageFilter

src, out = sys.argv[1], sys.argv[2]
img = Image.open(src).convert("RGBA")
W, H = img.size

# dunkler Verlauf oben, damit die Schrift vor den Schiffen lesbar bleibt
grad = Image.new("L", (1, H))
for y in range(H):
    t = max(0.0, 1 - y / (H * 0.34))
    grad.putpixel((0, y), int(215 * t ** 1.4))
shade = Image.new("RGBA", (W, H), (5, 8, 14, 255))
shade.putalpha(grad.resize((W, H)))
img = Image.alpha_composite(img, shade)

def font(size):
    f = ImageFont.truetype("C:/Windows/Fonts/bahnschrift.ttf", size)
    try:
        f.set_variation_by_name("Bold Condensed")
    except Exception:
        f.set_variation_by_name("Bold")
    return f

size = int(W * 0.2)
f = font(size)
words = [("NOMAD ", (235, 250, 255), (40, 220, 255)), ("HIVE", (255, 235, 230), (255, 50, 40))]
widths = [f.getlength(w) for w, _, _ in words]
x0 = (W - sum(widths)) / 2
y0 = int(H * 0.035)

layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
glow = Image.new("RGBA", (W, H), (0, 0, 0, 0))
d, g = ImageDraw.Draw(layer), ImageDraw.Draw(glow)
x = x0
for (w, fill, col), wd in zip(words, widths):
    g.text((x, y0), w, font=f, fill=col + (255,), stroke_width=int(size * 0.06), stroke_fill=col + (255,))
    d.text((x, y0), w, font=f, fill=fill + (255,), stroke_width=int(size * 0.025), stroke_fill=(10, 12, 18, 255))
    x += wd
glow = glow.filter(ImageFilter.GaussianBlur(size * 0.12))
img = Image.alpha_composite(img, glow)
img = Image.alpha_composite(img, glow)
img = Image.alpha_composite(img, layer)

rgb = img.convert("RGB")
rgb.save(out + "/nomad-hive-title.png")
small = rgb.resize((144, 144), Image.LANCZOS).filter(ImageFilter.UnsharpMask(1, 60, 2))
small.save(out + "/thumbnail-144.png")
