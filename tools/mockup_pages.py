"""Mockup: the panel pages opened full-screen (like the minimap). While a page
is open the top of the screen is in Mode 1 (320 pixels, the panel's 4 inks
and narrow font: 80 characters a line) and the game is paused; ESC goes back
to the map. Writes mockups/20_pages.png (GOODS, BUILD, JOBS, TOOLS,
SOLDIERS)."""
import os
import sys

from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import gen  # noqa: E402
from narrow_font import NARROW, SMALL  # noqa: E402
from art import STOCK_ICONS, BUILDINGS  # noqa: E402

INKS = [gen.CPC_RGB[c] for c in gen.PANEL_PALETTE]     # 0 black 1 white 2 yellow 3 orange
W, H = 320, 200
PAGES = ["GOODS", "BUILD", "JOBS", "TOOLS", "MILITARY"]

STAFF = ["................", "..............1.", ".............31.", "...........33...",
         ".........33.....", ".......33.......", ".....33.........", "...33..........."]
HELM = ["......1111......", "....11111111....", "...1111111111...", "...11.1111.11...",
        "...11..11..11...", "...111....111...", "....11....11....", "................"]
ICONS = STOCK_ICONS[:25] + [STAFF, HELM]
GOODS = ["LOGS", "PLANKS", "STONE", "FISH", "GRAIN", "FLOUR", "BREAD", "COAL", "IRON ORE",
         "GOLD ORE", "IRON BARS", "GOLD BARS", "SWORDS", "SHIELDS", "MEAT", "PIGS",
         "SHOVELS", "HAMMERS", "AXES", "SAWS", "PICKS", "RODS", "SCYTHES", "CLEAVERS",
         "PLIERS", "STAFFS", "HELMS"]
STOCKS = [12, 31, 8, 5, 20, 0, 3, 14, 6, 2, 4, 1, 2, 1, 0, 3, 2, 4, 3, 2, 6, 2, 2, 1, 3, 2, 0]


class Screen:
    def __init__(self):
        self.px = [[0] * W for _ in range(H)]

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
            if g:
                for j, row in enumerate(g):
                    for i, c in enumerate(row):
                        if c == "#":
                            self.put(x + n * 4 + i, y + j, pen)

    def icon(self, x, y, art):
        for j, row in enumerate(art):
            for i, c in enumerate(row):
                if c != ".":
                    self.put(x + i, y + j, int(c))

    def building(self, x, y, art):
        """Mode 0 building art (16 x 32) as a 32 x 16 Mode 1 picture."""
        for j in range(16):
            for i in range(16):
                c = art[j * 2][i]
                if c is not None:
                    p = gen.HUD_REMAP[c]
                    self.put(x + i * 2, y + j, p)
                    self.put(x + i * 2 + 1, y + j, p)

    def pips(self, x, y, level, on=2, off=3):
        for k in range(4):
            if k < level:
                self.rect(x + k * 4, y + 1, 3, 6, on)
            else:
                self.rect(x + k * 4, y + 6, 3, 1, off)


def tabs(s, active):
    x = 2
    for name in PAGES:
        w = len(name) * 4 + 8
        if name == active:
            s.rect(x, 0, w, 10, 3)
            s.text(x + 4, 1, name, 1)
        else:
            s.rect(x, 3, w, 7, 3)
            s.small(x + 4, 4, name, 2)
        x += w + 2
    s.text(W - 4 * 12 - 4, 1, "GAME PAUSED", 2)
    s.rect(0, 10, W, 1, 3)
    s.frame(0, 10, W, 134, 3)


def panel(s, keys1, keys2, info="X:50 Y:22  HEADQUARTERS"):
    top = 152
    for (y0, pen) in ((0, 2), (16, 1), (32, 3)):
        for x in (0, 219):
            s.rect(x, top + y0 + 1, 1, 13, pen)
        s.rect(0, top + y0, 3, 1, pen)
        s.rect(0, top + y0 + 14, 3, 1, pen)
        s.rect(217, top + y0, 3, 1, pen)
        s.rect(217, top + y0 + 14, 3, 1, pen)
    s.text(4, top, info, 2)
    s.text(4, top + 32, keys1, 3)
    s.text(4, top + 40, keys2, 3)


def page_goods():
    s = Screen()
    tabs(s, "GOODS")
    s.text(6, 14, "IN THE STORE (LIMIT 40 EACH, 1 STOREHOUSE)", 2)
    for i, name in enumerate(GOODS):
        col, row = i // 9, i % 9
        x, y = 6 + col * 104, 26 + row * 13
        sel = (i == 1)
        if sel:
            s.rect(x - 2, y - 2, 102, 12, 2)
        s.icon(x, y, ICONS[i])
        n = STOCKS[i]
        s.text(x + 20, y, name, 0 if sel else 1)
        cnt = f"{n:2d}/40"
        s.text(x + 76, y, cnt, 0 if sel else (3 if n == 0 else 1))
    panel(s, "ARROWS:PICK   ESC OR G:BACK TO THE MAP", "TAB:NEXT PAGE")
    return s


BUILD_LIST = [("WOODCUTTER", 2, 0), ("SAWMILL", 3, 2), ("FORESTER", 2, 0), ("QUARRY", 2, 0),
              ("FISHER", 2, 0), ("FARM", 3, 1), ("MILL", 3, 2), ("BAKERY", 2, 2),
              ("PIG FARM", 3, 1), ("BUTCHER", 2, 1), ("MINE", 3, 0), ("IRON MINE", 3, 0),
              ("GOLD MINE", 3, 0), ("STONE MINE", 3, 0), ("SMELTER", 3, 3), ("GOLD SMELTER", 3, 3),
              ("TOOLMAKER", 3, 2), ("WEAPONSMITH", 3, 3), ("GUARD HUT", 2, 1), ("TOWER", 3, 3),
              ("STOREHOUSE", 4, 3)]


def page_build():
    s = Screen()
    tabs(s, "BUILD")
    for i, (name, p, st) in enumerate(BUILD_LIST):
        col, row = i % 4, i // 4
        x, y = 4 + col * 79, 14 + row * 22
        sel = (i == 5)
        if sel:
            s.rect(x - 1, y - 1, 78, 21, 2)
        art = BUILDINGS.get(name if name != "MINE" else "MINE")
        if art:
            s.building(x, y + 2, art)
        s.text(x + 34, y + 2, name[:11], 0 if sel else 1)
        s.text(x + 34, y + 11, f"{p}P {st}S", 0 if sel else 3)
    panel(s, "ARROWS:PICK   FIRE:PLACE IT   ESC OR B:BACK", "FARM: GROWS GRAIN (NEEDS A SCYTHE)", "BUILD A FARM")
    return s


def page_jobs():
    s = Screen()
    tabs(s, "JOBS")
    s.text(6, 14, "PEOPLE", 2)
    rows = [("SETTLERS AT THE HQ", 7), ("CARRIERS", 14), ("WORKERS", 11), ("BUILDERS", 2),
            ("GEOLOGISTS", 1)]
    for i, (t, n) in enumerate(rows):
        s.text(6, 26 + i * 10, t, 1)
        s.text(90, 26 + i * 10, f"{n:2d}", 2)
    s.text(110, 14, "SOLDIERS       HQ  GUARDING", 2)
    ranks = [("MILITIA", 3, 1), ("FOOTMEN", 2, 2), ("MEN-AT-ARMS", 1, 1), ("KNIGHTS", 0, 1),
             ("PALADINS", 0, 0)]
    for i, (t, hq, g) in enumerate(ranks):
        s.text(110, 26 + i * 10, t, 1)
        s.text(170, 26 + i * 10, f"{hq:2d}", 2)
        s.text(190, 26 + i * 10, f"{g:2d}", 2)
    s.text(226, 14, "BUILDINGS", 2)
    blds = [("WORKING", 9), ("BUILDING SITES", 2), ("GUARD HUTS", 2), ("TOWERS", 1),
            ("STOREHOUSES", 1), ("TRAINING GROUNDS", 1)]
    for i, (t, n) in enumerate(blds):
        s.text(226, 26 + i * 10, t, 1)
        s.text(300, 26 + i * 10, f"{n:2d}", 2)
    s.text(6, 90, "NEW SETTLER IN 22 S", 3)
    s.text(110, 90, "TRAINING: 1 FOOTMAN (12 S LEFT)", 3)
    panel(s, "ESC OR J:BACK TO THE MAP", "TAB:NEXT PAGE")
    return s


TOOLS = [("SHOVELS", 2, 2, 0, 0), ("HAMMERS", 1, 4, 0, 0), ("AXES", 4, 3, 1, 1),
         ("SAWS", 2, 2, 0, 0), ("PICKS", 4, 6, 0, 1), ("RODS", 1, 2, 0, 0),
         ("SCYTHES", 3, 2, 0, 0), ("CLEAVERS", 1, 1, 0, 0), ("PLIERS", 2, 3, 0, 0),
         ("STAFFS", 3, 2, 0, 0)]


def page_tools():
    s = Screen()
    tabs(s, "TOOLS")
    s.text(6, 14, "TOOL       FOR                       WANT   STORE  WAITING  MAKING", 2)
    uses = ["FORESTERS", "TOOLMAKERS", "WOODCUTTERS", "SAWMILLS", "QUARRIES AND MINES",
            "FISHERS", "FARMS", "BUTCHERS", "SMELTERS AND SMITHS", "FOOTMEN"]
    for i, (name, pri, st, wait, mk) in enumerate(TOOLS):
        y = 26 + i * 11
        sel = (i == 2)
        if sel:
            s.rect(4, y - 1, 312, 10, 2)
        icon = ICONS[16 + i] if i < 9 else STAFF
        s.icon(6, y, icon)
        s.text(26, y, name, 0 if sel else 1)
        s.text(70, y, uses[i], 0 if sel else 3)
        s.pips(174, y, pri, on=0 if sel else 2, off=0 if sel else 3)
        s.text(206, y, f"{st:2d}", 0 if sel else 1)
        s.text(234, y, f"{wait:2d}", 0 if sel else 1)
        s.text(270, y, f"{mk:2d}", 0 if sel else 1)
    panel(s, "UP/DOWN:PICK  LEFT/RIGHT:LESS/MORE", "ESC OR T:BACK TO THE MAP  TAB:NEXT PAGE")
    return s


RANKS = [("MILITIA", "NOW", "A SPARE TOOL", 10, 1, 2), ("FOOTMAN", "20S", "STAFF", 25, 2, 3),
         ("MAN-AT-ARMS", "50S", "SWORD", 50, 3, 2), ("KNIGHT", "1M20", "SWORD SHIELD", 75, 4, 1),
         ("PALADIN", "2M", "SWORD SHIELD HELM", 100, 2, 0)]


def page_soldiers():
    s = Screen()
    tabs(s, "MILITARY")
    s.text(6, 14, "RANK          USES                      PRIORITY      TO MAKE", 2)
    for i, (name, t, uses, hp, pri, n) in enumerate(RANKS):
        y = 28 + i * 14
        sel = (i == 1)
        if sel:
            s.rect(4, y - 2, 312, 12, 2)
        pen = 0 if sel else 1
        s.text(6, y, name, pen)
        s.text(62, y, uses, 0 if sel else 3)
        s.pips(166, y, pri, on=0 if sel else 2, off=0 if sel else 3)
        s.text(222, y, f"< {n:2d} >", pen)
    s.text(6, 104, "TRAINING GROUNDS", 2)
    s.text(6, 116, "1: TRAINING A FOOTMAN - 12 S LEFT", 1)
    s.text(6, 126, "2: WAITING FOR A SWORD", 3)
    panel(s, "UP/DOWN:PICK  LEFT/RIGHT:PRIORITY  ,/.:FEWER/MORE",
          "ESC OR K:BACK TO THE MAP  TAB:NEXT PAGE")
    return s


def to_img(s, sx=3, sy=3):
    im = Image.new("RGB", (W, H))
    im.putdata([INKS[c] for row in s.px for c in row])
    return im.resize((W * sx, H * sy), Image.NEAREST)


def main():
    pages = [("GOODS", page_goods()), ("BUILD", page_build()), ("JOBS", page_jobs()),
             ("TOOLS", page_tools()), ("MILITARY", page_soldiers())]
    imgs = [(n, to_img(s)) for n, s in pages]
    w, h = imgs[0][1].size
    out = Image.new("RGB", (w * 2 + 30, (h + 30) * 3 + 10), (24, 24, 24))
    d = ImageDraw.Draw(out)
    for k, (n, im) in enumerate(imgs):
        x, y = 10 + (k % 2) * (w + 10), 10 + (k // 2) * (h + 30)
        d.text((x, y), n, fill=(230, 230, 230))
        out.paste(im, (x, y + 16))
    path = os.path.join(HERE, "..", "mockups", "20_pages.png")
    out.save(path)
    print(path)


if __name__ == "__main__":
    main()
