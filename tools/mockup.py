"""Render CPC Mode 0 screen mockups (160x200, 16 inks) to PNG.

Everything is drawn into a 160x200 grid of ink numbers using only the game's
16-ink palette, then scaled with the CPC's wide-pixel aspect (each Mode 0
pixel = 2:1). Text uses the real CPC font from the OS ROM.
"""
import os
import random
import sys

from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gen  # noqa: E402
from gen import parse, blank, TW, TH  # noqa: E402

W, H = 160, 200
ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
OUTDIR = os.path.join(ROOT, "mockups")
ROM = r"D:\Win APE\ROM\OS464.ROM"

with open(ROM, "rb") as f:
    FONT = f.read()[0x3800:0x4000]


SPLIT = 160                      # first scanline of the Mode 1 panel
HUD_PALETTE = gen.PANEL_PALETTE
# Mode 0 ink -> nearest panel ink (0 black, 1 white, 2 yellow, 3 red)
HUD_REMAP = {0: 0, 1: 3, 2: 3, 3: 2, 4: 3, 5: 1, 6: 1, 7: 3, 8: 2, 9: 3, 10: 2, 11: 1, 12: 1, 13: 2, 14: 3, 15: 2}


class Screen:
    def __init__(self):
        self.px = [[0] * W for _ in range(H)]
        self.hud = [[0] * 320 for _ in range(H - SPLIT)]

    def put(self, x, y, ink):
        if 0 <= x < W and 0 <= y < H and ink is not None:
            self.px[y][x] = ink

    def sprite(self, g, x, y):
        for j, row in enumerate(g):
            for i, ink in enumerate(row):
                self.put(x + i, y + j, ink)

    def rect(self, x, y, w, h, ink):
        for j in range(h):
            for i in range(w):
                self.put(x + i, y + j, ink)

    def tile(self, tx, ty, idx, oy=0):
        self.sprite(gen.TILES[idx], tx * TW, oy + ty * TH)

    def text(self, col, row_px, s, pen=12, paper=0):
        for n, ch in enumerate(s):
            glyph = FONT[ord(ch) * 8: ord(ch) * 8 + 8]
            for y, bits in enumerate(glyph):
                for x in range(8):
                    self.put((col + n) * 8 + x, row_px + y, pen if bits & (0x80 >> x) else paper)

    # ---- Mode 1 panel (lines SPLIT..199): 320 px wide, inks 0-3 from HUD_PALETTE
    def hput(self, x, y, ink):
        if 0 <= x < 320 and 0 <= y < H - SPLIT and ink is not None:
            self.hud[y][x] = ink

    def htext(self, col, row, s, pen=1, paper=0):
        for n, ch in enumerate(s):
            glyph = FONT[ord(ch) * 8: ord(ch) * 8 + 8]
            for y, bits in enumerate(glyph):
                for x in range(8):
                    self.hput((col + n) * 8 + x, row * 8 + y, pen if bits & (0x80 >> x) else paper)

    def hicon(self, g, x, y, frame=None):
        """Draw Mode 0 art in the Mode 1 panel: each wide pixel -> 2 Mode 1 pixels, inks remapped."""
        for j, row in enumerate(g):
            for i, ink in enumerate(row):
                if ink is not None:
                    c = HUD_REMAP[ink]
                    self.hput(x + 2 * i, y + j, c)
                    self.hput(x + 2 * i + 1, y + j, c)

    def hrect(self, x, y, w, h, ink):
        for j in range(h):
            for i in range(w):
                self.hput(x + i, y + j, ink)

    def save(self, name, border=0):
        img = Image.new("RGB", (320, H))
        rgb0 = [gen.CPC_RGB[c] for c in gen.PALETTE]
        rgb1 = [gen.CPC_RGB[c] for c in HUD_PALETTE]
        data = []
        for y in range(H):
            if y < SPLIT:
                for c in self.px[y]:
                    data += [rgb0[c], rgb0[c]]          # Mode 0 pixel = 2 Mode 1 pixels wide
            else:
                data += [rgb1[c] for c in self.hud[y - SPLIT]]
        img.putdata(data)
        img = img.resize((320 * 3, H * 3), Image.NEAREST)
        bw, bh = 48, 36
        framed = Image.new("RGB", (img.width + 2 * bw, img.height + 2 * bh), gen.CPC_RGB[gen.PALETTE[border]])
        framed.paste(img, (bw, bh))
        os.makedirs(OUTDIR, exist_ok=True)
        path = os.path.join(OUTDIR, name)
        framed.save(path)
        print(path)


from art import *  # noqa: E402,F401,F403


# ------------------------------------------------------------- scenes -------
SCENE = [  # 20 x 11 tiles: '.' grass ',' meadow T/C trees R rock M mountain S sand W water
    "MMMMMMM.CTCTC.CTCT..",
    "MMMMMR..TCTCT..TCC.,",
    "MMMRR....CT.....C...",
    "MRR,..........,.....",
    "R.,.................",
    "..........,.........",
    ".,..................",
    "................SSSS",
    "...,..........SSWWWW",
    ".............SWWWWWW",
    "..,..........SWWWWWW",
]
CODE = {".": gen.GRASS, ",": gen.MEADOW, "T": gen.TREE_T, "C": gen.CONIFER_T, "R": gen.STONE,
        "M": gen.MOUNTAIN_T, "S": gen.SAND, "W": gen.WATER}


PLACED = [("HQ", 8, 4), ("WOODCUTTER", 13, 2), ("QUARRY", 4, 3), ("SAWMILL", 13, 6), ("FISHER", 10, 7)]
ROADS = [
    [(9, 6), (11, 4), (14, 4)],          # HQ -> woodcutter
    [(9, 6), (6, 6), (5, 5)],            # HQ -> quarry
    [(9, 6), (12, 6), (12, 8), (14, 8)], # HQ -> sawmill
    [(12, 8), (12, 9), (11, 9)],         # junction -> fisher
]
FLAGS = [(9, 6), (14, 4), (5, 5), (14, 8), (11, 9), (12, 8), (11, 4)]
WALKERS = [((12.5, 4), "log"), ((7, 6), "stone"), ((10.5, 6), "plank"), ((11.6, 9), "fish"), ((13.3, 8), None)]
VIEW_ROWS = SPLIT // TH   # 10 tile rows above the panel


def centre(tx, ty):
    return int(tx * TW + TW // 2), int(ty * TH + TH // 2)


def draw_settlement(s):
    r = random.Random(7)
    for ty, row in enumerate(SCENE[:VIEW_ROWS]):
        for tx, ch in enumerate(row):
            t = CODE[ch]
            if t == gen.GRASS and r.random() < 0.45:
                t = gen.GRASS2
            s.tile(tx, ty, t)
    for road in ROADS:
        for (a, b) in zip(road, road[1:]):
            (x0, y0), (x1, y1) = centre(*a), centre(*b)
            n = max(abs(x1 - x0) * 2, abs(y1 - y0))
            for i in range(n + 1):
                x = round(x0 + (x1 - x0) * i / n)
                y = round(y0 + (y1 - y0) * i / n)
                for dy in (-1, 0, 1):
                    for dx in (0, 1):
                        s.put(x + dx - 1, y + dy, 9 if r.random() < 0.12 else 7)
    for name, tx, ty in PLACED:
        s.sprite(BUILDINGS[name], tx * TW, ty * TH)
    for f in FLAGS:
        x, y = centre(*f)
        s.sprite(FLAG, x, y - 5)
    for (tx, ty), item in WALKERS:
        x, y = int(tx * TW + 2), int(ty * TH + 8)
        s.sprite(CARRIER, x, y - 7)
        if item:
            s.sprite(ITEMS[item], x, y - 9)
    # keep the map strictly above the split
    for y in range(SPLIT, H):
        s.px[y] = [0] * W


def panel_frame(s):
    s.hrect(0, 0, 320, 1, 3)
    s.hrect(0, 1, 320, 1, 2)
    s.hrect(0, 2, 320, 1, 3)


ROWS = [4, 13, 22, 31]   # panel text rows (scanline offsets inside the panel)


def htext_y(s, col, y, txt, pen=1):
    for n, ch in enumerate(txt):
        glyph = FONT[ord(ch) * 8: ord(ch) * 8 + 8]
        for j, bits in enumerate(glyph):
            for x in range(8):
                s.hput((col + n) * 8 + x, y + j, pen if bits & (0x80 >> x) else 0)


def screen_terrain():
    s = Screen()
    m = gen.gen_map()
    camx, camy = 32, 30
    for ty in range(VIEW_ROWS):
        for tx in range(20):
            s.tile(tx, ty, m[camy + ty][camx + tx])
    cx, cy = 5, 6
    s.sprite(CURSOR, cx * TW, cy * TH)
    name = gen.TILE_NAMES[m[camy + cy][camx + cx]]
    panel_frame(s)
    htext_y(s, 0, ROWS[0], f"X:{camx + cx:02}  Y:{camy + cy:02}", 1)
    htext_y(s, 14, ROWS[0], name, 2)
    htext_y(s, 0, ROWS[1], "CAN BUILD HERE: LARGE BUILDING", 1)
    htext_y(s, 0, ROWS[3], "B:BUILD  R:ROAD  D:DEMOLISH  S:STOCK", 3)
    s.save("1_terrain.png")


def screen_settlement():
    s = Screen()
    draw_settlement(s)
    s.sprite(CURSOR, 14 * TW, 4 * TH)
    panel_frame(s)
    stock = [("log", 12), ("plank", 6), ("stone", 9), ("fish", 4),
             ("grain", 3), ("bread", 2), ("ore", 0), ("tool", 5)]
    for i, (icon, n) in enumerate(stock):
        x = i * 40
        s.hicon(ICONS[icon], x, ROWS[0])
        htext_y(s, i * 5 + 2, ROWS[0], f"{n:>2}", 1)
    htext_y(s, 0, ROWS[1], "SETTLERS 18   CARRIERS 6/12    DAY 3", 1)
    htext_y(s, 0, ROWS[2], "WOODCUTTER: TREE FELLED - LOG READY", 2)
    htext_y(s, 0, ROWS[3], "B:BUILD  R:ROAD  D:DEMOLISH  S:STOCK", 3)
    s.save("2_settlement.png")


def screen_build():
    s = Screen()
    draw_settlement(s)
    for tx, ty in [(16, 3), (18, 3), (2, 7), (5, 8), (7, 8), (17, 1), (18, 6)]:
        x, y = centre(tx, ty)
        s.sprite(MARKER, x - 2, y - 2)
    site = (16, 4)
    s.sprite(BUILDINGS["SAWMILL"], site[0] * TW, site[1] * TH)
    s.sprite(CURSOR2, site[0] * TW, site[1] * TH)
    panel_frame(s)
    labels = ["WOOD", "SAW", "STONE", "FISH"]
    for i, name in enumerate(["WOODCUTTER", "SAWMILL", "QUARRY", "FISHER"]):
        x = 8 + i * 48
        s.hicon(BUILDINGS[name][14:30], x, 5)
        if name == "SAWMILL":
            s.hrect(x - 3, 4, 38, 1, 1)
            s.hrect(x - 3, 21, 38, 1, 1)
            s.hrect(x - 3, 4, 1, 18, 1)
            s.hrect(x + 34, 4, 1, 18, 1)
        htext_y(s, 1 + i * 6, ROWS[2] + 1, labels[i], 2 if name == "SAWMILL" else 1)
    htext_y(s, 26, ROWS[0], "SAWMILL", 2)
    htext_y(s, 26, ROWS[1], "COST:", 1)
    s.hicon(ICONS["log"], 31 * 8, ROWS[1])
    htext_y(s, 33, ROWS[1], "2", 1)
    s.hicon(ICONS["stone"], 35 * 8, ROWS[1])
    htext_y(s, 37, ROWS[1], "1", 1)
    htext_y(s, 26, ROWS[2] + 1, "LOGS -> PLANKS", 1)
    htext_y(s, 0, ROWS[3], "FIRE:PLACE  ESC:CANCEL  LEFT/RIGHT:PICK", 3)
    s.save("3_build_menu.png")


if __name__ == "__main__":
    screen_terrain()
    screen_settlement()
    screen_build()
