"""Mockups: the bottom Mode 1 strip split into text on the left and a
switchable panel (GOODS / BUILD / JOBS) on the right. Output: mockups/8*.png"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import mockup  # noqa: E402
from mockup import Screen, draw_settlement  # noqa: E402
from art import STOCK_ICONS, BUILDINGS, CURSOR  # noqa: E402
from narrow_font import NARROW, SMALL  # noqa: E402

FONT = mockup.FONT

# Mode 1 goods icons (16x8, pens 0 black 1 white 2 yellow 3 orange)
NEW_ICONS = {
    "meat": ["................", "....33333.......", "..3332223333....", ".33322222233311.",
             ".3333333333331..", "...33333333..1..", "................", "................"],
    "water": ["................", "...1........1...", "...1111111111...", "...1222222221...",
              "...1222222221...", "....11111111....", "................", "................"],
    "ironore": ["................", "....1111........", "..11313111......", ".1131113311.....",
                ".1111311311.....", "..111111111.....", "................", "................"],
    "goldore": ["................", "....1111........", "..11212111......", ".1121112211.....",
                ".1111211211.....", "..111111111.....", "................", "................"],
    "ironbar": ["................", "................", "....111111111...", "...11111111111..",
                "..11111111111...", "..3333333333....", "................", "................"],
    "goldbar": ["................", "................", "....222222222...", "...22222222222..",
                "..22222222222...", "..3333333333....", "................", "................"],
    "tools": ["................", "..11111.........", "..11111.....1...", "....3......11...",
              "....3.....333...", "....3....33.....", "....3...3.......", "................"],
    "weapons": ["..............1.", ".............11.", "............11..", "...3.......11...",
                "....3....111....", ".....3.111......", "....3.3.........", "...3............"],
}
GOODS = [("log", 14), ("plank", 6), ("stone", 9), ("fish", 4), ("grain", 3), ("flour", 1),
         ("bread", 2), ("coal", 7), ("meat", 2), ("water", 5), ("ironore", 3), ("goldore", 1),
         ("ironbar", 2), ("goldbar", 0), ("tools", 5), ("weapons", 0)]
OLD = ["log", "plank", "stone", "fish", "grain", "flour", "bread", "coal"]


def icon(name):
    return STOCK_ICONS[OLD.index(name)] if name in OLD else NEW_ICONS[name]


class Panel:
    """Mode 1 text/graphics in the panel; row r = 8 lines, starting 8 lines below the map."""

    def __init__(self, s, top):
        self.s, self.top = s, top   # top = first panel scanline inside s.hud

    def text(self, col, row, txt, pen=1, paper=0):
        for n, ch in enumerate(txt):
            g = FONT[ord(ch) * 8: ord(ch) * 8 + 8]
            for y, bits in enumerate(g):
                for x in range(8):
                    self.s.hput((col + n) * 8 + x, self.top + row * 8 + y, pen if bits & (0x80 >> x) else paper)

    def art(self, rows, x, y):
        for j, row in enumerate(rows):
            for i, ch in enumerate(row):
                if ch != ".":
                    self.s.hput(x + i, self.top + y + j, int(ch))

    def rect(self, x, y, w, h, pen):
        for j in range(h):
            for i in range(w):
                self.s.hput(x + i, self.top + y + j, pen)

    def box(self, x, y, w, h, pen):
        self.rect(x, y, w, 1, pen)
        self.rect(x, y + h - 1, w, 1, pen)
        self.rect(x, y, 1, h, pen)
        self.rect(x + w - 1, y, 1, h, pen)

    def ntext(self, x, row, txt, pen=1, paper=0):
        """Narrow 4-pixel font: x in pixels (multiple of 4), row = text row."""
        for n, ch in enumerate(txt):
            g = NARROW[ch] + ["..."]
            for yy, line in enumerate(g):
                for xx in range(4):
                    on = xx < 3 and line[xx] == "#"
                    self.s.hput(x + n * 4 + xx, self.top + row * 8 + yy, pen if on else paper)

    def mode0(self, g, x, y):
        """Mode 0 art in the panel: each wide pixel -> 2 Mode 1 pixels, inks remapped."""
        for j, row in enumerate(g):
            for i, ink in enumerate(row):
                if ink is not None:
                    c = mockup.HUD_REMAP[ink]
                    self.s.hput(x + 2 * i, self.top + y + j, c)
                    self.s.hput(x + 2 * i + 1, self.top + y + j, c)


PX = 20          # right-hand panel starts at this text column


def tabs(p, active, extra=""):
    col = PX
    for name in ("GOODS", "BUILD", "JOBS"):
        if name == active:
            p.text(col, 0, name, pen=0, paper=2)
        else:
            p.text(col, 0, name, pen=3)
        col += len(name) + 1
    if extra:
        p.text(40 - len(extra), 0, extra, pen=1)


def divider(p, rows):
    p.rect(PX * 8 - 5, 0, 2, rows * 8, 3)


def goods_grid(p, first_row, rows, start=0, sel=None):
    for k in range(rows * 4):
        i = start + k
        if i >= len(GOODS):
            break
        g, n = GOODS[i]
        col = PX + (k % 4) * 5
        row = first_row + k // 4
        if i == sel:
            p.rect(col * 8 - 2, row * 8 - 1, 36, 10, 2)
            p.art(icon(g), col * 8, row * 8)
            p.text(col + 2, row, f"{n:02}", pen=0, paper=2)
        else:
            p.art(icon(g), col * 8, row * 8)
            p.text(col + 2, row, f"{n:02}", pen=1 if n else 3)


def base(split):
    mockup.SPLIT = split
    s = Screen()
    draw_settlement(s)
    for y in range(split, 200):
        s.px[y] = [0] * 160
    s.sprite(CURSOR, 13 * 8, 4 * 16)
    return s, Panel(s, 8)


def screen_4row_goods():
    s, p = base(160)
    divider(p, 4)
    p.text(0, 0, "X:23 Y:30", 1)
    p.text(0, 1, "WOODCUTTER", 2)
    p.text(0, 2, "TREE FELLED", 1)
    p.text(0, 3, "F:FLAG R:ROAD", 3)
    tabs(p, "GOODS", "1/2")
    goods_grid(p, 1, 3)
    s.save("8a_panel_4rows_goods.png")


def screen_6row_goods():
    s, p = base(144)
    divider(p, 6)
    p.text(0, 0, "X:23 Y:30", 1)
    p.text(0, 1, "WOODCUTTER", 2)
    p.text(0, 2, "TREE FELLED", 1)
    p.text(0, 4, "F:FLAG R:ROAD", 3)
    p.text(0, 5, "D:DEL TAB:PAGE", 3)
    tabs(p, "GOODS")
    goods_grid(p, 1, 4, sel=8)
    p.text(PX, 5, "MEAT", 2)
    p.text(PX + 5, 5, "BUTCHER>MINES", 1)
    s.save("8b_panel_6rows_goods.png")


BUILD = [("1", "WOODCUTTER", 2, 0), ("2", "FORESTER", 2, 0), ("3", "SAWMILL", 3, 2),
         ("4", "QUARRY", 2, 0), ("5", "FISHER", 2, 0)]


def screen_6row_build():
    s, p = base(144)
    divider(p, 6)
    s.sprite(BUILDINGS["SAWMILL"], 1 * 8, 5 * 16)       # ghost where it would go
    s.sprite(mockup.CURSOR2, 1 * 8, 5 * 16)
    p.text(0, 0, "X:10 Y:34", 1)
    p.text(0, 1, "GRASS", 2)
    p.text(0, 2, "SAWMILL:", 2)
    p.text(0, 3, "LOGS -> PLANKS", 1)
    p.text(0, 4, "UP/DN:PICK", 3)
    p.text(0, 5, "FIRE:PLACE", 3)
    tabs(p, "BUILD")
    for i, (key, name, pl, st) in enumerate(BUILD):
        row = 1 + i
        label = f"{key} {name:<10}"
        if i == 2:
            p.text(PX, row, label, pen=0, paper=2)
        else:
            p.text(PX, row, label, pen=1)
    p.text(PX + 11, 5, "\x0b", 3)                        # more below
    # the picked building, and its cost
    p.mode0(BUILDINGS["SAWMILL"][13:31], (PX + 13) * 8 + 2, 9)
    p.art(icon("plank"), (PX + 13) * 8, 4 * 8)
    p.text(PX + 15, 4, "3", 1)
    p.art(icon("stone"), (PX + 13) * 8, 5 * 8)
    p.text(PX + 15, 5, "2", 1)
    s.save("8c_panel_6rows_build.png")


ALL_BUILD = ["WOODCUTTER", "SAWMILL", "FORESTER", "QUARRY", "FISHER",
             "FARM", "MILL", "BAKERY", "MINE"]


def screen_narrow_build():
    """Build page with the narrow font: all 9 in two columns, no scrolling."""
    s, p = base(144)
    divider(p, 6)
    s.sprite(BUILDINGS["SAWMILL"], 1 * 8, 5 * 16)
    s.sprite(mockup.CURSOR2, 1 * 8, 5 * 16)
    p.text(0, 0, "X:10 Y:34", 1)
    p.text(0, 1, "GRASS", 2)
    p.text(0, 2, "SAWMILL:", 2)
    p.text(0, 3, "LOGS -> PLANKS", 1)
    p.text(0, 4, "ARROWS:PICK", 3)
    p.text(0, 5, "FIRE:PLACE", 3)
    tabs(p, "BUILD")
    sel = 1
    for i, name in enumerate(ALL_BUILD):
        x = 160 + (i // 5) * 56
        row = 1 + i % 5
        label = f"{i + 1} {name:<10} "
        if i == sel:
            p.ntext(x, row, label, pen=0, paper=2)
        else:
            p.ntext(x, row, label, pen=1)
    # the picked building and its cost, in the last 44 pixels
    p.mode0(BUILDINGS["SAWMILL"][13:31], 280, 9)
    p.art(icon("plank"), 276, 4 * 8)
    p.ntext(296, 4, "3", 1)
    p.art(icon("stone"), 276, 5 * 8)
    p.ntext(296, 5, "2", 1)
    s.save("8d_panel_narrow_build.png")


def screen_narrow_left():
    """Same, with the narrow font on the left half too (38 letters a line)."""
    s, p = base(144)
    divider(p, 6)
    s.sprite(BUILDINGS["SAWMILL"], 1 * 8, 5 * 16)
    s.sprite(mockup.CURSOR2, 1 * 8, 5 * 16)
    p.ntext(0, 0, "X:10 Y:34", 1)
    p.ntext(48, 0, "GRASS", 2)
    p.ntext(0, 1, "SAWMILL: TURNS LOGS INTO PLANKS", 2)
    p.ntext(0, 2, "SITE PLACED - HQ IS SENDING MATERIALS", 1)
    p.ntext(0, 4, "ARROWS:PICK  FIRE:PLACE", 3)
    p.ntext(0, 5, "ESC:BACK  TAB:NEXT PAGE", 3)
    tabs(p, "BUILD")
    for i, name in enumerate(ALL_BUILD):
        x = 160 + (i // 5) * 56
        row = 1 + i % 5
        label = f"{i + 1} {name:<10} "
        p.ntext(x, row, label, pen=0 if i == 1 else 1, paper=2 if i == 1 else 0)
    p.mode0(BUILDINGS["SAWMILL"][13:31], 280, 9)
    p.art(icon("plank"), 276, 4 * 8)
    p.ntext(296, 4, "3", 1)
    p.art(icon("stone"), 276, 5 * 8)
    p.ntext(296, 5, "2", 1)
    s.save("8e_panel_narrow_all.png")


def nt(p, x, y, txt, pen=1, paper=None):
    """Narrow text at any pixel position (y = panel line)."""
    for n, ch in enumerate(txt):
        for yy, line in enumerate(NARROW[ch]):
            for xx in range(4):
                on = xx < 3 and line[xx] == "#"
                if on:
                    p.s.hput(x + n * 4 + xx, p.top + y + yy, pen)
                elif paper is not None:
                    p.s.hput(x + n * 4 + xx, p.top + y + yy, paper)


BOX_X0, BOX_X1, BOX_TOP = 157, 318, 7     # page box: left, right, top line


TAB_STYLE = "raised"   # raised, or orange (the first version), white, plain, yellow
def small_text(p, x, y, txt, pen):
    for n, ch in enumerate(txt):
        for yy, line in enumerate(SMALL[ch]):
            for xx in range(3):
                if line[xx] == "#":
                    p.s.hput(x + n * 4 + xx, p.top + y + yy, pen)


def raised_tabs(p, active):
    """Current tab: full height (lines 0-7), white text, open into the box.
    The others sit lower (lines 2-7) with small yellow text."""
    top = 8
    p.rect(BOX_X0, top, BOX_X1 - BOX_X0 + 1, 1, 3)
    p.rect(BOX_X0, top, 1, 48 - top, 3)
    p.rect(BOX_X1, top, 1, 48 - top, 3)
    x = BOX_X0 + 2
    for name in ("GOODS", "BUILD", "JOBS"):
        w = len(name) * 4 + 7
        if name == active:
            p.rect(x, 0, w, top + 1, 3)
            p.rect(x, 0, 1, 1, 0)
            p.rect(x + w - 1, 0, 1, 1, 0)
            nt(p, x + 4, 1, name, pen=1)
        else:
            p.rect(x, 2, w, top - 2, 3)
            p.rect(x, 2, 1, 1, 0)
            p.rect(x + w - 1, 2, 1, 1, 0)
            small_text(p, x + 4, 3, name, pen=2)
        x += w + 2


def folder_tabs(p, active):
    if TAB_STYLE == "raised":
        return raised_tabs(p, active)
    """Filled folder tabs on panel lines 0-6; the box top on line 7 is open
    under the current tab. Current: white text; the others: yellow."""
    p.rect(BOX_X0, BOX_TOP, BOX_X1 - BOX_X0 + 1, 1, 3)       # box top
    p.rect(BOX_X0, BOX_TOP, 1, 48 - BOX_TOP, 3)              # box left
    p.rect(BOX_X1, BOX_TOP, 1, 48 - BOX_TOP, 3)              # box right
    x = BOX_X0 + 2
    for name in ("GOODS", "BUILD", "JOBS"):
        w = len(name) * 4 + 7
        st = TAB_STYLE
        on = name == active
        fill = {"orange": 3, "white": 1, "plain": 3, "yellow": 2}[st] if on else             (None if st in ("plain", "yellow") else 3)
        ink = {"orange": 1, "white": 0, "plain": 1, "yellow": 0}[st] if on else             (3 if st in ("plain", "yellow") else 2)
        if fill is not None:
            p.rect(x, 0, w, BOX_TOP, fill)
            p.rect(x, 0, 1, 1, 0)                            # rounded corners
            p.rect(x + w - 1, 0, 1, 1, 0)
        if on:
            p.rect(x, BOX_TOP, w, 1, 0)                      # opens into the box
            p.rect(x - 1, 1, 1, BOX_TOP, 3)                  # orange edges
            p.rect(x + w, 1, 1, BOX_TOP, 3)
            if fill != 3:
                p.rect(x, BOX_TOP, w, 1, fill)
        nt(p, x + 4, 0, name, pen=ink)
        x += w + 2


def left_half(p, lines):
    for row, (txt, pen) in enumerate(lines):
        if txt:
            nt(p, 0, row * 8, txt, pen)


def screen_tabs_build():
    s, p = base(144)
    s.sprite(BUILDINGS["SAWMILL"], 1 * 8, 5 * 16)
    s.sprite(mockup.CURSOR2, 1 * 8, 5 * 16)
    left_half(p, [("X:10 Y:34   GRASS", 1), ("SAWMILL: TURNS LOGS INTO PLANKS", 2),
                  ("SITE PLACED - HQ IS SENDING MATERIALS", 1), ("", 1),
                  ("ARROWS:PICK  FIRE:PLACE", 3), ("ESC:BACK  TAB:NEXT PAGE", 3)])
    folder_tabs(p, "BUILD")
    sel = 1
    for i, name in enumerate(ALL_BUILD):
        x = 161 + (i // 5) * 54
        y = 9 + (i % 5) * 8
        label = f"{i + 1} {name}"
        if i == sel:
            p.rect(x - 1, y, 51, 8, 2)
            nt(p, x, y, label, pen=0)
        else:
            nt(p, x, y, label, pen=1)
    p.mode0(BUILDINGS["SAWMILL"][13:31], 276, 10)
    p.art(icon("plank"), 274, 30)
    nt(p, 294, 30, "3", 1)
    p.art(icon("stone"), 274, 39)
    nt(p, 294, 39, "2", 1)
    s.save("8f_tabs_build.png")


def screen_tabs_goods():
    s, p = base(144)
    s.sprite(CURSOR, 13 * 8, 4 * 16)
    left_half(p, [("X:23 Y:30   WOODCUTTER", 1), ("", 1),
                  ("WOODCUTTER: TREE FELLED", 1), ("", 1),
                  ("B:BUILD F:FLAG R:ROAD D:DEMOLISH", 3), ("TAB:NEXT PAGE", 3)])
    folder_tabs(p, "GOODS")
    sel = 8
    for k, (g, n) in enumerate(GOODS):
        x = 161 + (k % 4) * 40
        y = 9 + (k // 4) * 8
        if k == sel:
            p.rect(x - 1, y, 27, 8, 2)
        p.art(icon(g), x, y)
        nt(p, x + 18, y, f"{n:02}", pen=0 if k == sel else (1 if n else 3))
    nt(p, 161, 41, "MEAT: BUTCHER > MINES", 2)
    s.save("8g_tabs_goods.png")


if __name__ == "__main__":
    screen_narrow_build()
    screen_narrow_left()
    screen_tabs_build()
    screen_tabs_goods()
    from PIL import Image, ImageDraw
    out = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "mockups")
    parts = []
    for st in ("raised",):
        TAB_STYLE = st
        globals()["TAB_STYLE"] = st
        screen_tabs_build()
        im = Image.open(os.path.join(out, "8f_tabs_build.png"))
        w, h = im.size
        parts.append((st, im.crop((w // 2 - 20, h - 190, w - 30, h - 30))))
    TAB_STYLE = "raised"
    globals()["TAB_STYLE"] = "raised"
    screen_tabs_build()
    pw, ph = parts[0][1].size
    sheet = Image.new("RGB", (pw, (ph + 24) * len(parts)), (40, 40, 40))
    d = ImageDraw.Draw(sheet)
    names = {"raised": "current tab taller, the others lower", "orange": "A  as now", "white": "B  white tab, black text",
             "plain": "C  orange tab, others just text",
             "yellow": "D  yellow tab, others just text"}
    for i, (st, im) in enumerate(parts):
        d.text((6, i * (ph + 24) + 6), names[st], fill=(255, 255, 255))
        sheet.paste(im, (0, i * (ph + 24) + 24))
    sheet.save(os.path.join(out, "8i_tabs_raised.png"))
    screen_4row_goods()
    screen_6row_goods()
    screen_6row_build()
