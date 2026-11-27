"""Mockup: the military.
  1. Three looks for the TRAINING GROUND (on the map, and as its BUILD card).
  2. The five ranks as little soldiers.
  3. The MILITARY page (Mode 0) with the detail panel underneath, for a
     picked rank and for a picked training ground.
Writes mockups/23_military.png."""
import os
import sys

from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import gen  # noqa: E402
from gen import parse, blank, stamp  # noqa: E402
from art import hut, _stone_box  # noqa: E402
from mockup_pages import ICONS, GOODS  # noqa: E402
import mockup_pages_m0 as m0  # noqa: E402
from mockup_pages_m0 import (Screen, tabs, BLACK, BGREEN, OLIVE, PALE, DRED, ORANGE, GREY,  # noqa: E402
                             WHITE, RED, YELLOW, BBLUE, SKY)
from mockup_panel_full import detail_panel, panel_img, top_img_page, compose  # noqa: E402

ROOT = os.path.join(HERE, "..")


# --------------------------------------------------------------- training ground
def dummy(g, x, y):
    """A straw practice dummy: post, cross-arm, straw body, red target."""
    for j in range(y, y + 9):
        g[j][x] = 9
    for i in range(x - 2, x + 3):
        if 0 <= i < 16:
            g[y + 2][i] = 9
    for j in range(y, y + 5):
        for i in (x - 1, x, x + 1):
            if i < 16 and g[j][i] != 9 or j != y + 2:
                g[j][i] = 15
    g[y + 3][x] = 14
    g[y - 1][x] = 15


def fence_row(g, y, x0, x1):
    for x in range(x0, x1 + 1):
        g[y][x] = 9
        if x % 3 == 0:
            g[y - 1][x] = g[y + 1][x] = 9


def tg_barracks():
    """A: a timber barracks with a red roof and a straw dummy by the door."""
    g = hut(14)
    for y in range(20, 30):                      # shorter: room for the dummy
        g[y][13] = 8
    dummy(g, 13, 21)
    for x in range(4, 6):                        # crossed staves on the wall
        pass
    g[21][10] = g[22][11] = g[23][10] = 7
    g[21][11] = g[23][11] = 7
    return g


def tg_yard():
    """B: an open fenced yard - a striped tent, a dummy and a weapon rack."""
    g = blank(16, 32)
    for i in range(8):                           # tent, y 14..21
        y = 14 + i
        for x in range(4 - i // 2, 5 + i // 2 + 1):
            if 0 <= x < 16:
                g[y][x] = 14 if (x // 2) % 2 else 12
        g[y][max(0, 4 - i // 2)] = 0
        g[y][min(15, 5 + i // 2)] = 0
    g[13][4] = g[13][5] = 0
    g[12][5] = 0
    g[11][5] = g[11][6] = 14                     # pennant on the tent
    for y in range(18, 22):
        g[y][4] = g[y][5] = 0                    # the tent's opening
    dummy(g, 12, 16)
    for x in (8, 10):                            # rack of staves
        for y in range(23, 28):
            g[y][x] = 7
    for x in range(7, 12):
        g[24][x] = 9
    fence_row(g, 29, 0, 15)
    return g


def tg_hall():
    """C: a stone hall with crossed swords over the door and a dummy."""
    g = blank(16, 32)
    _stone_box(g, 0, 17, 12, 13)
    for x in range(0, 12):                       # red tiled roof
        for y in range(14, 17):
            if 1 + (16 - y) <= x <= 10 - (16 - y):
                g[y][x] = 14
        g[17][x] = 0
    for y in range(24, 29):                      # door
        g[y][5] = g[y][6] = 9
    g[23][5] = g[23][6] = 0
    for k in range(4):                           # crossed swords over the door
        g[19 + k][4 + k] = 12
        g[19 + k][7 - k] = 12
    g[20][3] = g[20][8] = 15
    dummy(g, 13, 20)
    return g


TRAINING = [("A: TIMBER BARRACKS", tg_barracks()), ("B: OPEN YARD + TENT", tg_yard()),
            ("C: STONE HALL", tg_hall())]


def on_grass(art, seed):
    return stamp(gen.grass(seed, 16, 32), art)


def grid_img(g, scale):
    h, w = len(g), len(g[0])
    im = Image.new("RGB", (w * 2, h))           # Mode 0 pixels are 2 wide
    im.putdata([gen.CPC_RGB[gen.PALETTE[c if c is not None else 0]] for row in g for c in row
                for _ in range(2)])
    return im.resize((w * 2 * scale, h * scale), Image.NEAREST)


# --------------------------------------------------------------- ranks
#            helm/head   face   arm item
RANK_ART = {
    "MILITIA": ["..9.", ".99.", ".dd9", ".dd9", "5559", "d559", ".55.", ".44.", "4..4", "0..0"],
    "FOOTMAN": ["...7", ".997", ".dd7", ".dd7", "5557", "d557", ".557", ".44.", "4..4", "0..0"],
    "MAN-AT-ARMS": ["..b.", ".bb.", ".ddc", ".ddc", "555c", "d55.", ".55.", ".44.", "4..4", "0..0"],
    "KNIGHT": ["..b.", ".bb.", ".ddc", ".ddc", "e55c", "ef5.", "e55.", ".44.", "4..4", "0..0"],
    "PALADIN": ["f.c.", ".cc.", ".ccc", ".ddc", "e55c", "ef5.", "e55.", ".44.", "4..4", "0..0"],
}
RANKS = list(RANK_ART)
# what each rank needs, as goods-icon indexes (GOODS list)
TOOL, STAFF, SWORD, SHIELD, HELM = GOODS.index("HAMMERS"), 25, 12, 13, 26
NEEDS = {"MILITIA": [TOOL], "FOOTMAN": [STAFF], "MAN-AT-ARMS": [SWORD],
         "KNIGHT": [SWORD, SHIELD], "PALADIN": [SWORD, SHIELD, HELM]}
ICON_COL = {TOOL: (WHITE, YELLOW, ORANGE), STAFF: (WHITE, PALE, OLIVE), SWORD: (WHITE, GREY, GREY),
            SHIELD: (WHITE, RED, YELLOW), HELM: (WHITE, GREY, SKY)}
#        priority, to make, have (at HQ / in buildings)
STATE = {"MILITIA": (1, 2, 4), "FOOTMAN": (3, 3, 2), "MAN-AT-ARMS": (4, 2, 3),
         "KNIGHT": (2, 1, 1), "PALADIN": (0, 0, 0)}


def page_military(sel):
    s = Screen()
    tabs(s, "MILITARY")
    for x, word in ((3, "RANK"), (57, "NEEDS"), (88, "PRIORITY"), (128, "MAKE")):
        s.text(x, 13, word, YELLOW)
    for i, name in enumerate(RANKS):
        y = 25 + i * 13
        if sel == i:
            s.rect(1, y - 3, 158, 13, BBLUE)
        s.sprite(3, y - 2, parse(RANK_ART[name]))
        s.text(9, y, name, WHITE)
        for k, g in enumerate(NEEDS[name]):
            s.icon(57 + k * 9, y, ICONS[g], ICON_COL[g])
        pri, make, have = STATE[name]
        s.pips(94, y, pri)
        s.text(132, y, f"{make:2d}", WHITE if make else GREY)
    s.rect(1, 89, 158, 1, ORANGE)
    s.text(3, 92, "TRAINING GROUNDS", YELLOW)
    rows = [("1  FOOTMAN    TRAINING", WHITE), ("2  KNIGHT     WAITING FOR A SHIELD", RED),
            ("3  -          IDLE", GREY)]
    for k, (t, ink) in enumerate(rows):
        y = 103 + k * 10
        if sel == 5 + k:
            s.rect(1, y - 2, 158, 11, BBLUE)
        s.sprite(3, y - 2, parse(RANK_ART["FOOTMAN"])) if k == 0 else None
        s.text(9, y, t, ink)
    s.text(3, 134, "MILITIA ARE MADE AT ONCE AT THE HQ", GREY)
    return s


# --------------------------------------------------------------- sheet
def main():
    W = 980
    out = Image.new("RGB", (W, 2200), (24, 24, 24))
    d = ImageDraw.Draw(out)
    y = 10
    d.text((10, y), "1. TRAINING GROUND - three looks (on grass at 6x, and as a BUILD page card)",
           fill=(230, 230, 230))
    y += 20
    for k, (title, art) in enumerate(TRAINING):
        x = 10 + k * 320
        d.text((x, y), title, fill=(230, 230, 230))
        out.paste(grid_img(on_grass(art, 330 + k), 6), (x, y + 16))
        card = Screen()                          # the BUILD card at the page's 6x/3x scale
        card.rect(0, 0, 60, 20, BLACK)
        card.building(1, 1, art)
        card.text(19, 2, "TRAININ", WHITE)
        card.text(19, 11, "3P 2S", ORANGE)
        cim = Image.new("RGB", (60, 20))
        cim.putdata([gen.CPC_RGB[gen.PALETTE[c]] for row in card.px[:20] for c in row[:60]])
        out.paste(cim.resize((360, 60), Image.NEAREST), (x, y + 16 + 200))
    y += 16 + 200 + 60 + 20
    d.text((10, y), "2. THE RANKS (8x): MILITIA, FOOTMAN, MAN-AT-ARMS, KNIGHT, PALADIN",
           fill=(230, 230, 230))
    y += 18
    for k, name in enumerate(RANKS):
        g = blank(6, 12)
        g = [[2] * 6 for _ in range(12)]
        stamp(g, parse(RANK_ART[name]), 1, 1)
        out.paste(grid_img(g, 8), (10 + k * 130, y))
        d.text((10 + k * 130, y + 100), name, fill=(230, 230, 230))
    y += 130
    shots = [
        ("3. MILITARY page, FOOTMAN picked: details underneath", page_military(1), [
            "FOOTMAN  -  PRIORITY 3, 3 TO MAKE",
            "NEEDS: A SETTLER AND A STAFF  (2 STAFFS IN THE STORE)",
            "YOU HAVE: 1 AT THE HQ, 1 GUARDING",
            "TRAINED AT A TRAINING GROUND, ONE SOLDIER AT A TIME"],
         "UP/DOWN:PICK  LEFT/RIGHT:PRIORITY  < >:HOW MANY  TAB:NEXT  ESC:MAP"),
        ("4. MILITARY page, training ground 2 picked", page_military(6), [
            "TRAINING GROUND 2  -  TRAINING A KNIGHT",
            "WAITING FOR A SHIELD (NONE IN THE STORE)",
            "HAS: A SETTLER AND A SWORD",
            "AT X:41 Y:27"],
         "UP/DOWN:PICK   FIRE:GO TO IT ON THE MAP   TAB:NEXT   ESC:MAP"),
    ]
    for title, scr, lines, keys in shots:
        d.text((10, y), title, fill=(230, 230, 230))
        out.paste(compose(top_img_page(scr), panel_img(detail_panel(lines, keys))), (10, y + 16))
        y += 16 + 600 + 20
    out = out.crop((0, 0, W, y))
    path = os.path.join(ROOT, "mockups", "23_military.png")
    out.save(path)
    print(path)


if __name__ == "__main__":
    main()
