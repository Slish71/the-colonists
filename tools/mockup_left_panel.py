"""Mockup: three ways to separate the left half of the panel into its parts
(where you are / messages / keys). Writes mockups/14_left_panel.png.
Mode 1, the game's narrow font and panel inks; each variant is the full
panel width (320 x 48) so the box on the right shows how it would sit."""
import os
import sys

from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from mockup_tools_page import Panel, INKS, W, H  # noqa: E402

LW_PX = 220                                   # left half: 55 characters


def text_rows(p, x0=0):
    p.text(x0, 0, "X:34 Y:32", 1)
    p.text(x0 + 44, 0, "WOODCUTTER", 2)
    p.text(x0 + 88, 0, "(FELLING)", 1)
    p.text(x0, 8, "CARRYING 1 LOG", 1)
    p.text(x0, 16, "ROAD BUILT - CARRIER ASSIGNED", 1)
    p.text(x0, 32, "B:BUILD  F:FLAG  R:ROAD  D:DEMOLISH  G:GEOLOGIST", 3)
    p.text(x0, 40, "TAB:NEXT PAGE   , AND .:PICK GOODS", 3)


def right_box(p):
    p.rect(225, 8, 94, 1, 3)
    p.rect(225, 8, 1, 40, 3)
    p.rect(318, 8, 1, 40, 3)
    p.rect(228, 2, 21, 6, 3)
    p.rect(250, 0, 23, 8, 3)


def variant_lines():
    """Thin orange rules in the blank line under rows 1 and 3."""
    p = Panel()
    text_rows(p)
    for y in (15, 31):
        p.rect(0, y, LW_PX - 2, 1, 3)
    right_box(p)
    return p


def variant_dotted():
    """The same, dotted (quieter)."""
    p = Panel()
    text_rows(p)
    for y in (15, 31):
        for x in range(0, LW_PX - 2, 2):
            p.put(x, y, 3)
    right_box(p)
    return p


def variant_boxes():
    """Three framed areas, like the box on the right, text moved in a pixel."""
    p = Panel()
    text_rows(p, x0=3)
    for (y0, y1) in ((0, 15), (16, 31), (32, 47)):
        p.rect(0, y0, LW_PX - 2, 1, 3) if y0 else None
        p.rect(0, y1, LW_PX - 2, 1, 3)
        p.rect(0, y0, 1, y1 - y0 + 1, 3)
        p.rect(LW_PX - 3, y0, 1, y1 - y0 + 1, 3)
    right_box(p)
    return p


def variant_bars():
    """A short coloured bar at the left of each area, no lines across."""
    p = Panel()
    text_rows(p, x0=4)
    for (y0, y1, c) in ((0, 14, 2), (16, 30, 1), (32, 46, 3)):
        p.rect(0, y0, 2, y1 - y0 + 1, c)
    right_box(p)
    return p


def to_img(p, sx=3.53, sy=3.24):
    img = Image.new("RGB", (W, H))
    for y in range(H):
        for x in range(W):
            img.putpixel((x, y), INKS[p.px[y][x]])
    return img.resize((round(W * sx), round(H * sy)), Image.NEAREST)


def main():
    variants = [("A - thin lines", variant_lines()), ("B - dotted lines", variant_dotted()),
                ("C - three boxes", variant_boxes()), ("D - coloured side bars", variant_bars())]
    imgs = [(n, to_img(p)) for n, p in variants]
    w = imgs[0][1].width
    h = sum(i.height + 34 for _, i in imgs) + 10
    out = Image.new("RGB", (w + 20, h), (24, 24, 24))
    d = ImageDraw.Draw(out)
    y = 10
    for n, im in imgs:
        d.text((10, y), n, fill=(230, 230, 230))
        out.paste(im, (10, y + 18))
        y += im.height + 34
    path = os.path.join(HERE, "..", "mockups", "14_left_panel.png")
    out.save(path)
    print(path)


if __name__ == "__main__":
    main()
