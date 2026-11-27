"""Mockup: how many soldiers a guard hut / tower keeps (per building).
  A. On the map: fire on the hut, the panel underneath sets it.
  B. On the MILITARY page: fire on the hut opens the page with that
     building's section in place of the training grounds.
Writes mockups/31_garrison_keep.png."""
import os
import sys

from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from gen import parse  # noqa: E402
from mockup_pages_m0 import Screen, tabs, ORANGE, GREY, WHITE, YELLOW, BBLUE, RED  # noqa: E402
from mockup_panel_full import detail_panel, panel_img, top_img_page, top_img_map, compose  # noqa: E402
from mockup_military import RANK_ART, RANKS, NEEDS, ICON_COL, STATE  # noqa: E402
from mockup_pages import ICONS  # noqa: E402

ROOT = os.path.join(HERE, "..")
INSIDE = ["KNIGHT", "KNIGHT", "MAN-AT-ARMS", "FOOTMAN", "FOOTMAN", "MILITIA"]   # a full tower


def page_tower(keep):
    s = Screen()
    tabs(s, "MILITARY")
    for x, word in ((3, "RANK"), (57, "NEEDS"), (88, "PRIORITY"), (128, "MAKE")):
        s.text(x, 13, word, YELLOW)
    for i, name in enumerate(RANKS):
        y = 25 + i * 13
        s.sprite(3, y - 2, parse(RANK_ART[name]))
        s.text(9, y, name, WHITE)
        for k, g in enumerate(NEEDS[name]):
            s.icon(57 + k * 9, y, ICONS[g], ICON_COL[g])
        pri, make, have = STATE[name]
        s.pips(94, y, pri)
        s.text(132, y, f"{make:2d}", WHITE if make else GREY)
    s.rect(1, 89, 158, 1, ORANGE)
    s.text(3, 92, "THIS TOWER  (X:41 Y:27)", YELLOW)
    for k, name in enumerate(INSIDE):           # who is inside: the first `keep` stay
        x = 6 + k * 10
        s.sprite(x, 102, parse(RANK_ART[name]))
        if k >= keep:
            s.rect(x - 1, 115, 8, 1, RED)        # (these walk home)
    s.text(70, 104, "6 INSIDE", WHITE)
    s.rect(1, 118, 158, 11, BBLUE)
    s.text(3, 120, f"KEEP   - {keep} +   OF 6", WHITE)
    s.text(3, 134, f"{6 - keep} WALK BACK TO THE HQ (THE BEST STAY)", GREY)
    return s


def main():
    W = 980
    out = Image.new("RGB", (W, 1400), (24, 24, 24))
    d = ImageDraw.Draw(out)
    y = 10
    shots = [
        ("A. ON THE MAP: fire on your tower - the panel underneath sets how many it keeps "
         "(the game carries on)",
         compose(top_img_map(), panel_img(detail_panel([
             "TOWER  -  GUARDED: 6 OF 6  (2 KNIGHTS, 1 MAN-AT-ARMS, 3 MORE)",
             "KEEP:   < 1 >   OF 6",
             "5 WILL WALK BACK TO THE HQ - THE WEAKEST LEAVE FIRST",
             ""],
             "LEFT/RIGHT: HOW MANY TO KEEP     FIRE OR ESC: DONE")))),
        ("B. ON THE MILITARY PAGE: fire on your tower opens the page with that tower "
         "where the training grounds usually are",
         compose(top_img_page(page_tower(1)), panel_img(detail_panel([
             "TOWER AT X:41 Y:27  -  KEEPS 1 OF 6",
             "5 WALK BACK TO THE HQ: THE KNIGHT STAYS, THE WEAKEST LEAVE",
             "SPARE SOLDIERS AT THE HQ GO WHERE A BUILDING IS SHORT",
             ""],
             "UP/DOWN:PICK   LEFT/RIGHT:HOW MANY TO KEEP   TAB:NEXT   ESC:MAP")))),
    ]
    for title, im in shots:
        d.text((10, y), title, fill=(230, 230, 230))
        out.paste(im, (10, y + 16))
        y += 16 + 600 + 24
    out = out.crop((0, 0, W, y))
    path = os.path.join(ROOT, "mockups", "31_garrison_keep.png")
    out.save(path)
    print(path)


if __name__ == "__main__":
    main()
