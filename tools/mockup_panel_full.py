"""Mockup: the bottom panel at full width once the pages are full-screen.
  1. On the map: the three bracketed areas run the whole width (78 chars).
  2. A page open (Mode 0 GOODS): the panel is one plain area describing the
     picked item - no brackets, no coloured areas.
  3. The same for the MILITARY page.
Writes mockups/22_panel_full.png."""
import os
import sys

from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import gen  # noqa: E402
from mockup_pages import Screen as S1  # noqa: E402
import mockup_pages_m0 as m0  # noqa: E402

PANEL = [gen.CPC_RGB[c] for c in gen.PANEL_PALETTE]
ROOT = os.path.join(HERE, "..")


def bracket_panel():
    s = S1()
    top = 152
    for (y0, pen) in ((0, 2), (16, 1), (32, 3)):
        for x in (0, 319):
            s.rect(x, top + y0 + 1, 1, 13, pen)
        s.rect(0, top + y0, 3, 1, pen)
        s.rect(0, top + y0 + 14, 3, 1, pen)
        s.rect(317, top + y0, 3, 1, pen)
        s.rect(317, top + y0 + 14, 3, 1, pen)
    s.text(4, top, "X:33 Y:33  FARM (FARMING)", 2)
    s.text(4, top + 8, "HOLDS 2 GRAIN  -  FIELDS: 3 GROWING, 1 RIPE", 2)
    s.text(4, top + 16, "STOREHOUSE FINISHED - ROOM FOR 20 MORE OF EVERYTHING", 1)
    s.text(4, top + 32, "B:BUILD  F:FLAG  R:ROAD  D:DEMOLISH  G:GEOLOGIST  A:ATTACK  M:MAP  S:SOUND", 3)
    s.text(4, top + 40, "TAB OR G J T K:PAGES (GOODS JOBS TOOLS MILITARY)   < >:PICK GOODS", 3)
    return s


def detail_panel(lines, keys):
    """Page mode: one plain area across the whole width."""
    s = S1()
    top = 152
    s.rect(0, top - 2, 320, 1, 3)
    pens = [2, 1, 1, 1]
    for i, t in enumerate(lines):
        s.text(4, top + i * 8, t, pens[min(i, 3)])
    s.text(4, top + 40, keys, 3)
    return s


def panel_img(s):
    im = Image.new("RGB", (320, 48))
    im.putdata([PANEL[c] for row in s.px[152:200] for c in row])
    return im.resize((960, 144), Image.NEAREST)


def top_img_map():
    shot = Image.open(os.path.join(ROOT, "facebook", "4_settlement.png")).convert("RGB")
    return shot.crop((13, 13, 1143, 479)).resize((960, 432), Image.NEAREST)


def top_img_page(screen):
    im = Image.new("RGB", (160, 144))
    im.putdata([gen.CPC_RGB[gen.PALETTE[c]] for row in screen.px[:144] for c in row])
    return im.resize((960, 432), Image.NEAREST)


def compose(top, bottom):
    im = Image.new("RGB", (960, 600))
    im.paste(top, (0, 0))
    im.paste(bottom, (0, 456))
    return im


def main():
    shots = [
        ("1. On the map: the panel at full width", compose(top_img_map(), panel_img(bracket_panel()))),
        ("2. GOODS page: details of the picked good underneath",
         compose(top_img_page(m0.page_goods()), panel_img(detail_panel(
             ["PLANKS  -  31 IN THE STORE, ROOM FOR 40",
              "MADE BY: SAWMILLS (FROM LOGS)",
              "USED BY: EVERY NEW BUILDING, TOOLMAKERS",
              "ON THE ROADS: 3     WAITING AT FLAGS: 1"],
             "ARROWS:PICK   TAB:NEXT PAGE   ESC OR G:BACK TO THE MAP")))),
        ("3. MILITARY page: details of the picked rank underneath",
         compose(top_img_page(m0.page_soldiers()), panel_img(detail_panel(
             ["FOOTMAN  -  PRIORITY 2, 3 TO MAKE",
              "NEEDS: A SETTLER AND A STAFF (2 STAFFS IN THE STORE)",
              "YOU HAVE: 2 AT THE HQ, 2 GUARDING",
              "TRAINING GROUND 1 IS TRAINING ONE NOW"],
             "UP/DOWN:PICK  LEFT/RIGHT:PRIORITY  < >:NUMBER  ESC OR K:BACK")))),
    ]
    out = Image.new("RGB", (960 + 20, (600 + 30) * 3 + 10), (24, 24, 24))
    d = ImageDraw.Draw(out)
    for k, (t, im) in enumerate(shots):
        y = 10 + k * 630
        d.text((10, y), t, fill=(230, 230, 230))
        out.paste(im, (10, y + 18))
    path = os.path.join(ROOT, "mockups", "22_panel_full.png")
    out.save(path)
    print(path)


if __name__ == "__main__":
    main()
