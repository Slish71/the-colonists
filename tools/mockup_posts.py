"""Mockup: border post shapes (triangular vs rectangular), blue and red.

Writes mockups/border_posts.png: for each shape, a row of your posts (blue)
meeting a row of the rival's (red), as along a shared border.
"""
import os
import sys

from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import gen  # noqa: E402
from gen import grass, parse, stamp  # noqa: E402

OUT = os.path.join(HERE, "..", "mockups")
SX, SY = 8, 4

SHAPES = {
    "TRIANGLE (now)": ["c55.", "c555", "c55.", "c...", "c..."],
    "RECTANGLE 3x2": ["c555", "c555", "c...", "c...", "c..."],
    "RECTANGLE 3x3": ["c555", "c555", "c555", "c...", "c..."],
}


def post(shape, ink):
    rows = ["." * 8] * 5 + ["..." + r + "." for r in SHAPES[shape]] + ["." * 8] * 6
    return parse([r.replace("5", format(ink, "x")) for r in rows])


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


def scene(shape):
    """4 x 3 cells: your land on the left, the rival's on the right."""
    g = grass(21, 64, 48)
    for row in range(3):
        stamp(g, post(shape, 5), 24, row * 16)   # your last column
        stamp(g, post(shape, 14), 32, row * 16)  # their first column
    return g


def main():
    pad, label_h = 16, 22
    cw, ch = 64 * SX, 48 * SY
    im = Image.new("RGB", (len(SHAPES) * (cw + pad) + pad, ch + label_h + 2 * pad), (24, 24, 24))
    d = ImageDraw.Draw(im)
    for n, shape in enumerate(SHAPES):
        x = pad + n * (cw + pad)
        d.text((x, pad), shape, fill=(230, 230, 230))
        im.paste(render(scene(shape)), (x, pad + label_h))
    im.save(os.path.join(OUT, "border_posts.png"))
    print("ok")


if __name__ == "__main__":
    main()
