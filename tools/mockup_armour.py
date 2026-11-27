"""Mockup: ordering weapons like tools (priority + how many).
  NOW: the TOOLS page as it is.
  A: swords, shields and helms added under the tools (rows packed to 9 lines).
  B: their own ARMOUR tab between TOOLS and MILITARY; PAUSED moves to the
     panel's top line, far right.
Writes mockups/35_armour_page.png."""
import os
import sys

from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import gen  # noqa: E402
from mockup_pages_m0 import (Screen, BLACK, BBLUE, SKY, DRED, ORANGE, GREY, WHITE,  # noqa: E402
                             PALE, RED, YELLOW, OLIVE, PINK)
from mockup_tools_page import Panel  # noqa: E402
from mockup_pages import ICONS  # noqa: E402

TOOL_INKS = (WHITE, YELLOW, OLIVE)
INKS = {13: (WHITE, GREY, DRED), 14: (WHITE, YELLOW, RED), 27: (WHITE, GREY, SKY)}
# name, good, priority (0 off, 1-4 = P4..P1), ordered, store, waiting, making
TOOLS = [("SHOVELS", 17, 3, 0, 1, 0, 0), ("HAMMERS", 18, 2, 0, 0, 0, 0), ("AXES", 19, 4, 1, 0, 1, 1),
         ("SAWS", 20, 3, 0, 1, 0, 0), ("PICKS", 21, 4, 2, 2, 0, 0), ("FISH RODS", 22, 1, 0, 1, 0, 0),
         ("SCYTHES", 23, 3, 0, 0, 0, 0), ("CLEAVERS", 24, 1, 0, 1, 0, 0), ("PLIERS", 25, 2, 0, 0, 0, 0),
         ("STAFFS", 26, 2, 0, 3, 0, 0)]
WEAPONS = [("SWORDS", 13, 4, 2, 1, 1, 1), ("SHIELDS", 14, 3, 2, 0, 1, 0), ("HELMS", 27, 0, 0, 0, 0, 0)]
TABS = ["GOODS", "BUILD", "JOBS", "TOOLS", "MILITARY"]


def tabs(s, names, active, paused):
    d = 1                                       # byte columns, as pg_tabs
    for name in names:
        w = 2 * len(name) + 1
        if name == active:
            s.rect(d * 2, 0, w * 2, 10, ORANGE)
            s.text(d * 2 + 2, 1, name, WHITE)
        else:
            s.rect(d * 2, 2, w * 2, 8, DRED)
            s.text(d * 2 + 2, 2, name, PALE)
        d += w + 1
    if paused:
        s.text((80 - 13) * 2, 1, "PAUSED", YELLOW)
    s.rect(0, 10, 160, 1, ORANGE)
    s.rect(0, 143, 160, 1, ORANGE)
    s.rect(0, 10, 2, 134, ORANGE)
    s.rect(158, 10, 2, 134, ORANGE)


def row(s, y, item, picked, gap):
    name, g, pri, order, store, wait, make = item
    if picked:
        s.rect(2, y - 2, 156, gap - 1, BBLUE)
    paper = BBLUE if picked else None
    s.icon(4, y, ICONS[g - 1], INKS.get(g, TOOL_INKS))
    s.text(16, y, name, WHITE)
    if pri:
        s.text(56, y, f"P{5 - pri}", WHITE)
    else:
        s.text(56, y, "OFF", GREY)
    s.text(82, y, f"{order:2d}", WHITE if order else GREY)
    s.text(108, y, f"{store:2d}", SKY)
    s.text(128, y, f"{wait:2d}", RED if wait else SKY)
    s.text(148, y, f"{make:2d}", SKY)


def page(names, active, paused, head, items, sel, gap, divider=None):
    s = Screen()
    tabs(s, names, active, paused)
    s.text(4, 13, head, YELLOW)
    for x, w in ((56, "PRI"), (78, "QTY"), (96, "STORE"), (120, "WAIT"), (140, "MAKE")):
        s.text(x, 13, w, YELLOW)
    for i, it in enumerate(items):
        y = 25 + i * gap
        row(s, y, it, i == sel, gap + 1 if gap < 12 else 11 + 1)
    if divider is not None:
        s.rect(2, 25 + divider * gap - 2, 156, 1, ORANGE)
    return s


def panel(line0, line1, paused):
    p = Panel()
    p.text(0, 0, line0, 2)
    if paused:
        x0 = 320 - 6 * 8 - 14
        p.rect(x0, 1, 3, 14, 1)                 # the pause sign
        p.rect(x0 + 5, 1, 3, 14, 1)
        from narrow_font import NARROW
        for n, ch in enumerate("PAUSED"):
            g = NARROW[ch]
            for j in range(7):
                for i in range(3):
                    if g[j][i] == "#":
                        p.rect(x0 + 12 + n * 8 + i * 2, 1 + j * 2, 2, 2, 2)
    p.text(0, 8, line1, 1)
    p.text(0, 40, "UP/DOWN:PICK  LEFT/RIGHT:PRIORITY (P1 MOST)  < >:QTY  TAB:NEXT  ESC:BACK", 3)
    return p


def to_img(s, p):
    top = Image.new("RGB", (160, 144))
    for y in range(144):
        for x in range(160):
            top.putpixel((x, y), gen.CPC_RGB[gen.PALETTE[s.px[y][x]]])
    top = top.resize((640, 288), Image.NEAREST)
    pinks = [gen.CPC_RGB[c] for c in gen.PANEL_PALETTE]
    bot = Image.new("RGB", (320, 48))
    for y in range(48):
        for x in range(320):
            bot.putpixel((x, y), pinks[p.px[y][x]])
    bot = bot.resize((640, 96), Image.NEAREST)
    out = Image.new("RGB", (640, 288 + 8 + 96))
    out.paste(top, (0, 0))
    out.paste(bot, (0, 296))
    return out


def main():
    shots = []
    names = TABS[:4] + ["ARMOUR"] + TABS[4:]
    s = page(names, "TOOLS", False, "TOOL", TOOLS, 7, 12)
    shots.append(("TOOLS: QTY, the columns lined up", to_img(s, panel(
        "CLEAVER: FOR BUTCHERS", "0 WAITING FOR ONE   0 BEING MADE   0 ORDERED", True))))
    s = page(names, "ARMOUR", False, "WEAPON", WEAPONS, 0, 12)
    shots.append(("ARMOUR: the weaponsmith's swords, shields and helms", to_img(s, panel(
        "SWORD: MADE BY THE WEAPONSMITH, FOR KNIGHTS", "1 WAITING FOR ONE   1 BEING MADE   2 ORDERED",
        True))))
    W = 640 * 2 + 60
    img = Image.new("RGB", (W, 392 + 40), (24, 24, 24))
    d = ImageDraw.Draw(img)
    for i, (title, im) in enumerate(shots):
        x = 20 + i * 660
        d.text((x, 10), title, fill=(230, 230, 230))
        img.paste(im, (x, 30))
    path = os.path.join(HERE, "..", "mockups", "35_armour_page.png")
    img.save(path)
    print(path)


if __name__ == "__main__":
    main()
