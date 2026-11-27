"""Maps for The Colonists: the files in maps/ (made by the map editor) and the
packed MAPnnnn.BIN files the game loads.

A map file (maps/mapNNNN.json) holds what was painted - one letter a cell:
  G grass (the game mixes grass and meadow itself)   F forest
  R rock (for quarries)   W water   M mountain   P high peak
- plus both HQs (top-left cell of the 2x2), the deposits under the mountains
(0 none, 1 coal, 2 iron, 3 gold, 4 granite) and a name. Shores (sand) and foothills are
not painted: finish() adds them, as the original map generator did.

The packed file (what the game loads to MAP_STAGE):
  +0  your HQ x, y, the rival's x, y
  +4  the name, 16 letters
  +20 the terrain, a cell at a time in runs: count << 4 | tile (1-15 long),
      or tile then a count byte (16-255); grass is plain GRASS (the game
      scatters meadow over it); a mountain with granite under it is tile 8
      (GRANITE_T)
  ... then the deposits the same way (bit 6-7 values 0-3 for each cell, and
      1 under rocks that sit on foothills: see gen.py)"""
import json
import os
import random
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import gen  # noqa: E402

ROOT = os.path.join(HERE, "..")
if getattr(sys, "frozen", False):          # MapEditor.exe: it sits in the project folder
    ROOT = os.path.dirname(sys.executable)
MAP_STAGE = 0x2E00                          # where the game loads a map (main.asm MAP_STAGE)
MAPS = os.path.join(ROOT, "maps")
N = 64
PAINT = "GFRWMP"
# the menu's / minimap's colour for each final tile
MINI_INK = [2, 3, 1, 1, 11, 4, 8, 11, 11, 7, 3, 11, 7, 12, 7, 8]


def blank():
    return {"name": "NEW MAP", "cells": ["G" * N for _ in range(N)], "hq": [20, 20], "rival_hq": [40, 42],
            "deposits": [[0] * N for _ in range(N)], "seed": 1}


def path_of(number):
    return os.path.join(MAPS, "map%04d.json" % number)


def load(number):
    with open(path_of(number)) as f:
        return json.load(f)


def save(number, m):
    os.makedirs(MAPS, exist_ok=True)
    out = dict(m)
    out["deposits"] = ["".join(str(v) for v in row) for row in m["deposits"]]
    with open(path_of(number), "w") as f:
        json.dump(out, f, indent=1)


def numbers():
    if not os.path.isdir(MAPS):
        return []
    return sorted(int(f[3:7]) for f in os.listdir(MAPS) if f.startswith("map") and f.endswith(".json"))


def deposits_of(m):
    d = m["deposits"]
    if d and isinstance(d[0], str):
        return [[int(c) for c in row] for row in d]
    return d


# -----------------------------------------------------------------------------
def finish(cells, seed=0):
    """Painted letters -> the game's tiles (before deposits): forest as both
    kinds of tree, peaks, foothills round mountains, sand round water."""
    r = random.Random(seed * 7919 + 13)
    base = {"G": gen.GRASS, "F": None, "R": gen.STONE, "W": gen.WATER, "M": gen.MOUNTAIN_T, "P": gen.MOUNTAIN2_T}
    m = [[base[c] if base[c] is not None else r.choice((gen.TREE_T, gen.CONIFER_T)) for c in row] for row in cells]

    def near(x, y, kinds):
        return any(0 <= y + dy < N and 0 <= x + dx < N and m[y + dy][x + dx] in kinds
                   for dy in (-1, 0, 1) for dx in (-1, 0, 1))
    mount = (gen.MOUNTAIN_T, gen.MOUNTAIN2_T)
    hills = [(x, y) for y in range(N) for x in range(N) if m[y][x] not in mount + (gen.WATER,) and near(x, y, mount)]
    for x, y in hills:
        m[y][x] = gen.FOOTHILL_T
    shore = [(x, y) for y in range(N) for x in range(N)
             if m[y][x] not in (gen.WATER, gen.MOUNTAIN_T, gen.MOUNTAIN2_T, gen.FOOTHILL_T) and near(x, y, (gen.WATER,))]
    for x, y in shore:
        m[y][x] = gen.SAND
    return m


def rocks_under(m, dep):
    """Rocks touching hills sit on foothill ground: deposit value 1 marks it
    (gen.py does the same for map 1)."""
    hilly = {gen.FOOTHILL_T, gen.MOUNTAIN_T, gen.MOUNTAIN2_T}
    seen = set()
    todo = [(x, y) for y in range(N) for x in range(N) if m[y][x] == gen.STONE and any(
        0 <= x + dx < N and 0 <= y + dy < N and m[y + dy][x + dx] in hilly for dx in (-1, 0, 1) for dy in (-1, 0, 1))]
    while todo:
        x, y = todo.pop()
        if (x, y) in seen:
            continue
        seen.add((x, y))
        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            nx, ny = x + dx, y + dy
            if 0 <= nx < N and 0 <= ny < N and m[ny][nx] == gen.STONE:
                todo.append((nx, ny))
    out = [row[:] for row in dep]
    for x, y in seen:
        out[y][x] = 1
    return out


def roll_deposits(cells, seed):
    """New deposits for the mountains: coal common, iron less so, gold rare
    on the high peaks (as gen.gen_deposits, with this seed)."""
    m = finish(cells, seed)
    r = random.Random(seed)
    dep = [[0] * N for _ in range(N)]
    mine = (gen.MOUNTAIN_T, gen.MOUNTAIN2_T)
    mount = [(x, y) for y in range(N) for x in range(N) if m[y][x] in mine]
    if not mount:
        return dep
    peaks = [(x, y) for (x, y) in mount if m[y][x] == gen.MOUNTAIN2_T] or mount
    scale = max(1, len(mount) // 200)
    for kind, n, rad, pool in ((1, 14, 2.3, mount), (2, 8, 1.8, mount), (3, 5, 1.3, peaks)):
        for _ in range(n * scale):
            cx, cy = r.choice(pool)
            for y in range(cy - 3, cy + 4):
                for x in range(cx - 3, cx + 4):
                    if (0 <= x < N and 0 <= y < N and m[y][x] in mine
                            and ((x - cx) ** 2 + (y - cy) ** 2) ** 0.5 + r.uniform(-0.8, 0.8) <= rad):
                        dep[y][x] = kind
    add_granite(m, dep, r, scale)
    return dep


def add_granite(m, dep, r, scale=None):
    """Granite under plain mountain (not the peaks) where nothing else lies:
    a few clusters, as the original's light grey finds."""
    plain = [(x, y) for y in range(N) for x in range(N) if m[y][x] == gen.MOUNTAIN_T and dep[y][x] == 0]
    if not plain:
        return dep
    if scale is None:
        scale = max(1, len(plain) // 200)
    for _ in range(9 * scale):
        cx, cy = r.choice(plain)
        for y in range(cy - 3, cy + 4):
            for x in range(cx - 3, cx + 4):
                if (0 <= x < N and 0 <= y < N and m[y][x] == gen.MOUNTAIN_T and dep[y][x] == 0
                        and ((x - cx) ** 2 + (y - cy) ** 2) ** 0.5 + r.uniform(-0.8, 0.8) <= 1.8):
                    dep[y][x] = 4
    return dep


def generate(seed):
    """A new map: lakes, forests, rock and a mountain range, HQs far apart."""
    r = random.Random(seed)
    g = [["G"] * N for _ in range(N)]

    def blob(cx, cy, rad, ch, density=1.0):
        for y in range(max(0, cy - rad - 2), min(N, cy + rad + 3)):
            for x in range(max(0, cx - rad - 2), min(N, cx + rad + 3)):
                if ((x - cx) ** 2 + (y - cy) ** 2) ** 0.5 + r.uniform(-1.2, 1.2) <= rad and r.random() < density:
                    g[y][x] = ch
    for _ in range(r.randint(2, 4)):
        blob(r.randint(6, 57), r.randint(6, 57), r.randint(3, 6), "W")
    sx, sy = r.randint(4, 30), r.randint(3, 8)
    horiz = r.random() < 0.5
    for i in range(r.randint(7, 11)):
        if horiz:
            blob(sx + i * 2, sy + r.randint(-1, 2), 3, "M")
        else:
            blob(sy + r.randint(-1, 2), sx + i * 2, 3, "M")
    for _ in range(r.randint(1, 2)):
        blob(r.randint(8, 56), r.randint(8, 56), r.randint(2, 4), "M")
    for _ in range(r.randint(4, 6)):
        blob(r.randint(4, 59), r.randint(4, 59), 2, "R", 0.55)
    for _ in range(r.randint(5, 7)):
        blob(r.randint(4, 59), r.randint(4, 59), r.randint(3, 6), "F", 0.75)
    for y in range(N):
        for x in range(N):
            if g[y][x] == "M" and r.random() < 0.3:
                g[y][x] = "P"
    # HQs: opposite corners of the map, on open ground
    corners = [(14, 14), (48, 14), (14, 48), (48, 48)]
    a = r.randrange(4)
    (hx, hy), (rx, ry) = corners[a], corners[3 - a]
    # each start gets a forest, a rock outcrop and a small lake within reach
    for cx, cy in ((hx, hy), (rx, ry)):
        dirs = [(1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (-1, -1), (1, -1), (-1, 1)]
        r.shuffle(dirs)
        for (dx, dy), (ch, dist, rad, dens) in zip(dirs, (("F", 9, 3, 0.8), ("R", 8, 2, 0.6), ("W", 11, 2, 1.0))):
            blob(min(max(cx + dx * dist, 3), N - 4), min(max(cy + dy * dist, 3), N - 4), rad, ch, dens)
    for cx, cy in ((hx, hy), (rx, ry)):
        for y in range(cy - 5, cy + 7):
            for x in range(cx - 5, cx + 7):
                if 0 <= x < N and 0 <= y < N:
                    g[y][x] = "G"
    cells = ["".join(row) for row in g]
    return {"name": "MAP %d" % seed, "cells": cells, "hq": [hx, hy], "rival_hq": [rx, ry],
            "deposits": roll_deposits(cells, seed), "seed": seed}


# -----------------------------------------------------------------------------
def runs(values):
    out = []
    i = 0
    while i < len(values):
        v = values[i]
        n = 1
        while i + n < len(values) and values[i + n] == v and n < 255:
            n += 1
        out += [n << 4 | v] if n < 16 else [v, n]
        i += n
    return out


def final_tiles(m):
    return finish(m["cells"], m.get("seed", 0))


def pack(m):
    """The game's MAPnnnn.BIN for this map."""
    tiles = final_tiles(m)
    dep = rocks_under(tiles, deposits_of(m))
    name = (m.get("name", "") or "").upper()[:16].ljust(16)
    hdr = bytes(m["hq"] + m["rival_hq"]) + name.encode("ascii", "replace")
    flat_t = [t for row in tiles for t in row]
    flat_d = [d for row in dep for d in row]
    for i, d in enumerate(flat_d):          # granite: in the terrain (tile 8)
        if d == 4:
            if flat_t[i] in (gen.MOUNTAIN_T, gen.MOUNTAIN2_T):
                flat_t[i] = gen.GRANITE_T
            flat_d[i] = 0
    assert max(flat_t) < 16 and max(flat_d) < 4
    return hdr + bytes(runs(flat_t)) + bytes(runs(flat_d))


def unruns(data, pos, count):
    """-> (count values, next position) from a run stream (see runs)."""
    out = []
    while len(out) < count:
        b = data[pos]
        pos += 1
        n, v = b >> 4, b & 15
        if n == 0:
            n = data[pos]
            pos += 1
        out += [v] * n
    return out[:count], pos


LETTER_OF = {gen.TREE_T: "F", gen.CONIFER_T: "F", gen.STONE: "R", gen.WATER: "W",
             gen.MOUNTAIN_T: "M", gen.MOUNTAIN2_T: "P", gen.GRANITE_T: "M"}   # (everything else: grass)


def unpack(data):
    """A MAPnnnn.BIN (from a disc image) -> a map for the editor."""
    hq, rhq = list(data[0:2]), list(data[2:4])
    name = data[4:20].decode("ascii", "replace").rstrip()
    tiles, pos = unruns(data, 20, N * N)
    dep, _ = unruns(data, pos, N * N)
    cells = ["".join(LETTER_OF.get(tiles[y * N + x], "G") for x in range(N)) for y in range(N)]
    deps = [[4 if tiles[y * N + x] == gen.GRANITE_T else (dep[y * N + x] if cells[y][x] in "MP" else 0)
             for x in range(N)] for y in range(N)]
    return {"name": name or "MAP", "cells": cells, "hq": hq, "rival_hq": rhq, "deposits": deps, "seed": 1}


def disc_maps(disk):
    """-> sorted map numbers found on a cpcdsk.Disk."""
    out = []
    for f in disk.files():
        if f.startswith("MAP") and f.endswith(".BIN") and f[3:7].isdigit():
            out.append(int(f[3:7]))
    return sorted(out)


def checks(m):
    """-> list of (ok, text) for the editor's CHECKS panel."""
    t = final_tiles(m)
    dep = deposits_of(m)
    out = []
    open_ = {gen.GRASS}

    def area(hx, hy, rad):
        return [t[y][x] for y in range(max(0, hy - rad), min(N, hy + rad + 2))
                for x in range(max(0, hx - rad), min(N, hx + rad + 2))]
    for who, key in (("Your", "hq"), ("Rival", "rival_hq")):
        hx, hy = m[key]
        ok = 2 <= hx <= N - 4 and 2 <= hy <= N - 5 and all(
            t[hy + dy][hx + dx] in open_ for dy in (0, 1, 2) for dx in (0, 1)
            if hy + dy < N and hx + dx < N)
        out.append((ok, f"{who} HQ on open grass, away from the edge"))
    for who, key in (("you", "hq"), ("the rival", "rival_hq")):
        a = area(*m[key], 12)
        out.append((gen.WATER in a, f"Water near {who}"))
        out.append(((gen.TREE_T in a or gen.CONIFER_T in a) and gen.STONE in a, f"Forest and rock near {who}"))
    kinds = {d for row in dep for d in row}
    out.append((1 in kinds and 2 in kinds, "Mountains with coal and iron"))
    out.append((3 in kinds, "Some gold"))
    out.append((4 in kinds, "Some granite (for stone mines)"))
    (ax, ay), (bx, by) = m["hq"], m["rival_hq"]
    dist = abs(ax - bx) + abs(ay - by)
    out.append((dist >= 30, f"HQs {dist} cells apart (30 or more is best)"))
    return out


def export_map1():
    """maps/map0001.json from the original generated map (gen.py)."""
    t = gen.gen_map()
    back = {gen.GRASS: "G", gen.MEADOW: "G", gen.SAND: "G", gen.FOOTHILL_T: "G",
            gen.TREE_T: "F", gen.CONIFER_T: "F", gen.STONE: "R", gen.WATER: "W",
            gen.MOUNTAIN_T: "M", gen.MOUNTAIN2_T: "P"}
    cells = ["".join(back.get(v, "G") for v in row) for row in t]
    m = {"name": "GREEN VALLEY", "cells": cells, "hq": [47, 20], "rival_hq": [25, 54],
         "deposits": gen.gen_deposits(t), "seed": 1984}
    save(1, m)
    return m


def build():
    """Every map in maps/ -> src/data/mapNNNN.bin, and src/data/maps.asm with
    NUM_MAPS and a section saving each as MAPNNNN.BIN on the disc. The maps
    must be numbered 1, 2, 3 ... with no gaps (the menu counts through them)."""
    data = os.path.join(ROOT, "src", "data")
    nums = numbers() or [1]
    if not os.path.exists(path_of(1)):
        export_map1()
        nums = numbers()
    assert nums == list(range(1, len(nums) + 1)), f"maps must be numbered 1..n with no gaps: {nums}"
    lines = ["; Generated by tools/maplib.py build - do not edit (the maps on the disc)",
             f"NUM_MAPS    equ {len(nums)}"]
    for n in nums:
        b = pack(load(n))
        with open(os.path.join(data, "map%04d.bin" % n), "wb") as f:
            f.write(b)
        lines += ["        bank", "        org MAP_STAGE", f"map{n}_start:",
                  f"        incbin 'map{n:04d}.bin'", f"map{n}_end:",
                  f'        assert map{n}_end <= MAP_STAGE_END, "map {n} is too big"',
                  f"        save 'MAP{n:04d}.BIN',map{n}_start,map{n}_end-map{n}_start,DSK,'build/game.dsk'"]
        print(f"MAP{n:04d}.BIN {len(b)} bytes: {load(n)['name']}")
    with open(os.path.join(data, "maps.asm"), "w") as f:
        f.write("\n".join(lines) + "\n")


if __name__ == "__main__":
    if sys.argv[1:] == ["export1"]:
        export_map1()
        print("maps/map0001.json")
    elif sys.argv[1:] == ["build"]:
        build()
