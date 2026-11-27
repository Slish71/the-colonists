"""Mockup: what the border between your land and the rival's looks like,
using the game's own tiles and the game's own rule for posts (a post on
each cell of someone's land that touches land that is not theirs, unless a
building stands there). Two cases:
  1. the lands touch: a guard hut each side, the border halfway (equal
     strength), so a blue row and a red row of posts meet;
  2. a strip of nobody's land between them: each side keeps its own posts.
Writes mockups/18_border.png."""
import os
import sys

from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import gen  # noqa: E402
from gen import parse, OVL_INK, TW, TH  # noqa: E402
from art import paint_cloth, BUILDINGS  # noqa: E402

TILES, _ = gen.all_tiles()
VW, VH = 20, 9
YOU, RIVAL = 1, 2
POST = ["c555", "c555", "c555", "c...", "c...", "c...", "c...", "c...", "000."]


def owners(huts, gap):
    """Each cell: the hut whose (distance / strength) is smallest, if it is
    within that hut's radius; gap = cells of nobody's land kept between."""
    own = [[0] * VW for _ in range(VH)]
    for y in range(VH):
        for x in range(VW):
            best, who = None, 0
            for (hx, hy, side, strength, radius) in huts:
                # from the middle of the hut (the corner its 4 cells share,
                # hx, hy in cell edges) to the middle of the cell
                d = ((x + 0.5 - hx) ** 2 + (y + 0.5 - hy) ** 2) ** 0.5
                if d <= radius:
                    s = d / strength
                    if best is None or s < best:
                        best, who = s, side
            own[y][x] = who
    if gap:
        for y in range(VH):
            for x in range(VW):
                if 10 - gap // 2 <= x < 10 + (gap + 1) // 2:
                    own[y][x] = 0
    return own


def scene(own, huts):
    img = [[0] * (VW * TW) for _ in range(VH * TH)]
    terrain = [[0] * VW for _ in range(VH)]
    for (x, y) in [(0, 0), (1, 1), (0, 7), (1, 8), (18, 0), (19, 1), (18, 8), (19, 7),
                   (9, 0), (10, 8), (9, 8)]:
        terrain[y][x] = 2 + (x + y) % 2
    objects = {}
    for (hx, hy, side, _, _) in huts:              # hut covers (hx-1..hx, hy-1..hy)
        for i, (dx, dy) in enumerate(((0, 0), (1, 0), (0, 1), (1, 1))):
            objects[(hx - 1 + dx, hy - 1 + dy)] = gen.T_GUARD + i

    def put(tx, ty, g):
        for yy in range(TH):
            for xx in range(TW):
                c = g[yy][xx]
                if c is not None and c != OVL_INK:
                    img[ty * TH + yy][tx * TW + xx] = c

    def stamp(px, py, g):
        for yy, row in enumerate(g):
            for xx, c in enumerate(row):
                if c is not None and 0 <= py + yy < len(img) and 0 <= px + xx < len(img[0]):
                    img[py + yy][px + xx] = c

    for ty in range(VH):
        for tx in range(VW):
            put(tx, ty, TILES[terrain[ty][tx]])
            if (tx, ty) in objects:
                put(tx, ty, TILES[objects[(tx, ty)]])
    for (hx, hy, side, _, _) in huts:              # guarded: flag flying
        cl = [[None] * 4 for _ in range(3)]
        paint_cloth(cl, 0, 0, 1, "YOU" if side == YOU else "RIVAL")
        stamp(hx * TW, (hy - 1) * TH + 8, cl)
    for ty in range(VH):                           # the game's post rule
        for tx in range(VW):
            o = own[ty][tx]
            if not o or (tx, ty) in objects:
                continue
            edge = False
            for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                nx, ny = tx + dx, ty + dy
                if 0 <= nx < VW and 0 <= ny < VH and own[ny][nx] != o:
                    edge = True
            if edge:
                ink = 5 if o == YOU else 14
                stamp(tx * TW + 3, ty * TH + 4, parse([r.replace("5", format(ink, "x")) for r in POST]))
    im = Image.new("RGB", (VW * TW, VH * TH))
    im.putdata([gen.CPC_RGB[gen.PALETTE[c]] for row in img for c in row])
    return im.resize((VW * TW * 6, VH * TH * 3), Image.NEAREST)


def main():
    cases = [
        ("1. The lands touch: two guard huts, the border halfway between them",
         [(4, 4, YOU, 1, 9), (16, 4, RIVAL, 1, 9)], 0),
        ("2. A tower (left) and a guard hut (right): the tower gets 75% of the gap",
         [(3, 4, YOU, 3, 14), (17, 4, RIVAL, 1, 9)], 0),
        ("3. Nobody's land between them: each side keeps its own posts",
         [(4, 4, YOU, 1, 7), (16, 4, RIVAL, 1, 7)], 2),
    ]
    imgs = [(t, scene(owners(h, gap), h)) for t, h, gap in cases]
    w = imgs[0][1].width
    out = Image.new("RGB", (w + 20, sum(i.height + 30 for _, i in imgs) + 10), (24, 24, 24))
    d = ImageDraw.Draw(out)
    y = 10
    for t, im in imgs:
        d.text((10, y), t, fill=(230, 230, 230))
        out.paste(im, (10, y + 18))
        y += im.height + 30
    path = os.path.join(HERE, "..", "mockups", "18_border.png")
    out.save(path)
    print(path)


if __name__ == "__main__":
    main()
