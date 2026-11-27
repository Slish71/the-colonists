"""Production-chain diagrams for the manual (reportlab drawings): boxes are
goods (cream), places (white) and where goods end up (dark); arrows carry the
name of the building doing the work."""
import math

from reportlab.lib import colors
from reportlab.pdfbase import pdfmetrics
from reportlab.graphics.shapes import Drawing, Rect, String, Line, Polygon

INK = colors.HexColor("#1f1d2b")
RED = colors.HexColor("#8a1c12")
ORANGE = colors.HexColor("#b85a00")
NAVY = colors.HexColor("#151a2e")
PALE = colors.HexColor("#f6f1de")
DIM = colors.HexColor("#5d5a6b")
TEXT_W = 440           # (set by the caller: manual_charts.TEXT_W = ...)

# # Production charts: boxes are goods (or places), arrows say who does the work
BW, BH = 70, 22


def chart(nodes, edges, height):
    d = Drawing(TEXT_W, height)
    for a, b, label, *dashed in edges:
        ax, ay = nodes[a][0], nodes[a][1]
        bx, by = nodes[b][0], nodes[b][1]
        x1, y1 = ax + BW / 2, ay
        x2, y2 = bx - BW / 2, by
        ln = Line(x1, y1, x2, y2, strokeColor=ORANGE, strokeWidth=1.2)
        if dashed:
            ln.strokeDashArray = [3, 2]
        d.add(ln)
        ang = math.atan2(y2 - y1, x2 - x1)
        s = 6
        d.add(Polygon([x2, y2, x2 - s * math.cos(ang - 0.4), y2 - s * math.sin(ang - 0.4),
                       x2 - s * math.cos(ang + 0.4), y2 - s * math.sin(ang + 0.4)],
                      fillColor=ORANGE, strokeColor=ORANGE))
        if label:
            mx, my = (x1 + x2) / 2, (y1 + y2) / 2
            tw = pdfmetrics.stringWidth(label, "SerifI", 7.5)
            d.add(Rect(mx - tw / 2 - 2, my - 4, tw + 4, 10, fillColor=colors.white, strokeColor=None))
            d.add(String(mx, my - 1.5, label, fontName="SerifI", fontSize=7.5, fillColor=RED, textAnchor="middle"))
    for key, (x, y, text, kind) in nodes.items():
        fill = {"good": PALE, "place": colors.white, "use": NAVY}[kind]
        col = colors.white if kind == "use" else INK
        d.add(Rect(x - BW / 2, y - BH / 2, BW, BH, rx=4 if kind != "good" else 0, ry=4 if kind != "good" else 0,
                   fillColor=fill, strokeColor=NAVY if kind != "place" else DIM, strokeWidth=1))
        d.add(String(x, y - 3, text, fontName="SerifB", fontSize=7.5, fillColor=col, textAnchor="middle"))
    return d


def charts():
    xs = [40, 150, 260, 370, 445]
    wood = chart({
        "for": (xs[0], 125, "Forester", "place"), "tree": (xs[1], 125, "Trees", "place"),
        "log": (xs[2], 125, "Logs", "good"), "pl": (xs[3], 125, "Planks", "good"),
        "rock": (xs[1], 70, "Rock", "place"), "mtn": (xs[1], 20, "Mountain", "place"),
        "st": (xs[3], 45, "Stone", "good"), "all": (xs[4], 85, "All buildings", "use"),
    }, [("for", "tree", "plants", 1), ("tree", "log", "woodcutter"), ("log", "pl", "sawmill"),
        ("pl", "all", ""), ("rock", "st", "quarry"), ("mtn", "st", "stone mine"), ("st", "all", "")], 145)
    food = chart({
        "wat": (xs[0], 150, "Water", "place"), "fish": (xs[3], 150, "Fish", "good"),
        "fld": (xs[0], 80, "Fields", "place"), "gr": (xs[1], 80, "Grain", "good"),
        "fl": (xs[2], 105, "Flour", "good"), "br": (xs[3], 105, "Bread", "good"),
        "pig": (xs[2], 35, "Pigs", "good"), "meat": (xs[3], 35, "Meat", "good"),
        "mine": (xs[4], 95, "Mines", "use"),
    }, [("wat", "fish", "fisher"), ("fld", "gr", "farm"), ("gr", "fl", "mill"), ("fl", "br", "bakery"),
        ("gr", "pig", "pig farm"), ("pig", "meat", "butcher"), ("fish", "mine", ""), ("br", "mine", ""),
        ("meat", "mine", "")], 170)
    metal = chart({
        "food": (xs[0], 95, "Food", "good"),
        "im": (xs[1], 160, "Iron mine", "place"), "cm": (xs[1], 95, "Coal mine", "place"),
        "gm": (xs[1], 30, "Gold mine", "place"),
        "io": (xs[2], 160, "Iron ore", "good"), "c": (xs[2], 95, "Coal", "good"), "go": (xs[2], 30, "Gold ore", "good"),
        "ib": (xs[3], 135, "Iron bars", "good"), "gb": (xs[3], 55, "Gold bars", "good"),
        "mo": (xs[4], 55, "Morale", "use"),
    }, [("food", "cm", ""), ("food", "im", ""), ("food", "gm", ""), ("cm", "c", ""), ("im", "io", ""),
        ("gm", "go", ""), ("io", "ib", "smelter"), ("c", "ib", ""), ("go", "gb", "gold smelter"),
        ("c", "gb", ""), ("gb", "mo", "")], 185)
    tools = chart({
        "pl": (xs[0], 140, "Planks", "good"), "ib": (xs[0], 90, "Iron bars", "good"), "co": (xs[0], 35, "Coal", "good"),
        "to": (xs[2], 115, "Tools, staffs", "good"), "we": (xs[2], 50, "Weapons", "good"),
        "wk": (xs[4], 140, "New workers", "use"), "mil": (xs[4], 95, "Militia, footmen", "use"),
        "kn": (xs[4], 50, "Better soldiers", "use"),
    }, [("pl", "to", "toolmaker"), ("ib", "to", ""), ("ib", "we", ""),
        ("co", "we", "weaponsmith"), ("to", "wk", ""), ("to", "mil", ""), ("we", "kn", "")], 160)
    return wood, food, metal, tools


