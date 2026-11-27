"""The menu's graphics for MENU.BIN (block 6): src/data/menu_data.asm.
Pictures are ink grids (the map's 16 inks), run-length packed: one byte
(count << 4 | ink) for a run of 1-15, or two (ink, count) for a longer one. Each picture is 64 pixels wide (the
picture box) with a header: rows, lines per row.
  mn_logo      'The Colonists', 160 x 40 (1 line a row)
  mn_pic_*     64 x 37, 2 lines a row (46 x 37 art centred on its own
               background colour), and the map 64 x 64 (1 line a row)"""
import os
import sys

from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import gen  # noqa: E402
from art import hq  # noqa: E402
import mockup_menu0 as M  # noqa: E402

ROOT = os.path.join(HERE, "..")
MOCK = os.path.join(ROOT, "mockups")
LUT = {gen.CPC_RGB[c]: i for i, c in enumerate(gen.PALETTE)}


def rle(grid):
    """Runs of one ink: a run of 1-15 is one byte (count << 4 | ink); a
    longer one is two (ink, then count 16-255)."""
    out = []
    flat = [c for row in grid for c in row]
    i = 0
    while i < len(flat):
        c = flat[i]
        assert 0 <= c < 16
        n = 1
        while i + n < len(flat) and flat[i + n] == c and n < 255:
            n += 1
        out += [n << 4 | c] if n < 16 else [c, n]
        i += n
    return out


def from_png(name):
    """46 x 37 art -> 64 x 37, its sides in its own background colour."""
    im = Image.open(os.path.join(MOCK, name)).convert("RGB")
    art = [[LUT[im.getpixel((x, y))] for x in range(46)] for y in range(37)]
    grid = []
    for row in art:
        left, right = row[0], row[-1]
        grid.append([left] * 9 + row + [right] * 9)
    return grid


def from_screen(fn):
    """A picture drawn by the mockup into its box -> 64 x 37 (every other
    line of the 74)."""
    s = M.S()
    fn(s)
    return [[s.px[45 + j * 2][93 + i] for i in range(64)] for j in range(37)]


def map_grid():
    s = M.S()
    M.map_pic(s, 0, 0)
    return [[s.px[j][i] for i in range(64)] for j in range(64)]


LOGO_SIZE = 50                  # blackletter point size (drawn 320 wide, halved)
LOGO_TOP = 4                    # its first line
LOGO_ROWS = 53                  # lines the logo may use (the boxes start at 54)
BAYER = [[0, 2], [3, 1]]


def logo_grid():
    """'The Colonists': white at the top fading (dithered) through yellow and
    orange to red, white along the top edges, a dark red outline and a
    black drop shadow."""
    f = ImageFont.truetype(M.BLACKLETTER, LOGO_SIZE)
    m = Image.new("L", (320, 80))
    ImageDraw.Draw(m).text((160, 0), "The Colonists", font=f, fill=255, anchor="mt")
    bb = m.getbbox()
    h = bb[3] - bb[1]
    W = M.W
    g = [[m.getpixel((x * 2, y + bb[1])) > 100 or m.getpixel((x * 2 + 1, y + bb[1])) > 100
          for x in range(W)] for y in range(h)]

    def on(x, y):
        return 0 <= y < h and 0 <= x < W and g[y][x]

    cols = [M.WHITE, M.YELLOW, M.YELLOW, M.ORANGE, M.RED]
    out = [[M.BLACK] * W for _ in range(LOGO_ROWS)]

    def put(x, y, c):
        y += LOGO_TOP
        if 0 <= x < W and 0 <= y < LOGO_ROWS:
            out[y][x] = c

    for y in range(-1, h + 1):                     # outline
        for x in range(W):
            if not on(x, y) and any(on(x + dx, y + dy) for dx in (-1, 0, 1) for dy in (-1, 0, 1)):
                put(x, y, M.DRED)
    for y in range(h):                             # shadow
        for x in range(W):
            if g[y][x]:
                for dx, dy in ((1, 1), (1, 2)):
                    if not on(x + dx, y + dy):
                        put(x + dx, y + dy, M.BLACK)
    def shade(y, x):
        t = y / (h - 1) * (len(cols) - 1)
        i = int(t)
        if i >= len(cols) - 1:
            return cols[-1]
        return cols[i + 1] if (t - i) * 4 > BAYER[y % 2][x % 2] + 0.5 else cols[i]

    for y in range(h):                             # the letters: LETTER, so
        for x in range(W):                         # the menu shades them
            if g[y][x]:
                put(x, y, M.WHITE if not on(x, y - 1) else LETTER)
    assert LOGO_TOP + h + 1 < LOGO_ROWS, "the logo is too tall"
    # each line's letter colours for even and odd x (the dither)
    table = []
    for r in range(LOGO_ROWS):
        y = min(max(r - LOGO_TOP, 0), h - 1)
        table += [shade(y, 0), shade(y, 1)]
    return out, table


LETTER = M.DGREEN               # (not otherwise in the logo: the menu swaps
                                #  it for mn_logo_shade's colours)


def hexs(vals):
    return ", ".join(str(v) for v in vals)


def emit(label, grid, lines):
    data = rle(grid)
    out = [f"{label}:      db {len(grid)}, {lines}        ; rows, lines a row ({len(data)} bytes packed)"]
    for k in range(0, len(data), 24):
        out.append("        db " + hexs(data[k:k + 24]))
    return out, len(data)


def main():
    pics = [
        ("mn_pic_start", from_screen(M.p_start), 2),
        ("mn_pic_load", from_png("disc_46x37.png"), 2),
        ("mn_pic_easy", from_png("peasant_46x37.png"), 2),
        ("mn_pic_normal", from_png("king_46x37.png"), 2),
        ("mn_pic_hard", from_png("queen_46x37.png"), 2),

        ("mn_pic_snd_all", from_png("sound_all_46x37.png"), 2),
        ("mn_pic_snd_fx", from_png("sound_fx_46x37.png"), 2),
        ("mn_pic_snd_off", from_png("sound_off_46x37.png"), 2),
        ("mn_pic_kbd", from_png("keyboard_46x37.png"), 2),
        ("mn_pic_joy", from_png("joystick_46x37.png"), 2),
    ]
    lines = ["; Generated by tools/menu_gen.py - do not edit (the menu's pictures)"]
    total = 0
    grid, table = logo_grid()
    o, n = emit("mn_logo", grid, 1)
    lines += o
    total += n
    lines.append(f"MN_LOGO_MARK equ {LETTER}        ; the logo's letter ink")
    lines.append("; the logo's letter colours, a pair (even x, odd x) for each line")
    for k in range(0, len(table), 24):
        lines.append(("mn_logo_shade:  db " if k == 0 else "        db ") + hexs(table[k:k + 24]))
    total += len(table)
    for label, grid, lr in pics:
        o, n = emit(label, grid, lr)
        lines += o
        total += n
    lines.append(f"MN_PALETTE_COUNT equ 16")
    lines.append("mn_palette:     db " + hexs(gen.PALETTE))
    import title as T
    lines.append(f'mn_version:     db "{T.VERSION}",0')
    with open(os.path.join(ROOT, "src", "data", "menu_data.asm"), "w") as f:
        f.write("\n".join(lines) + "\n")
    print(f"menu graphics: {total} bytes packed")


if __name__ == "__main__":
    main()
