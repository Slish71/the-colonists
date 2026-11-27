"""Title screen mockup: 320x200 Mode 1, inks 0 black, 1 yellow, 2 orange, 3 red.
Output: mockups/9a_title.png (preview, 3x) and src/data/title.scr, a 16K dump of
Mode 1 screen memory loaded straight to #C000. "PRESS FIRE TO START" sits on character
row 23 (lines 184-191) on its own, so the loader can flash it."""
import os
import sys

from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import mockup  # noqa: E402

W, H = 320, 200
INKS = [(0, 0, 0), (255, 255, 0), (255, 128, 0), (255, 0, 0)]   # CPC 0, 24, 15, 6
BAYER = [[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]
# Version shown in the bottom right corner of the title screen: version.txt
# (set by hand, e.g. 0.5; 1.0 once the rival works) plus build_number.txt,
# which build.ps1 counts up on every build -> e.g. "V0.5.12".
def _read(name, default):
    try:
        with open(os.path.join(HERE, "..", name)) as f:
            return f.read().strip() or default
    except OSError:
        return default


VERSION = "V" + _read("version.txt", "0.0") + "." + f"{int(_read('build_number.txt', '0')):02d}"
BLACKLETTER = "C:/Windows/Fonts/OLDENGL.TTF"
CAPS = "C:/Windows/Fonts/ENGR.TTF"


def text_mask(txt, font_path, height, max_w=W - 8):
    """1-bit mask of txt, its cap height about `height` pixels, at most max_w wide."""
    size = height * 2
    while True:
        f = ImageFont.truetype(font_path, size)
        l, t, r, b = f.getbbox(txt)
        if r - l <= max_w and b - t <= height * 1.6:
            break
        size -= 1
    im = Image.new("L", (r - l + 2, b - t + 2), 0)
    ImageDraw.Draw(im).text((1 - l, 1 - t), txt, font=f, fill=255)
    return im.point(lambda v: 255 if v > 110 else 0)


def gradient_ink(y, y0, y1, stops):
    """Ink for row y of a word spanning y0..y1: dithered between the inks in stops."""
    t = (y - y0) / max(1, y1 - y0) * (len(stops) - 1)
    i = min(int(t), len(stops) - 2)
    return stops[i], stops[i + 1], t - i


def stamp(px, mask, x0, y0, stops, shadow=3):
    w, h = mask.size
    m = mask.load()
    # drop shadow / outline below-right in the darkest ink
    for y in range(h):
        for x in range(w):
            if m[x, y]:
                for dx, dy in ((1, 1), (2, 2), (1, 0), (0, 1)):
                    X, Y = x0 + x + dx, y0 + y + dy
                    if 0 <= X < W and 0 <= Y < H and px[Y][X] == 0:
                        px[Y][X] = shadow
    rows = [y for y in range(h) if any(m[x, y] for x in range(w))]
    top, bot = rows[0], rows[-1]
    for y in range(h):
        a, b, f = gradient_ink(y, top, bot, stops)
        for x in range(w):
            if m[x, y]:
                X, Y = x0 + x, y0 + y
                if 0 <= X < W and 0 <= Y < H:
                    px[Y][X] = b if f * 16 > BAYER[Y % 4][X % 4] else a


def centred(px, txt, font, height, y, stops, x_off=0):
    m = text_mask(txt, font, height)
    stamp(px, m, (W - m.size[0]) // 2 + x_off, y, stops)
    return y + m.size[1]


def rom_text(px, txt, y, ink, x0=None):
    """CPC ROM font line, centred (as the firmware would print it) unless x0."""
    if x0 is None:
        x0 = (W - len(txt) * 8) // 2
    for n, ch in enumerate(txt):
        g = mockup.FONT[ord(ch) * 8: ord(ch) * 8 + 8]
        for yy, bits in enumerate(g):
            for xx in range(8):
                if bits & (0x80 >> xx):
                    px[y + yy][x0 + n * 8 + xx] = ink


def rom_text_tall(px, txt, y, top_ink, bottom_ink):
    """CPC ROM font at double height (8x16), centred: top half one ink, bottom
    half another, for a crisp shaded line with no dither."""
    x0 = (W - len(txt) * 8) // 2
    for n, ch in enumerate(txt):
        g = mockup.FONT[ord(ch) * 8: ord(ch) * 8 + 8]
        for yy, bits in enumerate(g):
            for xx in range(8):
                if bits & (0x80 >> xx):
                    for k in range(2):
                        Y = y + yy * 2 + k
                        px[Y][x0 + n * 8 + xx] = top_ink if yy < 4 else bottom_ink


def main():
    px = [[0] * W for _ in range(H)]
    centred(px, "The", BLACKLETTER, 30, 6, [1, 1, 2], x_off=-40)
    centred(px, "Colonists", BLACKLETTER, 52, 44, [1, 1, 2, 2])
    rom_text_tall(px, "AMSTRAD CPC 6128", 126, 2, 3)
    rom_text_tall(px, "version by S.Lishman", 150, 2, 3)
    # (no PRESS FIRE and no version: after ~5 s the menu follows, which
    # shows the version)

    img = Image.new("RGB", (W, H))
    img.putdata([INKS[c] for row in px for c in row])
    out = os.path.join(HERE, "..", "mockups", "9a_title.png")
    img.resize((W * 3, H * 3), Image.NEAREST).save(out)
    os.makedirs(os.path.join(HERE, "..", "src", "data"), exist_ok=True)
    scr = bytearray(16384)
    for y in range(H):
        for x in range(0, W, 4):
            b = 0
            for i in range(4):
                ink = px[y][x + i]
                b |= ((ink & 1) << (7 - i)) | ((ink >> 1) << (3 - i))
            scr[(y & 7) * 0x800 + (y >> 3) * 80 + x // 4] = b
    with open(os.path.join(HERE, "..", "src", "data", "title.scr"), "wb") as f:
        f.write(scr)
    print(out)


if __name__ == "__main__":
    main()
