"""Pictures for the starter note types (Phase 3.8).

  python3 tools/make_notetype_art.py

Writes assets/images/notetypes/:
  death-note(.png/.xml, -pixel.png)    the flaming black orb ("kill") from NOTE_assets_extra
  warning-note(.png/.xml, -pixel.png)  the warning sign ("live") from NOTE_assets_extra
  heal-note(.png/.xml)                 default arrows, green-cyan with a small white plus in the middle of the fill
  heal-note-circles(.png/.xml)         the same for the Circles skin
"""
from PIL import Image, ImageDraw
import colorsys, os, xml.etree.ElementTree as ET

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
IMG = os.path.join(ROOT, "assets", "images")
OUT = os.path.join(IMG, "notetypes")
HEAL = (0x2B, 0xF5, 0xC0)
DIRS = ["left", "down", "up", "right"]
NAMES = ["purple", "blue", "green", "red"]
ORIG = [(0xC2, 0x4B, 0x99), (0x00, 0xFF, 0xFF), (0x12, 0xFA, 0x05), (0xF9, 0x39, 0x3F)]


def frames(sheet):
    im = Image.open(os.path.join(IMG, sheet + ".png")).convert("RGBA")
    out = {}
    for s in ET.parse(os.path.join(IMG, sheet + ".xml")).getroot():
        x, y, w, h = (int(s.get(k)) for k in ("x", "y", "width", "height"))
        fx, fy = int(s.get("frameX", 0)), int(s.get("frameY", 0))
        fw, fh = int(s.get("frameWidth", w)), int(s.get("frameHeight", h))
        canvas = Image.new("RGBA", (fw, fh), (0, 0, 0, 0)) if s.get("frameWidth") else Image.new("RGBA", (w, h), (0, 0, 0, 0))
        canvas.alpha_composite(im.crop((x, y, x + w, y + h)), (-fx, -fy) if s.get("frameWidth") else (0, 0))
        out[s.get("name")] = canvas
    return out


def write_sheet(name, items):
    """items: list of (frame name, image). One row."""
    W = sum(i.width + 2 for _, i in items)
    H = max(i.height for _, i in items) + 2
    sheet = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    xml = ['<?xml version="1.0" encoding="utf-8"?>', '<TextureAtlas imagePath="%s.png">' % name]
    x = 0
    for n, im in items:
        sheet.alpha_composite(im, (x + 1, 1))
        xml.append('\t<SubTexture name="%s" x="%d" y="1" width="%d" height="%d"/>' % (n, x + 1, im.width, im.height))
        x += im.width + 2
    xml.append("</TextureAtlas>")
    sheet.save(os.path.join(OUT, name + ".png"))
    open(os.path.join(OUT, name + ".xml"), "w").write("\n".join(xml) + "\n")


def recolor(im, src, dst):
    """Same idea as NoteLayout.recolor: hue becomes the target's, saturation/brightness scale by target/source."""
    sh, ss, sv = colorsys.rgb_to_hsv(*[c / 255 for c in src])
    th, ts, tv = colorsys.rgb_to_hsv(*[c / 255 for c in dst])
    out = im.copy()
    px = out.load()
    for y in range(out.height):
        for x in range(out.width):
            r, g, b, a = px[x, y]
            if a == 0:
                continue
            h, s, v = colorsys.rgb_to_hsv(r / 255, g / 255, b / 255)
            if s < 0.15:
                continue
            s2 = min(1, s * (ts / ss if ss > 0 else 1))
            v2 = min(1, v * (tv / sv if sv > 0 else 1))
            r2, g2, b2 = colorsys.hsv_to_rgb(th, s2, v2)
            px[x, y] = (round(r2 * 255), round(g2 * 255), round(b2 * 255), a)
    return out


def add_plus(im):
    """A small white plus in the middle of the bright inner fill."""
    px = im.load()
    pts = []
    for y in range(im.height):
        for x in range(im.width):
            r, g, b, a = px[x, y]
            if a > 200:
                h, s, v = colorsys.rgb_to_hsv(r / 255, g / 255, b / 255)
                if s > 0.35 and v > 0.75:
                    pts.append((x, y))
    if not pts:
        return im
    cx = sum(p[0] for p in pts) / len(pts)
    cy = sum(p[1] for p in pts) / len(pts)
    xs = sorted(p[0] for p in pts)
    ys = sorted(p[1] for p in pts)
    size = min(xs[int(len(xs) * 0.9)] - xs[int(len(xs) * 0.1)], ys[int(len(ys) * 0.9)] - ys[int(len(ys) * 0.1)])
    arm = max(6, size * 0.2)
    thick = max(3, arm * 0.42)
    out = im.copy()
    d = ImageDraw.Draw(out)
    d.rounded_rectangle([cx - arm, cy - thick / 2, cx + arm, cy + thick / 2], radius=thick / 3, fill=(255, 255, 255, 255))
    d.rounded_rectangle([cx - thick / 2, cy - arm, cx + thick / 2, cy + arm], radius=thick / 3, fill=(255, 255, 255, 255))
    return out


def pixel_of(im, size=17):
    """Shrink a picture to a 17 x 17 pixel note (hard edges)."""
    k = (size - 1) / max(im.width, im.height)
    small = im.resize((max(1, round(im.width * k)), max(1, round(im.height * k))), Image.LANCZOS)
    out = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    out.alpha_composite(small, ((size - small.width) // 2, (size - small.height) // 2))
    out.putalpha(out.getchannel("A").point(lambda a: 255 if a >= 110 else 0))
    return out


def main():
    os.makedirs(OUT, exist_ok=True)
    extra = frames("NOTE_assets_extra")
    for name, frame in (("death-note", "kill0000"), ("warning-note", "live0000")):
        im = extra[frame]
        write_sheet(name, [("note0000", im)])
        pixel_of(im).save(os.path.join(OUT, name + "-pixel.png"))
    for name, sheet in (("heal-note", "NOTE_assets"), ("heal-note-circles", "noteskins/circles")):
        f = frames(sheet)
        items = []
        for i, d in enumerate(DIRS):
            items.append(("note %s0000" % d, add_plus(recolor(f[NAMES[i] + "0000"], ORIG[i], HEAL))))
        write_sheet(name, items)
    print("note type pictures written to assets/images/notetypes")


if __name__ == "__main__":
    main()
