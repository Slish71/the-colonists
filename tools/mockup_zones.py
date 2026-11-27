"""Explainer: the original Settlers' knight zones (front line, second line,
third line, hinterland). Writes mockups/30_knight_zones.png."""
import os
from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "mockups", "30_knight_zones.png")

W, H = 1400, 940
img = Image.new("RGB", (W, H), (24, 26, 32))
d = ImageDraw.Draw(img)


def font(size, bold=False):
    name = "arialbd.ttf" if bold else "arial.ttf"
    try:
        return ImageFont.truetype(name, size)
    except OSError:
        return ImageFont.load_default()


F_T, F_H, F_B, F_S = font(34, True), font(22, True), font(18), font(15)

ZONES = [  # name, band colour, flag mark, ideal, may drop to, knights shown
    ("FRONT LINE", (190, 60, 50), "thick", "FULL", "GOOD", 6),
    ("SECOND LINE", (205, 120, 40), "cross", "GOOD", "AVERAGE", 4),
    ("THIRD LINE", (190, 170, 50), "stroke", "AVERAGE", "WEAK", 2),
    ("HINTERLAND", (70, 140, 70), "white", "MINIMUM", "MINIMUM", 1),
]

d.text((40, 24), "The original's knight zones", font=F_T, fill=(255, 225, 120))
d.text((40, 68), "Every guard hut, tower and castle belongs to a zone by how close it is to the enemy. "
       "You set how full each zone's buildings should be.", font=F_B, fill=(220, 220, 220))

# ---------------------------------------------------------------- the map --
MX, MY, MW, MH = 40, 110, 820, 560
bands = [(MX + MW - 160 - (i + 1) * 165, MX + MW - 160 - i * 165) for i in range(4)]
for (x0, x1), z in zip(bands, ZONES):
    d.rectangle((max(x0, MX), MY, x1, MY + MH), fill=tuple(c // 2 + 20 for c in z[1]))
    d.text((max(x0, MX) + 10, MY + 8), z[0], font=F_H, fill=(255, 255, 255))
# the enemy's land
ex = MX + MW - 160
d.rectangle((ex, MY, MX + MW, MY + MH), fill=(90, 40, 70))
d.text((ex + 14, MY + 10), "ENEMY LAND", font=F_B, fill=(255, 190, 220))
for y in range(MY, MY + MH - 10, 18):                       # the border
    d.line((ex, y, ex, y + 10), fill=(255, 80, 80), width=4)
d.text((ex - 54, MY + MH - 30), "border", font=F_S, fill=(255, 140, 140))
d.rectangle((MX, MY, MX + MW, MY + MH), outline=(200, 200, 200), width=2)


def building(x, y, mark, knights, enemy=False):
    body = (150, 70, 90) if enemy else (180, 170, 150)
    d.rectangle((x - 22, y - 10, x + 22, y + 26), fill=body, outline=(30, 30, 30), width=2)
    d.polygon([(x - 28, y - 10), (x, y - 34), (x + 28, y - 10)], fill=(120, 60, 40), outline=(30, 30, 30))
    d.rectangle((x - 6, y + 8, x + 6, y + 26), fill=(60, 40, 30))
    # flag pole + flag with its zone mark
    px, py = x + 26, y - 58
    d.line((px, py, px, y - 10), fill=(40, 30, 20), width=3)
    fx0, fy0, fx1, fy1 = px, py, px + 34, py + 22
    d.rectangle((fx0, fy0, fx1, fy1), fill=(245, 245, 245), outline=(30, 30, 30))
    cx, cy = (fx0 + fx1) // 2, (fy0 + fy1) // 2
    if mark == "thick":
        d.line((fx0 + 5, fy0 + 3, fx1 - 5, fy1 - 3), fill=(0, 0, 0), width=5)
        d.line((fx0 + 5, fy1 - 3, fx1 - 5, fy0 + 3), fill=(0, 0, 0), width=5)
    elif mark == "cross":
        d.line((fx0 + 6, fy0 + 4, fx1 - 6, fy1 - 4), fill=(0, 0, 0), width=2)
        d.line((fx0 + 6, fy1 - 4, fx1 - 6, fy0 + 4), fill=(0, 0, 0), width=2)
    elif mark == "stroke":
        d.line((fx0 + 6, cy, fx1 - 6, cy), fill=(0, 0, 0), width=3)
    # knights inside: dots under the building
    for k in range(knights):
        kx = x - 25 + (k % 6) * 10
        d.ellipse((kx, y + 34, kx + 8, y + 42), fill=(120, 170, 255), outline=(20, 30, 60))


for (x0, x1), z in zip(bands, ZONES):
    cx = (max(x0, MX) + x1) // 2
    for y in (MY + 170, MY + 390):
        building(cx - 10, y, z[2], z[5])
building(ex + 80, MY + 280, "thick", 4, enemy=True)
# the castle (HQ) deep in the hinterland
hx, hy = MX + 30, MY + 460
d.rectangle((hx, hy, hx + 60, hy + 50), fill=(200, 190, 160), outline=(30, 30, 30), width=2)
for i in range(4):
    d.rectangle((hx + i * 16, hy - 10, hx + i * 16 + 10, hy), fill=(200, 190, 160), outline=(30, 30, 30))
d.text((hx, hy + 54), "HQ", font=F_H, fill=(255, 255, 255))
# knights dots legend
d.ellipse((MX + 10, MY + MH + 14, MX + 18, MY + MH + 22), fill=(120, 170, 255))
d.text((MX + 26, MY + MH + 8), "= a knight inside        The zones move with the border as you or the enemy "
       "gain land.", font=F_S, fill=(210, 210, 210))

# --------------------------------------------------------------- settings --
SX, SY = 880, 110
d.rounded_rectangle((SX, SY, W - 40, SY + 470), radius=10, fill=(40, 44, 56), outline=(150, 150, 170), width=2)
d.text((SX + 20, SY + 14), "KNIGHTS SETTINGS (one line per zone)", font=F_H, fill=(255, 225, 120))
d.text((SX + 20, SY + 50), "FLAG       ZONE                     IDEAL              MAY DROP TO", font=F_S, fill=(170, 170, 190))
for i, z in enumerate(ZONES):
    y = SY + 80 + i * 92
    d.rectangle((SX + 14, y - 6, W - 54, y + 74), fill=tuple(c // 3 + 15 for c in z[1]))
    # mini flag
    fx0, fy0 = SX + 24, y + 6
    d.rectangle((fx0, fy0, fx0 + 40, fy0 + 26), fill=(245, 245, 245), outline=(0, 0, 0))
    if z[2] == "thick":
        d.line((fx0 + 6, fy0 + 4, fx0 + 34, fy0 + 22), fill=(0, 0, 0), width=5)
        d.line((fx0 + 6, fy0 + 22, fx0 + 34, fy0 + 4), fill=(0, 0, 0), width=5)
    elif z[2] == "cross":
        d.line((fx0 + 7, fy0 + 5, fx0 + 33, fy0 + 21), fill=(0, 0, 0), width=2)
        d.line((fx0 + 7, fy0 + 21, fx0 + 33, fy0 + 5), fill=(0, 0, 0), width=2)
    elif z[2] == "stroke":
        d.line((fx0 + 7, fy0 + 13, fx0 + 33, fy0 + 13), fill=(0, 0, 0), width=3)
    d.text((SX + 82, y + 8), z[0], font=F_B, fill=(255, 255, 255))
    d.text((SX + 232, y + 10), "- " + z[3] + " +", font=F_S, fill=(255, 230, 140))
    d.text((SX + 360, y + 10), "- " + z[4] + " +", font=F_S, fill=(180, 220, 255))
    d.text((SX + 82, y + 42), ["enemy right next to it", "just behind the front",
                               "further back", "no enemy in sight"][i], font=F_S, fill=(210, 210, 210))
d.text((SX + 20, SY + 432), "IDEAL: knights it keeps.\nMAY DROP TO: what stays when you attack.",
       font=F_S, fill=(200, 200, 200))

# ----------------------------------------------------------------- example --
BY = 700
d.rounded_rectangle((40, BY, W - 40, H - 30), radius=10, fill=(36, 50, 40), outline=(120, 180, 120), width=2)
d.text((60, BY + 14), "Lowering a level sends knights home", font=F_H, fill=(170, 255, 170))
building(140, BY + 120, "thick", 6)
d.text((100, BY + 170), "FULL: 6", font=F_B, fill=(255, 255, 255))
d.line((210, BY + 120, 330, BY + 120), fill=(255, 255, 255), width=4)
d.polygon([(330, BY + 110), (350, BY + 120), (330, BY + 130)], fill=(255, 255, 255))
d.text((215, BY + 92), "set to MINIMUM", font=F_S, fill=(255, 230, 140))
building(420, BY + 120, "thick", 1)
d.text((372, BY + 170), "MINIMUM: 1", font=F_B, fill=(255, 255, 255))
for k in range(5):
    kx = 560 + k * 34
    d.ellipse((kx, BY + 112, kx + 14, BY + 126), fill=(120, 170, 255), outline=(20, 30, 60))
d.line((740, BY + 119, 820, BY + 119), fill=(120, 170, 255), width=4)
d.polygon([(820, BY + 109), (840, BY + 119), (820, BY + 129)], fill=(120, 170, 255))
d.text((560, BY + 140), "5 knights walk back to the HQ", font=F_B, fill=(180, 210, 255))
d.text((870, BY + 70), "In the original this applies to every building in the zone at once.\n"
       "The castle then sends them wherever a building is short of\n"
       "its zone's level. The manual warns: set the FRONT LINE to\n"
       "MINIMUM and all its knights leave but one.",
       font=F_S, fill=(220, 220, 220), spacing=6)

img.save(OUT)
print(OUT)
