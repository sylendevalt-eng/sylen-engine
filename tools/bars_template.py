"""Bars note skin from a hand-drawn template.

  python3 tools/bars_template.py template            -> art/bars-template.png (+ bars-template-guide.png)
  python3 tools/bars_template.py build <drawing.png> -> assets/images/noteskins/bars.png + bars.xml

The template has 8 boxes: 4 resting notes (grey, top row) and the left / down / up / right notes (bottom row),
each exactly the size of the game's frame (154 x 157). Only what is inside a box is used.
The background inside a box can be transparent or any one plain colour (white, magenta...): the colour in the
box corners is taken as background and removed.
From the drawing, the tool makes:
  - pressed frames: the coloured note, darker and a bit smaller (4 frames, a small squash like the original)
  - hit (confirm) frames: the coloured note, brighter, with a glow (4 frames)
  - hold pieces and hold ends: copied from the regular NOTE_assets sheet
The pixel version (bars-pixel.png) is left as it is.
"""
from PIL import Image, ImageDraw, ImageFilter, ImageFont, ImageEnhance
import os, sys, xml.etree.ElementTree as ET

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
OUT = os.path.join(ROOT, "assets", "images", "noteskins")
DIRS = ["left", "down", "up", "right"]
NAMES = ["purple", "blue", "green", "red"]
COLS = [(0xC2, 0x4B, 0x99), (0x00, 0xFF, 0xFF), (0x12, 0xFA, 0x05), (0xF9, 0x39, 0x3F)]
CW, CH = 154, 157          # frame size of resting arrows and notes in NOTE_assets
GAP, LEFT, TOP1, TOP2 = 70, 60, 160, 430
W, H = LEFT * 2 + 4 * CW + 3 * GAP, 680


def cell(row, i):
    return (LEFT + i * (CW + GAP), TOP1 if row == 0 else TOP2)


def font(size, bold=False):
    for f in ["DejaVuSans-Bold.ttf" if bold else "DejaVuSans.ttf"]:
        p = "/usr/share/fonts/truetype/dejavu/" + f
        if os.path.exists(p):
            return ImageFont.truetype(p, size)
    return ImageFont.load_default()


def make_template():
    os.makedirs(os.path.join(ROOT, "art"), exist_ok=True)
    cur = Image.open(os.path.join(OUT, "bars.png")).convert("RGBA")
    frames = {s.get("name"): s for s in ET.parse(os.path.join(OUT, "bars.xml")).getroot()}

    def frame(n):
        s = frames[n]
        x, y, w, h = (int(s.get(k)) for k in ("x", "y", "width", "height"))
        return cur.crop((x, y, x + w, y + h))

    for guide in (False, True):
        im = Image.new("RGBA", (W, H), (40, 42, 48, 255))
        d = ImageDraw.Draw(im)
        d.text((LEFT, 24), "Bars note skin - template" + (" (guide)" if guide else ""),
               fill=(240, 240, 240), font=font(26, True))
        d.text((LEFT, 60), "Draw inside the boxes only (154 x 157 each). Keep each note centred in its box.",
               fill=(190, 190, 190), font=font(17))
        d.text((LEFT, 84), "Box background: leave it transparent, or fill it with one plain colour.",
               fill=(190, 190, 190), font=font(17))
        for row in (0, 1):
            d.text((LEFT, (TOP1 if row == 0 else TOP2) - 30),
                   "Resting notes (grey, the strum line)" if row == 0 else "Notes (the ones that scroll)",
                   fill=(255, 210, 90), font=font(19, True))
            for i, dname in enumerate(DIRS):
                x, y = cell(row, i)
                d.rectangle([x - 3, y - 3, x + CW + 2, y + CH + 2], outline=(255, 255, 255), width=2)
                d.text((x, y + CH + 10), dname.upper() + ("" if row == 0 else "  (" + NAMES[i] + ")"),
                       fill=(220, 220, 220), font=font(16))
                im.paste((0, 0, 0, 0), (x, y, x + CW, y + CH))
                if guide:
                    f = frame("arrow" + dname.upper() + "0000" if row == 0 else NAMES[i] + "0000")
                    f = f.copy()
                    f.putalpha(f.getchannel("A").point(lambda a: a * 90 // 255))
                    im.alpha_composite(f, (x + (CW - f.width) // 2, y + (CH - f.height) // 2))
                    gd = ImageDraw.Draw(im)
                    gd.line([x + CW // 2, y, x + CW // 2, y + CH - 1], fill=(255, 80, 80, 120))
                    gd.line([x, y + CH // 2, x + CW - 1, y + CH // 2], fill=(255, 80, 80, 120))
        d.text((LEFT, H - 40), "Pressed and hit frames are made from your notes; holds come from the normal arrows.",
               fill=(150, 150, 150), font=font(15))
        name = "bars-template-guide.png" if guide else "bars-template.png"
        im.save(os.path.join(ROOT, "art", name))
        print("written art/" + name)


def cut(src, row, i):
    """One box of the drawing, with its background removed."""
    x, y = cell(row, i)
    c = src.crop((x, y, x + CW, y + CH)).convert("RGBA")
    px = c.load()
    corners = [px[0, 0], px[CW - 1, 0], px[0, CH - 1], px[CW - 1, CH - 1]]
    opaque = [p for p in corners if p[3] > 200]
    if len(opaque) >= 3:
        bg = tuple(sorted(p[k] for p in opaque)[len(opaque) // 2] for k in range(3))
        for yy in range(CH):
            for xx in range(CW):
                r, g, b, a = px[xx, yy]
                dist = max(abs(r - bg[0]), abs(g - bg[1]), abs(b - bg[2]))
                if dist < 24:
                    px[xx, yy] = (r, g, b, 0)
                elif dist < 64:  # soft edge
                    px[xx, yy] = (r, g, b, a * (dist - 24) // 40)
    return c


def tone(im, factor):
    rgb = ImageEnhance.Brightness(im.convert("RGB")).enhance(factor).convert("RGBA")
    rgb.putalpha(im.getchannel("A"))
    return rgb


def scaled(im, k, size):
    w, h = max(1, round(im.width * k)), max(1, round(im.height * k))
    s = im.resize((w, h), Image.LANCZOS)
    out = Image.new("RGBA", size, (0, 0, 0, 0))
    out.alpha_composite(s, ((size[0] - w) // 2, (size[1] - h) // 2))
    return out


def glow(im, colour, size=(228, 231)):
    out = Image.new("RGBA", size, (0, 0, 0, 0))
    ox, oy = (size[0] - im.width) // 2, (size[1] - im.height) // 2
    g = Image.new("RGBA", size, (0, 0, 0, 0))
    g.paste(Image.new("RGBA", im.size, colour + (200,)), (ox, oy), im)
    out.alpha_composite(g.filter(ImageFilter.GaussianBlur(14)))
    out.alpha_composite(im, (ox, oy))
    return out


def build(path):
    src = Image.open(path).convert("RGBA")
    if src.size != (W, H):
        sys.exit("The drawing must be the template's size (%d x %d); it is %d x %d." % (W, H, src.width, src.height))
    base = Image.open(os.path.join(ROOT, "assets", "images", "NOTE_assets.png")).convert("RGBA")
    subs = {s.get("name"): s for s in ET.parse(os.path.join(ROOT, "assets", "images", "NOTE_assets.xml")).getroot()}

    def orig(n):
        s = subs[n]
        x, y, w, h = (int(s.get(k)) for k in ("x", "y", "width", "height"))
        return base.crop((x, y, x + w, y + h))

    frames = []
    for i, d in enumerate(DIRS):
        rest, note = cut(src, 0, i), cut(src, 1, i)
        if rest.getchannel("A").getbbox() is None or note.getchannel("A").getbbox() is None:
            sys.exit("Box for %s is empty." % d.upper())
        frames.append(("arrow" + d.upper() + "0000", rest))
        for k, s in enumerate([0.90, 0.86, 0.88, 0.91]):
            frames.append((d + " press%04d" % k, scaled(tone(note, 0.55), s, (146, 149))))
        for k in range(4):
            frames.append((d + " confirm%04d" % k, glow(scaled(tone(note, 1.35), 1.0 - k * 0.013, (CW, CH)), COLS[i])))
        frames.append((NAMES[i] + "0000", note))
        frames.append((NAMES[i] + " hold piece0000", orig(NAMES[i] + " hold piece0000")))
        end = "pruple end hold0000" if i == 0 else NAMES[i] + " hold end0000"
        frames.append((end, orig(end)))

    SW = 2048
    x = y = rowh = 0
    placed = []
    for n, im in frames:
        if x + im.width + 2 > SW:
            x, y, rowh = 0, y + rowh + 2, 0
        placed.append((n, im, x, y))
        x += im.width + 2
        rowh = max(rowh, im.height)
    sheet = Image.new("RGBA", (SW, y + rowh + 2), (0, 0, 0, 0))
    xml = ['<?xml version="1.0" encoding="utf-8"?>', '<TextureAtlas imagePath="bars.png">',
           '\t<!-- Claude Engine built-in skin, drawn by SylenPaws (tools/bars_template.py) -->']
    for n, im, px, py in placed:
        sheet.alpha_composite(im, (px, py))
        xml.append('\t<SubTexture name="%s" x="%d" y="%d" width="%d" height="%d"/>' % (n, px, py, im.width, im.height))
    xml.append("</TextureAtlas>")
    sheet.save(os.path.join(OUT, "bars.png"))
    open(os.path.join(OUT, "bars.xml"), "w").write("\n".join(xml) + "\n")
    print("bars skin built from", path, "-", len(frames), "frames")


if __name__ == "__main__":
    if len(sys.argv) >= 2 and sys.argv[1] == "template":
        make_template()
    elif len(sys.argv) >= 3 and sys.argv[1] == "build":
        build(sys.argv[2])
    else:
        print(__doc__)
