"""Mockup: player (blue) vs rival (red) flags, waving in the wind.

Writes mockups/flags_sheet.png (all frames side by side) and
mockups/flags_wind.gif (the animation, as it would run in the game).
"""
import os
import sys

from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import gen  # noqa: E402
from gen import grass, stamp, road_tile, OVL_INK  # noqa: E402
import art  # noqa: E402

OUT = os.path.join(HERE, "..", "mockups")
SX, SY = 8, 4                     # one Mode 0 pixel = 2:1 wide

SIDES = {"YOU": (5, 6), "RIVAL": (14, 13)}    # (main ink, light ink): not ink 4, see-through on flag tiles

# cloth frames, 4 pixels wide, next to the pole: M main, S light
CLOTH = [
    ["MMM.", "MMMS", "MSS.", "...."],      # blowing out
    ["MM..", "MMMM", "SMMS", "...."],      # tail dips
    ["MMS.", "SMMM", "MM..", "...."],      # tail flicks up
]


def cloth(frame, side):
    m, s = SIDES[side]
    return [[{"M": m, "S": s}.get(ch) for ch in row] for row in CLOTH[frame]]


def road_flag(frame, side):
    g = road_tile(2 | 8, 210)
    g = [[c for c in row] for row in g]
    bg = grass(7)
    g = [[bg[y][x] if c == OVL_INK else c for x, c in enumerate(row)] for y, row in enumerate(g)]
    for y in range(1, 10):
        g[y][3] = 0                       # pole
    return stamp(g, cloth(frame, side), 4, 1)


def military(kind, frame, side):
    b = art.guardhut() if kind == "hut" else art.tower()
    y0 = 8 if kind == "hut" else 0
    for y in range(y0, y0 + 3):           # take off the old fixed pennant
        for x in range(8, 12):
            b[y][x] = None
    stamp(b, cloth(frame, side), 8, y0)
    return stamp(grass(11, 16, 32), b)


def render(grid):
    h, w = len(grid), len(grid[0])
    img = Image.new("RGB", (w * SX, h * SY))
    px = img.load()
    for y in range(h):
        for x in range(w):
            rgb = gen.CPC_RGB[gen.PALETTE[grid[y][x]]]
            for j in range(SY):
                for i in range(SX):
                    px[x * SX + i, y * SY + j] = rgb
    return img


def scene(frame, side):
    """One side's row: a road with two flags, a guard hut, a tower (64x32 px)."""
    g = [[2] * 64 for _ in range(32)]
    road = road_tile(2 | 8, 200)
    bg = grass(5)
    plain = [[bg[y][x] if c == OVL_INK else c for x, c in enumerate(row)] for y, row in enumerate(road)]
    for tx in range(2):                   # road along the bottom: flag, road, flag
        pass
    pieces = [(road_flag(frame, side), 0, 16), (plain, 8, 16), (road_flag((frame + 1) % 3, side), 16, 16)]
    for (t, ox, oy) in pieces:
        stamp(g, t, ox, oy)
    for y in range(16):
        for x in range(24):
            g[y][x] = grass(3, 24, 16)[y][x]
    stamp(g, military("hut", frame, side), 24, 0)
    stamp(g, military("tower", (frame + 2) % 3, side), 40, 0)
    for y in range(32):                   # grass under the right edge
        for x in range(56, 64):
            g[y][x] = grass(9, 8, 32)[y][x - 56]
    return g


def main():
    os.makedirs(OUT, exist_ok=True)
    # sheet: each frame of each side, labelled
    pad, label_h = 16, 22
    cell_w, cell_h = 64 * SX, 32 * SY
    sheet = Image.new("RGB", (3 * (cell_w + pad) + pad, 2 * (cell_h + label_h + pad) + pad), (24, 24, 24))
    d = ImageDraw.Draw(sheet)
    for r, side in enumerate(SIDES):
        for f in range(3):
            x = pad + f * (cell_w + pad)
            y = pad + r * (cell_h + label_h + pad)
            d.text((x, y), f"{side} - frame {f + 1}", fill=(230, 230, 230))
            sheet.paste(render(scene(f, side)), (x, y + label_h))
    sheet.save(os.path.join(OUT, "flags_sheet.png"))

    # gif: both sides together, frames cycling as in the game
    frames = []
    for f in range(3):
        im = Image.new("RGB", (cell_w * 2 + pad * 3, cell_h + label_h + pad * 2), (24, 24, 24))
        d = ImageDraw.Draw(im)
        for c, side in enumerate(SIDES):
            x = pad + c * (cell_w + pad)
            d.text((x, pad), side, fill=(230, 230, 230))
            im.paste(render(scene(f, side)), (x, pad + label_h))
        frames.append(im)
    frames[0].save(os.path.join(OUT, "flags_wind.gif"), save_all=True,
                   append_images=frames[1:], duration=200, loop=0)
    print("ok")


if __name__ == "__main__":
    main()
