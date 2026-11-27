"""Mockup: where your land meets the rival's. Built from the game's own
tiles: your side blue (left), the rival red (right), border posts on both
sides of the frontier, an attack under way at the rival's guard hut, and
the panel when the cursor is on it. Writes mockups/17_rival.png."""
import os
import sys

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import gen  # noqa: E402
from gen import parse, OVL_INK, TW, TH  # noqa: E402
from art import paint_cloth, KNIGHT  # noqa: E402
from mockup_tools_page import Panel, INKS as PANEL_INKS, W as PW, H as PH  # noqa: E402

TILES, NAMES = gen.all_tiles()
VW, VH = 20, 9
GRASS, TREE_A, TREE_B, MOUNT = 0, 2, 3, 7
FRONTIER = 10                       # columns 0-9 yours, 10-19 the rival's

terrain = [[GRASS] * VW for _ in range(VH)]
for (x, y) in [(0, 0), (1, 0), (0, 1), (2, 1), (1, 2), (0, 3), (17, 0), (18, 0), (19, 1),
               (18, 2), (19, 3), (12, 7), (13, 8), (19, 6), (18, 7)]:
    terrain[y][x] = TREE_A if (x + y) % 2 else TREE_B
for (x, y) in [(6, 7), (7, 7), (6, 8), (7, 8), (8, 8)]:
    terrain[y][x] = MOUNT
objects = {}                        # (x, y) -> tile


def building(x, y, t):
    for i, (dx, dy) in enumerate(((0, 0), (1, 0), (0, 1), (1, 1))):
        objects[(x + dx, y + dy)] = t + i


def road(cells):
    for (x, y) in cells:
        m = 0
        for bit, (dx, dy) in ((1, (0, -1)), (2, (1, 0)), (4, (0, 1)), (8, (-1, 0))):
            if (x + dx, y + dy) in cells:
                m |= bit
        objects.setdefault((x, y), gen.T_ROAD + m)


flags = {}                          # (x, y) -> "YOU" / "RIVAL"
# your side: HQ, woodcutter, a guarded guard hut near the frontier
building(1, 4, gen.T_HQ)
building(4, 1, gen.T_WOODCUTTER)
building(7, 3, gen.T_GUARD)
road([(2, 6), (3, 6), (4, 6), (5, 6), (6, 6), (7, 6), (8, 6)])
road([(5, 3), (5, 4), (5, 5), (5, 6)])
for f in [(2, 6), (5, 3), (5, 6), (8, 5)]:
    flags[f] = "YOU"
road([(8, 5), (8, 6)])
# the rival: its HQ, a sawmill, a guard hut facing you
building(16, 4, gen.T_HQ)
building(13, 1, gen.T_SAWMILL)
building(11, 3, gen.T_GUARD)
road([(12, 5), (13, 5), (14, 5), (15, 5), (16, 5), (17, 5), (17, 6)])
road([(14, 3), (14, 4), (14, 5)])
for f in [(12, 5), (14, 3), (14, 5), (17, 6)]:
    flags[f] = "RIVAL"
for (x, y), side in flags.items():
    objects[(x, y)] = gen.T_FLAG + (objects.get((x, y), gen.T_ROAD) - gen.T_ROAD)


def tile_px(t):
    return TILES[t]


img = [[0] * (VW * TW) for _ in range(VH * TH)]


def put_tile(tx, ty, g):
    for y in range(TH):
        for x in range(TW):
            c = g[y][x]
            if c is not None and c != OVL_INK:
                img[ty * TH + y][tx * TW + x] = c


def stamp_grid(px, py, g):
    for y, row in enumerate(g):
        for x, c in enumerate(row):
            if c is not None and 0 <= py + y < len(img) and 0 <= px + x < len(img[0]):
                img[py + y][px + x] = c


for ty in range(VH):
    for tx in range(VW):
        put_tile(tx, ty, tile_px(terrain[ty][tx]))
        if (tx, ty) in objects:
            put_tile(tx, ty, tile_px(objects[(tx, ty)]))

# flag cloth: blue for you, red for the rival
for (x, y), side in flags.items():
    cl = [[None] * 4 for _ in range(3)]
    paint_cloth(cl, 0, 0, (x + y) % 3, side)
    stamp_grid(x * TW + 4, y * TH + 1, cl)
for (x, y), side in (((1, 4), "YOU"), ((16, 4), "RIVAL")):      # HQ flags
    cl = [[None] * 4 for _ in range(3)]
    paint_cloth(cl, 0, 0, 0, side)
    stamp_grid(x * TW + 4, y * TH, cl)
for (x, y), side in (((7, 3), "YOU"), ((11, 3), "RIVAL")):      # guard huts: guarded
    cl = [[None] * 4 for _ in range(3)]
    paint_cloth(cl, 0, 0, 1, side)
    stamp_grid((x + 1) * TW, y * TH + 8, cl)

# border posts: the last column of each side, facing the other
post = ["c555", "c555", "c555", "c...", "c...", "c...", "c...", "c...", "000."]
for ty in range(VH):
    for (tx, ink) in ((FRONTIER - 1, 5), (FRONTIER, 14)):
        if (tx, ty) in objects:
            continue
        g = parse([r.replace("5", format(ink, "x")) for r in post])
        stamp_grid(tx * TW + 3, ty * TH + 4, g)

# an attack: two of your knights at the rival hut's flag, one of theirs
red_knight = [[14 if c == 5 else c for c in row] for row in KNIGHT]
for (px, py, k) in ((12 * TW + 0, 5 * TH + 4, KNIGHT), (12 * TW + 5, 5 * TH + 4, red_knight),
                    (10 * TW + 2, 6 * TH + 3, KNIGHT)):
    stamp_grid(px, py, k)


def render_map(sx=7, sy=3.25):
    im = Image.new("RGB", (VW * TW, VH * TH))
    im.putdata([gen.CPC_RGB[gen.PALETTE[c]] for row in img for c in row])
    return im.resize((round(VW * TW * sx), round(VH * TH * sy)), Image.NEAREST)


def panel():
    p = Panel()
    for (y0, pen) in ((0, 2), (16, 1), (32, 3)):
        for x in (0, 219):
            p.rect(x, y0 + 1, 1, 13, pen)
        p.rect(0, y0, 3, 1, pen)
        p.rect(0, y0 + 14, 3, 1, pen)
        p.rect(217, y0, 3, 1, pen)
        p.rect(217, y0 + 14, 3, 1, pen)
    p.text(4, 0, "X:41 Y:33  RIVAL GUARD HUT (2 KNIGHTS)", 2)
    p.text(4, 8, "YOUR KNIGHTS IN REACH: 5", 2)
    p.text(4, 16, "2 OF YOUR KNIGHTS ARE ATTACKING!", 1)
    p.text(4, 32, "A:ATTACK  B:BUILD  F:FLAG  R:ROAD  D:DEMOLISH", 3)
    p.text(4, 40, "TAB:NEXT PAGE   < AND >:PICK GOODS", 3)
    p.rect(225, 8, 94, 1, 3)
    p.rect(225, 8, 1, 40, 3)
    p.rect(318, 8, 1, 40, 3)
    p.rect(225, 0, 24, 8, 3)
    p.text(227, 0, "GOODS", 1)
    for name, tx, w in (("BUILD", 249, 24), ("JOBS", 273, 20), ("TOOLS", 293, 24)):
        p.rect(tx, 2, w - 1, 6, 3)
        p.small(tx + 2, 2, name, 2)
    im = Image.new("RGB", (PW, PH))
    im.putdata([PANEL_INKS[c] for row in p.px for c in row])
    return im.resize((round(PW * 3.5), round(PH * 3.25)), Image.NEAREST)


def main():
    m = render_map()
    pn = panel()
    out = Image.new("RGB", (max(m.width, pn.width) + 20, m.height + pn.height + 40), (0, 0, 0))
    out.paste(m, (10, 10))
    out.paste(pn, (10, m.height + 30))
    path = os.path.join(HERE, "..", "mockups", "17_rival.png")
    out.save(path)
    print(path)


if __name__ == "__main__":
    main()
