"""Bars note skin from a hand-drawn template.

  python3 tools/bars_template.py template            -> art/bars-template.png (+ bars-template-guide.png)
  python3 tools/bars_template.py build <drawing.png> -> assets/images/noteskins/bars.png + bars.xml
  python3 tools/bars_template.py pixel-template      -> art/bars-pixel-template.png (+ guide)
  python3 tools/bars_template.py pixel-build <drawing.png> -> bars-pixel.png + bars-pixel-ends.png

The template has 8 boxes: 4 resting notes (grey, top row) and the left / down / up / right notes (bottom row),
each exactly the size of the game's frame (154 x 157). Only what is inside a box is used.
The background inside a box can be transparent or any one plain colour (white, magenta...): the colour in the
box corners is taken as background and removed.
From the drawing, the tool makes:
  - pressed frames: the coloured note, darker and a bit smaller (4 frames, a small squash like the original)
  - hit (confirm) frames: the coloured note, brighter, with a glow (4 frames)
  - hold pieces and hold ends: copied from the regular NOTE_assets sheet
Pixel version: the same 8 notes, 17 x 17 pixels each, drawn on a template zoomed 10x (one game pixel = one
10 x 10 square; the grid lines are ignored, only the middle of each square is read). Pressed and hit frames are
made the same way; the hold pieces and ends are the Week 6 pixel ones (weeb/pixelUI/arrowEnds.png).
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
        # remove only background that touches the box edges (so white shines inside a note stay)
        def dist(q):
            return max(abs(q[0] - bg[0]), abs(q[1] - bg[1]), abs(q[2] - bg[2]))
        seen = set()
        todo = [(xx, 0) for xx in range(CW)] + [(xx, CH - 1) for xx in range(CW)] + \
               [(0, yy) for yy in range(CH)] + [(CW - 1, yy) for yy in range(CH)]
        while todo:
            xx, yy = todo.pop()
            if (xx, yy) in seen or not (0 <= xx < CW and 0 <= yy < CH):
                continue
            seen.add((xx, yy))
            r, g, b, a = px[xx, yy]
            dd = dist(px[xx, yy])
            if dd < 24:
                px[xx, yy] = (r, g, b, 0)
                todo += [(xx + 1, yy), (xx - 1, yy), (xx, yy + 1), (xx, yy - 1)]
            elif dd < 64:  # soft edge
                px[xx, yy] = (r, g, b, a * (dd - 24) // 40)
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


# ---------------------------------------------------------------- pixel version
PS, PZ = 17, 10            # pixel note size, zoom on the template
PCW = PS * PZ
PGAP, PLEFT, PTOP1, PTOP2 = 70, 60, 160, 440
PW, PH = PLEFT * 2 + 4 * PCW + 3 * PGAP, 700


def pcell(row, i):
    return (PLEFT + i * (PCW + PGAP), PTOP1 if row == 0 else PTOP2)


def make_pixel_template():
    cur = Image.open(os.path.join(OUT, "bars-pixel.png")).convert("RGBA")
    for guide in (False, True):
        im = Image.new("RGBA", (PW, PH), (40, 42, 48, 255))
        d = ImageDraw.Draw(im)
        d.text((PLEFT, 24), "Pixel bars note skin - template" + (" (guide)" if guide else ""),
               fill=(240, 240, 240), font=font(26, True))
        d.text((PLEFT, 60), "Each box is 17 x 17 game pixels, zoomed 10x: fill whole 10 x 10 squares.",
               fill=(190, 190, 190), font=font(17))
        d.text((PLEFT, 84), "Grid lines are ignored. Box background: transparent, or one plain colour.",
               fill=(190, 190, 190), font=font(17))
        for row in (0, 1):
            d.text((PLEFT, (PTOP1 if row == 0 else PTOP2) - 30),
                   "Resting notes (grey, the strum line)" if row == 0 else "Notes (the ones that scroll)",
                   fill=(255, 210, 90), font=font(19, True))
            for i, dname in enumerate(DIRS):
                x, y = pcell(row, i)
                d.rectangle([x - 3, y - 3, x + PCW + 2, y + PCW + 2], outline=(255, 255, 255), width=2)
                d.text((x, y + PCW + 10), dname.upper() + ("" if row == 0 else "  (" + NAMES[i] + ")"),
                       fill=(220, 220, 220), font=font(16))
                im.paste((0, 0, 0, 0), (x, y, x + PCW, y + PCW))
                if guide:
                    f = cur.crop((i * PS, row * PS, i * PS + PS, row * PS + PS)).resize((PCW, PCW), Image.NEAREST)
                    f.putalpha(f.getchannel("A").point(lambda a: a * 90 // 255))
                    im.alpha_composite(f, (x, y))
                for k in range(1, PS):
                    d.line([x + k * PZ, y, x + k * PZ, y + PCW - 1], fill=(205, 205, 210, 255))
                    d.line([x, y + k * PZ, x + PCW - 1, y + k * PZ], fill=(205, 205, 210, 255))
        d.text((PLEFT, PH - 40), "Pressed and hit frames are made from your notes; holds are the Week 6 pixel ones.",
               fill=(150, 150, 150), font=font(15))
        name = "bars-pixel-template-guide.png" if guide else "bars-pixel-template.png"
        im.save(os.path.join(ROOT, "art", name))
        print("written art/" + name)


def pcut(src, row, i):
    """One pixel note (17 x 17) read from the middle of each zoomed square, background removed."""
    x, y = pcell(row, i)
    c = Image.new("RGBA", (PS, PS))
    for yy in range(PS):
        for xx in range(PS):
            c.putpixel((xx, yy), src.getpixel((x + xx * PZ + PZ // 2, y + yy * PZ + PZ // 2)))
    px = c.load()
    corners = [px[0, 0], px[PS - 1, 0], px[0, PS - 1], px[PS - 1, PS - 1]]
    opaque = [q for q in corners if q[3] > 200]
    if len(opaque) >= 3:
        bg = tuple(sorted(q[k] for q in opaque)[len(opaque) // 2] for k in range(3))
        seen, todo = set(), [(xx, yy) for xx in range(PS) for yy in (0, PS - 1)] + [(xx, yy) for yy in range(PS) for xx in (0, PS - 1)]
        while todo:
            xx, yy = todo.pop()
            if (xx, yy) in seen or not (0 <= xx < PS and 0 <= yy < PS):
                continue
            seen.add((xx, yy))
            q = px[xx, yy]
            if max(abs(q[0] - bg[0]), abs(q[1] - bg[1]), abs(q[2] - bg[2])) < 24:
                px[xx, yy] = (0, 0, 0, 0)
                todo += [(xx + 1, yy), (xx - 1, yy), (xx, yy + 1), (xx, yy - 1)]
    # pixel art: alpha is all or nothing
    c.putalpha(c.getchannel("A").point(lambda a: 255 if a >= 128 else 0))
    return c


def pixel_build(path):
    src = Image.open(path).convert("RGBA")
    if src.size != (PW, PH):
        sys.exit("The drawing must be the pixel template's size (%d x %d); it is %d x %d." % (PW, PH, src.width, src.height))
    sheet = Image.new("RGBA", (PS * 4, PS * 5), (0, 0, 0, 0))
    for i, d in enumerate(DIRS):
        rest, note = pcut(src, 0, i), pcut(src, 1, i)
        if rest.getchannel("A").getbbox() is None or note.getchannel("A").getbbox() is None:
            sys.exit("Pixel box for %s is empty." % d.upper())
        for r, im in enumerate([rest, note, tone(note, 0.55), tone(note, 1.3), tone(note, 1.6)]):
            sheet.alpha_composite(im, (i * PS, r * PS))
    sheet.save(os.path.join(OUT, "bars-pixel.png"))
    Image.open(os.path.join(ROOT, "assets", "images", "weeb", "pixelUI", "arrowEnds.png")).save(
        os.path.join(OUT, "bars-pixel-ends.png"))
    print("pixel bars built from", path)


if __name__ == "__main__":
    if len(sys.argv) >= 2 and sys.argv[1] == "template":
        make_template()
    elif len(sys.argv) >= 3 and sys.argv[1] == "build":
        build(sys.argv[2])
    elif len(sys.argv) >= 2 and sys.argv[1] == "pixel-template":
        make_pixel_template()
    elif len(sys.argv) >= 3 and sys.argv[1] == "pixel-build":
        pixel_build(sys.argv[2])
    else:
        print(__doc__)
