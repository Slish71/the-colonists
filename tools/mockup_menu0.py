"""Mockup: the menu screen in Mode 0 (160x200, the map's 16 inks), the user's
layout: options on the left (text with < >, the picked one on a red bar),
a picture on the right for the picked option:
  START  - your HQ, ready
  LEVEL  - the rival you face: easy / normal / hard (cartoon portraits)
  MAP    - the real map as a minimap, both HQs marked
  SOUND  - a loudspeaker: all on / effects only / off
  KEYS   - keyboard or joystick
Writes mockups/26_menu_mode0.png."""
import os
import sys

from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import gen  # noqa: E402
from narrow_font import NARROW  # noqa: E402
from art import hq  # noqa: E402

W, H = 160, 200
BLACK, DGREEN, GREEN, LIME, DBLUE, BLUE, SKY, OLIVE = 0, 1, 2, 3, 4, 5, 6, 7
PALE, DRED, ORANGE, GREY, WHITE, PINK, RED, YELLOW = 8, 9, 10, 11, 12, 13, 14, 15
BLACKLETTER = "C:/Windows/Fonts/OLDENGL.TTF"


class S:
    def __init__(self):
        self.px = [[BLACK] * W for _ in range(H)]

    def put(self, x, y, c):
        if 0 <= x < W and 0 <= y < H:
            self.px[y][x] = c

    def rect(self, x, y, w, h, c):
        for j in range(h):
            for i in range(w):
                self.put(x + i, y + j, c)

    def frame(self, x, y, w, h, c):
        self.rect(x, y, w, 1, c)
        self.rect(x, y + h - 1, w, 1, c)
        self.rect(x, y, 1, h, c)
        self.rect(x + w - 1, y, 1, h, c)

    def text(self, x, y, s, ink):
        for n, ch in enumerate(s):
            g = NARROW.get(ch, NARROW[" "])
            for j in range(7):
                for i in range(3):
                    if g[j][i] == "#":
                        self.put(x + n * 4 + i, y + j, ink)

    def ctext(self, cx, y, s, ink):
        self.text(cx - len(s) * 2, y, s, ink)

    def art(self, x, y, rows, sx=1, sy=None):
        sy = sx if sy is None else sy
        for j, row in enumerate(rows):
            for i, ch in enumerate(row):
                if ch != ".":
                    self.rect(x + i * sx, y + j * sy, sx, sy, int(ch, 16))

    def grid(self, x, y, g, sx=1, sy=1):
        for j, row in enumerate(g):
            for i, c in enumerate(row):
                if c is not None:
                    self.rect(x + i * sx, y + j * sy, sx, sy, c)


def logo(s):
    """'The Colonists' in blackletter, yellow to orange, a red shadow: drawn
    at 320 wide and halved across (Mode 0 pixels are 2 wide)."""
    f = ImageFont.truetype(BLACKLETTER, 30)
    m = Image.new("L", (320, 40))
    ImageDraw.Draw(m).text((160, 2), "The Colonists", font=f, fill=255, anchor="mt")
    for y in range(40):
        for x in range(W):
            if m.getpixel((x * 2, y)) > 100 or m.getpixel((x * 2 + 1, y)) > 100:
                s.put(x + 1, y + 3, RED)           # shadow
    for y in range(40):
        for x in range(W):
            if m.getpixel((x * 2, y)) > 100 or m.getpixel((x * 2 + 1, y)) > 100:
                s.put(x, y + 2, YELLOW if y < 18 else ORANGE)


def pad(rows, w=16):
    return [(r + "." * w)[:w] for r in rows]


# the rival, by level: 16 x 20, drawn at 2x
RIVAL_EASY = pad([
    "................",
    ".....555555.....",
    "....55555555....",
    "...5ffffffff5...",
    "...dddddddddd...",
    "..dddddddddddd..",
    "..dd00dddd00dd..",
    "..dd0cdddd0cdd..",
    "..dddddddddddd..",
    "..ddddd99ddddd..",
    "..ddeddddddedd..",
    "..ddd0dddd0ddd..",
    "...ddd0000ddd...",
    "....dddddddd....",
    ".....dddddd.....",
    "....55555555....",
    "...555ffff555...",
    "..55555ff55555..",
    "..555555555555..",
    "..555555555555..",
])
RIVAL_NORMAL = pad([
    ".......ee.......",
    "......eeee......",
    "....bbbbbbbb....",
    "...bbcbbbbbbb...",
    "..bbbbbbbbbbbb..",
    "..b0000000000b..",
    "..bddddddddddb..",
    "..bd00dddd00db..",
    "..bddddddddddb..",
    "..bdddd99ddddb..",
    "..bd99999999db..",
    "..bdd999999ddb..",
    "..bddd0000dddb..",
    "...bddddddddb...",
    "....bbbbbbbb....",
    "...eeeeeeeeee...",
    "..eeeebbbbeeee..",
    "..eeeeebbeeeee..",
    "..eeeeeeeeeeee..",
    "..eeeeeeeeeeee..",
])
RIVAL_HARD = pad([
    "c..............c",
    "cc............cc",
    ".cc..000000..cc.",
    "..c0000000000c..",
    "..000000000000..",
    "..0ddddddddd00..",
    "..0dee0dee0dd0..",
    "..0deedddeeddd..",
    "..0dd9dddddd00..",
    "..0ddd9ddddd00..",
    "..0dd0000000d0..",
    "..000eeeeee000..",
    "..000000000000..",
    "...0000000000...",
    "....00000000....",
    "...9999999999...",
    "..999e0ee0e999..",
    "..9999eeee9999..",
    "..999999999999..",
    "..999999999999..",
])
SPEAKER = pad([
    "......bb........",
    ".....bcb........",
    "....bccb........",
    "bbbbcccb........",
    "bccccccb........",
    "bccccccb........",
    "bccccccb........",
    "bbbbcccb........",
    "....bccb........",
    ".....bcb........",
    "......bb........",
])
NOTES = pad([
    "....ffff",
    "....f..f",
    "....f..f",
    "....f..f",
    "..fff.ff",
    ".ffff.ff",
    "..ff....",
], 8)
KEYBOARD = pad([
    "bbbbbbbbbbbbbbbbbbbbbbbb",
    "bcbcbcbcbcbcbcbcbcbcbcbb",
    "bbbbbbbbbbbbbbbbbbbbbbbb",
    "bcbcbcbcbcbcbcbcbcbcbcbb",
    "bbbbbbbbbbbbbbbbbbbbbbbb",
    "bbcbcbcbcbcbcbcbcbcbcbbb",
    "bbbbbbbbbbbbbbbbbbbbbbbb",
    "bbbbbccccccccccccbbbbbbb",
    "bbbbbbbbbbbbbbbbbbbbbbbb",
], 24)
JOYSTICK = pad([
    "......ee........",
    ".....eeee.......",
    ".....eeee.......",
    "......ee........",
    "......bb........",
    "......bb........",
    "......bb........",
    "......bb........",
    "...bbbbbbbbb....",
    "..bbeebbbbbbb...",
    "..bbbbbbbbbbbb..",
    "..999999999999..",
], 16)


def map_pic(s, x, y):
    """The real map, a pixel a cell (as the minimap draws it)."""
    m = gen.make_map() if hasattr(gen, "make_map") else None
    if m is None:
        r = gen.gen_map() if hasattr(gen, "gen_map") else None
        m = r[0] if isinstance(r, tuple) else r
    ink = [2, 3, 1, 1, 11, 4, 8, 11, 2, 7, 3, 11, 7, 12, 7, 8]
    for j in range(64):
        for i in range(64):
            s.put(x + i, y + j, ink[m[j][i] & 15])
    for (hx, hy, c) in ((48, 21, BLUE), (26, 55, RED)):     # the two HQs
        s.rect(x + hx - 1, y + hy - 1, 3, 3, c)


OPTIONS = ["START", "LOAD", "LEVEL", "MAP", "SOUND", "KEYS"]


def p_portrait(name):
    def f(s):
        from PIL import Image as _I
        im = _I.open(os.path.join(HERE, "..", "mockups", name)).convert("RGB")
        lut = {gen.CPC_RGB[c]: i for i, c in enumerate(gen.PALETTE)}
        for y in range(37):
            for x in range(46):
                c = lut[im.getpixel((x, y))]
                s.put(102 + x, 45 + y * 2, c)
                s.put(102 + x, 46 + y * 2, c)
    return f


VALUES = {"LEVEL": "N", "MAP": "1", "SOUND": "A", "KEYS": "K"}


def menu(sel, pic, caption, desc, value=None):
    s = S()
    logo(s)
    s.frame(4, 44, 86, 76, ORANGE)                 # options (wider)
    for i, name in enumerate(OPTIONS):
        y = 50 + i * 12
        if i == sel:
            s.rect(6, y - 2, 82, 10, RED)          # shaded bar: red with a darker edge
            s.rect(6, y + 8, 82, 1, DRED)
        ink = YELLOW if i == sel else ORANGE
        s.text(10, y, name, ink)
        v = VALUES.get(name)
        if i == sel and value:
            v = value
        if v:
            s.text(64, y, "< " + v + " >", ink)    # the setting between the arrows
    s.frame(92, 44, 66, 76, GREY)                  # the picture: the map's size
    pic(s)
    s.ctext(125, 122, caption, WHITE)              # its caption below it
    s.ctext(80, 138, desc, YELLOW)
    s.ctext(80, 156, "UP/DOWN:CHOOSE  LEFT/RIGHT:CHANGE", ORANGE)
    s.ctext(80, 166, "FIRE:START THE GAME", ORANGE)
    v = "V0.5.33"
    s.text(W - len(v) * 4, 192, v, RED)
    return s


def p_start(s):
    s.rect(93, 45, 64, 74, GREEN)
    s.grid(109, 52, hq(cloth=True), 2, 2)


def p_rival(rows):
    def f(s):
        s.rect(82, 46, 72, 66, DBLUE)       # a backdrop (the warlord is dark)
        s.art(102, 50, rows, 2, 3)          # (Mode 0 pixels are wide: taller)
    return f


def p_map(s):
    map_pic(s, 93, 50)


def p_sound(mode):
    def f(s):
        s.art(96, 60, SPEAKER, 2, 4)
        if mode == 0:
            s.art(122, 58, NOTES, 2, 4)
        if mode == 1:
            for k in range(3):                     # effects: little sound waves
                s.rect(124 + k * 5, 64 - k * 2, 2, 10 + k * 4, WHITE)
        if mode == 2:
            for k in range(14):                    # off: a red cross
                s.rect(96 + k * 2, 56 + k * 2, 3, 2, RED)
                s.rect(122 - k * 2, 56 + k * 2, 3, 2, RED)
    return f


def p_keys(joy):
    def f(s):
        if joy:
            s.rect(93, 45, 64, 74, DBLUE)
            s.art(109, 54, JOYSTICK, 2, 5)
        else:
            s.art(94, 64, KEYBOARD, 2, 4)
    return f


def img(s):
    im = Image.new("RGB", (W, H))
    im.putdata([gen.CPC_RGB[gen.PALETTE[c]] for row in s.px for c in row])
    return im.resize((W * 4, H * 2), Image.NEAREST)


def main():
    shots = [
        ("START", menu(0, p_start, "READY", "START A GAME WITH THESE SETTINGS")),
        ("LOAD", menu(1, p_portrait("disc_46x37.png"), "SAVED GAMES", "LOAD A SAVED GAME FROM THE DISC")),
        ("LEVEL: EASY", menu(2, p_portrait("peasant_46x37.png"), "EASY", "A PEASANT - GENTLE AND SLOW", "E")),
        ("LEVEL: NORMAL", menu(2, p_portrait("king_46x37.png"), "NORMAL", "THE KING - A FAIR MATCH", "N")),
        ("LEVEL: HARD", menu(2, p_portrait("queen_46x37.png"), "HARD", "THE QUEEN - STRONG FROM THE START", "H")),
        ("MAP", menu(3, p_map, "MAP 1 OF 3", "WHERE YOU (BLUE) AND THE RIVAL START", "1")),
        ("SOUND: ALL ON", menu(4, p_portrait("sound_all_46x37.png"), "ALL ON", "MUSIC AND SOUND EFFECTS", "A")),
        ("SOUND: EFFECTS ONLY", menu(4, p_portrait("sound_fx_46x37.png"), "EFFECTS ONLY", "SOUND EFFECTS, NO MUSIC", "E")),
        ("SOUND: ALL OFF", menu(4, p_portrait("sound_off_46x37.png"), "ALL OFF", "NO MUSIC, NO SOUND EFFECTS", "O")),
        ("KEYS: KEYBOARD", menu(5, p_portrait("keyboard_46x37.png"), "KEYBOARD", "ARROWS TO MOVE, SPACE TO FIRE", "K")),
        ("KEYS: JOYSTICK", menu(5, p_keys(True), "JOYSTICK", "THE JOYSTICK TO MOVE AND FIRE", "J")),
    ]
    cols = 2
    import mockup_menu as M1
    t = M1.img(M1.screen_title()).resize((W * 4, H * 2))
    shots = [("TITLE (on loading: ~4-5 s, fire skips)", t)] + shots
    rows = (len(shots) + 1) // 2
    out = Image.new("RGB", (cols * (W * 4 + 20) + 10, rows * (H * 2 + 30) + 10), (24, 24, 24))
    d = ImageDraw.Draw(out)
    for k, (t, s) in enumerate(shots):
        x, y = 10 + (k % cols) * (W * 4 + 20), 10 + (k // cols) * (H * 2 + 30)
        d.text((x, y), t, fill=(230, 230, 230))
        out.paste(s if isinstance(s, Image.Image) else img(s), (x, y + 16))
    path = os.path.join(HERE, "..", "mockups", "32_title_menu.png")
    out.save(path)
    print(path)


if __name__ == "__main__":
    main()
