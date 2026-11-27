"""Mockup: a whole-world minimap in the map area (Mode 0, 160 x 144).
Each of the 64 x 64 cells is one Mode 0 pixel wide and 2 lines high (Mode
0 pixels are twice as wide as tall, so the cells come out square): the
world is 64 x 128 pixels, centred. Built from the real map
(gen.gen_map), with your land and the rival's as at the start, the two
HQs, the view rectangle and the cursor. Writes mockups/19_minimap.png."""
import os
import sys

from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import gen  # noqa: E402

m = gen.gen_map()
if isinstance(m, tuple):
    m = m[0]
MW, MH = len(m[0]), len(m)

# terrain index -> ink (the game's palette): grass greens, trees dark green,
# rock grey, water blue, sand yellow, mountains white/grey
TERRAIN_INK = {0: 2, 1: 3, 2: 1, 3: 1, 4: 11, 5: 4, 6: 8, 7: 11, 8: 2, 9: 7, 10: 3,
               11: 11, 12: 7, 13: 12, 14: 7, 15: 15}


def claim(cx, cy, r):
    out = set()
    for dy in range(-r, r + 1):
        for dx in range(-r, r + 1):
            if (2 * dx + 1) ** 2 + (2 * dy + 1) ** 2 <= 4 * (r * r + r):
                x, y = cx + dx, cy + dy
                if 0 <= x < MW and 0 <= y < MH:
                    out.add((x, y))
    return out


yours = claim(32, 30, 9) | claim(40, 22, 6)          # HQ + a guard hut
rival = claim(8, 52, 9) - yours


def edge(cells, x, y):
    return (x, y) in cells and any((x + dx, y + dy) not in cells
                                   for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)))


def render():
    W, H = 160, 144
    px = [[0] * W for _ in range(H)]
    ox, oy = (W - MW) // 2, (H - 2 * MH) // 2
    for y in range(MH):
        for x in range(MW):
            ink = TERRAIN_INK.get(m[y][x], 2)
            if edge(yours, x, y):
                ink = 5                                     # your border: blue
            elif edge(rival, x, y):
                ink = 14                                    # the rival's: red
            for j in range(2):
                px[oy + y * 2 + j][ox + x] = ink
    for (hx, hy, ink) in ((31, 29, 12), (40, 21, 12), (7, 51, 12)):   # buildings: white
        for j in range(4):
            for i in range(2):
                px[oy + hy * 2 + j][ox + hx + i] = ink
    vx, vy = 22, 25                                         # the view: 20 x 9 cells
    for i in range(20):
        px[oy + vy * 2][ox + vx + i] = 15
        px[oy + (vy + 9) * 2 - 1][ox + vx + i] = 15
    for j in range(18):
        px[oy + vy * 2 + j][ox + vx] = 15
        px[oy + vy * 2 + j][ox + vx + 19] = 15
    img = Image.new("RGB", (W, H))
    img.putdata([gen.CPC_RGB[gen.PALETTE[c]] for row in px for c in row])
    return img.resize((W * 7, H * 3), Image.NEAREST)


def main():
    im = render()
    out = Image.new("RGB", (im.width + 20, im.height + 60), (0, 0, 0))
    out.paste(im, (10, 10))
    d = ImageDraw.Draw(out)
    d.text((10, im.height + 20), "Whole world (M): blue = your border, red = the rival's, white = buildings, "
           "yellow box = the part on screen. Arrows move the box; fire jumps there, M or ESC goes back.",
           fill=(230, 230, 230))
    path = os.path.join(HERE, "..", "mockups", "19_minimap.png")
    out.save(path)
    print(path)


if __name__ == "__main__":
    main()
