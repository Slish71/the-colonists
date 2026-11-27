"""Mockup: a TOOLS panel page for setting the toolmaker's priorities.

Draws the Mode 1 panel (320 x 48, the game's narrow font, stock icons and
panel inks) under the map from a real screenshot, plus a 3x close-up of
the box. Writes mockups/12_tool_priorities.png.
"""
import os
import sys

from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import gen  # noqa: E402
from narrow_font import NARROW, SMALL  # noqa: E402
from art import STOCK_ICONS  # noqa: E402

ROOT = os.path.join(HERE, "..")
INKS = [gen.CPC_RGB[c] for c in gen.PANEL_PALETTE]   # 0 black 1 white 2 yellow 3 orange
W, H = 320, 48

# toolmaker settings shown: (name, goods type, priority 0-4, in store)
TOOLS = [("SHOVEL", 17, 2, 1), ("HAMMER", 18, 1, 0), ("AXE", 19, 4, 0),
         ("SAW", 20, 2, 1), ("PICK", 21, 4, 2), ("ROD", 22, 1, 1),
         ("SCYTHE", 23, 3, 0), ("CLEAVER", 24, 1, 1), ("PLIERS", 25, 2, 0)]
FIRST, SEL = 0, 2          # list scrolled to the top, AXE picked


class Panel:
    def __init__(self):
        self.px = [[0] * W for _ in range(H)]

    def put(self, x, y, c):
        if 0 <= x < W and 0 <= y < H:
            self.px[y][x] = c

    def rect(self, x, y, w, h, c):
        for j in range(h):
            for i in range(w):
                self.put(x + i, y + j, c)

    def text(self, x, y, s, pen, paper=None):
        for n, ch in enumerate(s):
            g = NARROW.get(ch, NARROW[" "])
            for j in range(8):
                for i in range(4):
                    on = j < 7 and i < 3 and g[j][i] == "#"
                    if on:
                        self.put(x + n * 4 + i, y + j, pen)
                    elif paper is not None:
                        self.put(x + n * 4 + i, y + j, paper)

    def small(self, x, y, s, pen):
        for n, ch in enumerate(s):
            g = SMALL.get(ch)
            if not g:
                continue
            for j, row in enumerate(g):
                for i, c in enumerate(row):
                    if c == "#":
                        self.put(x + n * 4 + i, y + j, pen)

    def icon(self, x, y, art):
        for j, row in enumerate(art):
            for i, c in enumerate(row):
                if c != ".":
                    self.put(x + i, y + j, int(c))

    def pips(self, x, y, level, on=2, off=3):
        """Priority 0-4 as four little blocks (filled = on)."""
        for k in range(4):
            c = on if k < level else off
            if k < level:
                self.rect(x + k * 3, y + 1, 2, 5, c)
            else:
                self.rect(x + k * 3, y + 5, 2, 1, c)   # an empty slot: just a base line


def draw_panel():
    p = Panel()
    # --- left half (LW = 55 characters)
    p.text(0, 0, "X:33 Y:33", 1)
    p.text(44, 0, "TOOLMAKER", 2)
    p.text(84, 0, "(MAKING A PICK)", 1)
    p.text(0, 8, "HOLDS 2 PLANKS, 1 IRON BAR", 1)
    p.text(0, 16, "AXE: FOR WOODCUTTERS - 1 WAITING, 1 BEING MADE", 1)
    p.text(0, 32, "UP/DOWN:PICK   LEFT/RIGHT:LESS/MORE", 3)
    p.text(0, 40, "TAB:NEXT PAGE   ESC:BACK", 3)

    # --- the box (x 225-318), four tabs, TOOLS in front
    x0, x1 = 225, 318
    tabs = [("GOODS", 228), ("BUILD", 251), ("JOBS", 274), ("TOOLS", 295)]
    for name, tx in tabs:
        if name == "TOOLS":
            continue
        p.rect(tx, 2, 21, 6, 3)
        p.small(tx + 1 + (5 - len(name)) * 2, 2, name, 2)
    p.rect(295, 0, 23, 8, 3)                       # front tab, a little taller
    p.text(296, 0, "TOOLS", 1)
    p.rect(x0, 8, x1 - x0 + 1, 1, 3)               # frame
    p.rect(x0, 8, 1, 40, 3)
    p.rect(x1, 8, 1, 40, 3)

    # list: 5 rows of name + priority
    for r in range(5):
        i = FIRST + r
        name, _, pri, _ = TOOLS[i]
        y = 9 + r * 8
        if i == SEL:
            p.rect(228, y, 40, 7, 2)
            p.text(229, y, name, 3)
            p.pips(256, y, pri, on=3, off=3)
        else:
            p.text(229, y, name, 1)
            p.pips(256, y, pri)
    # scroll bar
    p.rect(270, 9, 3, 39, 3)
    p.rect(270, 9, 3, 20, 2)

    # the picked tool
    name, gt, pri, store = TOOLS[SEL]
    p.icon(286, 11, STOCK_ICONS[gt - 1])
    p.text(277, 22, "IN STORE", 2)
    p.text(277, 30, str(store), 1)
    p.text(277, 38, "WANT", 2)
    p.pips(297, 38, pri)
    return p


def to_image(p, sx, sy):
    img = Image.new("RGB", (W, H))
    for y in range(H):
        for x in range(W):
            img.putpixel((x, y), INKS[p.px[y][x]])
    return img.resize((round(W * sx), round(H * sy)), Image.NEAREST)


def main():
    shot = Image.open(os.path.join(ROOT, "facebook", "4_settlement.png")).convert("RGB")
    # map: 320 Mode 1 pixels from x 13 to 1143, 144 lines from y 13 to 479
    sx, sy = 1130 / 320, 466 / 144
    d = ImageDraw.Draw(shot)
    d.rectangle([0, 482, shot.width, shot.height], fill=(0, 0, 0))
    panel = draw_panel()
    shot.paste(to_image(panel, sx, sy), (13, round(13 + 152 * sy)))

    # close-up of the box, 3x bigger again
    box = to_image(panel, 1, 1).crop((222, 0, 320, 48)).resize((98 * 3 * 3, 48 * 3 * 3), Image.NEAREST)
    out = Image.new("RGB", (max(shot.width, box.width), shot.height + box.height + 40), (24, 24, 24))
    out.paste(shot, (0, 0))
    ImageDraw.Draw(out).text((10, shot.height + 10), "Close-up of the TOOLS page", fill=(230, 230, 230))
    out.paste(box, (0, shot.height + 30))
    path = os.path.join(ROOT, "mockups", "12_tool_priorities.png")
    out.save(path)
    print(path)


if __name__ == "__main__":
    main()
