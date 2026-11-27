"""Pictures for the draft manual: every building drawn from the game's own art
(on grass, Mode 0 pixels twice as wide as tall), and the menu screens as built
(gilded frames, four-letter values, the level names). Writes PNGs to the
folder given on the command line."""
import os
import sys

from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import gen  # noqa: E402
import mockup_menu0 as M  # noqa: E402
import menu_gen as G  # noqa: E402
import mockup_menu_now as N  # noqa: E402
from mockup_ornate import gilt  # noqa: E402
from art import BUILDINGS, hq, guardhut, tower  # noqa: E402

OUT = sys.argv[1] if len(sys.argv) > 1 else "."
RGB = [gen.CPC_RGB[c] for c in gen.PALETTE]


def grid_img(g, sx, sy):
    h, w = len(g), len(g[0])
    im = Image.new("RGB", (w, h))
    im.putdata([RGB[c] for row in g for c in row])
    return im.resize((w * sx, h * sy), Image.NEAREST)


def building(art, seed):
    g = gen.stamp(gen.grass(seed, 16, 32), art)
    return grid_img(g, 8, 4)                     # 128 x 128


def buildings():
    arts = {"HQ": hq(cloth=True), "GUARD HUT": guardhut(cloth=True), "TOWER": tower(cloth=True)}
    for k, a in BUILDINGS.items():
        arts.setdefault(k, a)
    for i, (name, art) in enumerate(arts.items()):
        fn = "b_" + name.lower().replace(" ", "_") + ".png"
        building(art, 400 + i).save(os.path.join(OUT, fn))


def menu(sel, setting, loadlist=False):
    s = M.S()
    grid, table = G.logo_grid()
    for y, row in enumerate(grid):
        for x, c in enumerate(row):
            s.px[y][x] = table[y * 2 + (x & 1)] if c == G.LETTER else c
    if loadlist:
        s.text(9, 58, "LOAD WHICH GAME?", M.WHITE)
        rows = ["1 NORMAL 1:24:10", "2 - EMPTY -", "3 HARD 0:12:45", "4 - EMPTY -"]
        for i, t in enumerate(rows):
            y = 72 + i * 12
            if i == 0:
                s.rect(4, y - 2, 84, 10, M.RED)
                s.rect(4, y + 8, 84, 1, M.DRED)
            ink = M.YELLOW if i == 0 else (M.ORANGE if "EMPTY" not in t else M.GREY)
            s.text(9, y, t, ink)
        pic, cap = "king", "NORMAL MAP 1"
        lines = ("PLAYED FOR 1:24:10", "34 BUILDINGS, 12 SOLDIERS")
        keys = ("UP/DOWN:PICK  FIRE:LOAD", "ESC:BACK TO THE MENU")
    else:
        for i, name in enumerate(N.OPTS):
            y = 60 + i * 12
            if i == sel:
                s.rect(4, y - 2, 84, 10, M.RED)
                s.rect(4, y + 8, 84, 1, M.DRED)
            ink = M.YELLOW if i == sel else M.ORANGE
            s.text(9, y, name, ink)
            if name in N.VALS:
                s.text(61, y, "<" + N.VALS[name][setting[name]] + ">", ink)
        name = N.OPTS[sel]
        k = setting.get(name, 0)
        pic = N.PICS.get(name, [None])[k] if name in N.PICS else None
        cap = N.CAPS[name][k] if name in N.CAPS else "READY"
        lines = N.DESC[name][k] if name in N.DESC else ("START A GAME WITH THESE SETTINGS", "")
        keys = ("UP/DOWN:CHOOSE  LEFT/RIGHT:CHANGE", "FIRE:START THE GAME")
        if name == "MAP":
            g = G.map_grid()
            for j, row in enumerate(g):
                for i, c in enumerate(row):
                    s.px[60 + j][94 + i] = c
    if pic:
        g = G.from_png(pic + "_46x37.png")
        for j, row in enumerate(g):
            for i, c in enumerate(row):
                s.px[55 + j * 2][94 + i] = s.px[56 + j * 2][94 + i] = c
    elif not loadlist and N.OPTS[sel] == "START":
        M.p_start_at = None
        s.rect(94, 55, 64, 74, M.GREEN)
        s.grid(110, 62, hq(cloth=True), 2, 2)
    gilt(s, (2, 52, 89, 131))
    gilt(s, (92, 52, 159, 131))
    s.ctext(126, 134, cap, M.WHITE)
    s.ctext(80, 146, lines[0], M.YELLOW)
    if lines[1]:
        s.ctext(80, 155, lines[1], M.YELLOW)
    s.ctext(80, 169, keys[0], M.ORANGE)
    s.ctext(80, 179, keys[1], M.ORANGE)
    v = "V0.6.05"
    s.text(M.W - len(v) * 4, 192, v, M.RED)
    return M.img(s)


def menus():
    base = {"LEVEL": 1, "MAP": 0, "SOUND": 0, "KEYS": 0}
    shots = {
        "menu_start": (0, base), "menu_easy": (2, dict(base, LEVEL=0)),
        "menu_normal": (2, base), "menu_hard": (2, dict(base, LEVEL=2)),
        "menu_map": (3, base), "menu_sound": (4, dict(base, SOUND=1)),
        "menu_keys": (5, dict(base, KEYS=1)),
    }
    for fn, (sel, st) in shots.items():
        menu(sel, st).save(os.path.join(OUT, fn + ".png"))
    menu(1, base, loadlist=True).save(os.path.join(OUT, "menu_load.png"))


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    buildings()
    menus()
    print("ok")
