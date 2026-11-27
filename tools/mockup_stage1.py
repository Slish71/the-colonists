"""Stage 1 mockups (6128 version): territory border posts, a geologist with his
signs on a mountain, and the panel reporting on them. Output: mockups/10*.png"""
import math
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gen  # noqa: E402
import mockup  # noqa: E402
from mockup import Screen  # noqa: E402
from gen import parse, TW, TH  # noqa: E402
from art import CURSOR, BUILD_OUT, CARRIER  # noqa: E402
import mockup_panel as mp  # noqa: E402

TILES, NAMES = gen.all_tiles()
VW, VH = 20, 9                      # the 6-line panel leaves 9 tile rows

# border post: white pole, blue pennant (the player's colour)
POST = parse(["55..", "555.", "55..", ".c..", ".c..", ".c..", ".0.."])
# geologist's signs: a pole with a coloured board (what was found)
SIGN_POLE = [".9..", ".9..", ".9..", ".9.."]
SIGNS = {
    "coal": parse(["0000", "0b00", "0000"] + SIGN_POLE),
    "iron": parse(["cccc", "cbbc", "cccc"] + SIGN_POLE),
    "gold": parse(["ffff", "f88f", "ffff"] + SIGN_POLE),
    "none": parse(["....", "....", ".9.."] + SIGN_POLE),
}
G = gen.GRASS
M, M2, F = gen.MOUNTAIN_T, gen.MOUNTAIN2_T, gen.FOOTHILL_T

# terrain: mountains top-left, foothills around them, grass elsewhere
SCENE = [
    "MMMMMNMMMMFggggggggg",
    "MMNMMMMMMFFggggggggg",
    "MMMMMMNMMFgggggggggg",
    "MNMMMMMMMFgggggggggg",
    "FMMMMMMMFFgggggggggg",
    "FFFMMMMFFggggggggggg",
    "gggFFFFggggggggggggg",
    "gggggggggggggggggggg",
    "gggggggggggggggggggg",
]
CODE = {"M": M, "N": M2, "F": F, "g": G}

HQ = (11, 4)                         # top-left of the 2x2 HQ
HQ_FLAG = (12, 6)
GEO_FLAG = (8, 2)                    # the flag the geologist works around
MINE = (5, 1)                        # a coal mine (top-left), its flag below right
MINE_FLAG = (6, 3)
ROADS = [  # cell paths between flags
    [HQ_FLAG, (11, 6), (10, 6), (9, 6), (9, 5), (9, 4), (9, 3), (9, 2), GEO_FLAG],
    [GEO_FLAG, (7, 2), (7, 3), MINE_FLAG],
]
SIGNS_AT = [((7, 0), "coal"), ((8, 0), "none"), ((8, 1), "coal"), ((7, 1), "iron"),
            ((9, 1), "none"), ((8, 3), "gold"), ((7, 4), "none"), ((6, 0), "iron")]
GEOLOGIST = (8, 4)
RADIUS = 8.5                         # territory radius around the HQ, in cells


def owned(x, y):
    cx, cy = HQ[0] + 1, HQ[1] + 1
    return math.hypot(x - cx, (y - cy) * 1.0) <= RADIUS


def draw_cell(s, x, y, t):
    s.sprite(TILES[t], x * TW, y * TH)


def overlay(s, x, y, t):
    """Road/flag tiles: ink OVL_INK lets the ground show through."""
    g = TILES[t]
    for j, row in enumerate(g):
        for i, ink in enumerate(row):
            if ink != gen.OVL_INK:
                s.put(x * TW + i, y * TH + j, ink)


def road_masks():
    masks = {}
    for path in ROADS:
        for a, b in zip(path, path[1:]):
            dx, dy = b[0] - a[0], b[1] - a[1]
            bit_a = {(0, -1): 1, (1, 0): 2, (0, 1): 4, (-1, 0): 8}[(dx, dy)]
            bit_b = {(0, -1): 1, (1, 0): 2, (0, 1): 4, (-1, 0): 8}[(-dx, -dy)]
            masks[a] = masks.get(a, 0) | bit_a
            masks[b] = masks.get(b, 0) | bit_b
    return masks


def scene(cursor):
    mockup.SPLIT = 144
    s = Screen()
    for y, row in enumerate(SCENE):
        for x, ch in enumerate(row):
            t = CODE[ch]
            if t == G and (x * 7 + y * 3) % 5 < 2:
                t = gen.GRASS2
            draw_cell(s, x, y, t)
    flags = {HQ_FLAG, GEO_FLAG, MINE_FLAG}
    for (x, y), m in road_masks().items():
        overlay(s, x, y, (gen.T_FLAG if (x, y) in flags else gen.T_ROAD) + m)
    for k in range(4):                                   # HQ and mine, 2x2 each
        draw_cell(s, HQ[0] + k % 2, HQ[1] + k // 2, gen.T_HQ + k)
        draw_cell(s, MINE[0] + k % 2, MINE[1] + k // 2, gen.T_MINE + k)
    # border posts on every owned cell next to land that isn't
    for y in range(VH):
        for x in range(VW):
            if owned(x, y) and any(not owned(x + dx, y + dy)
                                   for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                s.sprite(POST, x * TW + 2, y * TH + 6)
    for (x, y), kind in SIGNS_AT:
        s.sprite(SIGNS[kind], x * TW + 2, y * TH + 5)
    gx, gy = GEOLOGIST
    s.sprite(BUILD_OUT, gx * TW + 3, gy * TH + 4)
    s.sprite(CARRIER, 10 * TW + 2, 6 * TH + 2)
    s.sprite(CURSOR, cursor[0] * TW, cursor[1] * TH)
    for y in range(144, 200):
        s.px[y] = [0] * 160
    return s, mp.Panel(s, 8)


def jobs_page(p):
    mp.folder_tabs(p, "JOBS")
    rows = [("CARRIERS", "03"), ("BUILDINGS", "02"), ("SITES", "00"),
            ("GEOLOGISTS", "01"), ("LAND", "253")]
    for i, (label, n) in enumerate(rows):
        mp.nt(p, 161, 9 + i * 8, f"{label:<11}", 1)
        mp.nt(p, 161 + 44, 9 + i * 8, n, 2)


def screen_geologist():
    s, p = scene(cursor=(8, 3))
    mp.left_half(p, [("X:30 Y:21   MOUNTAIN  GOLD SIGN", 1), ("", 1),
                     ("THE GEOLOGIST FOUND GOLD!", 2), ("", 1),
                     ("B:BUILD F:FLAG R:ROAD G:GEOLOGIST", 3),
                     ("D:DEMOLISH  TAB:NEXT PAGE", 3)])
    jobs_page(p)
    s.save("10a_stage1_geologist.png")


def screen_border():
    s, p = scene(cursor=(2, 7))
    mp.left_half(p, [("X:25 Y:24   GRASS  (NOT YOUR LAND)", 1), ("", 1),
                     ("YOU CAN ONLY BUILD INSIDE YOUR BORDER", 2), ("", 1),
                     ("B:BUILD F:FLAG R:ROAD G:GEOLOGIST", 3),
                     ("D:DEMOLISH  TAB:NEXT PAGE", 3)])
    jobs_page(p)
    s.save("10b_stage1_border.png")


def screen_mine():
    s, p = scene(cursor=(5, 1))
    mp.left_half(p, [("X:26 Y:19   COAL MINE (MINING)", 1), ("", 1),
                     ("COAL LEFT HERE: PLENTY", 1), ("", 1),
                     ("B:BUILD F:FLAG R:ROAD G:GEOLOGIST", 3),
                     ("D:DEMOLISH  TAB:NEXT PAGE", 3)])
    jobs_page(p)
    s.save("10c_stage1_mine.png")


if __name__ == "__main__":
    screen_geologist()
    screen_border()
    screen_mine()
