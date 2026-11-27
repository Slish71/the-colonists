"""Mockups for the panel redesign: a Mode 0 sidebar (stock / build pages)
versus a taller tabbed Mode 1 bottom panel. Output: mockups/7_*.png"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import mockup  # noqa: E402
from mockup import Screen, draw_settlement, htext_y, panel_frame  # noqa: E402
from art import ICONS, BUILDINGS, CURSOR, parse  # noqa: E402

# --- the 16 goods of the planned economy --------------------------------
ICONS.update({
    "flour": parse(["..9.9...", "...9....", ".cccccc.", "cccccccc", "ccc88ccc", "cccccccc", ".cccccc.", "........"]),
    "coal": parse(["........", "..bbb...", ".b000b..", "b0b000bb", "b000b00b", ".bbbbbb.", "........", "........"]),
    "meat": parse(["........", "..eeee..", ".eeddee.", "eeddddec", "eeeeeecc", ".eeee.c.", "........", "........"]),
    "water": parse(["........", ".b....b.", ".bbbbbb.", ".b5555b.", ".b5655b.", ".b5555b.", "..bbbb..", "........"]),
    "goldore": parse(["........", "..000...", ".0bfb0..", "0bfb9b0.", "0bbbfb0.", ".00000..", "........", "........"]),
    "ironbar": parse(["........", "........", "..ccccc.", ".bbbbbbb", "bbbbbbb.", ".00000..", "........", "........"]),
    "goldbar": parse(["........", "........", "..fffff.", ".8888888", "8888888.", ".99999..", "........", "........"]),
    "sword": parse(["......cc", ".....cb.", "....cb..", "9..cb...", ".9cb....", "..9.....", ".9.9....", "9......."]),
})
GOODS = [("log", 14), ("plank", 6), ("stone", 9), ("fish", 4), ("meat", 2), ("grain", 3),
         ("flour", 1), ("bread", 2), ("water", 5), ("coal", 7), ("ore", 3), ("goldore", 1),
         ("ironbar", 2), ("goldbar", 0), ("tool", 5), ("sword", 0)]
NAMES = {"log": "LOGS", "plank": "PLANKS", "stone": "STONE", "fish": "FISH", "meat": "MEAT",
         "grain": "GRAIN", "flour": "FLOUR", "bread": "BREAD", "water": "WATER", "coal": "COAL",
         "ore": "IRON ORE", "goldore": "GOLD ORE", "ironbar": "IRON BARS", "goldbar": "GOLD BARS",
         "tool": "TOOLS", "sword": "WEAPONS"}

SX = 128          # sidebar starts here (map is 16 tiles wide)
BG, EDGE = 0, 9   # sidebar paper and frame inks


def sidebar_frame(s, title):
    s.rect(SX, 0, 32, 160, BG)
    s.rect(SX, 0, 1, 160, EDGE)
    s.rect(SX + 1, 0, 1, 160, 10)
    s.text(SX // 8, 1, title, pen=15)


def screen_sidebar_stock():
    s = Screen()
    draw_settlement(s)
    s.sprite(CURSOR, 13 * 8, 6 * 16)
    sidebar_frame(s, "")
    sel = 4                                     # meat, picked with up/down
    for i, (g, n) in enumerate(GOODS):
        y = 2 + i * 9 + (1 if i >= 8 else 0)
        if i == sel:
            s.rect(SX + 2, y - 1, 30, 9, 13)
        s.sprite(ICONS[g], SX + 3, y)
        s.text(SX // 8 + 2, y, f"{n:>2}", pen=0 if i == sel else (12 if n else 11),
               paper=13 if i == sel else BG)
    panel_frame(s)
    htext_y(s, 0, 4, "MEAT     IN STORE 2   ON ROADS 1", 2)
    htext_y(s, 0, 13, "FROM BUTCHER  -> MINES (FOOD)", 1)
    htext_y(s, 0, 22, "WOODCUTTER: TREE FELLED", 1)
    htext_y(s, 0, 31, "TAB:", 3)
    htext_y(s, 4, 31, "GOODS", 2)
    htext_y(s, 10, 31, "BUILD  WORKERS  MAP", 1)
    s.save("7a_sidebar_goods.png")


BUILD_LIST = [("1", "WOODCUTTER"), ("2", "FORESTER"), ("3", "SAWMILL"), ("4", "QUARRY"),
              ("5", "FISHER"), ("6", "FARM"), ("7", "MILL"), ("8", "BAKERY"), ("9", "MINE")]


def screen_sidebar_build():
    s = Screen()
    draw_settlement(s)
    sidebar_frame(s, "")
    sel = 2
    for i, (key, name) in enumerate(BUILD_LIST):
        y = 3 + i * 17
        if i == sel:
            s.rect(SX + 2, y - 1, 30, 17, 13)
        art = BUILDINGS[name][14:30]
        s.sprite(art, SX + 15, y)
        glyph = mockup.FONT[ord(key) * 8: ord(key) * 8 + 8]
        for yy, bits in enumerate(glyph):
            for xx in range(0, 8, 2):
                if bits & (0xC0 >> xx):
                    s.put(SX + 5 + xx // 2, y + 4 + yy, 0 if i == sel else 15)
    # where it can go: ghost of the sawmill at the cursor
    s.sprite(BUILDINGS["SAWMILL"], 1 * 8, 6 * 16)
    s.sprite(mockup.CURSOR2, 1 * 8, 6 * 16)
    panel_frame(s)
    htext_y(s, 0, 4, "SAWMILL      COST:", 2)
    s.hicon(ICONS["plank"], 19 * 8, 4)
    htext_y(s, 21, 4, "3", 1)
    s.hicon(ICONS["stone"], 23 * 8, 4)
    htext_y(s, 25, 4, "2", 1)
    htext_y(s, 0, 13, "TURNS LOGS INTO PLANKS", 1)
    htext_y(s, 0, 22, "PLACE IT: NEEDS 2X2 FLAT GROUND", 1)
    htext_y(s, 0, 31, "UP/DOWN:PICK  FIRE:PLACE  ESC:BACK", 3)
    s.save("7b_sidebar_build.png")


def screen_tall_panel():
    """Option B: full-width map, 6-row Mode 1 panel with tabs."""
    old = mockup.SPLIT
    mockup.SPLIT = 144
    s = Screen()
    draw_settlement(s)
    for y in range(144, 200):
        s.px[y] = [0] * 160
    s.sprite(CURSOR, 13 * 8, 6 * 16)
    panel_frame(s)
    htext_y(s, 0, 4, "X:23 Y:30   WOODCUTTER", 1)
    for i, (g, n) in enumerate(GOODS):
        col, row = (i % 8) * 5, i // 8
        s.hicon(ICONS[g], col * 8, 14 + row * 10)
        htext_y(s, col + 2, 14 + row * 10, f"{n:02}", 2 if n else 3)
    htext_y(s, 0, 36, "WOODCUTTER: TREE FELLED", 1)
    htext_y(s, 0, 46, "TAB:", 3)
    htext_y(s, 4, 46, "GOODS", 2)
    htext_y(s, 10, 46, "BUILD  WORKERS  MAP", 1)
    s.save("7c_tall_panel_goods.png")
    mockup.SPLIT = old


if __name__ == "__main__":
    screen_sidebar_stock()
    screen_sidebar_build()
    screen_tall_panel()
