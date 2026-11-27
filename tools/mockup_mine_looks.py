"""Mockup: ways to tell the four mines apart (coal, iron, gold, stone).
Only the bottom half (rows 16-31) changes, so the shared turning-wheel top
tiles (T_MINE_B) still fit every mine and no tile memory is needed.
Writes mockups/33_mine_looks.png."""
import os
import sys

from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import gen  # noqa: E402
from gen import mountain, stamp, TH  # noqa: E402
from art import mine  # noqa: E402

ORES = ["coal", "iron", "gold", "stone"]
# heap ink, glint ink: coal black, iron rust, gold yellow, stone white
ORE_INK = {"coal": (0, 11), "iron": (10, 14), "gold": (15, 12), "stone": (12, 11)}
FRAME = {"coal": 9, "iron": 10, "gold": 15, "stone": 12}     # option B frame inks


def big_heap(g, ore):
    heap, glint = ORE_INK[ore]
    pts = [(12, 26), (13, 26), (12, 27), (13, 27), (14, 27), (12, 28), (13, 28), (14, 28),
           (15, 28), (12, 29), (13, 29), (14, 29), (15, 29), (13, 25)]
    for x, y in pts:
        g[y][x] = heap
    g[26][13] = g[28][14] = glint
    g[27][12] = glint


def cart(g, ore):
    """A small cart of ore in the doorway, on a rail."""
    heap, glint = ORE_INK[ore]
    for x in range(3, 13):
        g[30][x] = 11                           # rail
    for x in range(5, 11):
        for y in (26, 27, 28):
            g[y][x] = 11                        # cart body (iron grey)
        g[25][x] = heap                         # its load
        g[24][x] = heap if 6 <= x <= 9 else g[24][x]
    g[25][6] = g[24][8] = glint
    g[29][6] = g[29][9] = 0                     # wheels
    g[28][5] = g[28][10] = 7


def frame(g, ore):
    ink = FRAME[ore]
    for y in range(17, 30):
        g[y][3] = g[y][12] = ink
    for x in range(2, 14):
        g[16][x] = ink


def plate(g, ore):
    """A board over the door with a lump of the ore on it."""
    heap, glint = ORE_INK[ore]
    for y in range(18, 23):
        for x in range(5, 11):
            g[y][x] = 9 if y in (18, 22) or x in (5, 10) else 6
    for x, y in ((7, 19), (8, 19), (6, 20), (7, 20), (8, 20), (9, 20), (7, 21), (8, 21)):
        g[y][x] = heap
    g[19][7] = glint


def now(ore):
    return mine(ore)


def opt_a(ore):
    g = mine(ore)
    for y in range(26, 30):                     # clear the old heap
        for x in range(12, 16):
            if g[y][x] is not None and y >= 27:
                g[y][x] = None
    big_heap(g, ore)
    return g


def opt_b(ore):
    g = opt_a(ore)
    frame(g, ore)
    return g


def opt_c(ore):
    g = mine(ore)
    cart(g, ore)
    return g


def opt_d(ore):
    g = mine(ore)
    plate(g, ore)
    return g


OPTIONS = [("NOW: a small heap by the door", now),
           ("A: a bigger heap in the ore's colour (iron = orange)", opt_a),
           ("B: A + the door frame in the ore's colour", opt_b),
           ("C: a cart of ore in the doorway, on a rail", opt_c),
           ("D: a board over the door showing the ore", opt_d)]


def main():
    rock = [mountain(310 + i)[y % TH][:] for i in range(2) for y in range(TH)]
    rock = [r + r for r in rock]
    S = 6
    mw = 16 * S + 24
    rh = 32 * S // 2 + 34
    img = Image.new("RGB", (len(ORES) * mw + 20, len(OPTIONS) * rh + 30), (24, 24, 24))
    d = ImageDraw.Draw(img)
    for i, ore in enumerate(ORES):
        d.text((10 + i * mw + 30, 8), ore.upper() + " MINE", fill=(255, 220, 80))
    for n, (name, fn) in enumerate(OPTIONS):
        oy = 26 + n * rh
        d.text((10, oy), name, fill=(230, 230, 230))
        for i, ore in enumerate(ORES):
            g = stamp([r[:] for r in rock], fn(ore))
            ox = 10 + i * mw
            for y, row in enumerate(g):
                for x, c in enumerate(row):
                    rgb = gen.CPC_RGB[gen.PALETTE[c]]
                    x0, y0 = ox + x * S, oy + 14 + y * S // 2
                    d.rectangle([x0, y0, x0 + S - 1, y0 + S // 2 - 1], fill=rgb)
    path = os.path.join(HERE, "..", "mockups", "33_mine_looks.png")
    img.save(path)
    print(path)


if __name__ == "__main__":
    main()
