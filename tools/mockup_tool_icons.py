"""Mockup: the shovel taking the old axe picture, and two new axes.
Writes mockups/13_tool_icons.png (panel inks, each icon as on the goods page)."""
import os, sys
from PIL import Image, ImageDraw
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import gen
from art import STOCK_ICONS

INKS = [gen.CPC_RGB[c] for c in gen.PANEL_PALETTE]
ICONS = [
    ("SHOVEL (old axe picture)", STOCK_ICONS[18]),
    ("AXE - option A (flared blade)", ["11..............",
                        "111.............",
                        "1111............",
                        "1111333333333333",
                        "1111............",
                        "111.............",
                        "11..............",
                        "................"]),
    ("AXE - option B (bright edge)", ["21..............",
                        "211.............",
                        "2111............",
                        "2111333333333333",
                        "2111............",
                        "211.............",
                        "21..............",
                        "................"]),
    ("AXE - option C (bearded)", ["..111...........",
                        ".1111...........",
                        "21111333333333..",
                        "2111............",
                        "211.............",
                        "21..............",
                        "2...............",
                        "................"]),
]
S = 14  # one Mode 1 pixel -> 14 x 14 screen pixels
W = 16 * S * 2 // 2
cell_w, cell_h = 16 * S + 60, 8 * S + 60
img = Image.new("RGB", (cell_w * len(ICONS) + 20, cell_h + 20), (24, 24, 24))
d = ImageDraw.Draw(img)
for n, (name, art) in enumerate(ICONS):
    x0, y0 = 20 + n * cell_w, 40
    d.rectangle([x0 - 6, y0 - 6, x0 + 16 * S + 6, y0 + 8 * S + 6], fill=(0, 0, 0))
    for y, row in enumerate(art):
        for x, c in enumerate(row):
            if c != ".":
                d.rectangle([x0 + x * S, y0 + y * S, x0 + x * S + S - 1, y0 + y * S + S - 1],
                            fill=INKS[int(c)])
    d.text((x0, 12), name, fill=(230, 230, 230))
out = os.path.join(HERE, "..", "mockups", "13_tool_icons.png")
img.save(out)
print(out)
