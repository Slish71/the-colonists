"""Render all game tiles and sprites to mockups/tilesheet.png for a quick visual check."""
import os, sys
from PIL import Image
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import gen

tiles, names = gen.all_tiles()
sprites = gen.all_sprites()
rgb = [gen.CPC_RGB[c] for c in gen.PALETTE]
cols = 16
rows = (len(tiles) + cols - 1) // cols + 1
img = Image.new("RGB", (max(cols * 9 * 2, len(sprites) * 18), rows * 17), (40, 40, 40))
for i, t in enumerate(tiles):
    ox, oy = (i % cols) * 9 * 2, (i // cols) * 17
    for y in range(16):
        for x in range(8):
            img.putpixel((ox + 2 * x, oy + y), rgb[t[y][x]])
            img.putpixel((ox + 2 * x + 1, oy + y), rgb[t[y][x]])
for i, s in enumerate(sprites):
    ox, oy = i * 18, (rows - 1) * 17
    for y, row in enumerate(s):
        for x, c in enumerate(row):
            if c is not None:
                img.putpixel((ox + 2 * x, oy + y), rgb[c])
                img.putpixel((ox + 2 * x + 1, oy + y), rgb[c])
img = img.resize((img.width * 3, img.height * 3), Image.NEAREST)
out = os.path.join(HERE, "..", "mockups", "tilesheet.png")
img.save(out)
print(out)
