"""Shared sprite and building art (Mode 0 ink grids; None = transparent)."""
from gen import parse, blank

def hut(roof, extra=None):
    g = blank(16, 32)
    for i in range(9):                          # roof, y 11..19
        y, x0, x1 = 11 + i, 7 - i, 8 + i
        for x in range(max(0, x0), min(15, x1) + 1):
            g[y][x] = roof
        if x0 >= 0:
            g[y][x0] = 0
        if x1 <= 15:
            g[y][x1] = 0
    for x in range(0, 16):
        g[19][x] = 0
    for y in range(20, 30):                     # walls
        for x in range(2, 14):
            g[y][x] = 8
        g[y][2] = g[y][13] = 0
    for x in range(2, 14):
        g[20][x] = 9
        g[29][x] = 0
    for y in range(24, 29):                     # door
        g[y][7] = g[y][8] = 9
    g[23][7] = g[23][8] = 0
    for x in (4, 5, 10, 11):                    # windows
        g[22][x] = g[23][x] = 6
    if extra:
        extra(g)
    return g


def logs(g):
    for y in (26, 27, 28):
        for x in range(12, 16):
            g[y][x] = 9
        g[y][15] = 7


def saw(g, turned=False):
    blade = ([".000.", "0bcb0", "0c0c0", "0bcb0", ".000."] if turned else
             [".000.", "0cbc0", "0b0b0", "0cbc0", ".000."])
    for y, row in enumerate(blade):
        for x, ch in enumerate(row):
            if ch != ".":
                g[22 + y][x] = int(ch, 16)
    for y in (26, 28):
        for x in range(11, 16):
            g[y][x] = 8
            g[y + 1][x] = 7


def stones(g):
    for (x, y) in [(12, 27), (14, 27), (13, 25)]:
        g[y][x] = g[y][x + 1] = 11
        g[y + 1][x] = g[y + 1][x + 1] = 0
        g[y][x] = 12


def fishrack(g):
    for x in range(12, 16):
        g[24][x] = 9
    for x in (13, 15):
        for y in range(25, 28):
            g[y][x] = 6


# Flag cloth: 3 wind frames, 4 pixels wide x 3 high, next to the pole.
# M = main ink, S = light ink ('.' shows what is behind). The game draws
# these over the map tiles (render.asm: draw_cloth); the tiles have no cloth.
CLOTH = [
    ["MMM.", "MMMS", "MSS."],       # blowing out
    ["MM..", "MMMM", "SMMS"],       # tail dips
    ["MMS.", "SMMM", "MM.."],       # tail flicks up
]
CLOTH_INKS = {"YOU": (5, 6), "RIVAL": (14, 13)}   # (not ink 4: see-through on flags)


def paint_cloth(g, x, y, frame=0, side="YOU"):
    m, s = CLOTH_INKS[side]
    for j, row in enumerate(CLOTH[frame]):
        for i, ch in enumerate(row):
            if ch != ".":
                g[y + j][x + i] = m if ch == "M" else s


def hq(cloth=True):
    g = blank(16, 32)

    def box(x, y, w, h, fill):
        for j in range(h):
            for i in range(w):
                g[y + j][x + i] = 0 if i in (0, w - 1) or j in (0, h - 1) else fill
    box(5, 10, 6, 20, 11)                       # keep
    box(0, 7, 6, 23, 11)                        # left tower
    box(10, 7, 6, 23, 11)                       # right tower
    for x in (0, 2, 4, 10, 12, 14):             # battlements
        g[5][x] = g[6][x] = 0
        g[5][x + 1 if x + 1 < 16 else x] = 0
    for x in (6, 8):
        g[8][x] = g[9][x] = 0
    for y in range(7, 29):
        g[y][1] = g[y][11] = 12                 # highlights
    for y in (12, 13):
        g[y][2] = g[y][3] = g[y][12] = g[y][13] = 0
    for y in range(22, 29):
        g[y][7] = g[y][8] = 9
    g[21][7] = g[21][8] = 0
    g[15][7] = g[15][8] = g[16][7] = g[16][8] = 0
    for y in range(0, 5):                        # flag pole
        g[y][3] = 0
    if cloth:
        paint_cloth(g, 4, 0)
    return g


def _stone_box(g, x, y, w, h):
    """Grey stone block, black outline, light left edge."""
    for j in range(h):
        for i in range(w):
            g[y + j][x + i] = 0 if i in (0, w - 1) or j in (0, h - 1) else 11
    for j in range(1, h - 1):
        g[y + j][x + 1] = 12


def _battlements(g, x0, x1, y):
    for x in range(x0, x1 + 1, 2):
        g[y][x] = g[y + 1][x] = 0
        if x + 1 <= x1:
            g[y + 1][x + 1] = 0


def _pennant(g, x, y0, y1, cloth=True):
    """Pole from y0 to y1 at x, the owner's flag at the top."""
    for y in range(y0, y1 + 1):
        g[y][x] = 0
    if cloth:
        paint_cloth(g, x + 1, y0)


def guardhut(cloth=True):
    """Small military building: a squat stone hut with battlements."""
    g = blank(16, 32)
    _stone_box(g, 2, 18, 12, 12)
    _battlements(g, 2, 13, 16)
    for y in range(24, 29):                     # door
        g[y][7] = g[y][8] = 9
    g[23][7] = g[23][8] = 0
    g[21][4] = g[22][4] = g[21][11] = g[22][11] = 0   # arrow slits
    _pennant(g, 7, 8, 15, cloth)
    return g


def tower(cloth=True):
    """Large military building: a tall round-topped stone tower."""
    g = blank(16, 32)
    _stone_box(g, 3, 8, 10, 22)
    _battlements(g, 3, 12, 6)
    for y in range(24, 29):                     # door
        g[y][7] = g[y][8] = 9
    g[23][7] = g[23][8] = 0
    for y in (12, 13, 18, 19):                  # arrow slits
        g[y][6] = g[y][9] = 0
    _pennant(g, 7, 0, 5, cloth)
    return g


BUILDINGS = {
    "HQ": hq(),
    "WOODCUTTER": hut(9, logs),
    "SAWMILL": hut(14, saw),
    "QUARRY": hut(11, stones),
    "FISHER": hut(4, fishrack),
}


def sapling_deco(g):
    for (x, y, c) in [(14, 24, 3), (13, 25, 3), (14, 25, 1), (15, 25, 3), (14, 26, 1), (14, 27, 9), (14, 28, 9)]:
        g[y][x] = c


BUILDINGS["FORESTER"] = hut(1, sapling_deco)

FLAG = parse(["0ee.", "0eee", "0ee.", "0...", "0...", "00.."])
CARRIER = parse([".dd.", ".dd.", "eeee", "deed", ".ee.", ".44.", "4..4", "0..0"])
ITEMS = {
    "log": parse(["9997", "9997"]),
    "plank": parse(["8888", "7777"]),
    "stone": parse([".cb.", "bbbb"]),
    "fish": parse([".66c", "6666"]),
}
CURSOR = parse(["fff..fff", "f0....0f", "f......f"] + ["........"] * 10 + ["f......f", "f0....0f", "fff..fff"])
CURSOR2 = parse(["ccccc......ccccc", "c..............c", "c..............c"]
                + ["................"] * 26
                + ["c..............c", "c..............c", "ccccc......ccccc"])
MARKER = parse([".ff.", "ffff", "f00f"])

ICONS = {
    "log": parse(["........", "9999997.", "9999997.", "........", ".9999997", ".9999997", "........", "........"]),
    "plank": parse(["........", "88888888", "77777777", "........", "88888888", "77777777", "........", "........"]),
    "stone": parse(["........", "..000...", ".0cbb0..", "0bbbbb0.", "0bbbcb0.", ".00000..", "........", "........"]),
    "fish": parse(["........", "..666...", ".6c666.6", "66666666", ".66666.6", "..666...", "........", "........"]),
    "grain": parse(["..f.f...", ".f.f.f..", "..fff...", "...7....", "...7....", "..7.7...", "........", "........"]),
    "bread": parse(["........", "..aaaa..", ".aafaaa.", "aaaaaafa", "9aaaaaa9", ".999999.", "........", "........"]),
    "ore": parse(["........", "..000...", ".0bab0..", "0bab9b0.", "0bbbab0.", ".00000..", "........", "........"]),
    "tool": parse(["........", ".bbbb...", ".bbbb...", "...9....", "...9....", "...9....", "...9....", "........"]),
}


# Woodcutter worker (orange tunic 'a', axe: grey head 'b', brown handle '9')
WOOD_WALK = parse(["...b", "..b9", ".dd9", ".dd9", "aaa9", "daad", ".aa.", ".44.", "4..4", "0..0"])
WOOD_CHOP_UP = parse(["bb..", ".9..", ".dd.", ".dd.", "aaaa", "daad", ".aa.", ".44.", "4..4", "0..0"])
WOOD_CHOP_DOWN = parse(["....", "....", ".dd.", ".dd.", "aaa9", "daa9", ".aab", ".44b", "4..4", "0..0"])
WOOD_LOG = parse(["9997", "9997", ".dd.", ".dd.", "aaaa", "daad", ".aa.", ".44.", "4..4", "0..0"])

# Forester worker (sky-blue tunic '6'), carrying a sapling out, spade like the axe
def _recolour(art, old="a", new="6"):
    return [[None if c is None else (int(new, 16) if c == int(old, 16) else c) for c in row] for row in art]


FOR_CARRY = parse([".33.", "..9.", ".dd.", ".dd.", "6666", "d66d", ".66.", ".44.", "4..4", "0..0"])
FOR_UP = _recolour(WOOD_CHOP_UP)
FOR_DOWN = _recolour(WOOD_CHOP_DOWN)
FOR_WALK = parse(["....", "....", ".dd.", ".dd.", "6666", "d66d", ".66.", ".44.", "4..4", "0..0"])


def site():
    """Building site: dirt patch, wooden frame, a few planks stacked."""
    import random
    r = random.Random(5)
    g = blank(16, 32)
    for y in range(21, 30):
        for x in range(1, 15):
            g[y][x] = 9 if r.random() < 0.15 else 7
    for y in range(11, 30):
        g[y][2] = g[y][13] = 9          # corner posts
    for y in range(15, 30):
        g[y][7] = 9                     # middle post
    for x in range(2, 14):
        g[11][x] = 9                    # top beam
        g[19][x] = 8                    # half-built wall plank
        g[20][x] = 7
    for x in (3, 4, 5):
        g[10][x] = 9                    # rafters starting
    for y, x0 in ((26, 9), (27, 9), (28, 8)):
        for x in range(x0, x0 + 5):
            g[y][x] = 8 if y != 27 else 7
    return g


BUILDINGS["SITE"] = site()

# Builder (bright yellow tunic 'f'): walks out with his hammer, then kneels
# and knocks it down at the site
BUILD_OUT = _recolour(WOOD_WALK, "a", "f")
BUILD_UP = parse(["b...", "99..", ".9d.", ".dd.", "fff.", "dff.", ".ff.", ".444", ".4.4", "00.0"])
BUILD_DOWN = parse(["....", "....", ".dd.", ".dd.", "fff9", "dff9", ".ffb", ".444", ".4.4", "00.0"])
# Geologist (white tunic 'c'): a bundle on his way out, kneels and taps the
# rock with a small pick, walks back empty-handed
GEO_OUT = parse(["....", ".33.", ".dd.", ".dd.", "cccc", "dccd", ".cc.", ".44.", "4..4", "0..0"])
GEO_UP = parse(["cc..", ".9..", ".9d.", ".dd.", "ccc.", "dcc.", ".cc.", ".444", ".4.4", "00.0"])
GEO_DOWN = parse(["....", "....", ".dd.", ".dd.", "ccc9", "dcc9", ".cc9", ".44c", ".4.4", "00.0"])
# The five soldier ranks (blue tunic: yours): Militia (cap, stick), Footman
# (staff), Man-at-Arms (helmet, sword), Knight (+ red shield), Paladin (white
# helm with a yellow plume)
RANKS = [
    parse(["..9.", ".99.", ".dd9", ".dd9", "5559", "d559", ".55.", ".44.", "4..4", "0..0"]),
    parse(["...7", ".997", ".dd7", ".dd7", "5557", "d557", ".557", ".44.", "4..4", "0..0"]),
    parse(["..b.", ".bb.", ".ddc", ".ddc", "555c", "d55.", ".55.", ".44.", "4..4", "0..0"]),
    parse(["..b.", ".bb.", ".ddc", ".ddc", "e55c", "ef5.", "e55.", ".44.", "4..4", "0..0"]),
    parse(["f.c.", ".cc.", ".ccc", ".ddc", "e55c", "ef5.", "e55.", ".44.", "4..4", "0..0"]),
]
# Fighting (at a building's flag): yours (blue) on the left facing right,
# the rival's (red) on the right facing left; sword up, then down
FIGHT = [
    parse(["...c", "..bc", ".ddc", ".dd.", "5555", "d55.", ".55.", ".44.", "4..4", "0..0"]),
    parse(["..b.", ".bb.", ".dd.", ".dd.", "5555", "d55c", ".55c", ".44.", "4..4", "0..0"]),
    parse(["c...", "cb..", "cdd.", ".dd.", "eeee", ".eed", ".ee.", ".44.", "4..4", "0..0"]),
    parse([".b..", ".bb.", ".dd.", ".dd.", "eeee", "ceed", "cee.", ".44.", "4..4", "0..0"]),
]
# Fallen in a fight: lying on the ground (yours blue, the rival's red)
DEAD = [
    parse(["....", "....", "....", "....", "....", "....", "....", "b...", "d555", "04c4"]),
    parse(["....", "....", "....", "....", "....", "....", "....", "...b", "eeed", "4c40"]),
]
GEO_BACK = parse(["....", "....", ".dd.", ".dd.", "cccc", "dccd", ".cc.", ".44.", "4..4", "0..0"])
BUILD_WAIT = _recolour(FOR_WALK, "6", "f")

# Quarry worker (grey tunic 'b'), pick like the axe; comes back with a stone
QUARRY_OUT = _recolour(WOOD_WALK, "a", "b")
QUARRY_UP = _recolour(WOOD_CHOP_UP, "a", "b")
QUARRY_DOWN = _recolour(WOOD_CHOP_DOWN, "a", "b")
QUARRY_BACK = parse([".cb.", "bbbb", ".dd.", ".dd.", "bbbb", "dbbd", ".bb.", ".44.", "4..4", "0..0"])


# ---- food chain and mining ---------------------------------------------------
def fence(g):
    """Low fence to the right of a farmhouse."""
    for x in range(12, 16):
        g[27][x] = 9
    for x in (12, 15):
        g[26][x] = g[28][x] = 9


def chimney(g):
    """Bakery chimney (smoke only while baking: see smoke_low / smoke_high)."""
    for y in range(13, 17):
        g[y][11] = g[y][12] = 0


def smoke_low(g):
    """Baking, frame 1: a puff just above the chimney."""
    chimney(g)
    for (x, y, c) in [(11, 12, 11), (12, 12, 11), (11, 11, 12), (12, 11, 12), (10, 10, 11),
                      (11, 10, 12), (12, 10, 12), (13, 10, 11), (11, 9, 12), (12, 9, 12), (12, 8, 11)]:
        g[y][x] = c


def smoke_high(g):
    """Baking, frame 2: the puff drifts up and right, a new one starts."""
    chimney(g)
    for (x, y, c) in [(11, 12, 11), (12, 12, 12), (12, 11, 11), (12, 8, 11), (13, 8, 12),
                      (14, 8, 11), (12, 7, 12), (13, 7, 12), (14, 7, 12), (13, 6, 12),
                      (14, 6, 11), (14, 5, 12), (15, 4, 11), (14, 3, 12)]:
        g[y][x] = c


def windmill(turned=False):
    """Windmill; turned=True gives the sails at 45 degrees (the second frame
    of their turning)."""
    g = blank(16, 32)
    for y in range(15, 30):                      # tapering white tower
        inset = (29 - y) // 7
        for x in range(4 + inset, 12 - inset):
            g[y][x] = 12
        g[y][4 + inset] = g[y][11 - inset] = 0
    for x in range(4, 12):
        g[29][x] = 0
        g[15][x] = 0
    for x in range(5, 11):                       # dark cap
        g[14][x] = 9
    for y in range(25, 29):                      # door
        g[y][7] = g[y][8] = 9
    if not turned:
        for y in range(1, 22):                   # sails: a + of spars ...
            g[y][7] = g[y][8] = 9
        for x in range(0, 16):
            g[10][x] = g[11][x] = 9
        for y in range(1, 9):                    # ... with cloth on one side of each
            g[y][9] = 12
        for y in range(13, 21):
            g[y][6] = 12
        for x in range(0, 6):
            g[12][x] = 12
        for x in range(10, 16):
            g[9][x] = 12
    else:
        # an x of spars: pixels are twice as wide as tall, so one step across
        # for every two down looks like 45 degrees
        for d in range(1, 11):
            dx = (d + 1) // 2
            for (x, y) in [(7 - dx, 10 - d), (8 + dx, 10 - d), (7 - dx, 11 + d), (8 + dx, 11 + d)]:
                if 0 <= x < 16 and 0 <= y < 32:
                    g[y][x] = 9
        for d in range(3, 10):                   # cloth on one side of each spar
            dx = (d + 1) // 2
            for (x, y) in [(8 - dx, 10 - d), (9 + dx, 11 - d), (6 - dx, 10 + d), (7 + dx, 11 + d)]:
                if 0 <= x < 16 and 0 <= y < 32 and g[y][x] is None:
                    g[y][x] = 12
    g[10][7] = g[10][8] = g[11][7] = g[11][8] = 0  # hub
    return g


def mine(ore="coal", wheel=0):
    """Mine entrance; ore = the cart's load in the doorway (coal, iron, gold, stone);
    wheel = 0 or 1, the headframe wheel's two frames (it turns while digging)."""
    g = blank(16, 32)
    for y in range(17, 30):                      # dark entrance in a timber frame
        for x in range(4, 12):
            g[y][x] = 0
        g[y][3] = g[y][12] = 9
    for x in range(2, 14):
        g[16][x] = 9
        g[17][x] = 7
    for y in range(8, 16):                       # headframe on top
        g[y][6] = g[y][9] = 9
    for x in range(5, 11):
        g[8][x] = 9
    ring = [".####.", "#....#", "#....#", "#....#", "#....#", "#....#", ".####."]
    for j, row in enumerate(ring):               # the winding wheel's rim, y 1..7
        for i, c in enumerate(row):
            if c == "#":
                g[1 + j][5 + i] = 9             # brown timber, like the headframe
    if wheel == 0:                               # spokes: a cross ...
        spokes = [(7, 2), (8, 2), (7, 3), (8, 3), (6, 4), (9, 4), (7, 5), (8, 5), (7, 6), (8, 6)]
    else:                                        # ... then turned, an X
        spokes = [(6, 2), (9, 2), (7, 3), (8, 3), (7, 5), (8, 5), (6, 6), (9, 6)]
    for (x, y) in spokes:
        g[y][x] = 15                             # yellow spokes: easy to see turn
    g[4][7] = g[4][8] = 9                        # the hub
    for y in range(18, 30):                      # the tunnel inside: dark blue
        for x in range(4, 12):
            g[y][x] = 4
    load, glint = {"coal": (0, 11), "iron": (9, 10), "gold": (15, 12), "stone": (12, 11)}[ore]
    for x in range(5, 11):                       # a cart of the ore in the doorway
        g[26][x] = g[27][x] = 9
        g[25][x] = load
    for x in range(6, 10):
        g[28][x] = 9
        g[24][x] = load
    g[28][5] = g[28][10] = g[29][5] = g[29][10] = 7     # wheels
    g[25][6] = g[24][8] = glint
    return g


BUILDINGS["FARM"] = hut(15, fence)
BUILDINGS["MILL"] = windmill()
BUILDINGS["BAKERY"] = hut(10, chimney)
BUILDINGS["MINE"] = mine("coal")
BUILDINGS["IRON MINE"] = mine("iron")
BUILDINGS["GOLD MINE"] = mine("gold")
MINE_TURNED = mine("coal", wheel=1)
SAW_TURNED = hut(14, lambda g: saw(g, turned=True))
# animation frames (not buildings of their own)
MILL_TURNED = windmill(turned=True)
BAKERY_SMOKE = [hut(10, smoke_low), hut(10, smoke_high)]
BUILDINGS["GUARD HUT"] = guardhut()


def smelter(glow, smoke=0, hot=None):
    """Stone furnace house with a tall chimney; glow = ink of the fire.
    Working frames: smoke = 1 or 2 (a puff low / drifting up), hot = the
    ink of a flaring fire."""
    g = blank(16, 32)
    _stone_box(g, 1, 17, 12, 13)
    for y in range(6, 18):                      # chimney
        for x in range(10, 13):
            g[y][x] = 11
        g[y][9] = g[y][13] = 0
    for x in range(9, 14):
        g[6][x] = 0
    g[4][11] = g[3][12] = 12                    # a wisp of smoke
    for y in range(23, 29):                     # furnace mouth
        for x in range(4, 9):
            g[y][x] = glow
    for x in range(4, 9):
        g[22][x] = 0
    g[26][5] = g[25][7] = 14                    # embers
    if smoke:
        g[4][11] = g[3][12] = None
        puffs = {1: [(10, 5, 11), (11, 5, 12), (12, 5, 12), (11, 4, 12), (12, 4, 11),
                     (10, 3, 12), (11, 3, 12), (11, 2, 11)],
                 2: [(11, 5, 11), (12, 5, 12), (12, 4, 12), (12, 3, 11), (13, 3, 12),
                     (13, 2, 11), (14, 2, 12), (14, 1, 12), (15, 0, 11)]}[smoke]
        for (x, y, c) in puffs:
            g[y][x] = c
    if hot is not None:                         # the fire flares up
        for y in range(23, 29):
            for x in range(4, 9):
                g[y][x] = hot if (x + y) % 3 else 14
        g[23][5] = g[23][7] = 15
    return g


def anvil(g):
    """Toolmaker: an anvil and hammer by the door."""
    for x in range(12, 16):
        g[26][x] = 0
    for x in range(13, 15):
        g[27][x] = g[28][x] = 0
    g[24][13] = g[25][13] = 9                   # hammer handle
    g[24][14] = g[24][15] = 11                  # hammer head


def swords(g):
    """Weaponsmith: a sword and shield hung on the wall."""
    for y in range(21, 28):                     # sword
        g[y][11] = 12
    g[24][10] = g[24][12] = 9                   # cross-guard
    for y in range(22, 27):                     # shield
        for x in range(3, 6):
            g[y][x] = 5
    g[24][4] = 15


def pigs(g):
    """Pig farm: a fence and a pink pig."""
    fence(g)
    for (x, y) in [(12, 27), (13, 27), (14, 27), (12, 28), (13, 28), (14, 28), (15, 27)]:
        g[y][x] = 13
    g[29][12] = g[29][14] = 0


BUILDINGS["SMELTER"] = smelter(10)
BUILDINGS["GOLD SMELTER"] = smelter(15)
# animation frames: chimney smoke (top right), fire flaring (bottom left)
SMELTER_SMOKE = [smelter(10, smoke=1), smelter(10, smoke=2)]
SMELTER_HOT = smelter(10, hot=15)
GSMELTER_HOT = smelter(15, hot=10)
BUILDINGS["TOOLMAKER"] = hut(11, anvil)
BUILDINGS["WEAPONSMITH"] = hut(9, swords)
BUILDINGS["PIG FARM"] = hut(14, pigs)


def cleaver_sign(g):
    """Butcher: a joint of meat hung by the door."""
    for (x, y, c) in [(12, 23, 0), (12, 24, 13), (13, 24, 13), (12, 25, 13), (13, 25, 14),
                      (12, 26, 14)]:
        g[y][x] = c


BUILDINGS["BUTCHER"] = hut(13, cleaver_sign)
BUILDINGS["STONE MINE"] = mine("stone")
BUILDINGS["TOWER"] = tower()


def storehouse():
    """A long plank barn with a grey slate roof, big braced double doors,
    a barrel and a crate outside."""
    g = blank(16, 32)
    for i in range(8):                              # roof, y 10..17
        y, x0, x1 = 10 + i, 7 - i, 8 + i
        for x in range(max(0, x0), min(15, x1) + 1):
            g[y][x] = 11 if (x + y) % 3 else 12
        if x0 >= 0:
            g[y][x0] = 0
        if x1 <= 15:
            g[y][x1] = 0
    for x in range(0, 16):
        g[18][x] = 0
    for y in range(18, 30):                         # plank walls
        for x in range(1, 15):
            g[y][x] = 8 if x % 3 else 7
        g[y][1] = g[y][14] = 0
    for x in range(1, 15):
        g[29][x] = 0
    for y in range(21, 29):                         # big double doors
        for x in range(4, 12):
            g[y][x] = 9
        g[y][7] = g[y][8] = 0
    for k in range(4):                              # cross braces
        g[21 + k * 2][4 + k] = g[21 + k * 2][11 - k] = 7
    for x in range(4, 12):
        g[20][x] = 0
    g[30][0] = g[30][1] = g[29][0] = 9              # a barrel and a crate
    g[30][14] = g[30][15] = g[29][15] = 8
    g[11][7] = g[11][8] = 15                        # a gold sign under the ridge
    return g


BUILDINGS["STOREHOUSE"] = storehouse()


def _dummy(g, x, y):
    """A straw practice dummy: post, cross-arm, straw body, red target."""
    for j in range(y, y + 9):
        g[j][x] = 9
    for j in range(y, y + 5):
        for i in (x - 1, x, x + 1):
            if i < 16:
                g[j][i] = 15
    for i in range(x - 2, x + 3):
        if 0 <= i < 16:
            g[y + 2][i] = 9
    g[y + 3][x] = 14
    g[y - 1][x] = 15


def training_ground():
    """A stone hall with a red roof, crossed swords over the door and a
    straw dummy beside it (mockup 23, look C)."""
    g = blank(16, 32)
    _stone_box(g, 0, 17, 12, 13)
    for x in range(0, 12):                       # red tiled roof
        for y in range(14, 17):
            if 1 + (16 - y) <= x <= 10 - (16 - y):
                g[y][x] = 14
        g[17][x] = 0
    for y in range(24, 29):                      # door
        g[y][5] = g[y][6] = 9
    g[23][5] = g[23][6] = 0
    for k in range(4):                           # crossed swords over the door
        g[19 + k][4 + k] = 12
        g[19 + k][7 - k] = 12
    g[20][3] = g[20][8] = 15
    _dummy(g, 13, 20)
    return g


BUILDINGS["TRAINING GROUND"] = training_ground()

ITEMS["grain"] = parse(["f.f.", "ffff"])
ITEMS["flour"] = parse([".cc.", "cccc"])
ITEMS["bread"] = parse([".aa.", "aaa9"])
ITEMS["coal"] = parse([".00.", "0b00"])
ITEMS["ironore"] = parse([".bb.", "b9bb"])
# Knight: grey helmet, blue tunic (the player's colour), white sword
ITEMS["ironbar"] = parse([".cc.", "bbbb"])
ITEMS["goldbar"] = parse([".ff.", "f88f"])
ITEMS["tools"] = parse(["bb..", ".99b"])
ITEMS["weapons"] = parse(["..c5", ".c55"])
ITEMS["meat"] = parse([".dd.", "ddde"])
ITEMS["shield"] = parse([".55.", "5f55"])
ITEMS["pig"] = parse(["dd..", "dddd"])
KNIGHT = parse(["..b.", ".bb.", ".ddc", ".ddc", "555c", "d55.", ".55.", ".44.", "4..4", "0..0"])
ITEMS["goldore"] = parse([".ff.", "f8fb"])

# Fisher (bright blue tunic '5', rod) and farmer (pale yellow tunic '8', scythe)
FISH_OUT = _recolour(WOOD_WALK, "a", "5")
FISH_UP = _recolour(WOOD_CHOP_UP, "a", "5")
FISH_DOWN = _recolour(WOOD_CHOP_DOWN, "a", "5")
FISH_BACK = parse([".66c", "6666", ".dd.", ".dd.", "5555", "d55d", ".55.", ".44.", "4..4", "0..0"])
FARM_OUT = _recolour(WOOD_WALK, "a", "8")
FARM_UP = _recolour(WOOD_CHOP_UP, "a", "8")
FARM_DOWN = _recolour(WOOD_CHOP_DOWN, "a", "8")
FARM_BACK = parse(["f.f.", "ffff", ".dd.", ".dd.", "8888", "d88d", ".88.", ".44.", "4..4", "0..0"])


# ---------------------------------------------------------------------------
# Stock icons for the Mode 1 panel: 16x8 pixels, panel pens
# 0 black, 1 white, 2 yellow, 3 orange. Order = goods types 1-8.
STOCK_ICONS = [
    [  # log: orange bark, yellow cut end with rings
        "................",
        "..33333333332...",
        ".3333333333222..",
        ".3113333333232..",
        ".3333311333222..",
        "..33333333332...",
        "................",
        "................",
    ],
    [  # planks: two yellow boards with orange edges
        "................",
        ".22222222222222.",
        ".33333333333333.",
        "................",
        "...22222222222..",
        "...33333333333..",
        "................",
        "................",
    ],
    [  # stone: white blocks
        "................",
        "...1111..111....",
        "..111111.11111..",
        "..111111.11111..",
        ".1111.1111111...",
        ".1111.11111111..",
        "..111.1111111...",
        "................",
    ],
    [  # fish: white body, orange tail, black eye
        "................",
        "....11111....3..",
        "..111111111.33..",
        ".10111111111333.",
        ".11111111111333.",
        "..111111111.33..",
        "....11111....3..",
        "................",
    ],
    [  # grain: yellow ears on orange stalks
        "...2..2...2.....",
        "..222.22.222....",
        "...2.222..2.....",
        "....3.3..3......",
        ".....333........",
        "....33333.......",
        "....3.3.3.......",
        "................",
    ],
    [  # flour: white sack, orange tie
        "......3.3.......",
        ".......3........",
        ".....11111......",
        "...111111111....",
        "..11112221111...",
        "..11111111111...",
        "...111111111....",
        "................",
    ],
    [  # bread: orange loaf with yellow scores
        "................",
        "....33333333....",
        "..332332332333..",
        ".33323323323333.",
        ".33333333333333.",
        "..333333333333..",
        "................",
        "................",
    ],
    [  # coal: black lumps outlined in white
        "................",
        "...1111...111...",
        "..100001.10001..",
        "..100001100001..",
        ".1100011100011..",
        ".10000011000001.",
        ".11111111111111.",
        "................",
    ],
]

STOCK_ICONS += [
    [  # iron ore: white lumps, orange rust
        "................", "....1111........", "..11313111......", ".1131113311.....",
        ".1111311311.....", "..111111111.....", "................", "................"],
    [  # gold ore: white rock, yellow seams
        "................", "....1111........", "..11212111......", ".1121112211.....",
        ".1111211211.....", "..111111111.....", "................", "................"],
]

STOCK_ICONS += [
    [  # iron bars: white ingots on an orange shadow
        "................", "................", "....111111111...", "...11111111111..",
        "..11111111111...", "..3333333333....", "................", "................"],
    [  # gold bars: yellow ingots
        "................", "................", "....222222222...", "...22222222222..",
        "..22222222222...", "..3333333333....", "................", "................"],
    [  # sword
        "..............1.", ".............11.", "............11..", "...3.......11...",
        "....3....111....", ".....3.111......", "....3.3.........", "...3............"],
    [  # shield
        "....11111111....", "....12222221....", "....12233221....", "....12233221....",
        ".....122221.....", "......1221......", ".......11.......", "................"],
    [  # meat: a joint with a bone
        "................", "....33333.......", "..3332223333....", ".33322222233311.",
        ".3333333333331..", "...33333333..1..", "................", "................"],
]

STOCK_ICONS += [
    [  # pig
        "................", "...33333333.....", "..3333333333.33.", ".333.3333333333.",
        "..33333333333...", "...3..3..3..3...", "................", "................"],
    [  # shovel: a rounded blade on a long handle
        "...1111.........", "..11111.........", "..1113333333333.", "..11111.........",
        "...1111.........", "................", "................", "................"],
    [  # hammer
        "..111111........", "..111111........", ".....33.........", ".....33.........",
        ".....33.........", ".....33.........", ".....33.........", "................"],
    [  # axe: a bearded blade with a bright edge
        "..111...........", ".1111...........", "21111333333333..", "2111............",
        "211.............", "21..............", "2...............", "................"],
    [  # saw
        "................", "..1111111111.33.", "..1111111111.33.", "..1.1.1.1.1..33.",
        "................", "................", "................", "................"],
    [  # pick
        "..11111111111...", ".1.....33.....1.", ".......33.......", ".......33.......",
        ".......33.......", ".......33.......", "................", "................"],
    [  # fishing rod
        ".............3..", "............3.1.", "...........3..1.", "..........3...1.",
        ".........3....1.", "........3.....2.", ".......3........", "......3........."],
    [  # scythe
        "..111111111.....", ".1.......3......", ".........3......", "........3.......",
        "........3.......", ".......3........", ".......3........", "................"],
    [  # cleaver
        "..11111.........", "..111111........", "..1111113333....", "..11111.........",
        "................", "................", "................", "................"],
    [  # pliers
        "..1.....1.......", "...1...1........", "....1.1.........", ".....1..........",
        "....3.3.........", "...3...3........", "..3.....3.......", "................"],
]


# staff and helm icons (goods 26, 27)
STOCK_ICONS += [
    ["................", "..............1.", ".............31.", "...........33...",
     ".........33.....", ".......33.......", ".....33.........", "...33..........."],
    ["......1111......", "....11111111....", "...1111111111...", "...11.1111.11...",
     "...11..11..11...", "...111....111...", "....11....11....", "................"],
]


def burning(phase):
    """A building on fire: charred beams and rubble, flames licking up
    (two frames, phase 0 / 1)."""
    import random
    r = random.Random(40 + phase)
    g = blank(16, 32)
    for y in range(26, 31):                      # rubble along the bottom
        for x in range(1, 15):
            g[y][x] = r.choice((0, 0, 11, 9))
    for x in (2, 6, 10, 13):                     # charred beams
        for y in range(17 + (x % 3), 27):
            g[y][x] = 0
    for x in range(2, 14):
        g[18][x] = 0 if (x + phase) % 3 else 9
    for x in range(1, 15):                       # flames: red at the base,
        top = 9 + r.randint(0, 8) + (3 if (x + phase) % 2 else 0)
        for y in range(top, 27):
            if g[y][x] == 0 and y > 18:
                continue
            d = y - top
            g[y][x] = 15 if d < 2 else (10 if d < 6 else 14)
    return g


def ruins():
    """Smoking ruins: a heap of ash and charred timber, a wisp of smoke."""
    import random
    r = random.Random(77)
    g = blank(16, 32)
    for y in range(23, 31):
        w = (y - 22) * 2
        for x in range(8 - w // 2, 8 + w // 2):
            if 0 <= x < 16:
                g[y][x] = r.choice((0, 0, 11, 11, 9))
    for (x, y) in ((4, 24), (5, 23), (11, 25), (12, 24)):
        g[y][x] = 0
    for (x, y) in ((7, 20), (8, 18), (7, 16), (8, 14), (9, 12), (8, 10),
                   (10, 19), (11, 17), (10, 15)):
        g[y][x] = 11 if y % 4 else 12
    return g


FIRE = [burning(0), burning(1)]
RUINS = ruins()
