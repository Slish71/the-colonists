"""Mockup: the title screen (no version, moves on by itself after ~4-5 s)
and the menu screen that follows it. Mode 1, the title's four inks:
0 black, 1 yellow, 2 orange, 3 red. Writes mockups/25_title_menu.png."""
import os
import sys

from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import title as T  # noqa: E402

W, H = T.W, T.H


def screen_title():
    px = [[0] * W for _ in range(H)]
    T.centred(px, "The", T.BLACKLETTER, 30, 6, [1, 1, 2], x_off=-40)
    T.centred(px, "Colonists", T.BLACKLETTER, 52, 44, [1, 1, 2, 2])
    T.rom_text_tall(px, "AMSTRAD CPC 6128", 126, 2, 3)
    T.rom_text_tall(px, "version by S.Lishman", 150, 2, 3)
    return px


def bar(px, y, x0, x1, ink):
    for yy in range(y, y + 10):
        for xx in range(x0, x1):
            px[yy][xx] = ink


def frame(px, x0, y0, x1, y1, ink):
    for x in range(x0, x1 + 1):
        px[y0][x] = px[y1][x] = ink
    for y in range(y0, y1 + 1):
        px[y][x0] = px[y][x1] = ink


def screen_menu(sel=1):
    px = [[0] * W for _ in range(H)]
    T.centred(px, "The Colonists", T.BLACKLETTER, 30, 4, [1, 1, 2])
    frame(px, 40, 52, 279, 150, 2)
    items = [("START A NEW GAME", ""),
             ("LEVEL", "< NORMAL >"),
             ("MAP", "< 1 OF 3 >"),
             ("SOUND", "< ALL ON >"),
             ("KEYS", "< KEYBOARD >")]
    for i, (name, val) in enumerate(items):
        y = 62 + i * 17
        if i == sel:
            bar(px, y - 1, 44, 276, 3)               # red bar behind the picked one
        ink = 1 if i == sel else 2
        if val:
            T.rom_text(px, name, y, ink, x0=56)
            T.rom_text(px, val, y, ink, x0=272 - len(val) * 8)
        else:
            T.rom_text(px, name, y, ink)
    desc = {0: "THE GAME BEGINS WITH THESE SETTINGS",
            1: "NORMAL: THE RIVAL IS A FAIR MATCH",
            2: "THE MAP: WHERE YOU AND THE RIVAL START",
            3: "ALL ON, EFFECTS ONLY, OR ALL OFF",
            4: "KEYBOARD (ARROWS) OR JOYSTICK"}[sel]
    T.rom_text(px, desc, 158, 1)
    T.rom_text(px, "UP/DOWN:CHOOSE  LEFT/RIGHT:CHANGE", 176, 2)
    T.rom_text(px, "FIRE:START", 184, 2)
    v = T.VERSION
    T.rom_text(px, v, 192, 3, x0=W - len(v) * 8)
    return px


def img(px):
    im = Image.new("RGB", (W, H))
    im.putdata([T.INKS[c] for row in px for c in row])
    return im.resize((W * 2, H * 2), Image.NEAREST)


def main():
    shots = [("1. TITLE: as now, no version, no PRESS FIRE (moves on after ~4-5 s; fire skips)",
              screen_title()),
             ("2. MENU: LEVEL picked (left/right change it, fire starts the game)", screen_menu(1)),
             ("3. MENU: START A NEW GAME picked", screen_menu(0))]
    out = Image.new("RGB", (W * 2 + 20, (H * 2 + 30) * len(shots) + 10), (24, 24, 24))
    d = ImageDraw.Draw(out)
    for k, (t, px) in enumerate(shots):
        y = 10 + k * (H * 2 + 30)
        d.text((10, y), t, fill=(230, 230, 230))
        out.paste(img(px), (10, y + 16))
    path = os.path.join(HERE, "..", "mockups", "25_title_menu.png")
    out.save(path)
    print(path)


if __name__ == "__main__":
    main()
