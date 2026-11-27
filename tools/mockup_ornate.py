"""Mockup: more ornate, medieval frames for the menu's two boxes.
  A  gilded frame: gold bands lit from the top left, white studs, red
     jewels at the corners
  B  as A, the picture an arched window with a jewel keystone
  C  castle stone: grey blocks with mortar, iron rivets, arched window
The boxes grow to 2 pixels / 3 lines of frame (options 2-89, picture
92-159, lines 52-131); the caption and text move down a little.
Writes mockups/41_ornate_frames.png."""
import os
import sys

from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import mockup_menu0 as M  # noqa: E402
import menu_gen as G  # noqa: E402
import mockup_menu_now as N  # noqa: E402

ROOT = os.path.join(HERE, "..")
BLACK, DRED, ORANGE, GREY, WHITE, RED, YELLOW = M.BLACK, M.DRED, M.ORANGE, M.GREY, M.WHITE, M.RED, M.YELLOW
OPT = (2, 52, 89, 131)             # outer x0, y0, x1, y1 (inclusive)
PIC = (92, 52, 159, 131)
JEWEL = [".ff.", "feef", "fecf", "feef", ".ff."]
RIVET = ["0", "0"]


def gilt(s, box):
    x0, y0, x1, y1 = box
    for x in range(x0, x1 + 1):
        for k, c in enumerate((YELLOW, ORANGE, DRED)):
            s.put(x, y0 + k, c)
            s.put(x, y1 - 2 + k, (YELLOW, ORANGE, DRED)[k])
    for y in range(y0 + 1, y1):
        s.put(x0, y, YELLOW)
        s.put(x0 + 1, y, ORANGE)
        s.put(x1 - 1, y, ORANGE)
        s.put(x1, y, DRED)
    for x in range(x0 + 6, x1 - 4, 6):            # studs
        s.put(x, y0 + 1, WHITE)
        s.put(x, y1 - 1, WHITE)
    for y in range(y0 + 10, y1 - 8, 10):
        s.put(x0, y, WHITE)
        s.put(x1 - 1, y, WHITE)
    for cx, cy in ((x0, y0), (x1 - 3, y0), (x0, y1 - 4), (x1 - 3, y1 - 4)):
        s.art(cx, cy, JEWEL, 1, 1)


def stone(s, box):
    x0, y0, x1, y1 = box
    for y in range(y0, y1 + 1):
        for x in range(x0, x1 + 1):
            if y0 + 2 < y < y1 - 2 and x0 + 1 < x < x1 - 1:
                continue
            c = GREY
            top = y in (y0, y1 - 2) or x in (x0,) and y > y0
            if top:
                c = WHITE
            if y in (y1,) or x == x1:
                c = BLACK if (x + y) % 2 else GREY
            # mortar between blocks
            if y <= y0 + 2 or y >= y1 - 2:
                if (x - x0) % 7 == 0 and x not in (x0, x1):
                    c = BLACK
            elif (y - y0) % 9 == 0:
                c = BLACK
            s.put(x, y, c)
    for cx, cy in ((x0 + 1, y0 + 1), (x1 - 1, y0 + 1), (x0 + 1, y1 - 2), (x1 - 1, y1 - 2)):
        s.art(cx - 0, cy, RIVET, 1, 1)


def arch(s, edge, key=True):
    """Round the picture's top corners into an arch, a keystone on top."""
    x0, y0, x1, y1 = PIC[0] + 2, PIC[1] + 3, PIC[2] - 2, PIC[3] - 3
    rx, ry = 12, 22
    for y in range(y0, y0 + ry):
        for x in range(x0, x0 + rx):
            for cx in (x0 + rx, x1 - rx):
                xx = x if cx == x0 + rx else x1 - (x - x0)
                d = ((xx - cx) / rx) ** 2 + ((y - (y0 + ry)) / ry) ** 2
                if d > 1.25:
                    s.put(xx, y, BLACK)
                elif d > 1.0:
                    s.put(xx, y, edge)
    if key:
        s.art((x0 + x1) // 2 - 2, PIC[1], JEWEL, 1, 1)


def screen(style):
    s = M.S()
    grid, table = G.logo_grid()
    for y, row in enumerate(grid):
        for x, c in enumerate(row):
            s.px[y][x] = table[y * 2 + (x & 1)] if c == G.LETTER else c
    setting = {"LEVEL": 1, "MAP": 0, "SOUND": 0, "KEYS": 0}
    for i, name in enumerate(N.OPTS):
        y = 60 + i * 12
        if i == 2:
            s.rect(4, y - 2, 84, 10, RED)
            s.rect(4, y + 8, 84, 1, DRED)
        ink = YELLOW if i == 2 else ORANGE
        s.text(9, y, name, ink)
        if name in N.VALS:
            s.text(61, y, "<" + N.VALS[name][setting[name]] + ">", ink)
    g = G.from_png("king_46x37.png")
    for j, row in enumerate(g):
        for i, c in enumerate(row):
            s.px[55 + j * 2][94 + i] = s.px[56 + j * 2][94 + i] = c
    if style == "A":
        gilt(s, OPT)
        gilt(s, PIC)
    elif style == "B":
        gilt(s, OPT)
        arch(s, YELLOW)
        gilt(s, PIC)
        arch(s, YELLOW)
    else:
        stone(s, OPT)
        arch(s, GREY, key=False)
        stone(s, PIC)
    s.ctext(126, 134, "NORMAL", WHITE)
    s.ctext(80, 146, "KING SUGAR", YELLOW)
    s.ctext(80, 155, "FOUNDER OF THE AMSTRAD EMPIRE", YELLOW)
    s.ctext(80, 169, "UP/DOWN:CHOOSE  LEFT/RIGHT:CHANGE", ORANGE)
    s.ctext(80, 179, "FIRE:START THE GAME", ORANGE)
    v = "V0.5.40"
    s.text(M.W - len(v) * 4, 192, v, RED)
    return M.img(s)


def main():
    shots = [("A: gilded frames, jewels at the corners", screen("A")),
             ("B: gilded, the picture an arched window", screen("B")),
             ("C: castle stone, iron rivets, arched window", screen("C"))]
    W4, H2 = M.W * 4, M.H * 2
    out = Image.new("RGB", (2 * (W4 + 20) + 10, 2 * (H2 + 30) + 10), (24, 24, 24))
    d = ImageDraw.Draw(out)
    for k, (t, im) in enumerate(shots):
        x, y = 10 + (k % 2) * (W4 + 20), 10 + (k // 2) * (H2 + 30)
        d.text((x, y), t, fill=(230, 230, 230))
        out.paste(im, (x, y + 16))
    # a close-up of B's picture box
    b = shots[1][1].crop((92 * 4 - 8, 52 * 2 - 6, 160 * 4, 136 * 2)).resize((300, 330), Image.NEAREST)
    x, y = 10 + (W4 + 20), 10 + (H2 + 30)
    d.text((x, y), "B close up", fill=(230, 230, 230))
    out.paste(b, (x, y + 16))
    p = os.path.join(ROOT, "mockups", "41_ornate_frames.png")
    out.save(p)
    print(p)


if __name__ == "__main__":
    main()
