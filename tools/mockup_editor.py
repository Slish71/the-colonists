"""Mockup: the PC map editor (a window on Windows). Writes
mockups/43_map_editor.png: the main window with map 1 open, and the New
map dialog (generated or blank)."""
import os
import sys

from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import gen  # noqa: E402

ROOT = os.path.join(HERE, "..")
F = "C:/Windows/Fonts/"
UI = ImageFont.truetype(F + "segoeui.ttf", 14)
UIB = ImageFont.truetype(F + "segoeuib.ttf", 14)
SM = ImageFont.truetype(F + "segoeui.ttf", 12)
SYM = ImageFont.truetype(F + "seguisym.ttf", 14)
TITLE = ImageFont.truetype(F + "segoeui.ttf", 13)
PAL = [gen.CPC_RGB[c] for c in gen.PALETTE]
CELL = 12


def tile_img(t, size=CELL):
    g = gen.TILES[t]
    im = Image.new("RGB", (8, 16))
    im.putdata([PAL[c] for row in g for c in row])
    return im.resize((16, 16), Image.NEAREST).resize((size, size), Image.LANCZOS)


def main():
    m = gen.gen_map()
    dep = gen.gen_deposits(m)
    W, H = 1300, 900
    win = Image.new("RGB", (W, H), (243, 243, 243))
    d = ImageDraw.Draw(win)
    # title bar and menu
    d.rectangle((0, 0, W, 32), fill=(255, 255, 255))
    d.text((12, 8), "The Colonists \u2013 Map Editor \u2013 MAP 0002 (not saved)", font=TITLE, fill=(20, 20, 20))
    d.text((W - 110, 6), "\u2013     \u25a1     \u2715", font=UI, fill=(40, 40, 40))
    d.rectangle((0, 32, W, 58), fill=(250, 250, 250))
    x = 12
    for item in ["File", "Map", "View", "Help"]:
        d.text((x, 36), item, font=UI, fill=(20, 20, 20))
        x += 52
    d.line((0, 58, W, 58), fill=(210, 210, 210))
    # toolbar (left)
    d.text((14, 70), "PAINT", font=UIB, fill=(60, 60, 60))
    brushes = [("Grass (mixed)", gen.GRASS), ("Forest", gen.TREE_T), ("Rock (quarry)", gen.STONE),
               ("Water", gen.WATER), ("Mountain", gen.MOUNTAIN_T), ("High peak", gen.MOUNTAIN2_T)]
    y = 96
    for i, (name, t) in enumerate(brushes):
        sel = i == 1
        d.rectangle((10, y - 4, 196, y + 30), fill=(204, 228, 247) if sel else (243, 243, 243),
                    outline=(0, 120, 215) if sel else (243, 243, 243))
        win.paste(tile_img(t, 26), (16, y))
        d.text((52, y + 4), name, font=UI, fill=(20, 20, 20))
        y += 38
    d.text((14, y + 6), "BRUSH", font=UIB, fill=(60, 60, 60))
    y += 32
    for i, s in enumerate(["1", "3", "5", "9"]):
        bx = 14 + i * 44
        sel = i == 1
        d.rectangle((bx, y, bx + 38, y + 28), fill=(204, 228, 247) if sel else (255, 255, 255),
                    outline=(0, 120, 215) if sel else (180, 180, 180))
        d.text((bx + 14, y + 4), s, font=UI, fill=(20, 20, 20))
    y += 36
    d.rectangle((14, y, 184, y + 28), fill=(255, 255, 255), outline=(180, 180, 180))
    d.polygon([(24, y + 18), (32, y + 8), (40, y + 18), (32, y + 24)], fill=(0, 120, 215))
    d.text((48, y + 4), "Fill area  (F)", font=UI, fill=(20, 20, 20))
    y += 44
    d.text((14, y), "PLACE", font=UIB, fill=(60, 60, 60))
    y += 26
    for name, col in [("Your HQ", (30, 70, 220)), ("Rival HQ", (220, 40, 30))]:
        d.rectangle((10, y - 4, 196, y + 30), fill=(243, 243, 243))
        d.rectangle((16, y, 42, y + 26), fill=col, outline=(0, 0, 0))
        d.text((52, y + 4), name, font=UI, fill=(20, 20, 20))
        y += 38
    y += 10
    d.text((14, y), "SHOW", font=UIB, fill=(60, 60, 60))
    y += 26
    for name, on in [("Deposits (coal, iron, gold)", True), ("Start land (both HQs)", True), ("Grid", False)]:
        d.rectangle((16, y + 3, 30, y + 17), fill=(0, 120, 215) if on else (255, 255, 255), outline=(120, 120, 120))
        if on:
            d.text((18, y), "\u2713", font=UIB, fill=(255, 255, 255))
        d.text((38, y), name, font=SM, fill=(20, 20, 20))
        y += 24
    # the map
    mx, my = 212, 70
    for cy in range(64):
        for cx in range(64):
            win.paste(tile_img(m[cy][cx]), (mx + cx * CELL, my + cy * CELL))
    ov = Image.new("RGBA", (64 * CELL, 64 * CELL), (0, 0, 0, 0))
    od = ImageDraw.Draw(ov)
    dep_col = {1: (20, 20, 20, 200), 2: (200, 90, 40, 210), 3: (255, 215, 0, 230)}
    for cy in range(64):
        for cx in range(64):
            if dep[cy][cx]:
                c = cx * CELL + CELL // 2
                r = cy * CELL + CELL // 2
                od.ellipse((c - 2, r - 2, c + 2, r + 2), fill=dep_col[dep[cy][cx]])
    for (hx, hy, col) in [(47, 20, (40, 90, 255)), (25, 54, (230, 40, 30))]:
        od.ellipse(((hx + 1 - 9) * CELL, (hy + 1 - 9) * CELL, (hx + 1 + 9) * CELL, (hy + 1 + 9) * CELL),
                   outline=col + (200,), width=2)
        od.rectangle((hx * CELL, hy * CELL, (hx + 2) * CELL, (hy + 2) * CELL), fill=col + (255,), outline=(0, 0, 0, 255))
        od.text((hx * CELL + 2, hy * CELL + 3), "HQ", font=SM, fill=(255, 255, 255, 255))
    # brush outline under the mouse
    od.rectangle((30 * CELL, 30 * CELL, 33 * CELL, 33 * CELL), outline=(255, 255, 0, 255), width=2)
    win.paste(ov, (mx, my), ov)
    d.rectangle((mx - 1, my - 1, mx + 64 * CELL, my + 64 * CELL), outline=(120, 120, 120))
    # right panel
    rx = mx + 64 * CELL + 16
    d.text((rx, 70), "MENU PICTURE", font=UIB, fill=(60, 60, 60))
    pic = Image.new("RGB", (64, 64))
    pic.putdata([PAL[gen.TILES[m[yy][xx]][8][4]] for yy in range(64) for xx in range(64)])
    pic = pic.resize((192, 192), Image.NEAREST)
    win.paste(pic, (rx, 94))
    dd = ImageDraw.Draw(win)
    dd.rectangle((rx + 47 * 3, 94 + 20 * 3, rx + 49 * 3, 94 + 22 * 3), fill=(40, 90, 255))
    dd.rectangle((rx + 25 * 3, 94 + 54 * 3, rx + 27 * 3, 94 + 56 * 3), fill=(230, 40, 30))
    y = 300
    d.text((rx, y), "CHECKS", font=UIB, fill=(60, 60, 60))
    y += 26
    checks = [("\u2713", (20, 140, 60), "Both HQs on open grass"), ("\u2713", (20, 140, 60), "Water near your start"),
              ("\u2713", (20, 140, 60), "Forest and rock near both"), ("\u2713", (20, 140, 60), "Mountains with coal and iron"),
              ("!", (200, 120, 0), "Gold only on the rival's side"), ("\u2713", (20, 140, 60), "HQs 39 cells apart")]
    for mark, col, text in checks:
        d.text((rx, y - 2), mark, font=SYM, fill=col)
        d.text((rx + 20, y), text, font=SM, fill=(20, 20, 20))
        y += 22
    y += 14
    d.text((rx, y), "MAP", font=UIB, fill=(60, 60, 60))
    y += 24
    for k, v in [("Number", "0002"), ("Name", "TWIN LAKES"), ("Deposits", "auto (seed 77)")]:
        d.text((rx, y), k, font=SM, fill=(90, 90, 90))
        d.rectangle((rx + 70, y - 2, rx + 250, y + 18), fill=(255, 255, 255), outline=(180, 180, 180))
        d.text((rx + 76, y), v, font=SM, fill=(20, 20, 20))
        y += 28
    y += 8
    for label in ["Re-roll deposits", "Save to the game"]:
        d.rectangle((rx, y, rx + 250, y + 30), fill=(0, 120, 215) if label.startswith("Save") else (255, 255, 255),
                    outline=(0, 120, 215))
        d.text((rx + 14, y + 6), label, font=UIB if label.startswith("Save") else UI,
               fill=(255, 255, 255) if label.startswith("Save") else (20, 20, 20))
        y += 40
    # status bar
    d.rectangle((0, H - 28, W, H), fill=(230, 230, 230))
    d.text((12, H - 24), "x 31  y 31   FOREST   \u00b7   left: paint   right: pick up   wheel: brush size   F: fill area   ctrl+Z: undo   ·   grass paints a random mix of grass and meadow",
           font=SM, fill=(50, 50, 50))

    # the New map dialog
    dlg = Image.new("RGB", (430, 300), (255, 255, 255))
    g = ImageDraw.Draw(dlg)
    g.rectangle((0, 0, 429, 299), outline=(120, 120, 120))
    g.text((16, 12), "New map", font=UIB, fill=(20, 20, 20))
    y = 50
    for i, (title, sub) in enumerate([("Generated", "Lakes, forests, rock and a mountain range,\nshaped like map 1, ready to edit"),
                                      ("Blank", "Plain grass everywhere: paint it all yourself")]):
        sel = i == 0
        g.ellipse((18, y + 3, 34, y + 19), outline=(60, 60, 60), width=2, fill=(255, 255, 255))
        if sel:
            g.ellipse((22, y + 7, 30, y + 15), fill=(0, 120, 215))
        g.text((44, y), title, font=UIB, fill=(20, 20, 20))
        g.text((44, y + 20), sub, font=SM, fill=(90, 90, 90))
        y += 70 if i == 0 else 50
    g.text((44, y), "Seed", font=SM, fill=(90, 90, 90))
    g.rectangle((90, y - 2, 200, y + 18), fill=(255, 255, 255), outline=(180, 180, 180))
    g.text((96, y), "51207", font=SM, fill=(20, 20, 20))
    g.rectangle((210, y - 3, 300, y + 19), outline=(180, 180, 180))
    g.text((222, y), "Another", font=SM, fill=(20, 20, 20))
    for i, lab in enumerate(["Cancel", "Create"]):
        bx = 230 + i * 100
        g.rectangle((bx, 250, bx + 86, 282), fill=(0, 120, 215) if i else (255, 255, 255), outline=(0, 120, 215))
        g.text((bx + 20, 257), lab, font=UIB if i else UI, fill=(255, 255, 255) if i else (20, 20, 20))

    out = Image.new("RGB", (W + 470, H), (40, 40, 40))
    out.paste(win, (0, 0))
    out.paste(dlg, (W + 20, 60))
    ImageDraw.Draw(out).text((W + 20, 30), "File \u25b8 New\u2026", font=UIB, fill=(230, 230, 230))
    p = os.path.join(ROOT, "mockups", "43_map_editor.png")
    out.save(p)
    print(p)


if __name__ == "__main__":
    main()
