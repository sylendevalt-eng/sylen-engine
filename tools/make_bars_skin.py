"""OLD generator of the "bars" note skin. Do NOT run: the skin is now SylenPaws' drawing (tools/bars_template.py build art/drawn/bars-drawing.png),
and the pixel bars have a hand-added white inner outline. Kept for reference.

Makes the built-in "bars" note skin (assets/images/noteskins/bars.png + .xml + pixel versions).

Same animation names and frame sizes as the default NOTE_assets, so it works like any Psych skin.
Run: python3 tools/make_bars_skin.py
"""
from PIL import Image, ImageDraw, ImageFilter
import os

OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "images", "noteskins")
COLS = [(0xC2, 0x4B, 0x99), (0x00, 0xFF, 0xFF), (0x12, 0xFA, 0x05), (0xF9, 0x39, 0x3F)]
NAMES = ["purple", "blue", "green", "red"]
DIRS = ["left", "down", "up", "right"]
GREY = (0x87, 0xA3, 0xAD)


def bar(w, h, fill, outline=(0, 0, 0), ow=7, shine=True, size=(154, 157)):
    im = Image.new("RGBA", size, (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    x0 = (size[0] - w) // 2
    y0 = (size[1] - h) // 2
    d.rounded_rectangle([x0, y0, x0 + w - 1, y0 + h - 1], radius=h // 2, fill=outline)
    d.rounded_rectangle([x0 + ow, y0 + ow, x0 + w - 1 - ow, y0 + h - 1 - ow], radius=(h - 2 * ow) // 2, fill=fill)
    if shine:
        lighter = tuple(min(255, c + 90) for c in fill[:3]) + (255,)
        d.rounded_rectangle([x0 + ow + 10, y0 + ow + 4, x0 + w - 1 - ow - 10, y0 + ow + 4 + max(4, (h - 2 * ow) // 4)], radius=4,
                            fill=lighter)
    return im


def glow(im, colour, size=(228, 231)):
    out = Image.new("RGBA", size, (0, 0, 0, 0))
    g = Image.new("RGBA", size, (0, 0, 0, 0))
    ox, oy = (size[0] - im.width) // 2, (size[1] - im.height) // 2
    g.paste(Image.new("RGBA", im.size, colour + (200,)), (ox, oy), im)
    g = g.filter(ImageFilter.GaussianBlur(14))
    out.alpha_composite(g)
    out.alpha_composite(im, (ox, oy))
    return out


frames = []  # (name, image)
for i, d in enumerate(DIRS):
    c = COLS[i]
    frames.append(("arrow" + d.upper() + "0000", bar(146, 58, GREY, shine=False)))
    for k, w in enumerate([138, 132, 136, 140]):
        frames.append((d + " press%04d" % k, bar(w, 54, tuple(int(v * 0.55) for v in c), size=(146, 149))))
    for k in range(4):
        b = bar(150 - k * 2, 62, tuple(min(255, v + 60) for v in c))
        frames.append((d + " confirm%04d" % k, glow(b, c)))
    frames.append((NAMES[i] + "0000", bar(150, 60, c)))
    hold = Image.new("RGBA", (50, 44), (0, 0, 0, 0))
    hd = ImageDraw.Draw(hold)
    hd.rectangle([8, 0, 41, 43], fill=(0, 0, 0))
    hd.rectangle([14, 0, 35, 43], fill=c)
    frames.append((NAMES[i] + " hold piece0000", hold))
    end = Image.new("RGBA", (50, 64), (0, 0, 0, 0))
    ed = ImageDraw.Draw(end)
    ed.rounded_rectangle([8, -20, 41, 63], radius=16, fill=(0, 0, 0))
    ed.rounded_rectangle([14, -20, 35, 57], radius=11, fill=c)
    frames.append(("pruple end hold0000" if i == 0 else NAMES[i] + " hold end0000", end))

# shelf packing
W = 2048
x = y = rowh = 0
placed = []
for n, im in frames:
    if x + im.width + 2 > W:
        x = 0
        y += rowh + 2
        rowh = 0
    placed.append((n, im, x, y))
    x += im.width + 2
    rowh = max(rowh, im.height)
H = y + rowh + 2
sheet = Image.new("RGBA", (W, H), (0, 0, 0, 0))
xml = ['<?xml version="1.0" encoding="utf-8"?>', '<TextureAtlas imagePath="bars.png">', '\t<!-- Claude Engine built-in skin (tools/make_bars_skin.py) -->']
for n, im, px, py in placed:
    sheet.alpha_composite(im, (px, py))
    xml.append('\t<SubTexture name="%s" x="%d" y="%d" width="%d" height="%d"/>' % (n, px, py, im.width, im.height))
xml.append("</TextureAtlas>")
os.makedirs(OUT, exist_ok=True)
sheet.save(os.path.join(OUT, "bars.png"))
open(os.path.join(OUT, "bars.xml"), "w").write("\n".join(xml) + "\n")

# Pixel version: 4 columns x 5 rows of 17 px (static, note, pressed, confirm 1, confirm 2), holds 7 x 6
px = Image.new("RGBA", (68, 85), (0, 0, 0, 0))
pd = ImageDraw.Draw(px)
for i in range(4):
    c = COLS[i]
    rows = [GREY, c, tuple(int(v * 0.55) for v in c), tuple(min(255, v + 60) for v in c), tuple(min(255, v + 100) for v in c)]
    for r, col in enumerate(rows):
        x0, y0 = i * 17, r * 17
        hgt = 7 if r != 2 else 6
        top = y0 + (17 - hgt) // 2
        pd.rectangle([x0, top, x0 + 16, top + hgt - 1], fill=(0, 0, 0))
        pd.rectangle([x0 + 1, top + 1, x0 + 15, top + hgt - 2], fill=col)
px.save(os.path.join(OUT, "bars-pixel.png"))
pe = Image.new("RGBA", (28, 12), (0, 0, 0, 0))
ped = ImageDraw.Draw(pe)
for i in range(4):
    c = COLS[i]
    ped.rectangle([i * 7 + 1, 0, i * 7 + 5, 5], fill=(0, 0, 0))
    ped.rectangle([i * 7 + 2, 0, i * 7 + 4, 5], fill=c)
    ped.rectangle([i * 7 + 1, 6, i * 7 + 5, 10], fill=(0, 0, 0))
    ped.rectangle([i * 7 + 2, 6, i * 7 + 4, 9], fill=c)
pe.save(os.path.join(OUT, "bars-pixel-ends.png"))
print("bars skin written:", W, "x", H, len(frames), "frames")
