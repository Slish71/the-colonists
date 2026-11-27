"""Mockup: saving and loading. In the game, ESC pauses with a small box
(CONTINUE / SAVE GAME / QUIT TO MENU); SAVE GAME lists the slots; a full
disc asks for another. On the menu, LOAD lists the saves on the disc in the
options box, the picked one's level picture beside it.
Writes mockups/39_save_load.png."""
import os
import sys

from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import gen  # noqa: E402
import mockup_menu0 as M  # noqa: E402
import menu_gen as G  # noqa: E402

ROOT = os.path.join(HERE, "..")
BLACK, DBLUE, BLUE = M.BLACK, 4, 5
ORANGE, GREY, WHITE, RED, YELLOW, DRED = M.ORANGE, M.GREY, M.WHITE, M.RED, M.YELLOW, M.DRED

SLOTS = [("NORMAL", "MAP 1", "1:24:10"), None, ("HARD", "MAP 1", "0:12:45"), None]


class O(M.S):
    """An overlay: None = see through."""
    def __init__(self, h=200):
        self.px = [[None] * M.W for _ in range(h)]


def box(o, x, y, w, h, title):
    o.rect(x, y, w, h, BLACK)
    o.frame(x, y, w, h, ORANGE)
    o.rect(x + 1, y + 1, w - 2, 10, DRED)
    o.ctext(x + w // 2, y + 3, title, YELLOW)


def rows(o, x, y, w, items, sel):
    for i, t in enumerate(items):
        yy = y + i * 11
        if i == sel:
            o.rect(x, yy - 2, w, 10, RED)
        o.text(x + 3, yy, t, YELLOW if i == sel else ORANGE)


def slot_text(i, s):
    if s is None:
        return f"{i + 1}  - EMPTY -"
    return f"{i + 1}  {s[0]:<6}  {s[1]}  {s[2]}"


def game_screen(o):
    """The map from mockup 22 under an overlay (6 x 3 a Mode 0 pixel)."""
    src = Image.open(os.path.join(ROOT, "mockups", "22_panel_full.png")).convert("RGB")
    base = src.crop((10, 28, 970, 628))
    for y, row in enumerate(o.px[:200]):
        for x, c in enumerate(row):
            if c is not None and y * 3 < base.height:
                rgb = gen.CPC_RGB[gen.PALETTE[c]]
                base.paste(rgb, (x * 6, y * 3, x * 6 + 6, y * 3 + 3))
    return base.resize((640, 400), Image.NEAREST)


def pause():
    o = O()
    box(o, 36, 40, 88, 66, "PAUSED")
    rows(o, 40, 56, 80, ["CONTINUE", "SAVE GAME", "QUIT TO MENU"], 1)
    o.ctext(80, 94, "ESC:CONTINUE", WHITE)
    return game_screen(o)


def save_slots():
    o = O()
    box(o, 6, 26, 148, 100, "SAVE GAME - WHICH SLOT?")
    rows(o, 14, 46, 132, [slot_text(i, s) for i, s in enumerate(SLOTS)], 1)
    o.ctext(80, 92, "SAVES ON THIS DISC: 2 OF 4", WHITE)
    o.ctext(80, 112, "UP/DOWN:PICK FIRE:SAVE ESC:BACK", ORANGE)
    return game_screen(o)


def overwrite():
    o = O()
    box(o, 10, 40, 140, 44, "SLOT 1 HAS A SAVE")
    o.ctext(80, 56, "NORMAL  MAP 1  1:24:10", WHITE)
    o.ctext(80, 70, "FIRE:SAVE OVER IT  ESC:BACK", ORANGE)
    return game_screen(o)


def no_space():
    o = O()
    box(o, 8, 36, 144, 64, "NOT ENOUGH SPACE")
    o.ctext(80, 52, "THIS SAVE NEEDS 22K, THE DISC", WHITE)
    o.ctext(80, 61, "HAS 9K FREE", WHITE)
    o.ctext(80, 76, "INSERT ANOTHER DISC: FIRE", YELLOW)
    o.ctext(80, 87, "ESC:CANCEL", ORANGE)
    return game_screen(o)


def saving():
    o = O()
    box(o, 30, 50, 100, 30, "SAVING")
    o.ctext(80, 66, "SLOT 2 ...", WHITE)
    return game_screen(o)


def menu_load(sel):
    """The menu's LOAD: the options box lists the saves."""
    s = M.S()
    grid, table = G.logo_grid()
    for y, row in enumerate(grid):
        for x, c in enumerate(row):
            if c == G.LETTER:
                c = table[y * 2 + (x & 1)]
            s.px[y][x] = c
    s.frame(4, 54, 86, 76, ORANGE)
    s.text(10, 58, "LOAD WHICH GAME?", WHITE)
    for i, sl in enumerate(SLOTS):
        y = 72 + i * 12
        t = f"{i + 1} {sl[0]} {sl[2]}" if sl else f"{i + 1} - EMPTY -"
        if i == sel:
            s.rect(6, y - 2, 82, 10, RED)
            s.rect(6, y + 8, 82, 1, DRED)
        s.text(10, y, t, YELLOW if i == sel else (ORANGE if sl else GREY))
    s.frame(93, 54, 66, 76, GREY)
    lvl = SLOTS[sel][0]
    pic = {"EASY": "peasant", "NORMAL": "king", "HARD": "queen"}[lvl]
    g = G.from_png(f"{pic}_46x37.png")
    for j, row in enumerate(g):
        for i, c in enumerate(row):
            s.px[55 + j * 2][94 + i] = c
            s.px[56 + j * 2][94 + i] = c
    s.ctext(126, 132, f"{lvl}  {SLOTS[sel][1]}", WHITE)
    s.ctext(80, 148, f"PLAYED FOR {SLOTS[sel][2]}", YELLOW)
    s.ctext(80, 157, "34 BUILDINGS, 12 SOLDIERS", YELLOW)
    s.ctext(80, 166, "UP/DOWN:PICK  FIRE:LOAD", ORANGE)
    s.ctext(80, 176, "ESC:BACK TO THE MENU", ORANGE)
    return M.img(s).resize((640, 400), Image.NEAREST)


def main():
    shots = [
        ("1. In the game, ESC: the game stops, a box over the map", pause()),
        ("2. SAVE GAME: four slots (level, map, time played)", save_slots()),
        ("3. A slot already used: check first", overwrite()),
        ("4. Saving", saving()),
        ("5. Not enough room on the disc: swap discs or cancel", no_space()),
        ("6. Menu, LOAD: the saves on the disc in the drive", menu_load(0)),
    ]
    cols = 2
    out = Image.new("RGB", (cols * 660 + 10, 3 * 430 + 10), (24, 24, 24))
    d = ImageDraw.Draw(out)
    for k, (t, im) in enumerate(shots):
        x, y = 10 + (k % cols) * 660, 10 + (k // cols) * 430
        d.text((x, y), t, fill=(230, 230, 230))
        out.paste(im, (x, y + 16))
    path = os.path.join(ROOT, "mockups", "39_save_load.png")
    out.save(path)
    print(path)


if __name__ == "__main__":
    main()
