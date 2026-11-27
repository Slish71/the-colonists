"""Mockup: the full-screen pages kept in Mode 0 (the map's 16 colours, but
160 pixels across: 40 narrow characters a line). Same five pages as
mockup_pages.py, laid out for half the width, with colour pictures and
coloured text. Writes mockups/20b_pages_mode0.png."""
import os
import sys

from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import gen  # noqa: E402
from narrow_font import NARROW, SMALL  # noqa: E402
from art import BUILDINGS, KNIGHT  # noqa: E402
from mockup_pages import ICONS, GOODS, STOCKS, BUILD_LIST, TOOLS, RANKS  # noqa: E402

W, H = 160, 200
BLACK, GREEN, BGREEN, LIME, BLUE, BBLUE, SKY, OLIVE = 0, 1, 2, 3, 4, 5, 6, 7
PALE, DRED, ORANGE, GREY, WHITE, PINK, RED, YELLOW = 8, 9, 10, 11, 12, 13, 14, 15
PANEL = [gen.CPC_RGB[c] for c in gen.PANEL_PALETTE]
# each good's icon (4 panel pens) in Mode 0 colours, per good: pen 1/2/3 -> ink
ICON_INKS = {0: (WHITE, YELLOW, ORANGE)}
GOOD_INKS = [(WHITE, PALE, DRED), (WHITE, PALE, OLIVE), (WHITE, GREY, GREY), (WHITE, SKY, BBLUE),
             (WHITE, YELLOW, OLIVE), (WHITE, WHITE, PALE), (WHITE, PALE, ORANGE), (GREY, GREY, BLACK),
             (WHITE, DRED, GREY), (WHITE, YELLOW, GREY), (WHITE, GREY, SKY), (WHITE, YELLOW, ORANGE),
             (WHITE, GREY, DRED), (WHITE, YELLOW, RED), (WHITE, PINK, RED), (WHITE, PINK, PINK)]
TOOL_INKS = (WHITE, YELLOW, OLIVE)


class Screen:
    def __init__(self):
        self.px = [[BLACK] * W for _ in range(H)]

    def put(self, x, y, c):
        if 0 <= x < W and 0 <= y < H:
            self.px[y][x] = c

    def rect(self, x, y, w, h, c):
        for j in range(h):
            for i in range(w):
                self.put(x + i, y + j, c)

    def frame(self, x, y, w, h, c):
        self.rect(x, y, w, 1, c)
        self.rect(x, y + h - 1, w, 1, c)
        self.rect(x, y, 1, h, c)
        self.rect(x + w - 1, y, 1, h, c)

    def text(self, x, y, s, ink, paper=None):
        for n, ch in enumerate(s):
            g = NARROW.get(ch, NARROW[" "])
            for j in range(8):
                for i in range(4):
                    on = j < 7 and i < 3 and g[j][i] == "#"
                    if on:
                        self.put(x + n * 4 + i, y + j, ink)
                    elif paper is not None:
                        self.put(x + n * 4 + i, y + j, paper)

    def small(self, x, y, s, ink):
        for n, ch in enumerate(s):
            g = SMALL.get(ch)
            if g:
                for j, row in enumerate(g):
                    for i, c in enumerate(row):
                        if c == "#":
                            self.put(x + n * 4 + i, y + j, ink)

    def icon(self, x, y, art, inks):
        """A 16x8 panel icon at half width (8x8 Mode 0 pixels), in colour."""
        for j, row in enumerate(art):
            for i in range(0, 16, 2):
                c = row[i] if row[i] != "." else row[i + 1]
                if c != ".":
                    self.put(x + i // 2, y + j, inks[int(c) - 1])

    def building(self, x, y, art, half=True):
        rows = range(0, 32, 2) if half else range(32)
        for jj, j in enumerate(rows):
            for i in range(16):
                c = art[j][i]
                if c is not None:
                    self.put(x + i, y + jj, c)

    def sprite(self, x, y, art):
        for j, row in enumerate(art):
            for i, c in enumerate(row):
                if c is not None:
                    self.put(x + i, y + j, c)

    def pips(self, x, y, level):
        for k in range(4):
            if k < level:
                self.rect(x + k * 3, y + 1, 2, 6, BGREEN)
            else:
                self.rect(x + k * 3, y + 6, 2, 1, GREY)


PAGES = ["GOODS", "BUILD", "JOBS", "TOOLS", "MILITARY"]


def tabs(s, active):
    x = 1
    for name in PAGES:
        w = len(name) * 4 + 4
        if name == active:
            s.rect(x, 0, w, 10, ORANGE)
            s.text(x + 2, 1, name, WHITE)
        else:
            s.rect(x, 3, w, 7, DRED)
            s.small(x + 2, 4, name, PALE)
        x += w + 1
    s.text(W - 4 * 6 - 1, 1, "PAUSED", YELLOW)
    s.frame(0, 10, W, 134, ORANGE)


def panel_strip(s, keys1, keys2, info):
    """The bottom panel (Mode 1 as now), drawn in its own 4 inks later."""
    s.keys = (info, keys1, keys2)


def page_goods():
    s = Screen()
    tabs(s, "GOODS")
    s.text(3, 13, "STORE  LIMIT 40", YELLOW)
    for i, name in enumerate(GOODS):
        col, row = i // 14, i % 14
        x, y = 3 + col * 79, 21 + row * 8
        sel = i == 1
        if sel:
            s.rect(x - 1, y - 1, 77, 9, BBLUE)
        inks = GOOD_INKS[i] if i < 16 else TOOL_INKS
        s.icon(x, y, ICONS[i], inks)
        n = STOCKS[i]
        s.text(x + 10, y, name[:9], WHITE)
        s.text(x + 50, y, f"{n:2d}/40", RED if n == 0 else (WHITE if sel else SKY))
    panel_strip(s, "ARROWS:PICK  ESC OR G:BACK TO THE MAP", "TAB:NEXT PAGE", "X:50 Y:22  HEADQUARTERS")
    return s


def page_build():
    s = Screen()
    tabs(s, "BUILD")
    for i, (name, p, st) in enumerate(BUILD_LIST):
        col, row = i % 3, i // 3
        x, y = 2 + col * 53, 12 + row * 19
        sel = i == 5
        if sel:
            s.rect(x - 1, y - 1, 52, 19, BBLUE)
        art = BUILDINGS.get(name)
        if art:
            s.building(x, y + 1, art)
        s.text(x + 17, y + 1, name[:8], WHITE)
        s.text(x + 17, y + 9, f"{p}P {st}S", YELLOW if sel else ORANGE)
    panel_strip(s, "ARROWS:PICK  FIRE:PLACE IT  ESC OR B:BACK", "FARM: GROWS GRAIN (NEEDS A SCYTHE)",
                "BUILD A FARM")
    return s


def page_jobs():
    s = Screen()
    tabs(s, "JOBS")
    s.text(3, 13, "PEOPLE", YELLOW)
    for i, (t, n) in enumerate([("SETTLERS", 7), ("CARRIERS", 14), ("WORKERS", 11),
                                ("BUILDERS", 2), ("GEOLOGISTS", 1)]):
        s.text(3, 23 + i * 9, t, WHITE)
        s.text(55, 23 + i * 9, f"{n:2d}", SKY)
    s.text(83, 13, "SOLDIERS  HQ OUT", YELLOW)
    red_knight = KNIGHT
    for i, (t, hq, g) in enumerate([("MILITIA", 3, 1), ("FOOTMEN", 2, 2), ("MEN-AT-ARMS", 1, 1),
                                    ("KNIGHTS", 0, 1), ("PALADINS", 0, 0)]):
        s.text(83, 23 + i * 9, t[:9], WHITE)
        s.text(123, 23 + i * 9, f"{hq:2d}", SKY)
        s.text(143, 23 + i * 9, f"{g:2d}", SKY)
    s.text(3, 73, "BUILDINGS", YELLOW)
    for i, (t, n) in enumerate([("WORKING", 9), ("SITES", 2), ("GUARD HUTS", 2), ("TOWERS", 1),
                                ("STOREHOUSES", 1), ("TRAINING", 1)]):
        col, row = i // 3, i % 3
        s.text(3 + col * 80, 83 + row * 9, t, WHITE)
        s.text(55 + col * 80, 83 + row * 9, f"{n:2d}", SKY)
    s.text(3, 115, "NEW SETTLER IN 22 S", ORANGE)
    s.text(3, 125, "TRAINING A FOOTMAN 12 S", ORANGE)
    for k in range(5):                                  # some colour: knights
        s.sprite(110 + k * 8, 112, KNIGHT)
    panel_strip(s, "ESC OR J:BACK TO THE MAP", "TAB:NEXT PAGE", "X:50 Y:22  HEADQUARTERS")
    return s


def page_tools():
    s = Screen()
    tabs(s, "TOOLS")
    s.text(3, 13, "TOOL       WANT  STORE WAIT", YELLOW)
    for i, (name, pri, st, wait, mk) in enumerate(TOOLS):
        y = 23 + i * 11
        sel = i == 2
        if sel:
            s.rect(1, y - 2, 158, 11, BBLUE)
        s.icon(3, y, ICONS[16 + i] if i < 9 else ICONS[25], TOOL_INKS)
        s.text(13, y, name, WHITE)
        s.pips(47, y, pri)
        s.text(75, y, f"{st:2d}", SKY)
        s.text(99, y, f"{wait:2d}", RED if wait else SKY)
    panel_strip(s, "UP/DOWN:PICK  LEFT/RIGHT:LESS/MORE", "AXES: FOR WOODCUTTERS - 1 BEING MADE",
                "X:50 Y:22  HEADQUARTERS")
    return s


def page_soldiers():
    s = Screen()
    tabs(s, "MILITARY")
    s.text(3, 13, "RANK        USES      WANT  MAKE", YELLOW)
    for i, (name, t, uses, hp, pri, n) in enumerate(RANKS):
        y = 25 + i * 14
        sel = i == 1
        if sel:
            s.rect(1, y - 3, 158, 13, BBLUE)
        s.sprite(3, y - 2, KNIGHT)
        s.text(9, y, name[:11], WHITE)
        k = 0
        for word, ink in (("STAFF", OLIVE), ("SWORD", GREY), ("SHIELD", RED), ("HELM", WHITE),
                          ("TOOL", YELLOW)):
            if word in uses:
                s.rect(57 + k * 7, y + 1, 5, 5, ink)
                k += 1
        s.pips(91, y, pri)
        s.text(119, y, f"<{n:2d}>", WHITE)
    s.text(3, 100, "TRAINING GROUNDS", YELLOW)
    s.text(3, 110, "1: FOOTMAN - 12 S LEFT", WHITE)
    s.text(3, 120, "2: WAITING FOR A SWORD", RED)
    x = 3
    for word, ink in (("TOOL", YELLOW), ("STAFF", OLIVE), ("SWORD", GREY), ("SHIELD", RED),
                      ("HELM", WHITE)):
        s.rect(x, 133, 5, 5, ink)
        s.text(x + 7, 132, word, GREY)
        x += 7 + len(word) * 4 + 3
    panel_strip(s, "UP/DOWN:PICK  LEFT/RIGHT:WANT  < >:MAKE", "ESC OR K:BACK TO THE MAP",
                "X:50 Y:22  HEADQUARTERS")
    return s


def render(s):
    top = Image.new("RGB", (W, 144))
    top.putdata([gen.CPC_RGB[gen.PALETTE[c]] for row in s.px[:144] for c in row])
    top = top.resize((W * 6, 144 * 3), Image.NEAREST)
    # the panel below stays Mode 1 (drawn simply here)
    from mockup_pages import Screen as S1, panel
    p = S1()
    info, k1, k2 = s.keys
    panel(p, k1, k2, info)
    bot = Image.new("RGB", (320, 48))
    bot.putdata([PANEL[c] for row in p.px[152:200] for c in row])
    bot = bot.resize((960, 144), Image.NEAREST)
    im = Image.new("RGB", (960, 600))
    im.paste(top, (0, 0))
    im.paste(bot, (0, 456))
    return im


def main():
    pages = [("GOODS", page_goods()), ("BUILD", page_build()), ("JOBS", page_jobs()),
             ("TOOLS", page_tools()), ("MILITARY", page_soldiers())]
    imgs = [(n, render(s)) for n, s in pages]
    w, h = imgs[0][1].size
    out = Image.new("RGB", (w * 2 + 30, (h + 30) * 3 + 10), (24, 24, 24))
    d = ImageDraw.Draw(out)
    for k, (n, im) in enumerate(imgs):
        x, y = 10 + (k % 2) * (w + 10), 10 + (k // 2) * (h + 30)
        d.text((x, y), n + " (Mode 0)", fill=(230, 230, 230))
        out.paste(im, (x, y + 16))
    path = os.path.join(HERE, "..", "mockups", "20b_pages_mode0.png")
    out.save(path)
    print(path)


if __name__ == "__main__":
    main()
