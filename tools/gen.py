"""Generate Mode 0 tile graphics and the world map for the CPC build.

Tiles are 8x16 Mode 0 pixels (4 bytes x 16 lines = 64 bytes). Mode 0 pixels
are twice as wide as tall, so a tile appears square on a CPC monitor.

Outputs (into src/data/):
  tiles.bin  - NUMTILES x 64 bytes
  map.bin    - MAPW x MAPH / 2 bytes, two tile indices (nibbles) per byte
"""
import os
import random

MAPW, MAPH = 64, 64   # must match MAPW/MAPH in src/main.asm
TW, TH = 8, 16        # tile size in Mode 0 pixels

# Firmware colour numbers for inks 0-15 (see CPC_RGB for what they look like).
PALETTE = [0, 9, 18, 21, 1, 2, 11, 12, 25, 3, 15, 13, 26, 16, 6, 24]
#          blk grn bgrn lime blu bblu sky olive pyel dred orng grey bwht pink bred byel

# Firmware colour number -> RGB (as displayed on a CPC colour monitor).
CPC_RGB = [
    (0x00, 0x00, 0x00), (0x00, 0x00, 0x80), (0x00, 0x00, 0xFF), (0x80, 0x00, 0x00),
    (0x80, 0x00, 0x80), (0x80, 0x00, 0xFF), (0xFF, 0x00, 0x00), (0xFF, 0x00, 0x80),
    (0xFF, 0x00, 0xFF), (0x00, 0x80, 0x00), (0x00, 0x80, 0x80), (0x00, 0x80, 0xFF),
    (0x80, 0x80, 0x00), (0x80, 0x80, 0x80), (0x80, 0x80, 0xFF), (0xFF, 0x80, 0x00),
    (0xFF, 0x80, 0x80), (0xFF, 0x80, 0xFF), (0x00, 0xFF, 0x00), (0x00, 0xFF, 0x80),
    (0x00, 0xFF, 0xFF), (0x80, 0xFF, 0x00), (0x80, 0xFF, 0x80), (0x80, 0xFF, 0xFF),
    (0xFF, 0xFF, 0x00), (0xFF, 0xFF, 0x80), (0xFF, 0xFF, 0xFF),
]

# Firmware colour number -> Gate Array hardware colour byte (includes the &40 command bits).
CPC_HW = [0x54, 0x44, 0x55, 0x5C, 0x58, 0x5D, 0x4C, 0x45, 0x4D, 0x56, 0x46, 0x57, 0x5E, 0x40,
          0x5F, 0x4E, 0x47, 0x4F, 0x52, 0x42, 0x53, 0x5A, 0x59, 0x5B, 0x4A, 0x43, 0x4B]

# Mode 1 panel inks 0-3: black, bright white, bright yellow, orange.
PANEL_PALETTE = [0, 26, 24, 15]

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "src", "data")


# ---------------------------------------------------------------- art ------
def blank(w, h, fill=None):
    return [[fill] * w for _ in range(h)]


def speckle(w, h, fill, specks, seed):
    r = random.Random(seed)
    g = blank(w, h, fill)
    for y in range(h):
        for x in range(w):
            for ink, chance in specks:
                if r.random() < chance:
                    g[y][x] = ink
                    break
    return g


def parse(art):
    """ASCII art -> grid of inks (None = transparent '.')."""
    w = len(art[0])
    for i, row in enumerate(art):
        assert len(row) == w, f"art row {i} is {len(row)} wide, expected {w}: {row!r}"
    return [[None if ch == "." else int(ch, 16) for ch in row] for row in art]


def stamp(dst, src, ox=0, oy=0):
    for y, row in enumerate(src):
        for x, ink in enumerate(row):
            if ink is not None and 0 <= oy + y < len(dst) and 0 <= ox + x < len(dst[0]):
                dst[oy + y][ox + x] = ink
    return dst


def grass(seed, w=TW, h=TH):
    return speckle(w, h, 2, [(1, 0.05), (3, 0.04)], seed)


TREE = parse([
    "...11...",
    "..1131..",
    ".113111.",
    ".131131.",
    "11111311",
    "13113111",
    "11311131",
    ".111311.",
    ".131111.",
    "..1111..",
    "...99...",
    "...99...",
    "...99...",
    "..9999..",
    "........",
    "........",
])

CONIFER = parse([
    "........",
    "...11...",
    "...11...",
    "..1131..",
    "..1111..",
    ".113111.",
    "..1111..",
    ".111131.",
    "11311111",
    ".111111.",
    "11111311",
    "13111111",
    "...99...",
    "...99...",
    "........",
    "........",
])

ROCK = parse([
    "........",
    "........",
    "........",
    "..000...",
    ".0bcb0..",
    "0bcbbb0.",
    "0bbbbb0.",
    ".00000..",
    "....00..",
    "...0cb0.",
    "...0bb0.",
    "....00..",
    "........",
    "........",
    "........",
    "........",
])

MOUNTAIN = parse([
    "...0....",
    "..0c0...",
    "..0cc0..",
    ".0cbc0..",
    ".0cbb0..",
    ".0cbbb0.",
    "0cbbbb0.",
    "0cbbbbb0",
    "0bcbbbb0",
    "0cbbbbb0",
    "0bbbcbb0",
    "0cbbbbb0",
    "0bbbbbb0",
    "00000000",
    "........",
    "........",
])


def mountain(seed, lump=False):
    """Grey rock plateau: grey ground, light and dark flecks, short cracks."""
    r = random.Random(seed)
    g = speckle(TW, TH, 11, [(12, 0.035), (0, 0.025)], seed)
    x, y = r.randrange(TW - 3), r.randrange(2, TH - 2)  # one short crack
    g[y][x] = g[y][x + 1] = g[y + 1][x + 2] = 0
    g[y - 1][x] = 12
    if lump:
        stamp(g, parse(["..00....", ".0cb0...", "0cbbb0..", "000000.."]), 3, 9)
    return g


def foothill(seed):
    """Brown earth around the mountains."""
    return speckle(TW, TH, 9, [(7, 0.22), (10, 0.05), (0, 0.03)], seed)


def field(seed, ripe):
    """Farm field: brown furrows with shoots, or ripe yellow grain."""
    r = random.Random(seed)
    g = blank(TW, TH)
    for y in range(TH):
        for x in range(TW):
            if ripe:
                g[y][x] = 15 if (x + y // 3) % 3 else (7 if r.random() < 0.5 else 8)
            else:
                g[y][x] = 9 if y % 4 < 2 else 7
                if y % 4 == 1 and r.random() < 0.35:
                    g[y][x] = 3
    return g


def water(seed, frame=0):
    """Water; frames 0-3 move the ripples 2 pixels along each time. The
    pattern repeats every 8 pixels, so neighbouring cells join up."""
    g = speckle(TW, TH, 5, [(4, 0.06)], seed)
    for row, x0, n in ((2, 0, 3), (6, 4, 2), (10, 1, 3), (14, 5, 2)):
        for i in range(n):
            g[row][(x0 + 2 * frame + i) % TW] = 6
            g[row + 1][(x0 + 2 * frame + i + 1) % TW] = 4
    return g


WATER_SEED = 6

# Order defines tile numbers used by the map and src/main.asm.
STUMP = parse(["........"] * 8 + [
    "..8888..",
    "..9889..",
    "..9999..",
    "..9999..",
    ".99..99.",
    "........",
    "........",
    "........",
])


SAPLING = parse(["........"] * 7 + [
    "...3....",
    "..333...",
    ".33133..",
    "...1....",
    "...9....",
    "..999...",
    "........",
    "........",
    "........",
])

RUBBLE = parse(["........"] * 9 + [
    "...00...",
    "..0cb0..",
    ".0bbbb0.",
    "..0000..",
    "........",
    "........",
    "........",
])

TILE_NAMES = ["GRASS", "MEADOW", "FOREST", "FOREST", "STONE", "WATER", "SAND", "MOUNTAIN"]
TILES = [
    grass(1),                                                # 0 grass
    speckle(TW, TH, 2, [(15, 0.04), (12, 0.04), (1, 0.08)], 2),  # 1 meadow
    stamp(grass(3), TREE),                                   # 2 forest (broadleaf)
    stamp(grass(4), CONIFER),                                # 3 forest (conifer)
    stamp(grass(5), ROCK),                                   # 4 stone
    water(WATER_SEED),                                       # 5 water (frame 0)
    speckle(TW, TH, 8, [(7, 0.12), (9, 0.02)], 7),          # 6 sand
    mountain(8),                                             # 7 mountain (rock plateau)
    mountain(8),                                             # 8 mountain with granite under it
                                                             #   (looks like 7; in the game this
                                                             #   slot holds the granite sign)
    stamp(grass(10), STUMP),                                 # 9 tree stump
    stamp(grass(11), SAPLING),                               # 10 sapling
    stamp(grass(12), RUBBLE),                                # 11 rubble (rock half mined)
    foothill(13),                                            # 12 foothill (brown earth)
    mountain(14, lump=True),                                 # 13 mountain (variant)
    field(15, ripe=False),                                   # 14 field, sown
    field(16, ripe=True),                                    # 15 field, ripe grain
]
TILE_NAMES += ["MOUNTAIN", "STUMP", "SAPLING", "RUBBLE", "FOOTHILLS", "MOUNTAIN", "FIELD", "RIPE GRAIN"]
(GRASS, MEADOW, TREE_T, CONIFER_T, STONE, WATER, SAND, MOUNTAIN_T, GRANITE_T, STUMP_T, SAPLING_T,
 RUBBLE_T, FOOTHILL_T, MOUNTAIN2_T, FIELD_T, RIPE_T) = range(16)


def cloth_line(row, side):
    """One line of flag cloth -> keep-mask bytes, then pixel bytes (2 each)."""
    from art import CLOTH_INKS
    m, s = CLOTH_INKS[side]
    inks = [None if c == "." else (m if c == "M" else s) for c in row]
    masks, pix = [], []
    for i in (0, 2):
        l, r = inks[i], inks[i + 1]
        masks.append((0xAA if l is None else 0) | (0x55 if r is None else 0))
        pix.append(mode0_byte(l or 0, r or 0))
    return masks + pix


def mode0_byte(p0, p1):
    """Pack two 4-bit inks into one Mode 0 screen byte."""
    b = 0
    # pixel 0 (left): ink bits 0,1,2,3 -> byte bits 7,3,5,1
    b |= ((p0 >> 0) & 1) << 7 | ((p0 >> 1) & 1) << 3 | ((p0 >> 2) & 1) << 5 | ((p0 >> 3) & 1) << 1
    # pixel 1 (right): ink bits 0,1,2,3 -> byte bits 6,2,4,0
    b |= ((p1 >> 0) & 1) << 6 | ((p1 >> 1) & 1) << 2 | ((p1 >> 2) & 1) << 4 | ((p1 >> 3) & 1) << 0
    return b


def tile_bytes(g):
    out = bytearray()
    for y in range(TH):
        for x in range(0, TW, 2):
            out.append(mode0_byte(g[y][x], g[y][x + 1]))
    assert len(out) == TW * TH // 2
    return out


# ------------------------------------------------------------------ map ----
def gen_map():
    r = random.Random(1984)
    m = [[r.choices((GRASS, MEADOW), (9, 1))[0] for _ in range(MAPW)] for _ in range(MAPH)]

    def blob(cx, cy, rad, tile, density=1.0):
        for y in range(max(0, cy - rad - 2), min(MAPH, cy + rad + 3)):
            for x in range(max(0, cx - rad - 2), min(MAPW, cx + rad + 3)):
                d = ((x - cx) ** 2 + (y - cy) ** 2) ** 0.5 + r.uniform(-1.2, 1.2)
                if d <= rad and r.random() < density:
                    m[y][x] = tile() if callable(tile) else tile

    forest = lambda: r.choice((TREE_T, CONIFER_T))

    for cx, cy, rad in [(45, 44, 6), (50, 48, 5), (41, 50, 4), (48, 38, 4)]:
        blob(cx, cy, rad, WATER)
    blob(10, 13, 4, WATER)

    for i in range(10):                                  # range along the north-east
        blob(40 + i * 2, 5 + r.randint(-1, 2), 3, MOUNTAIN_T)
    blob(19, 43, 4, MOUNTAIN_T)                          # plateau south-west of the HQ
    blob(23, 46, 3, MOUNTAIN_T)
    for cx, cy in [(37, 12), (46, 13), (56, 12), (16, 54), (26, 40)]:
        blob(cx, cy, 2, STONE, 0.55)

    for cx, cy, rad in [(18, 26, 6), (8, 40, 5), (34, 56, 5), (56, 24, 5), (24, 8, 4), (40, 24, 3)]:
        blob(cx, cy, rad, forest, 0.75)

    for y in range(27, 37):          # keep the starting area open
        for x in range(26, 38):
            if m[y][x] not in (GRASS, MEADOW):
                m[y][x] = GRASS

    def touching(x, y, t):
        return any(0 <= y + dy < MAPH and 0 <= x + dx < MAPW and m[y + dy][x + dx] == t
                   for dy in (-1, 0, 1) for dx in (-1, 0, 1))
    hills = [(x, y) for y in range(MAPH) for x in range(MAPW)
             if m[y][x] not in (MOUNTAIN_T, WATER) and touching(x, y, MOUNTAIN_T)]
    for x, y in hills:
        m[y][x] = FOOTHILL_T
    for y in range(MAPH):
        for x in range(MAPW):
            if m[y][x] == MOUNTAIN_T and r.random() < 0.3:
                m[y][x] = MOUNTAIN2_T

    shore = [(x, y) for y in range(MAPH) for x in range(MAPW)
             if m[y][x] not in (WATER, MOUNTAIN_T, MOUNTAIN2_T, FOOTHILL_T)
             and any(0 <= y + dy < MAPH and 0 <= x + dx < MAPW and m[y + dy][x + dx] == WATER
                     for dy in (-1, 0, 1) for dx in (-1, 0, 1))]
    for x, y in shore:
        m[y][x] = SAND

    return [row[:] for row in m]


# ------------------------------------------------------- game tiles --------
# Tile numbers: 0-15 terrain, 16-31 road (+connection mask), 32-47 flag
# (+mask), 48-51 HQ, 52-55 woodcutter (2x2: TL, TR, BL, BR).
# Connection mask bits: 1 = north, 2 = east, 4 = south, 8 = west.
T_ROAD, T_FLAG, T_HQ, T_WOODCUTTER, T_SAWMILL, T_FORESTER, T_SITE, T_QUARRY = 16, 32, 48, 52, 56, 60, 64, 68
T_FISHER, T_FARM, T_MILL, T_BAKERY, T_MINE = 72, 76, 80, 84, 88
BUILDABLE = {GRASS, MEADOW, STUMP_T}   # (tree stumps can be built over)
PLANTABLE = {GRASS, MEADOW, STUMP_T}
ROADABLE = BUILDABLE | {SAND, FOOTHILL_T, MOUNTAIN_T, MOUNTAIN2_T, GRANITE_T}
MINEABLE = {MOUNTAIN_T, MOUNTAIN2_T, GRANITE_T}
# terrain flag bits, see TF_* in src/world.asm
TF_BUILD, TF_ROAD, TF_MINE, TF_PLANT = 1, 2, 4, 8
# pile colours per goods type 0-8: -, log, plank, stone, fish, grain, flour, bread, coal
GOODS_INKS = [(0, 0), (9, 8), (8, 7), (11, 12), (6, 12), (15, 7), (12, 12), (10, 9), (0, 11),
              (11, 9), (15, 8),  # ..., coal, iron ore, gold ore,
              (12, 11), (15, 8),                      # iron bars, gold bars
              (12, 9), (5, 15), (13, 14), (13, 13)] + [(11, 9)] * 9 + [  # sword, shield, meat, pig, tools
              (7, 9), (11, 12)]                                         # staff, helm


def terrain_flags(t):
    return ((TF_BUILD if t in BUILDABLE else 0) | (TF_ROAD if t in ROADABLE else 0)
            | (TF_MINE if t in MINEABLE else 0) | (TF_PLANT if t in PLANTABLE else 0))


OVL_INK = 4      # roads, flags and sites: this ink is see-through (shows the ground)


def road_tile(mask, seed):
    r = random.Random(seed)
    g = [[OVL_INK] * TW for _ in range(TH)]

    def dirt(x0, x1, y0, y1):
        for y in range(y0, y1 + 1):
            for x in range(x0, x1 + 1):
                g[y][x] = 9 if r.random() < 0.12 else 7
    dirt(3, 4, 6, 9)
    if mask & 1: dirt(3, 4, 0, 5)
    if mask & 2: dirt(5, 7, 6, 9)
    if mask & 4: dirt(3, 4, 10, 15)
    if mask & 8: dirt(0, 2, 6, 9)
    return g


def flag_tile(mask):
    g = road_tile(mask, 200 + mask)
    for y in range(1, 10):
        g[y][3] = 0                       # pole (the cloth is drawn by the game)
    if not mask & 7:                      # no road right, up or down: no dirt
        for y in range(6, 10):            # beside the pole either
            g[y][4] = OVL_INK
    return g


def building_tiles(art, seed, ground=None):
    g = stamp(ground if ground is not None else grass(seed, 16, 32), art)
    return [[row[x0:x0 + 8] for row in g[y0:y0 + 16]] for (x0, y0) in ((0, 0), (8, 0), (0, 16), (8, 16))]


def all_tiles():
    import sys
    sys.path.insert(0, HERE)
    from art import BUILDINGS, hq, guardhut, tower
    tiles = list(TILES) + [TILES[GRASS]] * (16 - len(TILES))
    names = list(TILE_NAMES) + [""] * (16 - len(TILE_NAMES))
    tiles += [road_tile(m, 100 + m) for m in range(16)]
    names += ["ROAD"] * 16
    tiles += [flag_tile(m) for m in range(16)]
    names += ["FLAG"] * 16
    tiles += building_tiles(hq(cloth=False), 300)           # (flags drawn by the game)
    names += ["HEADQUARTERS"] * 4
    tiles += building_tiles(BUILDINGS["WOODCUTTER"], 301)
    names += ["WOODCUTTER"] * 4
    tiles += building_tiles(BUILDINGS["SAWMILL"], 302)
    names += ["SAWMILL"] * 4
    tiles += building_tiles(BUILDINGS["FORESTER"], 303)
    names += ["FORESTER"] * 4
    tiles += building_tiles(BUILDINGS["SITE"], 304, ground=[[OVL_INK] * 16 for _ in range(32)])
    names += ["BUILDING SITE"] * 4
    for t in tiles[T_ROAD:T_FLAG + 16] + tiles[T_SITE:T_SITE + 4]:
        assert sum(row.count(OVL_INK) for row in t) > 0, "overlay tile without see-through"
    assert all(c != OVL_INK for row in BUILDINGS["SITE"] for c in row if c is not None)
    tiles += building_tiles(BUILDINGS["QUARRY"], 305)
    names += ["QUARRY"] * 4
    tiles += building_tiles(BUILDINGS["FISHER"], 306)
    names += ["FISHER"] * 4
    tiles += building_tiles(BUILDINGS["FARM"], 307)
    names += ["FARM"] * 4
    tiles += building_tiles(BUILDINGS["MILL"], 308)
    names += ["MILL"] * 4
    tiles += building_tiles(BUILDINGS["BAKERY"], 309)
    names += ["BAKERY"] * 4
    rock = [mountain(310 + i)[y % TH][:] for i in range(2) for y in range(TH)]
    rock = [r + r for r in rock]                      # 16 x 32 rock background
    tiles += building_tiles(BUILDINGS["MINE"], 310, ground=rock)
    names += ["COAL MINE"] * 4
    # border post (drawn over the ground on the edge of your land)
    post = parse(["........"] * 5 + ["...c555.", "...c555.", "...c555.", "...c....", "...c....",
                                     "...c....", "...c....", "...c....", "..000...", "........", "........"])
    tiles.append([[OVL_INK if c is None else c for c in row] for row in post])
    names.append("BORDER")
    tiles += building_tiles(guardhut(cloth=False), 311)
    names += ["GUARD HUT"] * 4
    tiles += building_tiles(tower(cloth=False), 312)
    names += ["TOWER"] * 4
    # geologist's signs: what lies under the cell (nothing, coal, iron, gold)
    pole = ["...9....", "...9....", "...9....", "...9....", "...9....", "...9....", "..999...", "........"]
    boards = {
        "NOTHING": ["........", "........", "........", "........", "........", "...9....", "...9....", "...9...."],
        "COAL": ["........", "........", "........", ".bbbbbb.", ".b0000b.", ".b0b00b.", ".b0000b.", ".bbbbbb."],
        "IRON": ["........", "........", "........", ".000000.", ".0cccc0.", ".0cbbc0.", ".0cccc0.", ".000000."],
        "GOLD": ["........", "........", "........", ".999999.", ".9ffff9.", ".9f88f9.", ".9ffff9.", ".999999."],
        "GRANITE": ["........", "........", "........", ".bbbbbb.", ".bccccb.", ".bcbbcb.", ".bccccb.", ".bbbbbb."],
    }
    for kind in ("NOTHING", "COAL", "IRON", "GOLD"):
        sign = parse(boards[kind] + pole)
        tiles.append([[OVL_INK if c is None else c for c in row] for row in sign])
        names.append("SIGN: " + kind)
    # granite's sign (object T_SIGN+4): no room for another tile, so its
    # picture takes the slot of terrain 8 (granite mountain, which the game
    # draws as plain mountain), and its name the first wave frame's (wave
    # frames are never named: water is named by its terrain)
    tiles[GRANITE_T] = [[OVL_INK if c is None else c for c in row]
                        for row in parse(boards["GRANITE"] + pole)]
    granite_sign_name = "SIGN: GRANITE"
    # animation frames
    from art import MILL_TURNED, BAKERY_SMOKE
    tiles += [water(WATER_SEED, f) for f in (1, 2, 3)]           # T_WAVE..+2
    names += [granite_sign_name] + ["WATER"] * 2
    tiles += building_tiles(MILL_TURNED, 308)                   # T_MILL_B..+3
    names += ["MILL"] * 4
    tiles += [building_tiles(f, 309)[1] for f in BAKERY_SMOKE]   # T_SMOKE, +1
    names += ["BAKERY"] * 2
    from art import MINE_TURNED, SAW_TURNED
    tiles += building_tiles(BUILDINGS["IRON MINE"], 310, ground=rock)   # T_IRONMINE
    names += ["IRON MINE"] * 4
    tiles += building_tiles(BUILDINGS["GOLD MINE"], 310, ground=rock)   # T_GOLDMINE
    names += ["GOLD MINE"] * 4
    tiles += building_tiles(MINE_TURNED, 310, ground=rock)[:2]          # T_MINE_B (top two)
    names += ["MINE"] * 2
    tiles.append(building_tiles(SAW_TURNED, 302)[2])                    # T_SAW_B (bottom-left)
    names.append("SAWMILL")
    for k, n in enumerate(("SMELTER", "GOLD SMELTER", "TOOLMAKER", "WEAPONSMITH", "PIG FARM",
                           "BUTCHER")):
        tiles += building_tiles(BUILDINGS[n], 320 + k)                  # T_SMELTER ...
        names += [n] * 4
    tiles += building_tiles(BUILDINGS["STONE MINE"], 310, ground=rock)  # T_STONEMINE
    names += ["STONE MINE"] * 4
    tiles += [stamp(foothill(13), ROCK), stamp(foothill(13), RUBBLE)]  # T_ROCK_H, T_RUBBLE_H
    names += ["STONE", "RUBBLE"]
    from art import SMELTER_SMOKE, SMELTER_HOT, GSMELTER_HOT
    tiles += [building_tiles(f, 320)[1] for f in SMELTER_SMOKE]   # T_SMELT_SMOKE, +1
    names += ["SMELTER"] * 2
    tiles.append(building_tiles(SMELTER_HOT, 320)[2])             # T_SMELT_HOT
    names.append("SMELTER")
    tiles.append(building_tiles(GSMELTER_HOT, 321)[2])            # T_GSMELT_HOT
    names.append("GOLD SMELTER")
    tiles += building_tiles(BUILDINGS["STOREHOUSE"], 322)          # T_STORE
    names += ["STOREHOUSE"] * 4
    tiles.append([[OVL_INK if c is None else (14 if c == 5 else c) for c in row]
                  for row in post])                                 # T_POST_R: red
    names.append("BORDER")
    tiles += building_tiles(BUILDINGS["TRAINING GROUND"], 323)     # T_TRAIN
    names += ["TRAINING GROUND"] * 4
    from art import FIRE, RUINS
    tiles += building_tiles(FIRE[0], 324)                          # T_FIRE: frame 1
    tiles += building_tiles(FIRE[1], 324)[:2]                      # +4, +5: frame 2's top
    names += ["FIRE"] * 6
    tiles += building_tiles(RUINS, 325)[2:]                        # T_RUINS: bottom only
    names += ["RUINS/ASH"] * 2
    return tiles, names


T_POST = 92         # (checked in main(): the tile after the mine)
T_GUARD = 93
T_TOWER = 97
T_SIGN = 101        # +0 nothing, +1 coal, +2 iron, +3 gold
T_WAVE = 105        # water frames 1-3 (frame 0 is the WATER terrain tile)
T_MILL_B = 108      # mill with its sails turned
T_SMOKE = 112       # bakery top-right with smoke, 2 frames
T_IRONMINE = 114
T_GOLDMINE = 118
T_MINE_B = 122      # any mine's top two tiles, winding wheel turned
T_SAW_B = 124       # sawmill bottom-left, blade turned
T_SMELTER, T_GSMELTER, T_TOOLMAKER, T_WEAPONSMITH, T_PIGFARM = 125, 129, 133, 137, 141
T_BUTCHER, T_STONEMINE = 145, 149
T_ROCK_H, T_RUBBLE_H = 153, 154     # rock and rubble drawn on foothill ground
T_SMELT_SMOKE = 155     # smelter top-right, smoking: 2 frames (both kinds)
T_SMELT_HOT, T_GSMELT_HOT = 157, 158    # smelter / gold smelter bottom-left, fire flaring
T_STORE = 159           # storehouse (4 tiles)
T_POST_R = 163          # the rival's border post (red)
T_TRAIN = 164           # training ground (4 tiles)
T_FIRE = 168            # a building burning: 4 tiles, + 2 tops for frame 2
T_RUINS = 174           # then its ruins (the bottom 2 tiles; ground above)


def gen_deposits(m):
    """What lies under each mountain cell: 0 nothing, 1 coal, 2 iron, 3 gold.
    Clusters: coal common, iron less so, gold rare (prefers the high peaks)."""
    r = random.Random(77)
    dep = [[0] * MAPW for _ in range(MAPH)]
    mount = [(x, y) for y in range(MAPH) for x in range(MAPW) if m[y][x] in MINEABLE]
    peaks = [(x, y) for (x, y) in mount if m[y][x] == MOUNTAIN2_T] or mount
    for kind, n, rad, pool in ((1, 14, 2.3, mount), (2, 8, 1.8, mount), (3, 5, 1.3, peaks)):
        for _ in range(n):
            cx, cy = r.choice(pool)
            for y in range(cy - 3, cy + 4):
                for x in range(cx - 3, cx + 4):
                    if (0 <= x < MAPW and 0 <= y < MAPH and m[y][x] in MINEABLE
                            and ((x - cx) ** 2 + (y - cy) ** 2) ** 0.5 + r.uniform(-0.8, 0.8) <= rad):
                        dep[y][x] = kind
    return dep


def mode1_icon_bytes(art):
    """16x8 panel icon (rows of '0'-'3') -> 4 bytes x 8 lines of Mode 1."""
    out = bytearray()
    for row in art:
        assert len(row) == 16, row
        for x in range(0, 16, 4):
            b = 0
            for i, ch in enumerate(row[x:x + 4]):
                ink = 0 if ch == "." else int(ch)
                b |= ((ink & 1) << (7 - i)) | ((ink >> 1) << (3 - i))
            out.append(b)
    return out


def sprite_bytes(g):
    """Masked Mode 0 sprite: per byte a (mask, data) pair; mask keeps transparent pixels."""
    out = bytearray()
    for row in g:
        for x in range(0, len(row), 2):
            p0, p1 = row[x], row[x + 1]
            mask = (0xAA if p0 is None else 0) | (0x55 if p1 is None else 0)
            out += bytes([mask, mode0_byte(p0 or 0, p1 or 0)])
    return out


def all_sprites():
    from art import (CARRIER, ITEMS, WOOD_WALK, WOOD_CHOP_UP, WOOD_CHOP_DOWN, WOOD_LOG,
                     FOR_CARRY, FOR_UP, FOR_DOWN, FOR_WALK, BUILD_OUT, BUILD_UP, BUILD_DOWN, BUILD_WAIT,
                     QUARRY_OUT, QUARRY_UP, QUARRY_DOWN, QUARRY_BACK,
                     FISH_OUT, FISH_UP, FISH_DOWN, FISH_BACK, FARM_OUT, FARM_UP, FARM_DOWN, FARM_BACK,
                     KNIGHT, GEO_OUT, GEO_UP, GEO_DOWN, GEO_BACK, RANKS, FIGHT, DEAD)
    empty = [[None] * 4, [None] * 4] + CARRIER
    with_log = ITEMS["log"] + CARRIER
    # order matches SPR_* in src/render.asm
    with_plank = ITEMS["plank"] + CARRIER
    return [empty, with_log, with_plank,
            WOOD_WALK, WOOD_CHOP_UP, WOOD_CHOP_DOWN, WOOD_LOG,
            FOR_CARRY, FOR_UP, FOR_DOWN, FOR_WALK,
            BUILD_OUT, BUILD_UP, BUILD_DOWN, BUILD_WAIT,
            ITEMS["stone"] + CARRIER,
            QUARRY_OUT, QUARRY_UP, QUARRY_DOWN, QUARRY_BACK,
            FISH_OUT, FISH_UP, FISH_DOWN, FISH_BACK,                 # 20
            FARM_OUT, FARM_UP, FARM_DOWN, FARM_BACK,                 # 24
            ITEMS["fish"] + CARRIER, ITEMS["grain"] + CARRIER,       # 28, 29
            ITEMS["flour"] + CARRIER, ITEMS["bread"] + CARRIER,      # 30, 31
            ITEMS["coal"] + CARRIER,                                # 32
            ITEMS["ironore"] + CARRIER, ITEMS["goldore"] + CARRIER,  # 33, 34
            KNIGHT,                                                  # 35
            ITEMS["ironbar"] + CARRIER, ITEMS["goldbar"] + CARRIER,  # 36, 37
            ITEMS["tools"] + CARRIER, ITEMS["weapons"] + CARRIER,    # 38, 39
            ITEMS["meat"] + CARRIER,                                # 40
            ITEMS["shield"] + CARRIER, ITEMS["pig"] + CARRIER,      # 41, 42
            GEO_OUT, GEO_UP, GEO_DOWN, GEO_BACK] + RANKS + FIGHT + DEAD  # 43-46, 47-51, 52-55, 56-57


# Panel inks for Mode 0 art shown in the Mode 1 panel (map ink -> pen 0-3)
HUD_REMAP = {0: 0, 1: 3, 2: 3, 3: 2, 4: 3, 5: 1, 6: 1, 7: 3, 8: 2, 9: 3, 10: 2, 11: 1, 12: 1,
             13: 2, 14: 3, 15: 2}
PANEL_BUILDINGS = ["WOODCUTTER", "SAWMILL", "FORESTER", "QUARRY", "FISHER",
                   "FARM", "MILL", "BAKERY", "MINE",
                   "GUARD HUT", "TOWER",                     # building types 1-11
                   "TOWER", "IRON MINE", "GOLD MINE",        # (12 is the geologist: unused)
                   "SMELTER", "GOLD SMELTER", "TOOLMAKER", "WEAPONSMITH", "PIG FARM",  # 15-19
                   "BUTCHER", "STONE MINE", "STOREHOUSE",    # 20, 21, 22
                   "TRAINING GROUND"]                        # 23
PIC_H = 18


def glyph_bytes(rows, n=8):
    """Glyph rows of '#'/'.' (3 wide) -> n/2 bytes, two lines per byte (even line
    in the high nibble); bit 3 of a nibble is the left pixel. Missing lines blank."""
    nib = [sum(8 >> i for i, c in enumerate(r) if c == "#") for r in rows]
    nib += [0] * (n - len(nib))
    return [(nib[i] << 4) | nib[i + 1] for i in range(0, n, 2)]


def page_art(name):
    """The building's art as on the map (guard hut and tower without flags)."""
    from art import BUILDINGS, guardhut, tower
    if name == "GUARD HUT":
        return guardhut(cloth=False)
    if name == "TOWER":
        return tower(cloth=False)
    return BUILDINGS[name]


MINE_NAMES = ("MINE", "IRON MINE", "GOLD MINE", "STONE MINE")


def page_picture(art, mine=False):
    """The building alone at half height (its even rows), full colour: no
    ground - pen 0 is see-through (the page's paper), so real black becomes
    pen 4 (the darkest blue). A mine's tunnel is that blue already, so black
    in it (the coal cart's load) stays see-through: black on the page.
    8 bytes a line, 16 lines."""
    rows = [list(r) + [None] * (16 - len(r)) for r in art]
    rows += [[None] * 16] * (32 - len(rows))
    out = []
    for y in range(0, 32, 2):
        r = rows[y]
        pens = [0 if c is None or (c == 0 and mine and 4 <= x <= 11 and 18 <= y <= 29)
                else (4 if c == 0 else c) for x, c in enumerate(r)]
        out += [mode0_byte(pens[x], pens[x + 1]) for x in range(0, 16, 2)]
    return out


def panel_picture(art):
    """The bottom PIC_H rows of a building, 2 bits per Mode 0 pixel (pen via
    HUD_REMAP, see-through = 0), left pixel in the top bits: 4 bytes a row."""
    rows = [r for r in art]
    last = max(y for y, r in enumerate(rows) if any(c is not None for c in r))
    out = []
    for r in rows[last - PIC_H + 1:last + 1]:
        pens = [0 if c is None else HUD_REMAP[c] for c in r]
        for x in range(0, 16, 4):
            out.append((pens[x] << 6) | (pens[x + 1] << 4) | (pens[x + 2] << 2) | pens[x + 3])
    return out


def pic_pair_byte(p0, p1):
    """Mode 1 byte showing pens p0, p0, p1, p1 (each Mode 0 pixel is two wide)."""
    b = 0
    for i, pen in enumerate((p0, p0, p1, p1)):
        b |= ((pen & 1) << (7 - i)) | ((pen >> 1) << (3 - i))
    return b


def main():
    import sys
    sys.path.insert(0, HERE)
    from art import STOCK_ICONS, BUILDINGS
    from narrow_font import NARROW, SMALL
    os.makedirs(OUT, exist_ok=True)
    tiles, names = all_tiles()
    assert names[T_POST] == "BORDER"
    assert names[T_GUARD] == "GUARD HUT" and names[T_TOWER] == "TOWER"
    assert names[T_SIGN] == "SIGN: NOTHING"
    assert names[T_WAVE] == "SIGN: GRANITE" and names[T_MILL_B] == "MILL" and names[T_SMOKE] == "BAKERY"
    assert names[T_IRONMINE] == "IRON MINE" and names[T_GOLDMINE] == "GOLD MINE"
    assert names[T_SAW_B] == "SAWMILL" and names[T_PIGFARM] == "PIG FARM"
    assert names[T_BUTCHER] == "BUTCHER" and names[T_STONEMINE] == "STONE MINE"
    assert names[T_POST_R] == "BORDER" and names[T_STORE] == "STOREHOUSE"
    assert names[T_TRAIN] == "TRAINING GROUND" and names[T_FIRE] == "FIRE"
    assert len(tiles) == T_RUINS + 2 and names[T_RUINS] == "RUINS/ASH"
    assert names[T_SMELT_HOT] == "SMELTER" and names[T_GSMELT_HOT] == "GOLD SMELTER"
    tile_data = b"".join(tile_bytes(t) for t in tiles)
    with open(os.path.join(OUT, "tiles.bin"), "wb") as f:
        f.write(tile_data)
    sprites = all_sprites()
    spr_data = b"".join(sprite_bytes(s) for s in sprites)
    with open(os.path.join(OUT, "sprites.bin"), "wb") as f:
        f.write(spr_data)
    the_map = gen_map()
    dep2 = gen_deposits(the_map)
    # rocks off the mountains: bit 6 says the ground under them is foothill
    # (rock clusters that touch foothills or mountains), so a quarried rock
    # leaves the right ground and is drawn on it
    hilly = {FOOTHILL_T, MOUNTAIN_T, MOUNTAIN2_T}
    under = set()
    todo = [(x, y) for y in range(MAPH) for x in range(MAPW) if the_map[y][x] == STONE and any(
        0 <= x + dx < MAPW and 0 <= y + dy < MAPH and the_map[y + dy][x + dx] in hilly
        for dx in (-1, 0, 1) for dy in (-1, 0, 1))]
    while todo:
        x, y = todo.pop()
        if (x, y) in under:
            continue
        under.add((x, y))
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            nx, ny = x + dx, y + dy
            if 0 <= nx < MAPW and 0 <= ny < MAPH and the_map[ny][nx] == STONE:
                todo.append((nx, ny))
    for x, y in under:
        dep2[y][x] = 1
    print('rocks on foothill ground:', len(under))
    dep = [d for row in dep2 for d in row]
    # four cells per byte, the first in bits 0-1 (merged into the map at start-up)
    dbin = bytes(dep[i] | dep[i + 1] << 2 | dep[i + 2] << 4 | dep[i + 3] << 6
                 for i in range(0, len(dep), 4))
    with open(os.path.join(OUT, "deposits.bin"), "wb") as f:
        f.write(dbin)
    print("deposits: coal", dep.count(1), "iron", dep.count(2), "gold", dep.count(3))
    cells = [t for row in the_map for t in row]
    assert max(cells) < 16, "map cells must fit in 4 bits"
    # two cells per byte, the left one in the high nibble (unpacked at start-up)
    mp = bytes((cells[i] << 4) | cells[i + 1] for i in range(0, len(cells), 2))
    with open(os.path.join(OUT, "map.bin"), "wb") as f:
        f.write(mp)
    uniq = list(dict.fromkeys(names))     # each distinct name stored once
    from art import CLOTH
    hexs = lambda vals: ",".join(f"#{v:02X}" for v in vals)
    lines = [
        "; Generated by tools/gen.py - do not edit",
        f"MAP_W equ {MAPW}",
        f"MAP_H equ {MAPH}",
        f"NUM_TILES equ {len(tiles)}",
        f"T_ROAD equ {T_ROAD}",
        f"T_FLAG equ {T_FLAG}",
        f"T_HQ equ {T_HQ}",
        f"T_WOODCUTTER equ {T_WOODCUTTER}",
        f"T_TREE_A equ {TREE_T}",
        f"T_TREE_B equ {CONIFER_T}",
        f"T_STUMP equ {STUMP_T}",
        f"T_SAPLING equ {SAPLING_T}",
        f"T_SAWMILL equ {T_SAWMILL}",
        f"T_FORESTER equ {T_FORESTER}",
        f"T_SITE equ {T_SITE}",
        f"T_QUARRY equ {T_QUARRY}",
        f"T_FISHER equ {T_FISHER}",
        f"T_FARM equ {T_FARM}",
        f"T_MILL equ {T_MILL}",
        f"T_BAKERY equ {T_BAKERY}",
        f"T_MINE equ {T_MINE}",
        f"T_POST equ {T_POST}",
        f"T_GUARD equ {T_GUARD}",
        f"T_TOWER equ {T_TOWER}",
        f"T_SIGN equ {T_SIGN}",
        f"T_WAVE equ {T_WAVE}",
        f"T_MILL_B equ {T_MILL_B}",
        f"T_SMOKE equ {T_SMOKE}",
        f"T_IRONMINE equ {T_IRONMINE}",
        f"T_GOLDMINE equ {T_GOLDMINE}",
        f"T_MINE_B equ {T_MINE_B}",
        f"T_SAW_B equ {T_SAW_B}",
        f"T_SMELTER equ {T_SMELTER}",
        f"T_GSMELTER equ {T_GSMELTER}",
        f"T_TOOLMAKER equ {T_TOOLMAKER}",
        f"T_WEAPONSMITH equ {T_WEAPONSMITH}",
        f"T_PIGFARM equ {T_PIGFARM}",
        f"T_BUTCHER equ {T_BUTCHER}",
        f"T_STONEMINE equ {T_STONEMINE}",
        f"T_ROCK_H equ {T_ROCK_H}",
        f"T_RUBBLE_H equ {T_RUBBLE_H}",
        f"T_SMELT_SMOKE equ {T_SMELT_SMOKE}",
        f"T_SMELT_HOT equ {T_SMELT_HOT}",
        f"T_GSMELT_HOT equ {T_GSMELT_HOT}",
        f"T_STORE equ {T_STORE}",
        f"T_POST_R equ {T_POST_R}",
        f"T_TRAIN equ {T_TRAIN}",
        f"T_FIRE equ {T_FIRE}",
        f"T_RUINS equ {T_RUINS}",
        f"T_WATER equ {WATER}",
        f"T_SAND equ {SAND}",
        f"T_FOOTHILL equ {FOOTHILL_T}",
        f"T_MOUNTAIN equ {MOUNTAIN_T}",
        f"T_MOUNTAIN2 equ {MOUNTAIN2_T}",
        f"T_GRANITE equ {GRANITE_T}",
        f"T_FIELD equ {FIELD_T}",
        f"T_RIPE equ {RIPE_T}",
        f"T_ROCK equ {STONE}",
        f"T_RUBBLE equ {RUBBLE_T}",
        f"T_GRASS equ {GRASS}",
        f"STONE_B0 equ #{mode0_byte(11, 11):02X}",
        f"STONE_B1 equ #{mode0_byte(11, 12):02X}",
        f"PLANK_B0 equ #{mode0_byte(8, 8):02X}",
        f"PLANK_B1 equ #{mode0_byte(8, 7):02X}",
        f"LOG_B0 equ #{mode0_byte(9, 9):02X}",
        f"LOG_B1 equ #{mode0_byte(9, 8):02X}",
        f"SPRITE_H equ {len(sprites[0])}",
        f"OVL_L equ #{mode0_byte(OVL_INK, 0) & 0xAA:02X}",
        f"OVL_R equ #{mode0_byte(0, OVL_INK) & 0x55:02X}",
        f"SPRITE_BYTES equ {len(spr_data) // len(sprites)}",
        f"terrain_flags: db {','.join(str(terrain_flags(t)) for t in range(16))}",
        "; flag cloth, 3 frames x 3 lines: keep-mask byte 0, 1, then pixel byte 0, 1",
        "cloth_gfx:",
    ] + [f"  db {hexs(cloth_line(r, 'YOU'))}" for f in CLOTH for r in f] + [
        "cloth_gfx_red:",
    ] + [f"  db {hexs(cloth_line(r, 'RIVAL'))}" for f in CLOTH for r in f] + [
        # one scanline per good on a flag pile: two Mode 0 bytes per goods type
        "goods_b0:      db " + ",".join(f"#{mode0_byte(a, a):02X}" for a, b in GOODS_INKS),
        # minimap: each ink as a byte's left pixel, and as its right pixel
        "mm_pixl:       db " + ",".join(f"#{mode0_byte(i, 0):02X}" for i in range(16)),
        "mm_pixr:       db " + ",".join(f"#{mode0_byte(0, i):02X}" for i in range(16)),
        "goods_b1:      db " + ",".join(f"#{mode0_byte(a, b):02X}" for a, b in GOODS_INKS),
    ] + [
        "; narrow panel font, chars 32-95: 4 bytes each, two lines per byte",
        "nfont:",
    ] + [f"  db {hexs(glyph_bytes(NARROW.get(chr(c), [])))}" for c in range(32, 96)] + [
    ] + [
        "; building pictures for the build page: 16 x 18 at 2 bits a pixel",
        f"PIC_H equ {PIC_H}",
    ] + [
        "        align 16",
        "pic_tab:       db " + hexs(pic_pair_byte(i >> 2, i & 3) for i in range(16)),
    ]
    # the palettes are read by the interrupt handler, so they go with the
    # bank-safe code above #8000 (banksafe.asm includes this file)
    with open(os.path.join(OUT, "gen_pal.asm"), "w") as f:
        f.write("; Generated by tools/gen.py - do not edit" + "\n" +
                f"map_palette:   db {hexs(CPC_HW[c] for c in PALETTE)}" + "\n" +
                f"panel_palette: db {hexs(CPC_HW[c] for c in PANEL_PALETTE)}" + "\n")
    # goods icons and building pictures live in extra RAM block 5
    bank5 = ["; Generated by tools/gen.py - do not edit (assembled for block 5)",
             "stock_icons:"] + [f"  db {hexs(mode1_icon_bytes(a))}" for a in STOCK_ICONS] + [
             "; BUILD page pictures: 16 x 16 Mode 0, 8 bytes a line, ground = pen 0",
             "bld_pics:"] + [f"  db {hexs(page_picture(page_art(n), n in MINE_NAMES))}" for n in PANEL_BUILDINGS] + [
             "tile_names:"] + [f"  dw tile_name_{uniq.index(n)}" for n in names] + [
             f'tile_name_{i}: db "{n}",0' for i, n in enumerate(uniq)]
    with open(os.path.join(OUT, "gen_bank5.asm"), "w") as f:
        f.write("\n".join(bank5) + "\n")
    with open(os.path.join(OUT, "gen.asm"), "w") as f:
        f.write("\n".join(lines) + "\n")
    print(f"tiles.bin {len(tile_data)} bytes ({len(tiles)} tiles), sprites.bin {len(spr_data)} bytes, "
          f"map.bin {len(mp)} bytes ({MAPW}x{MAPH})")


if __name__ == "__main__":
    main()
