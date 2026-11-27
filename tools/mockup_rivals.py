"""Mockup: more detailed rival portraits for the menu's LEVEL picture, two
ideas per level. Each is 40 x 32 'art pixels', an art pixel being one Mode 0
pixel wide and two lines tall (square on screen), so it fills the 72 x 66
picture panel. Drawn from shapes (head, hair, hat, eyes ...) in the map's 16
inks. Writes mockups/27_rivals.png."""
import os
import sys

from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import gen  # noqa: E402

BLACK, DGREEN, GREEN, LIME, DBLUE, BLUE, SKY, OLIVE = 0, 1, 2, 3, 4, 5, 6, 7
PALE, DRED, ORANGE, GREY, WHITE, PINK, RED, YELLOW = 8, 9, 10, 11, 12, 13, 14, 15
W, H = 40, 32


class P:
    def __init__(self, bg):
        self.g = [[bg] * W for _ in range(H)]

    def put(self, x, y, c):
        if 0 <= x < W and 0 <= y < H:
            self.g[y][x] = c

    def rect(self, x, y, w, h, c):
        for j in range(h):
            for i in range(w):
                self.put(x + i, y + j, c)

    def ell(self, cx, cy, rx, ry, c, outline=None):
        for y in range(H):
            for x in range(W):
                d = ((x - cx) / rx) ** 2 + ((y - cy) / ry) ** 2
                if d <= 1.0:
                    self.put(x, y, c)
        if outline is not None:
            for y in range(H):
                for x in range(W):
                    d = ((x - cx) / rx) ** 2 + ((y - cy) / ry) ** 2
                    if 0.82 < d <= 1.0:
                        self.put(x, y, outline)

    def tri(self, x0, y0, x1, y1, x2, y2, c):
        def s(a, b, p):
            return (b[0] - a[0]) * (p[1] - a[1]) - (b[1] - a[1]) * (p[0] - a[0])
        A, B, C = (x0, y0), (x1, y1), (x2, y2)
        for y in range(H):
            for x in range(W):
                p = (x + 0.5, y + 0.5)
                d1, d2, d3 = s(A, B, p), s(B, C, p), s(C, A, p)
                neg = d1 < 0 or d2 < 0 or d3 < 0
                pos = d1 > 0 or d2 > 0 or d3 > 0
                if not (neg and pos):
                    self.put(x, y, c)

    def eyes(self, y, white=WHITE, pupil=BLACK, gap=7, cx=20):
        for ex in (cx - gap // 2 - 2, cx + gap // 2):
            self.rect(ex, y, 3, 2, white)
            self.put(ex + 1, y + 1, pupil)
            self.put(ex + 1, y, pupil)


def shoulders(p, c, trim=None):
    p.ell(20, 34, 18, 9, c)
    if trim is not None:
        p.rect(14, 26, 12, 1, trim)


def young_lord():
    p = P(SKY)
    shoulders(p, BLUE, YELLOW)
    p.tri(16, 26, 24, 26, 20, 31, YELLOW)            # gold collar
    p.rect(17, 21, 6, 4, PINK)                       # neck
    p.ell(20, 14, 9, 9, PINK)                        # round face
    p.ell(13, 15, 2, 2, PINK)                        # ears
    p.ell(27, 15, 2, 2, PINK)
    p.ell(20, 6, 11, 4, BLUE)                        # cap
    p.rect(9, 7, 22, 2, YELLOW)                      # its band
    p.tri(27, 6, 36, 0, 33, 7, RED)                  # feather
    p.eyes(13)
    p.rect(14, 17, 2, 1, RED)                        # rosy cheeks
    p.rect(24, 17, 2, 1, RED)
    p.rect(17, 19, 6, 1, BLACK)                      # a big smile
    p.put(16, 18, BLACK)
    p.put(23, 18, BLACK)
    p.rect(19, 15, 2, 2, DRED)                       # nose
    return p, "YOUNG LORD PIP", "EASY"


def farmer():
    p = P(LIME)
    shoulders(p, DGREEN, OLIVE)
    p.rect(17, 21, 6, 4, PINK)
    p.ell(20, 15, 9, 8, PINK)
    p.ell(20, 20, 8, 5, DRED)                        # a bushy beard
    p.rect(16, 18, 8, 2, PINK)
    p.rect(17, 19, 6, 1, RED)                        # laughing mouth
    p.ell(20, 8, 16, 3, PALE)                        # straw hat brim
    p.ell(20, 5, 8, 4, PALE)                         # its crown
    p.rect(12, 7, 16, 1, DRED)                       # its band
    for x in range(5, 36, 3):                        # straw texture
        p.put(x, 8, YELLOW)
    p.eyes(13)
    p.rect(19, 15, 2, 2, DRED)
    return p, "FARMER HOB", "EASY"


def knight():
    p = P(DBLUE)
    shoulders(p, RED, WHITE)
    p.rect(19, 26, 2, 6, WHITE)                      # a white cross on red
    p.rect(15, 28, 10, 2, WHITE)
    p.ell(20, 14, 11, 12, GREY, outline=WHITE)       # helmet
    p.rect(13, 10, 14, 11, PINK)                     # face, visor up
    p.rect(12, 8, 16, 2, BLACK)                      # visor edge
    p.tri(18, 0, 22, 0, 20, 4, RED)                  # plume
    p.rect(19, 0, 2, 5, RED)
    p.eyes(12)
    p.rect(19, 14, 2, 2, DRED)
    p.rect(15, 17, 10, 2, DRED)                      # moustache
    p.rect(17, 19, 6, 1, BLACK)                      # stern mouth
    return p, "SIR GARETH", "NORMAL"


def queen():
    p = P(DBLUE)
    p.ell(20, 18, 15, 14, DRED)                      # long red hair behind
    shoulders(p, RED, WHITE)
    p.rect(17, 21, 6, 4, PINK)
    p.ell(20, 14, 8, 9, PINK)
    p.rect(12, 6, 16, 3, YELLOW)                     # crown
    for x in (12, 16, 20, 24, 27):
        p.rect(x, 3, 1, 3, YELLOW)
    p.put(20, 7, RED)                                # its jewel
    p.put(15, 7, BLUE)
    p.put(25, 7, BLUE)
    p.eyes(13, pupil=DGREEN)
    p.rect(19, 15, 2, 2, DRED)
    p.rect(18, 19, 4, 1, RED)                        # a calm smile
    p.rect(14, 24, 12, 2, WHITE)                     # lace collar
    return p, "LADY MORWEN", "NORMAL"


def warlord():
    p = P(DRED)
    shoulders(p, BLACK, RED)                         # dark cloak, red trim
    p.ell(20, 14, 11, 11, GREY)                      # iron helmet
    p.rect(9, 12, 22, 2, BLACK)
    p.tri(9, 8, 0, 0, 4, 9, WHITE)                   # horns
    p.tri(31, 8, 39, 0, 35, 9, WHITE)
    p.rect(13, 13, 14, 9, PINK)                      # face under it
    p.ell(20, 22, 9, 6, BLACK)                       # black beard
    p.rect(16, 19, 8, 1, RED)                        # a snarl
    p.rect(14, 14, 4, 2, RED)                        # glowing red eyes
    p.rect(22, 14, 4, 2, RED)
    p.put(15, 14, YELLOW)
    p.put(23, 14, YELLOW)
    for k in range(5):                               # a scar
        p.put(23 + k // 2, 13 + k, WHITE)
    p.rect(19, 16, 2, 2, DRED)
    return p, "WARLORD GRIMBALD", "HARD"


def black_king():
    p = P(DRED)
    shoulders(p, BLACK, RED)
    p.tri(4, 32, 20, 22, 36, 32, BLACK)              # high cape collar
    p.rect(17, 21, 6, 4, PALE)
    p.ell(20, 14, 8, 10, PALE)                       # a pale gaunt face
    p.rect(12, 5, 16, 3, BLACK)                      # black crown
    for x in (12, 16, 20, 23, 27):
        p.tri(x - 1, 5, x + 2, 5, x + 0.5, 0, BLACK)
    p.put(20, 6, RED)
    p.put(14, 6, RED)
    p.put(26, 6, RED)
    p.rect(13, 12, 5, 1, BLACK)                      # sharp brows
    p.rect(22, 12, 5, 1, BLACK)
    p.eyes(13, pupil=RED)
    p.rect(19, 16, 2, 2, GREY)
    p.tri(16, 20, 24, 20, 20, 30, BLACK)             # a pointed beard
    p.rect(17, 19, 6, 1, DRED)
    return p, "THE BLACK KING", "HARD"


def panel(p, name, level):
    """The menu's picture panel: 76 x 84 Mode 0 pixels, grey frame."""
    w, h = 76, 84
    g = [[BLACK] * w for _ in range(h)]
    for x in range(w):
        g[0][x] = g[h - 1][x] = GREY
    for y in range(h):
        g[y][0] = g[y][w - 1] = GREY
    for j in range(H):                               # 40 x 32 art, 2 lines each
        for i in range(W):
            for k in range(2):
                g[3 + j * 2 + k][18 + i] = p.g[j][i]
    return g, name, level


def text(img, x, y, s, rgb, scale):
    d = ImageDraw.Draw(img)
    d.text((x, y), s, fill=rgb)


def main():
    people = [young_lord(), farmer(), knight(), queen(), warlord(), black_king()]
    cols = 2
    sx, sy = 6, 3                                     # Mode 0 pixel: 2:1
    pw, ph = 76 * sx, 84 * sy
    out = Image.new("RGB", (cols * (pw + 30) + 10, 3 * (ph + 40) + 10), (24, 24, 24))
    d = ImageDraw.Draw(out)
    for k, pp in enumerate(people):
        g, name, level = panel(*pp)
        im = Image.new("RGB", (76, 84))
        im.putdata([gen.CPC_RGB[gen.PALETTE[c]] for row in g for c in row])
        im = im.resize((pw, ph), Image.NEAREST)
        x, y = 10 + (k % cols) * (pw + 30), 10 + (k // cols) * (ph + 40)
        d.text((x, y), f"{level}: {name}", fill=(230, 230, 230))
        out.paste(im, (x, y + 16))
    path = os.path.join(HERE, "..", "mockups", "27_rivals.png")
    out.save(path)
    print(path)


if __name__ == "__main__":
    main()
