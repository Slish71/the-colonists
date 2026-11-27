"""Mockup: storage limits and the storehouse.

Writes mockups/15_storage.png: a storehouse on the map (from a real
screenshot), the GOODS page showing how full the store is (12/20, full
goods in orange), the woodcutter paused because logs are full, and a
close-up of the storehouse picture."""
import os
import sys

from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import gen  # noqa: E402
from gen import blank, grass, stamp  # noqa: E402
from art import STOCK_ICONS  # noqa: E402
from mockup_tools_page import Panel, INKS, W, H  # noqa: E402

ROOT = os.path.join(HERE, "..")


def storehouse():
    """A long plank barn with a grey roof, big braced double doors and a
    few barrels and crates beside it."""
    g = blank(16, 32)
    for i in range(8):                              # roof, y 10..17, grey slate
        y, x0, x1 = 10 + i, 7 - i, 8 + i
        for x in range(max(0, x0), min(15, x1) + 1):
            g[y][x] = 11 if (x + y) % 3 else 12
        if x0 >= 0:
            g[y][x0] = 0
        if x1 <= 15:
            g[y][x1] = 0
    for x in range(0, 16):
        g[18][x] = 0
    for y in range(18, 30):                         # plank walls
        for x in range(1, 15):
            g[y][x] = 8 if x % 3 else 7
        g[y][1] = g[y][14] = 0
    for x in range(1, 15):
        g[29][x] = 0
    for y in range(21, 29):                         # big double doors
        for x in range(4, 12):
            g[y][x] = 9
        g[y][7] = g[y][8] = 0
    for k in range(4):                              # cross braces
        g[21 + k * 2][4 + k] = g[21 + k * 2][11 - k] = 7
    for x in range(4, 12):
        g[20][x] = 0
    g[30][0] = g[30][1] = 9                         # a barrel and a crate outside
    g[29][0] = 9
    g[30][14] = g[30][15] = g[29][15] = 8
    g[11][7] = g[11][8] = 15                        # a gold sign under the ridge
    return g


def render_map_art(img, art, x0, y0, sx, sy):
    px = img.load()
    for y, row in enumerate(art):
        for x, ink in enumerate(row):
            if ink is None:
                continue
            rgb = gen.CPC_RGB[gen.PALETTE[ink]]
            for j in range(round(sy)):
                for i in range(round(sx)):
                    X, Y = round(x0 + x * sx) + i, round(y0 + y * sy) + j
                    if 0 <= X < img.width and 0 <= Y < img.height:
                        px[X, Y] = rgb


def brackets(p):
    for (y0, pen) in ((0, 2), (16, 1), (32, 3)):
        for x in (0, 219):
            p.rect(x, y0 + 1, 1, 13, pen)
        p.rect(0, y0, 3, 1, pen)
        p.rect(0, y0 + 14, 3, 1, pen)
        p.rect(217, y0, 3, 1, pen)
        p.rect(217, y0 + 14, 3, 1, pen)


def draw_panel():
    p = Panel()
    brackets(p)
    p.text(4, 0, "X:41 Y:30  WOODCUTTER (STORE FULL)", 2)
    p.text(4, 8, "LOGS: 20 OF 20 STORED", 2)
    p.text(4, 16, "THE STORE IS FULL OF LOGS - BUILD A STOREHOUSE", 1)
    p.text(4, 32, "B:BUILD  F:FLAG  R:ROAD  D:DEMOLISH  G:GEOLOGIST", 3)
    p.text(4, 40, "TAB:NEXT PAGE   < AND >:PICK GOODS", 3)
    # the box and tabs
    p.rect(225, 8, 94, 1, 3)
    p.rect(225, 8, 1, 40, 3)
    p.rect(318, 8, 1, 40, 3)
    p.rect(225, 0, 24, 8, 3)
    p.text(227, 0, "GOODS", 1)
    for name, tx, w in (("BUILD", 249, 24), ("JOBS", 273, 20), ("TOOLS", 293, 24)):
        p.rect(tx, 2, w - 1, 6, 3)
        p.small(tx + 2, 2, name, 2)
    # list: full goods in orange
    goods = [("LOGS", 20, 20), ("PLANKS", 12, 20), ("STONE", 20, 20), ("FISH", 3, 20), ("GRAIN", 0, 20)]
    for r, (name, n, cap) in enumerate(goods):
        y = 9 + r * 8
        if r == 0:
            p.rect(228, y, 40, 7, 2)
            p.text(229, y, name, 0)
        else:
            p.text(229, y, name, 3 if n >= cap else 1)
    p.rect(270, 9, 3, 39, 3)
    p.rect(270, 9, 3, 10, 2)
    p.icon(286, 11, STOCK_ICONS[0])
    p.text(277, 22, "IN STORE", 3)
    p.text(277, 30, "20/20", 3)
    p.text(277, 38, "FULL", 3)
    return p


def to_img(p, sx, sy):
    img = Image.new("RGB", (W, H))
    for y in range(H):
        for x in range(W):
            img.putpixel((x, y), INKS[p.px[y][x]])
    return img.resize((round(W * sx), round(H * sy)), Image.NEAREST)


def main():
    shot = Image.open(os.path.join(ROOT, "facebook", "4_settlement.png")).convert("RGB")
    sx, sy = 1130 / 320, 466 / 144                  # Mode 1 pixel on the screenshot
    mx, my = 1130 / 160, 466 / 144                  # Mode 0 pixel
    art = stamp(grass(41, 16, 32), storehouse())
    cell_w, cell_h = 1130 / 20, 466 / 9
    render_map_art(shot, art, 13 + 15 * cell_w, 13 + 4 * cell_h, mx, my)
    d = ImageDraw.Draw(shot)
    d.rectangle([0, 482, shot.width, shot.height], fill=(0, 0, 0))
    shot.paste(to_img(draw_panel(), sx, sy), (13, round(13 + 152 * sy)))

    # close-up of the storehouse as the build page / map would show it
    big = Image.new("RGB", (16 * 16, 32 * 8), (0, 0, 0))
    render_map_art(big, art, 0, 0, 16, 8)
    out = Image.new("RGB", (shot.width + big.width + 40, max(shot.height, big.height + 40)), (24, 24, 24))
    out.paste(shot, (0, 0))
    ImageDraw.Draw(out).text((shot.width + 20, 8), "STOREHOUSE (close-up)", fill=(230, 230, 230))
    out.paste(big, (shot.width + 20, 30))
    path = os.path.join(ROOT, "mockups", "15_storage.png")
    out.save(path)
    print(path)


if __name__ == "__main__":
    main()
