"""Note skin templates for modders (shipped in the game's templates/ folder).

  python3 tools/note_template.py

makes, in templates/:
  note-skin-template.png          boxes to draw in (normal size)
  note-skin-example.png           the same, filled with the game's own arrows (what goes where)
  note-skin-pixel-template.png    pixel version: one game pixel = one 10 x 10 square
  note-skin-pixel-example.png     filled with the Week 6 pixel arrows
  How to make a note skin.txt     the steps

Rows: Left, Down, Up, Right, Middle (optional). Columns: Resting, Pressed 1-2, Lit up 1-2, Note, Hold, Hold end.
 (Version 1 had 6 columns: Resting, Pressed, Lit up, Note, Hold, Hold end; the game still reads those.)
Each box is exactly the size the game uses. Only what is inside a box is used; the box's background can be
transparent or one plain colour (the colour in its corners is removed).
The game reads a finished drawing in the Notes editor → From pictures → "Use a template drawing…"
(editors/notes/NoteImportState.hx: the box positions there must match the ones here).
"""
from PIL import Image, ImageDraw, ImageFont
import os, xml.etree.ElementTree as ET

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
OUT = os.path.join(ROOT, "templates")
ROWS = ["Left", "Down", "Up", "Right", "Middle\n(optional)"]
COLS = ["Resting", "Pressed 1", "Pressed 2", "Lit up 1", "Lit up 2", "Note", "Hold", "Hold end"]

# normal: box sizes per column (the game's frame sizes), slots of SLOT x SLOT
NORMAL = {"slot": 260, "left": 150, "top": 80, "boxes": [(160, 160), (160, 160), (160, 160), (240, 240), (240, 240), (160, 160), (50, 44), (50, 64)]}
# pixel: game pixels per box, drawn 10x bigger
PIXEL = {"slot": 220, "left": 150, "top": 80, "zoom": 10, "boxes": [(17, 17)] * 5 + [(17, 17), (7, 6), (7, 6)]}


def font(size, bold=False):
    p = "/usr/share/fonts/truetype/dejavu/" + ("DejaVuSans-Bold.ttf" if bold else "DejaVuSans.ttf")
    return ImageFont.truetype(p, size) if os.path.exists(p) else ImageFont.load_default()


def box_rect(L, r, c):
    """Top-left and size (in template pixels) of the box for row r, column c."""
    z = L.get("zoom", 1)
    w, h = L["boxes"][c]
    w, h = w * z, h * z
    sx = L["left"] + c * L["slot"] + (L["slot"] - w) // 2
    sy = L["top"] + r * L["slot"] + (L["slot"] - h) // 2
    return sx, sy, w, h


def template(L, title):
    W = L["left"] + len(COLS) * L["slot"] + 20
    H = L["top"] + 5 * L["slot"] + 60
    im = Image.new("RGBA", (W, H), (255, 255, 255, 255))
    d = ImageDraw.Draw(im)
    d.text((20, 18), title, fill=(30, 30, 40), font=font(26, True))
    for c, name in enumerate(COLS):
        d.text((L["left"] + c * L["slot"] + 10, L["top"] - 34), name, fill=(40, 40, 60), font=font(20, True))
    for r, name in enumerate(ROWS):
        d.multiline_text((16, L["top"] + r * L["slot"] + L["slot"] // 2 - 20), name, fill=(40, 40, 60), font=font(20, True))
        for c in range(len(COLS)):
            x, y, w, h = box_rect(L, r, c)
            # the frame is drawn just outside the box; the inside is see-through
            d.rectangle([x - 3, y - 3, x + w + 2, y + h + 2], outline=(150, 150, 170), width=3)
            d.rectangle([x, y, x + w - 1, y + h - 1], fill=(0, 0, 0, 0))
            if "zoom" in L:
                z = L["zoom"]
                for gx in range(0, w + 1, z):
                    d.line([x + gx, y, x + gx, y + h - 1], fill=(225, 225, 232, 255))
                for gy in range(0, h + 1, z):
                    d.line([x, y + gy, x + w - 1, y + gy], fill=(225, 225, 232, 255))
                # the grid lines are only a guide: clear the middles again so they stay see-through
                for gx in range(0, w, z):
                    for gy in range(0, h, z):
                        d.rectangle([x + gx + 1, y + gy + 1, x + gx + z - 1, y + gy + z - 1], fill=(0, 0, 0, 0))
    foot = ("Draw inside the boxes only. Each of Left, Down, Up and Right needs its Note; everything else is optional and made for you. "
            "Only one Pressed / Lit up frame? It gets a small squish / pop.")
    d.text((20, H - 40), foot, fill=(90, 90, 110), font=font(16))
    return im


def frames_of(xml_path, png_path):
    sheet = Image.open(png_path).convert("RGBA")
    out = {}
    for s in ET.parse(xml_path).getroot():
        x, y, w, h = (int(s.get(k)) for k in ("x", "y", "width", "height"))
        out[s.get("name")] = sheet.crop((x, y, x + w, y + h))
    return out


def paste_center(im, pic, x, y, w, h):
    pw, ph = pic.size
    if pw > w or ph > h:
        pic = pic.crop(((pw - min(pw, w)) // 2, (ph - min(ph, h)) // 2, (pw - min(pw, w)) // 2 + min(pw, w), (ph - min(ph, h)) // 2 + min(ph, h)))
        pw, ph = pic.size
    im.alpha_composite(pic, (x + (w - pw) // 2, y + (h - ph) // 2))


def example_normal(im):
    f = frames_of(os.path.join(ROOT, "assets/images/NOTE_assets.xml"), os.path.join(ROOT, "assets/images/NOTE_assets.png"))
    dirs = ["left", "down", "up", "right"]
    cols = ["purple", "blue", "green", "red"]
    for r in range(4):
        D, C = dirs[r], cols[r]
        names = ["arrow" + D.upper() + "0000", D + " press0000", D + " press0003", D + " confirm0000", D + " confirm0002", C + "0000", C + " hold piece0000",
                 ("pruple end hold0000" if r == 0 else C + " hold end0000")]
        for c, n in enumerate(names):
            x, y, w, h = box_rect(NORMAL, r, c)
            paste_center(im, f[n], x, y, w, h)
    return im


def example_pixel(im):
    arrows = Image.open(os.path.join(ROOT, "assets/images/weeb/pixelUI/arrows-pixels.png")).convert("RGBA")
    ends = Image.open(os.path.join(ROOT, "assets/images/weeb/pixelUI/arrowEnds.png")).convert("RGBA")
    z = PIXEL["zoom"]
    for r in range(4):
        cells = [arrows.crop((r * 17, row * 17, r * 17 + 17, row * 17 + 17)) for row in (0, 1, 2, 3, 4, 1)]
        cells += [ends.crop((r * 7, 0, r * 7 + 7, 6)), ends.crop((r * 7, 6, r * 7 + 7, 12))]
        for c, pic in enumerate(cells):
            x, y, w, h = box_rect(PIXEL, r, c)
            big = pic.resize((pic.width * z, pic.height * z), Image.NEAREST)
            im.alpha_composite(big, (x, y))
    return im


GUIDE = """How to make a note skin with the template
=========================================

1. Open note-skin-template.png (or note-skin-pixel-template.png for pixel art) in any drawing program.
   note-skin-example.png shows the game's own arrows in the boxes, so you can see what goes where.

2. Draw your notes inside the boxes. Rows: Left, Down, Up, Right, Middle (only for 5, 7 and 9 keys).
   Columns:
     Resting      - the arrow waiting at the top of the screen (usually grey)
     Pressed 1-2  - the arrow while you hold the key but nothing is hit (2 frames; it stays on frame 2)
     Lit up 1-2   - the arrow when you hit a note (2 frames, often brighter and bigger)
     Note         - the note that scrolls up to the arrow
     Hold         - one piece of a hold trail (it is repeated)
     Hold end     - the end of a hold trail
   Only the Note box of Left, Down, Up and Right is needed. Empty boxes are made for you:
     - only one Pressed frame drawn: it gets a small automatic squish
     - only one Lit up frame drawn: it gets a small automatic pop
   Keep the box backgrounds see-through, or fill them with one plain colour (it is removed).
   Pixel template: every small square is one pixel of the game's pixel art.

3. Save it as a PNG (keep the picture's size exactly the same).

4. In the game: Editors -> Notes -> From pictures -> "Use a template drawing..." -> pick your PNG.
   Check the boxes it filled, then press "Build skin...", give it a name, and adjust it in the Skins tab.
   The skin is saved in the mod you are working on.
"""


def main():
    os.makedirs(OUT, exist_ok=True)
    t = template(NORMAL, "SylenEngine note skin template")
    t.save(os.path.join(OUT, "note-skin-template.png"))
    example_normal(template(NORMAL, "SylenEngine note skin template (example: the game's arrows)")).save(os.path.join(OUT, "note-skin-example.png"))
    p = template(PIXEL, "SylenEngine pixel note skin template (1 square = 1 pixel)")
    p.save(os.path.join(OUT, "note-skin-pixel-template.png"))
    example_pixel(template(PIXEL, "SylenEngine pixel note skin template (example: Week 6 arrows)")).save(os.path.join(OUT, "note-skin-pixel-example.png"))
    with open(os.path.join(OUT, "How to make a note skin.txt"), "w") as f:
        f.write(GUIDE)
    print("templates written to", OUT, t.size, p.size)


if __name__ == "__main__":
    main()
