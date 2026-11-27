"""Mockup: mine winding-wheel colours on mountain ground (both frames).
Writes mockups/16_mine_wheel.png."""
import os
import sys

from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import gen  # noqa: E402
from gen import mountain, stamp, TH  # noqa: E402
from art import mine  # noqa: E402

OPTIONS = [("now: grey rim, white spokes", 11, 12),
           ("A: brown rim, yellow spokes", 9, 15),
           ("B: orange rim, white spokes", 10, 12),
           ("C: yellow rim, brown spokes", 15, 9)]


def recolour(g, rim, spoke):
    out = [row[:] for row in g]
    for y in range(1, 8):                       # the wheel sits in rows 1-7
        for x in range(5, 11):
            if out[y][x] == 11:
                out[y][x] = rim
            elif out[y][x] == 12:
                out[y][x] = spoke
    return out


def main():
    rock = [mountain(310 + i)[y % TH][:] for i in range(2) for y in range(TH)]
    rock = [r + r for r in rock]
    S = 8
    cw, ch = 2 * 16 * S + 30, 32 * S // 2 + 40
    img = Image.new("RGB", (cw * 2 + 20, ch * 2 + 20), (24, 24, 24))
    d = ImageDraw.Draw(img)
    for n, (name, rim, spoke) in enumerate(OPTIONS):
        ox, oy = 10 + (n % 2) * cw, 10 + (n // 2) * ch
        d.text((ox, oy), name, fill=(230, 230, 230))
        for f in range(2):
            g = stamp([r[:] for r in rock], recolour(mine("coal", f), rim, spoke))
            for y, row in enumerate(g):
                for x, c in enumerate(row):
                    rgb = gen.CPC_RGB[gen.PALETTE[c]]
                    x0, y0 = ox + f * (16 * S + 10) + x * S, oy + 16 + y * S // 2
                    d.rectangle([x0, y0, x0 + S - 1, y0 + S // 2 - 1], fill=rgb)
    path = os.path.join(HERE, "..", "mockups", "16_mine_wheel.png")
    img.save(path)
    print(path)


if __name__ == "__main__":
    main()
