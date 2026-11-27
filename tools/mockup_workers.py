"""Mockup: telling builders and geologists apart from woodcutters.
  Row 1: as now - woodcutter (orange, axe), builder and geologist (both
         yellow, the same axe swing).
  Row 2: proposed - the builder kneels and knocks a hammer down; the
         geologist gets his own tunic (two choices) and taps with a pick.
  Row 3: in place on the map at game size (x4): a builder at a site, a
         geologist on the mountain, a woodcutter at a tree.
Writes mockups/24_workers.png."""
import os
import sys

from PIL import Image, ImageDraw

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import gen  # noqa: E402
from gen import parse, stamp  # noqa: E402
from art import (WOOD_WALK, WOOD_CHOP_UP, WOOD_CHOP_DOWN, BUILD_OUT, BUILD_UP, BUILD_DOWN,  # noqa: E402
                 BUILDINGS, _recolour)

ROOT = os.path.join(HERE, "..")

# builder: kneeling, a short hammer (grey head 'b', brown handle '9')
KNEEL_UP = parse(["b...", "99..", ".9d.", ".dd.", "fff.", "dff.", ".ff.", ".444", ".4.4", "00.0"])
KNEEL_DOWN = parse(["....", "....", ".dd.", ".dd.", "fff9", "dff9", ".ffb", ".444", ".4.4", "00.0"])
# geologist: a small pick (white head 'c'), tunic 'g' replaced per choice
GEO_UP = parse(["cc..", ".9..", ".9d.", ".dd.", "aaa.", "daa.", ".aa.", ".444", ".4.4", "00.0"])
GEO_DOWN = parse(["....", "....", ".dd.", ".dd.", "aaa9", "daa9", ".aa9", ".44c", ".4.4", "00.0"])
GEO_WALK = parse(["....", ".33.", ".dd.", ".dd.", "aaaa", "daad", ".aa.", ".44.", "4..4", "0..0"])
GEO_INKS = [("WHITE TUNIC", 12), ("DARK GREEN TUNIC", 1)]


def geo(art, ink):
    return _recolour(art, "a", f"{ink:x}")


def sprite_img(art, scale, bg=2, pad=1):
    h, w = len(art) + pad * 2, len(art[0]) + pad * 2
    g = [[bg] * w for _ in range(h)]
    stamp(g, art, pad, pad)
    im = Image.new("RGB", (w * 2, h))
    im.putdata([gen.CPC_RGB[gen.PALETTE[c]] for row in g for c in row for _ in range(2)])
    return im.resize((w * 2 * scale, h * scale), Image.NEAREST)


def scene(builder, geol, ink):
    """48 x 32 Mode 0 pixels: a site with the builder, a mountain with the
    geologist, a tree with the woodcutter."""
    g = [row[:] for row in gen.grass(7, 48, 32)]
    stamp(g, BUILDINGS["SITE"][8:32], 0, 8)
    stamp(g, builder, 12, 18)
    m = gen.mountain(9)
    for y in range(16):
        for x in range(16):
            g[y + 16][x + 16] = m[y % len(m)][x % len(m[0])]
    stamp(g, geo(geol, ink), 22, 20)
    stamp(g, gen.TREE, 36, 8)
    stamp(g, WOOD_CHOP_DOWN, 34, 20)
    im = Image.new("RGB", (96, 32))
    im.putdata([gen.CPC_RGB[gen.PALETTE[c]] for row in g for c in row for _ in range(2)])
    return im.resize((96 * 4, 32 * 4), Image.NEAREST)


def main():
    out = Image.new("RGB", (980, 760), (24, 24, 24))
    d = ImageDraw.Draw(out)
    y = 10

    def row(title, items):
        nonlocal y
        d.text((10, y), title, fill=(230, 230, 230))
        x = 10
        for label, arts in items:
            d.text((x, y + 16), label, fill=(200, 200, 200))
            for k, a in enumerate(arts):
                out.paste(sprite_img(a, 8), (x + k * 56, y + 32))
            x += 56 * len(arts) + 30
        y += 32 + 96 + 20

    row("1. AS NOW (x8): the builder and the geologist wear yellow and swing like the woodcutter",
        [("WOODCUTTER", [WOOD_WALK, WOOD_CHOP_UP, WOOD_CHOP_DOWN]),
         ("BUILDER / GEOLOGIST", [BUILD_OUT, BUILD_UP, BUILD_DOWN])])
    row("2. PROPOSED (x8): the builder kneels and knocks a hammer down at the site",
        [("BUILDER", [BUILD_OUT, KNEEL_UP, KNEEL_DOWN])] +
        [(f"GEOLOGIST - {n}", [geo(GEO_WALK, i), geo(GEO_UP, i), geo(GEO_DOWN, i)])
         for n, i in GEO_INKS])
    d.text((10, y), "3. ON THE MAP (x4): builder at a site, geologist on the mountain, woodcutter at a tree",
           fill=(230, 230, 230))
    y += 16
    for k, (n, i) in enumerate(GEO_INKS):
        d.text((10 + k * 420, y), "GEOLOGIST: " + n, fill=(200, 200, 200))
        out.paste(scene(KNEEL_DOWN, GEO_DOWN, i), (10 + k * 420, y + 16))
    y += 16 + 128 + 10
    d.text((10, y), "(The geologist also carries a little white sign flag on his way out - not drawn here.)",
           fill=(160, 160, 160))
    out = out.crop((0, 0, 980, y + 20))
    path = os.path.join(ROOT, "mockups", "24_workers.png")
    out.save(path)
    print(path)


if __name__ == "__main__":
    main()
