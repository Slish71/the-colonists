"""Mockup: the menu as built now (big shaded title, layout 10 lines lower,
two-line descriptions), with four-letter values between the arrows:
LEVEL <EASY> <NORM> <HARD>, MAP <0001>.., SOUND <ALL > <-FX-> <OFF >,
KEYS <KEYS> <JOY >. Writes mockups/40_menu_values.png."""
import os
import sys

from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import mockup_menu0 as M  # noqa: E402
import menu_gen as G  # noqa: E402

ROOT = os.path.join(HERE, "..")
OPTS = ["START", "LOAD", "LEVEL", "MAP", "SOUND", "KEYS"]
VALS = {"LEVEL": ["EASY", "NORM", "HARD"], "MAP": ["0001", "0002", "0003"],
        "SOUND": ["ALL ", "-FX-", "OFF "], "KEYS": ["KEYS", "JOY "]}
PICS = {"LEVEL": ["peasant", "king", "queen"],
        "SOUND": ["sound_all", "sound_fx", "sound_off"], "KEYS": ["keyboard", "joystick"]}
CAPS = {"LEVEL": ["EASY", "NORMAL", "HARD"], "SOUND": ["ALL ON", "EFFECTS ONLY", "ALL OFF"],
        "KEYS": ["KEYBOARD", "JOYSTICK"], "MAP": ["MAP 1", "MAP 2", "MAP 3"]}
DESC = {"LEVEL": [("TIM 'NICE BUT DIM'", "THE POSH GUY FROM THE PUB"),
                  ("KING SUGAR", "FOUNDER OF THE AMSTRAD EMPIRE"),
                  ("QUEEN CARAMEL", "SUGAR TEMPERED IN THE FIRES OF HELL")],
        "SOUND": [("MUSIC AND SOUND EFFECTS", ""), ("SOUND EFFECTS, NO MUSIC", ""),
                  ("NO MUSIC, NO SOUND EFFECTS", "")],
        "KEYS": [("ARROWS TO MOVE, SPACE TO FIRE", ""), ("THE JOYSTICK TO MOVE AND FIRE", "")],
        "MAP": [("WHERE YOU (BLUE) AND THE RIVAL START", "")] * 3}


def screen(sel, setting):
    s = M.S()
    grid, table = G.logo_grid()
    for y, row in enumerate(grid):
        for x, c in enumerate(row):
            s.px[y][x] = table[y * 2 + (x & 1)] if c == G.LETTER else c
    s.frame(4, 54, 86, 76, M.ORANGE)
    for i, name in enumerate(OPTS):
        y = 60 + i * 12
        s.rect(6, y - 2, 82, 11, M.BLACK)
        if i == sel:
            s.rect(6, y - 2, 82, 10, M.RED)
            s.rect(6, y + 8, 82, 1, M.DRED)
        ink = M.YELLOW if i == sel else M.ORANGE
        s.text(10, y, name, ink)
        if name in VALS:
            v = VALS[name][setting.get(name, 0)]
            s.text(62, y, "<" + v + ">", ink)
    s.frame(93, 54, 66, 76, M.GREY)
    name = OPTS[sel]
    k = setting.get(name, 0)
    if name == "MAP":
        g = G.map_grid()
        for j, row in enumerate(g):
            for i, c in enumerate(row):
                s.px[60 + j][94 + i] = c
    elif name in PICS:
        g = G.from_png(PICS[name][k] + "_46x37.png")
        for j, row in enumerate(g):
            for i, c in enumerate(row):
                s.px[55 + j * 2][94 + i] = s.px[56 + j * 2][94 + i] = c
    s.ctext(126, 132, CAPS[name][k], M.WHITE)
    a, b = DESC[name][k]
    s.ctext(80, 146, a, M.YELLOW)
    if b:
        s.ctext(80, 155, b, M.YELLOW)
    s.ctext(80, 169, "UP/DOWN:CHOOSE  LEFT/RIGHT:CHANGE", M.ORANGE)
    s.ctext(80, 179, "FIRE:START THE GAME", M.ORANGE)
    v = "V0.5.40"
    s.text(M.W - len(v) * 4, 192, v, M.RED)
    return M.img(s)


def main():
    base = {"LEVEL": 1, "MAP": 0, "SOUND": 0, "KEYS": 0}
    shots = [
        ("LEVEL: NORMAL", screen(2, base)),
        ("LEVEL: HARD", screen(2, dict(base, LEVEL=2))),
        ("MAP: 0001", screen(3, base)),
        ("SOUND: -FX-", screen(4, dict(base, SOUND=1))),
        ("KEYS: JOY", screen(5, dict(base, KEYS=1))),
        ("LEVEL: EASY", screen(2, dict(base, LEVEL=0))),
    ]
    W4, H2 = M.W * 4, M.H * 2
    out = Image.new("RGB", (2 * (W4 + 20) + 10, 3 * (H2 + 30) + 10), (24, 24, 24))
    d = ImageDraw.Draw(out)
    for k, (t, im) in enumerate(shots):
        x, y = 10 + (k % 2) * (W4 + 20), 10 + (k // 2) * (H2 + 30)
        d.text((x, y), t, fill=(230, 230, 230))
        out.paste(im, (x, y + 16))
    p = os.path.join(ROOT, "mockups", "40_menu_values.png")
    out.save(p)
    print(p)


if __name__ == "__main__":
    main()
