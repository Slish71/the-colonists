"""Preview of milestone 6 (mountains, food chain, build menu) as a CPC screen."""
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gen  # noqa: E402
from mockup import Screen, BUILDINGS, FLAG, CARRIER, ITEMS, CURSOR, TW, TH  # noqa: E402
import art  # noqa: E402

SCENE = [  # 20 x 10
    "hhMMNMMMhh..TCT.CT..",
    "hMMNMMNMMh...TC.....",
    "hMNMMMMNMh..........",
    "hhMMNMMMhh....ffrr..",
    ".hhhhhhhh.....ffrr..",
    "................SSSS",
    "...............SWWWW",
    "..............SWWWWW",
    "..............SWWWWW",
    "...............SWWWW",
]
CODE = {".": gen.GRASS, ",": gen.MEADOW, "T": gen.TREE_T, "C": gen.CONIFER_T, "M": gen.MOUNTAIN_T,
        "N": gen.MOUNTAIN2_T, "h": gen.FOOTHILL_T, "S": gen.SAND, "W": gen.WATER, "f": gen.FIELD_T,
        "r": gen.RIPE_T}
PLACED = [("MINE", 3, 1), ("FARM", 12, 3), ("MILL", 8, 6), ("BAKERY", 4, 6), ("FISHER", 12, 6)]
ROADS = [[(4, 3), (4, 5), (5, 5)], [(5, 5), (9, 5)], [(9, 5), (13, 5)],
         [(5, 5), (5, 8)], [(9, 5), (9, 8)], [(13, 5), (13, 8)]]
FLAGS = [(4, 3), (5, 5), (9, 5), (13, 5), (5, 8), (9, 8), (13, 8)]
CARRIERS = [((4, 4.2), "coal"), ((7, 5), "flour"), ((11, 5), "grain"), ((5, 6.6), "bread"), ((13, 6.5), "fish")]
WORKERS = [((16, 3), art.FARM_DOWN), ((15, 7), art.FISH_UP)]


def centre(tx, ty):
    return int(tx * TW + TW // 2), int(ty * TH + TH // 2)


def main():
    s = Screen()
    r = random.Random(3)
    for ty, row in enumerate(SCENE):
        for tx, ch in enumerate(row):
            t = CODE[ch]
            if t == gen.GRASS and r.random() < 0.45:
                t = gen.GRASS2
            s.tile(tx, ty, t)
    for road in ROADS:
        for a, b in zip(road, road[1:]):
            (x0, y0), (x1, y1) = centre(*a), centre(*b)
            n = max(abs(x1 - x0) * 2, abs(y1 - y0))
            for i in range(n + 1):
                x = round(x0 + (x1 - x0) * i / n)
                y = round(y0 + (y1 - y0) * i / n)
                for dy in (-1, 0, 1):
                    for dx in (0, 1):
                        s.put(x + dx - 1, y + dy, 9 if r.random() < 0.12 else 7)
    for name, tx, ty in PLACED:
        if name == "MINE":
            g = gen.building_tiles(BUILDINGS["MINE"], 0, ground=[[None] * 16 for _ in range(32)])
            for i, (ox, oy) in enumerate(((0, 0), (8, 0), (0, 16), (8, 16))):
                s.sprite(g[i], tx * TW + ox, ty * TH + oy)
        else:
            s.sprite(BUILDINGS[name], tx * TW, ty * TH)
    for f in FLAGS:
        x, y = centre(*f)
        s.sprite(FLAG, x, y - 5)
    for (tx, ty), item in CARRIERS:
        x, y = int(tx * TW + 2), int(ty * TH + 8)
        s.sprite(CARRIER, x, y - 7)
        s.sprite(ITEMS[item], x, y - 9)
    for (tx, ty), spr in WORKERS:
        s.sprite(spr, int(tx * TW + 2), int(ty * TH + 2))
    s.sprite(CURSOR, 6 * TW, 1 * TH)
    for y in range(160, 200):
        s.px[y] = [0] * 160

    # panel: rows at lines 168, 176, 184, 192 (panel-relative 8, 16, 24, 32)
    s.htext(0, 1, "X:22  Y:37  MOUNTAIN", 1)
    s.htext(0, 2, "1:WOOD 2:SAW 3:FORESTER 4:QUARRY 5:FISH", 1)
    s.htext(0, 3, "6:FARM 7:MILL 8:BAKERY 9:MINE  ESC:BACK", 2)
    stock = [("LG", 12), ("PL", 6), ("ST", 4), ("FI", 3), ("GR", 2), ("FL", 1), ("BR", 2), ("CO", 5)]
    for i, (code, n) in enumerate(stock):
        s.htext(i * 5, 4, code, 3)
        s.htext(i * 5 + 2, 4, f"{n:02}", 2)
    s.save("6_food_chain.png")


if __name__ == "__main__":
    main()
