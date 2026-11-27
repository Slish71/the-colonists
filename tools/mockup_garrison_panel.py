"""Mockup: setting how many soldiers a tower keeps, in the map panel.
Writes mockups/32_garrison_panel.png."""
import os
import sys

from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from mockup_panel_full import S1, panel_img, top_img_map, compose  # noqa: E402

ROOT = os.path.join(HERE, "..")


def panel(info1, info2, msg, help1, help2):
    """The map panel as in the game: bracketed info rows (yellow), the
    message row (white), the key help (orange)."""
    s = S1()
    top = 152
    for (y0, pen) in ((0, 2), (16, 1), (32, 3)):
        for x in (0, 319):
            s.rect(x, top + y0 + 1, 1, 13, pen)
        s.rect(0, top + y0, 3, 1, pen)
        s.rect(0, top + y0 + 14, 3, 1, pen)
        s.rect(317, top + y0, 3, 1, pen)
        s.rect(317, top + y0 + 14, 3, 1, pen)
    s.text(4, top, info1, 2)
    s.text(4, top + 8, info2, 2)
    s.text(4, top + 16, msg, 1)
    s.text(4, top + 32, help1, 3)
    s.text(4, top + 40, help2, 3)
    return s


NORMAL_KEYS = ("B:BUILD  F:FLAG  R:ROAD  D:DEMOLISH  G:GEOLOGIST  A:ATTACK  M:MAP  S:SOUND",
               "FIRE ON A BUILDING: ITS PAGE (HUT OR TOWER: HOW MANY IT KEEPS)")
STEPS = [
    ("1. Cursor on your tower (as now): what is inside",
     panel("X:41 Y:27  TOWER (GUARDED)",
           "6 OF 6 INSIDE: 2 KNIGHTS, 1 MAN-AT-ARMS, 2 FOOTMEN, 1 MILITIA",
           "", *NORMAL_KEYS), True),
    ("2. Fire: the panel sets how many it keeps (LEFT/RIGHT; the game carries on)",
     panel("X:41 Y:27  TOWER  -  KEEP  < 1 >  OF 6",
           "6 OF 6 INSIDE: 2 KNIGHTS, 1 MAN-AT-ARMS, 2 FOOTMEN, 1 MILITIA",
           "5 WILL WALK BACK TO THE HQ  -  THE WEAKEST LEAVE FIRST",
           "LEFT/RIGHT: HOW MANY TO KEEP (1 TO 6)",
           "FIRE OR ESC: DONE"), False),
    ("3. Done: they walk back (shown as soldiers on the roads); the tower remembers its setting",
     panel("X:41 Y:27  TOWER (GUARDED)  -  KEEPS 1 OF 6",
           "1 INSIDE: 1 KNIGHT",
           "5 SOLDIERS WALKING BACK TO THE HQ",
           *NORMAL_KEYS), False),
    ("4. Later, raise it again: spare soldiers at the HQ walk out to fill it",
     panel("X:41 Y:27  TOWER  -  KEEP  < 4 >  OF 6",
           "1 OF 6 INSIDE: 1 KNIGHT  -  3 MORE ON THEIR WAY",
           "",
           "LEFT/RIGHT: HOW MANY TO KEEP (1 TO 6)",
           "FIRE OR ESC: DONE"), False),
]


def main():
    W = 980
    out = Image.new("RGB", (W, 2000), (24, 24, 24))
    d = ImageDraw.Draw(out)
    y = 10
    for title, s, with_map in STEPS:
        d.text((10, y), title, fill=(230, 230, 230))
        im = compose(top_img_map(), panel_img(s)) if with_map else panel_img(s)
        out.paste(im, (10, y + 16))
        y += 16 + im.size[1] + 24
    out = out.crop((0, 0, W, y))
    path = os.path.join(ROOT, "mockups", "32_garrison_panel.png")
    out.save(path)
    print(path)


if __name__ == "__main__":
    main()
