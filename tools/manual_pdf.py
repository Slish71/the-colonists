"""The Colonists - Instructions Manual (draft), A4 PDF in the manner of a 1990s
strategy-game manual: wood-grain cover, numbered chapters (1., 1.1), a running
chapter title over a rule, a stone strip down the outer edge with red pixel
symbols in black boxes and a large page number, contents and an index.
Pictures: docs/manual/img (tools/manual_images.py and screenshots).
Writes docs/The_Colonists_Manual_draft.pdf."""
import math
import os
import random
import sys

from PIL import Image as PILImage, ImageFilter
from reportlab.lib import colors
from reportlab.lib.enums import TA_CENTER, TA_JUSTIFY
from reportlab.lib.pagesizes import A4
from reportlab.lib.styles import ParagraphStyle
from reportlab.lib.units import mm
from reportlab.lib.utils import ImageReader
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.pdfmetrics import registerFontFamily
from reportlab.pdfbase.ttfonts import TTFont
from reportlab.platypus import (BaseDocTemplate, Frame, PageTemplate, Paragraph, Spacer, Image, Table,
                                TableStyle, PageBreak, KeepTogether, NextPageTemplate, CondPageBreak,
                                ImageAndFlowables)
from reportlab.platypus.tableofcontents import TableOfContents, SimpleIndex

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import manual_charts  # noqa: E402

ROOT = os.path.join(HERE, "..")
IMG = os.path.join(ROOT, "docs", "manual", "img")
GEN = os.path.join(ROOT, "docs", "manual", "gen")
OUT = os.path.join(ROOT, "docs", "The_Colonists_Manual_draft.pdf")
VERSION = "V0.6.05"

F = "C:/Windows/Fonts/"
for name, file in [("Black", "OLDENGL.TTF"), ("Serif", "BOOKOS.TTF"), ("SerifB", "BOOKOSB.TTF"),
                   ("SerifI", "BOOKOSI.TTF"), ("SerifBI", "BOOKOSBI.TTF"), ("Mono", "consolab.ttf")]:
    pdfmetrics.registerFont(TTFont(name, F + file))
registerFontFamily("Serif", normal="Serif", bold="SerifB", italic="SerifI", boldItalic="SerifBI")

INK = colors.HexColor("#1b1a1f")
RED = colors.HexColor("#b3121b")
DRED = colors.HexColor("#6e0d10")
DIM = colors.HexColor("#55535c")
RULE = colors.HexColor("#3a3940")
PALE = colors.HexColor("#f1ede2")
NAVY = colors.HexColor("#151a2e")
GOLD = colors.HexColor("#f2c230")

W, H = A4
INNER = 20 * mm             # binding-side margin
STRIP = 30 * mm             # the stone strip on the outer edge
GAP = 10 * mm               # between the text and the strip
TOP = 24 * mm
BOTTOM = 18 * mm
TEXT_W = W - INNER - STRIP - GAP
TEXT_H = H - TOP - BOTTOM

ST = {
    "body": ParagraphStyle("body", fontName="Serif", fontSize=9.6, leading=13.6, textColor=INK, spaceAfter=6,
                           alignment=TA_JUSTIFY),
    "ch": ParagraphStyle("ch", fontName="Serif", fontSize=19, leading=24, textColor=INK, spaceAfter=10),
    "sec": ParagraphStyle("sec", fontName="Serif", fontSize=13, leading=17, textColor=INK, spaceBefore=10, spaceAfter=6, keepWithNext=1),
    "sub": ParagraphStyle("sub", fontName="SerifB", fontSize=9.8, leading=13, textColor=INK, spaceBefore=6, spaceAfter=3, keepWithNext=1),
    "cap": ParagraphStyle("cap", fontName="SerifI", fontSize=8, leading=10.5, textColor=DIM, spaceBefore=2, spaceAfter=8),
    "cell": ParagraphStyle("cell", fontName="Serif", fontSize=8.5, leading=11.2, textColor=INK),
    "cellh": ParagraphStyle("cellh", fontName="SerifB", fontSize=8.3, leading=11, textColor=colors.white),
    "list": ParagraphStyle("list", fontName="Serif", fontSize=9.6, leading=13.6, textColor=INK, leftIndent=16,
                           bulletIndent=3, spaceAfter=3),
    "note": ParagraphStyle("note", fontName="SerifI", fontSize=9.2, leading=13, textColor=INK),
}


# -----------------------------------------------------------------------------
# Generated art: stone strip, wood cover, red pixel symbols

def make_art():
    os.makedirs(GEN, exist_ok=True)
    rnd = random.Random(7)
    # stone: grey noise, blurred, with a few darker veins
    w, h = 240, 1700
    im = PILImage.new("L", (w, h))
    im.putdata([rnd.randint(110, 200) for _ in range(w * h)])
    im = im.filter(ImageFilter.GaussianBlur(3))
    px = im.load()
    for _ in range(26):
        x, y = rnd.randrange(w), rnd.randrange(h)
        for k in range(rnd.randint(60, 180)):
            x = (x + rnd.choice((-1, 0, 1))) % w
            y = (y + 1) % h
            px[x, y] = max(60, px[x, y] - 55)
    im = im.filter(ImageFilter.GaussianBlur(1.2)).convert("RGB")
    im.save(os.path.join(GEN, "stone.png"))
    # wood: warm stripes along the board with knots and noise
    w, h = 600, 850
    wood = PILImage.new("RGB", (w, h))
    wp = wood.load()
    knots = [(rnd.randrange(w), rnd.randrange(h), rnd.randint(18, 40)) for _ in range(5)]
    for y in range(h):
        for x in range(w):
            v = math.sin(x * 0.045 + math.sin(y * 0.012) * 3 + math.sin(y * 0.003 + x * 0.002) * 6)
            for kx, ky, kr in knots:
                d = math.hypot(x - kx, (y - ky) * 0.5)
                if d < kr * 3:
                    v += math.sin(d * 0.5) * (1 - d / (kr * 3)) * 1.4
            n = rnd.random() * 0.25
            t = 0.5 + 0.35 * v + n
            wp[x, y] = (int(95 + 70 * t), int(45 + 38 * t), int(18 + 18 * t))
    wood.filter(ImageFilter.GaussianBlur(0.8)).save(os.path.join(GEN, "wood.png"))


# 8 x 8 red symbols for the strip (our own: axe, house, sword, wheat, crown, fish)
SYMBOLS = [
    ["..XX....", ".XXXX...", "XXXXX...", ".XXX#...", "...X#...", "....#...", "....#...", "....#..."],
    ["...XX...", "..XXXX..", ".XXXXXX.", "XXXXXXXX", ".X....X.", ".X.XX.X.", ".X.XX.X.", ".XXXXXX."],
    [".......X", "......X.", ".....X..", "X...X...", ".X.X....", "..X.....", ".X.X....", "X...X..."],
    ["X..X..X.", ".X.X.X..", "X.XXX.X.", ".XXXXX..", "..XXX...", "...X....", "...X....", "...X...."],
    ["X..X..X.", "XX.X.XX.", "XXXXXXX.", "XXXXXXX.", "X.X.X.X.", "XXXXXXX.", "........", "........"],
    ["........", "..XXXX.X", ".XXXXXXX", "XX.XXXX.", "XXXXXXXX", ".XXXXX.X", "........", "........"],
]


def draw_symbol(c, x, y, size, rows):
    c.setFillColor(colors.black)
    c.rect(x, y, size, size, stroke=0, fill=1)
    p = size * 0.78 / 8
    ox, oy = x + size * 0.11, y + size * 0.11
    c.setFillColor(RED)
    for j, row in enumerate(rows):
        for i, ch in enumerate(row):
            if ch != ".":
                c.setFillColor(RED if ch == "X" else colors.HexColor("#d86b20"))
                c.rect(ox + i * p, oy + (7 - j) * p, p + 0.2, p + 0.2, stroke=0, fill=1)


# -----------------------------------------------------------------------------
def K(k):
    return f'<font name="Mono" color="#b3121b">[{k}]</font>'


def idx(*items):
    return "".join('<index item="%s"/>' % i.replace('"', "&quot;") for i in items)


def P(text, style="body", index=()):
    return Paragraph(idx(*index) + text, ST[style])


def steps(items):
    return [Paragraph(t, ST["list"], bulletText=f"{n}.") for n, t in enumerate(items, 1)]


def bullets(items):
    return [Paragraph(t, ST["list"], bulletText="\u2022") for t in items]


def img(name, width):
    path = os.path.join(IMG, name)
    w, h = PILImage.open(path).size
    return Image(path, width=width, height=width * h / w)


def pic(name, width=TEXT_W, caption=None):
    parts = [img(name, width)]
    if caption:
        parts.append(Paragraph(caption, ST["cap"]))
    return KeepTogether(parts)


def wrap(name, paras, width=58 * mm, side="left", caption=None):
    """A picture with the text flowing round it, as in the old manuals."""
    im = img(name, width)
    return ImageAndFlowables(im, paras, imageSide=side, imageLeftPadding=0 if side == "left" else 8,
                             imageRightPadding=8 if side == "left" else 0, imageBottomPadding=4)


def pics(items, cols=2):
    gap = 5 * mm
    cw = (TEXT_W - gap * (cols - 1)) / cols
    cells = [[img(f, cw), Paragraph(c, ST["cap"])] for f, c in items]
    rows = [cells[i:i + cols] for i in range(0, len(cells), cols)]
    for r in rows:
        r += [""] * (cols - len(r))
    t = Table(rows, colWidths=[cw + (gap if i < cols - 1 else 0) for i in range(cols)])
    t.setStyle(TableStyle([("VALIGN", (0, 0), (-1, -1), "TOP"), ("LEFTPADDING", (0, 0), (-1, -1), 0),
                           ("RIGHTPADDING", (0, 0), (-1, -1), 0)]))
    return t


def table(head, rows, widths):
    data = [[Paragraph(h, ST["cellh"]) for h in head]]
    data += [[Paragraph(str(c), ST["cell"]) for c in r] for r in rows]
    t = Table(data, colWidths=[w * TEXT_W for w in widths], repeatRows=1)
    t.setStyle(TableStyle([
        ("BACKGROUND", (0, 0), (-1, 0), INK),
        ("ROWBACKGROUNDS", (0, 1), (-1, -1), [colors.white, PALE]),
        ("LINEBELOW", (0, 0), (-1, -1), 0.35, colors.HexColor("#bdb7a6")),
        ("VALIGN", (0, 0), (-1, -1), "TOP"),
        ("TOPPADDING", (0, 0), (-1, -1), 3.5), ("BOTTOMPADDING", (0, 0), (-1, -1), 3.5),
    ]))
    return KeepTogether([t, Spacer(1, 8)])


def note(text):
    t = Table([[Paragraph(text, ST["note"])]], colWidths=[TEXT_W])
    t.setStyle(TableStyle([("BACKGROUND", (0, 0), (-1, -1), PALE), ("LINEBEFORE", (0, 0), (0, -1), 3, RED),
                           ("LEFTPADDING", (0, 0), (-1, -1), 9), ("TOPPADDING", (0, 0), (-1, -1), 5),
                           ("BOTTOMPADDING", (0, 0), (-1, -1), 5)]))
    return KeepTogether([t, Spacer(1, 8)])


# -----------------------------------------------------------------------------
class Doc(BaseDocTemplate):
    def __init__(self, path):
        super().__init__(path, pagesize=A4, title="The Colonists - Instructions Manual (draft)",
                         author="S. Lishman", subject="Amstrad CPC 6128")
        self.chapter = ""
        self.page_chapter = {}      # page -> chapter, from the pass before
        self.this_pass = {}
        odd = Frame(INNER, BOTTOM, TEXT_W, TEXT_H, id="odd", leftPadding=0, rightPadding=0)
        even = Frame(STRIP + GAP, BOTTOM, TEXT_W, TEXT_H, id="even", leftPadding=0, rightPadding=0)
        full = Frame(0, 0, W, H, id="full", leftPadding=0, rightPadding=0, topPadding=0, bottomPadding=0)
        half = (TEXT_W - 7 * mm) / 2
        idx_odd = [Frame(INNER, BOTTOM, half, TEXT_H, id="io1"),
                   Frame(INNER + half + 7 * mm, BOTTOM, half, TEXT_H, id="io2")]
        idx_even = [Frame(STRIP + GAP, BOTTOM, half, TEXT_H, id="ie1"),
                    Frame(STRIP + GAP + half + 7 * mm, BOTTOM, half, TEXT_H, id="ie2")]
        self.addPageTemplates([
            PageTemplate(id="cover", frames=[full], onPage=self.cover),
            PageTemplate(id="odd", frames=[odd], onPage=self.decorate, autoNextPageTemplate="even"),
            PageTemplate(id="even", frames=[even], onPage=self.decorate, autoNextPageTemplate="odd"),
            PageTemplate(id="iodd", frames=idx_odd, onPage=self.decorate, autoNextPageTemplate="ieven"),
            PageTemplate(id="ieven", frames=idx_even, onPage=self.decorate, autoNextPageTemplate="iodd"),
        ])

    # the wood-grain cover
    def cover(self, c, d):
        c.drawImage(ImageReader(os.path.join(GEN, "wood.png")), 0, 0, W, H)
        c.setFillColor(colors.Color(0, 0, 0, alpha=0.25))
        c.rect(0, 0, W, H, stroke=0, fill=1)
        c.setFont("Black", 66)
        for dx, dy, col in ((3, -3, colors.HexColor("#3b0606")), (1.5, -1.5, DRED), (0, 0, colors.HexColor("#e8e2d0"))):
            c.setFillColor(col)
            c.drawCentredString(W / 2 + dx, H - 70 * mm + dy, "The Colonists")
        c.setFont("Serif", 20)
        c.setFillColor(colors.HexColor("#f4efe0"))
        c.drawCentredString(W / 2, H - 86 * mm, "Instructions Manual")
        art = ImageReader(os.path.join(IMG, "player_end.jpg"))
        aw = 130 * mm
        ah = aw * 600 / 800
        ax, ay = (W - aw) / 2, 52 * mm
        c.setFillColor(colors.black)
        c.rect(ax - 3, ay - 3, aw + 6, ah + 6, stroke=0, fill=1)
        c.drawImage(art, ax, ay, aw, ah)
        c.setFont("Serif", 11)
        c.setFillColor(colors.HexColor("#f4efe0"))
        c.drawCentredString(W / 2, 34 * mm, "AMSTRAD CPC 6128  \u00b7  DISC")
        c.setFont("SerifI", 9)
        c.drawCentredString(W / 2, 26 * mm, f"Draft {VERSION}")

    def handle_documentBegin(self):
        if self.this_pass:
            self.page_chapter = self.this_pass
        self.this_pass = {}
        self.chapter = ""
        super().handle_documentBegin()

    # every other page: the stone strip, symbols, page number, running title
    def decorate(self, c, d):
        p = d.page
        right = p % 2 == 1
        sx = W - STRIP if right else 0
        c.drawImage(ImageReader(os.path.join(GEN, "stone.png")), sx, 0, STRIP, H)
        c.setStrokeColor(colors.HexColor("#2b2a2f"))
        c.setLineWidth(1)
        c.line(sx if right else STRIP, 0, sx if right else STRIP, H)
        size = 8.6 * mm
        gap = 1.2 * mm
        x0 = sx + (STRIP - 3 * size - 2 * gap) / 2
        for k in range(3):
            draw_symbol(c, x0 + k * (size + gap), H - 14 * mm, size, SYMBOLS[(p + k) % 6])
            draw_symbol(c, x0 + k * (size + gap), 6 * mm, size, SYMBOLS[(p + k + 3) % 6])
        c.setFont("Serif", 26)
        c.setFillColor(INK)
        c.drawCentredString(sx + STRIP / 2, H / 2 - 9, str(p))
        chapter = self.page_chapter.get(p, "")
        if chapter:
            tx = INNER if right else STRIP + GAP
            c.setFont("Serif", 8.5)
            c.setFillColor(INK)
            if right:
                c.drawRightString(tx + TEXT_W, H - 15 * mm, chapter)
                c.line(tx + TEXT_W * 0.45, H - 16.5 * mm, tx + TEXT_W, H - 16.5 * mm)
            else:
                c.drawString(tx, H - 15 * mm, chapter)
                c.line(tx, H - 16.5 * mm, tx + TEXT_W * 0.55, H - 16.5 * mm)

    def afterFlowable(self, f):
        if self.chapter:
            self.this_pass.setdefault(self.page, self.chapter)
        if not isinstance(f, Paragraph):
            return
        name = f.style.name
        if name in ("ch", "sec"):
            text = f.getPlainText()
            key = "k%d" % id(f)
            self.canv.bookmarkPage(key)
            level = 0 if name == "ch" else 1
            self.canv.addOutlineEntry(text, key, level=level, closed=True)
            self.notify("TOCEntry", (level, text, self.page, key))
            if name == "ch":
                self.chapter = text
                self.this_pass[self.page] = text


def CH(text, *index):
    return [NextPageTemplate("odd"), PageBreak(), Paragraph(idx(*index) + text, ST["ch"])]


def SEC(text, *index):
    return [CondPageBreak(45 * mm), Paragraph(idx(*index) + text, ST["sec"])]


# -----------------------------------------------------------------------------
def story():
    s = [Spacer(1, 1)]

    # credits and contents
    s += [NextPageTemplate("odd"), PageBreak(), Spacer(1, 20 * mm)]
    cred = ParagraphStyle("cr", parent=ST["body"], alignment=TA_CENTER, fontSize=10, leading=16)
    s += [Paragraph("<b>THE COLONISTS</b>", cred),
          Paragraph("A colony-building strategy game for the Amstrad CPC 6128", cred), Spacer(1, 10 * mm),
          Paragraph("<b>CREDITS</b>", cred),
          Paragraph("Game, design and testing: S. Lishman<br/>Pictures of the rivals, sound and keys: "
                    "S. Lishman, with art made using AI tools<br/>Music: an original tune for the CPC's sound chip", cred),
          Spacer(1, 10 * mm),
          Paragraph(f"This is a draft manual for version {VERSION}. Some pictures come from earlier versions or "
                    "design mockups.", ParagraphStyle("cr2", parent=cred, fontName="SerifI", fontSize=8.5))]
    toc = TableOfContents()
    toc.levelStyles = [ParagraphStyle("t0", fontName="Serif", fontSize=10, leading=15, textColor=INK),
                       ParagraphStyle("t1", fontName="Serif", fontSize=9, leading=12.5, leftIndent=14, textColor=DIM)]
    toc.dotsMinLevel = 0
    s += [PageBreak(), Paragraph("TABLE OF CONTENTS", ParagraphStyle("tc", parent=ST["sec"], fontName="SerifB")), toc]

    # 0. Preface
    s += CH("0. Preface", "Preface")
    s += [P("Welcome to The Colonists. You have been sent to settle an empty land. You start with a single "
            "headquarters, a store of goods, a handful of settlers and three footmen. Everything else is up to you: "
            "where to build, how to link your buildings with roads, how to feed the miners and equip the soldiers, and "
            "when to move against the rival who has landed on the same shore."),
          P("Nothing in your colony happens by magic. Every plank was a tree that a woodcutter felled and a carrier "
            "brought along a road; every sword began as ore in a mountain and bread in a bakery. Watch your people at "
            "work, and you will soon see where the colony needs help."),
          P("This manual will:"),
          *bullets(["show you how to load the game and use the menu (chapters 1 and 2);",
                    "take you through a first game, step by step (chapter 3);",
                    "explain the economy, every building and every good (chapter 4);",
                    "explain soldiers, attack and defence (chapter 5);",
                    "describe the other screens, the messages and some hints (chapters 6 and 7);",
                    "help if something goes wrong (chapter 8)."]),
          P("An index at the back lists every building, good, key and term.")]

    # 1. On the right path
    s += CH("1. On the right path...")
    s += SEC("1.1 What you need", "Amstrad CPC 6128")
    s += [P("The Colonists runs on an Amstrad CPC 6128, or a CPC 464 or 664 with an extra 64K of memory. It uses the "
            "built-in disc drive (drive A). A joystick is optional. It also runs on CPC emulators set up as a 6128 "
            "with AMSDOS (see chapter 8).")]
    s += SEC("1.2 The Colonists - presentation", "Presentation")
    s += [wrap("game_screen.jpg", [
        P("The Colonists is a game of building and supply in the tradition of the classic 'settlers' games. You do not "
          "control your people directly. You decide what to build and where; your settlers do the rest. Carriers walk the "
          "roads with goods, builders put up the buildings, and each building's worker fells trees, catches fish, "
          "bakes bread or forges swords."),
        P("Your land is marked by blue border flags. To grow, you build guard huts and towers and man them with soldiers; "
          "each claims the land around it. Sooner or later your borders meet the rival's, and then it comes to a fight. "
          "Take the rival's headquarters to win.")], width=62 * mm)]
    s += SEC("1.3 Loading the game", "Loading the game", "RUN\"COLONIST")
    s += [P(f"Switch on, insert the disc and type {K('RUN\"COLONIST')} then press {K('RETURN')}. The title appears for "
            "about five seconds while the music starts (press fire to skip it), and then the menu."),
          note("If the border turns red, a file could not be read from the disc. If you see a message saying the game "
               "needs a CPC 6128, the machine has no extra 64K of memory.")]

    # 2. To get started
    s += CH("2. To get started...")
    s += SEC("2.1 The main menu", "Menu")
    s += [wrap("menu_start.png", [
        P("Move up and down the list with the cursor keys or joystick. Left and right change the setting shown between "
          "the arrows. The picture on the right and the lines underneath always describe the option you are on."),
        P("Press fire on <b>START</b> to begin a new game, or on <b>LOAD</b> to carry on with a saved one.")], width=70 * mm),
          table(["Option", "Settings", "What it does"], [
              ["START", "", "Starts a new game with the settings below."],
              ["LOAD", "", "Lists the saved games on the disc (2.9)."],
              ["LEVEL", "EASY  NORM  HARD", "Chooses your rival and how strong it is (7.2)."],
              ["MAP", "0001", "The world to play on. Blue marks your start, red the rival's."],
              ["SOUND", "ALL  -FX-  OFF", f"Music and effects, effects only, or silence. {K('S')} changes it in play too."],
              ["KEYS", "KEYS  JOY", "Keyboard or joystick."]], [0.14, 0.26, 0.60]),
          pics([("menu_easy.png", "EASY: Tim 'Nice but Dim', the posh guy from the pub." + idx("Tim 'Nice but Dim'")),
                ("menu_normal.png", "NORMAL: King Sugar, founder of the Amstrad empire." + idx("King Sugar")),
                ("menu_hard.png", "HARD: Queen Caramel, sugar tempered in the fires of hell." + idx("Queen Caramel"))],
               cols=3)]
    s += SEC("2.2 The game - the commands", "Keys")
    s += [table(["Key", "What it does"], [
        [f"{K('CURSOR')} or joystick", "Move the cursor; while laying a road, add one step."],
        [K("B"), "Build: choose a building on the BUILD page." + idx("B key")],
        [K("F"), "Place a flag on your land." + idx("F key")],
        [K("R"), f"Start a road from the flag under the cursor; {K('R')} or fire ends it." + idx("R key")],
        [K("D"), "Demolish the building, flag or road under the cursor." + idx("D key")],
        [K("G"), "Send a geologist from the flag under the cursor." + idx("G key")],
        [K("A"), "Attack the rival HQ, guard hut or tower under the cursor." + idx("A key")],
        [K("M"), "The whole-world map." + idx("M key")],
        [K("S"), "Sound: all, effects only, off." + idx("S key")],
        [K("TAB"), "The pages: GOODS, BUILD, JOBS, TOOLS, MILITARY." + idx("TAB key")],
        [K("ESC"), "Cancel; with nothing to cancel, pause the game and save it." + idx("ESC key", "Pause")],
        [f"{K('SPACE')} {K('RETURN')} fire", "Confirm: build here, end a road, pick an option."]], [0.27, 0.73])]
    s += SEC("2.3 The map", "Map", "Cursor", "Panel")
    s += [P("The top of the screen shows the land around the cursor (the yellow square). Move the cursor and the view "
            "scrolls with it. Blue border flags mark your land, red ones the rival's. You can only build inside your own "
            "border."),
          P("Under the map is the <b>panel</b>. Its first line says where the cursor is and what is there: grass, trees, "
            "rock, a building and what its worker is doing, or a flag and the goods waiting at it. The second line shows "
            "messages (6.2). The last two lines remind you of the keys.")]
    s += SEC("2.4 The headquarters", "Headquarters (HQ)", "Store limit")
    s += [wrap("b_hq.png", [
        P("Your headquarters (HQ) is the heart of the colony. It holds your store of goods, the settlers who are not yet "
          "working, and your soldiers. Every new road's carrier, every builder and every worker starts from here, and all "
          "the goods your buildings make are carried back here unless another building needs them first."),
        P("The HQ holds up to 40 of each good; each storehouse you build adds room for 20 more. If the HQ is taken, the "
          "game is lost.")], width=30 * mm)]
    s += SEC("2.5 Constructing buildings", "Building", "Building sites")
    s += steps([f"Press {K('B')} and pick a building on the BUILD page. Each shows its cost in planks (P) and stone (S).",
                "Move the outline into place and press fire. Most buildings need a 2\u00d72 space of clear grass on your "
                "land, with room for a flag below the right half. Mines need mountain instead (3.4).",
                "A building site appears. The HQ sends a builder and the materials along the roads; when everything has "
                "arrived the building goes up and its worker walks out to start work."])
    s += [P("Up to six sites can be under construction at once, and there can be up to 48 buildings and people out "
            "in the land. A site that cannot be reached by road says <i>NOT CONNECTED TO THE ROADS</i>." +
            idx("Not connected to the roads")),
          pic("page_build.png", width=TEXT_W * 0.85, caption="The BUILD page (layout as designed; colours differ a little on screen).")]
    s += SEC("2.6 Constructing roads", "Roads", "Flags")
    s += [P("Everything travels by road, from flag to flag. Every building has its own flag, and the HQ's flag is the "
            "start of your network.")]
    s += steps([f"Put the cursor on a flag and press {K('R')}.",
                "Move the cursor to lay the road a step at a time, in straight steps. A road can be up to 24 steps long "
                "and cannot cross water, rock, trees or buildings.",
                f"End it on another flag, or press {K('R')} or fire where a new flag can stand. {K('ESC')} abandons it."])
    s += [P(f"Put extra flags ({K('F')}) along long roads. Each road between two flags has its own carrier, so more "
            "flags mean more carriers sharing the work. Up to four goods can wait at a flag.")]
    s += SEC("2.7 The first settlers", "Settlers", "Carriers", "Builders", "Workers")
    s += [P("Watch the HQ door after you build. These are the people you will see:"),
          table(["Person", "What they do"], [
              ["Carrier", "One for every road. Carries one item at a time between the road's two flags."],
              ["Builder", "Walks to a building site and puts the building up once its materials arrive."],
              ["Worker", "Runs a finished building. Most need a tool from the store (4.5)."],
              ["Geologist", "Searches mountains for coal, iron, gold and stone (3.4)." + idx("Geologists")],
              ["Soldier", "Guards huts and towers, attacks and defends (chapter 5)."]], [0.2, 0.8]),
          P("New settlers appear at the HQ over time. If none is free you will see "
            "<i>NO SETTLERS FREE AT THE HQ - WAIT A WHILE</i>.")]
    s += SEC("2.8 Demolition", "Demolishing")
    s += [P(f"Put the cursor on a building, flag or road and press {K('D')}. A building is dismantled and half its "
            "materials go back to the store; a site that was never finished returns everything. Removing a flag also "
            "removes its roads, and a flag that a building uses cannot be removed. The HQ cannot be demolished. "
            f"{K('D')} also clears any stray piece of road left on your land.")]
    s += SEC("2.9 Saving and loading the game", "Saving", "Loading", "Save slots")
    s += [P("There are four save slots on the disc. A save holds the whole game: the land, every building, road and "
            "person, the rival, and the time played.")]
    s += steps([f"On the map, with nothing else in hand, press {K('ESC')}. The game stops and the PAUSED box appears.",
                "Pick SAVE GAME, then a slot. Each slot shows its level, map and time played. A used slot asks before it "
                "is saved over.",
                "A yellow bar fills as the game is written. When it says SAVED, press fire to play on."])
    s += [pics([("pause.jpg", "ESC pauses the game."), ("slots.jpg", "The four save slots."),
                ("saving.jpg", "Saving.")], cols=3),
          P("The game checks the disc has room before writing. If it hasn't, it says how much the save needs and how much "
            f"is free: put in another disc and press fire, or press {K('ESC')}." + idx("Disc full")),
          wrap("menu_load.png", [
              P("To carry on later, choose LOAD on the menu. The saves on the disc in the drive are listed with the "
                "rival's picture, the map, the time played and the number of buildings and soldiers. Press fire to load "
                f"one, or {K('ESC')} to go back."),
              P("A save made by a different version of the game shows as <i>- OLD -</i> and cannot be loaded." +
                idx("Old saves"))], width=70 * mm)]

    # 3. Training
    s += CH("3. Training", "Training")
    s += [P("This chapter takes you through the first hour of a game, a stage at a time. Choose EASY on the menu and "
            "follow along; later games will go faster once you know the order things need to happen in.")]
    s += SEC("3.1 Game step 1 - your land", "Guard hut", "Land")
    s += [wrap("b_guard_hut.png", [
        P("Your land is small to begin with. Before anything else, find a spot near your border, build a <b>guard hut</b> "
          "(2 planks, 1 stone) and join its flag to the HQ by road. When it is finished, soldiers walk out from the HQ to "
          "man it and your border moves outwards: <i>GUARD HUT FINISHED - YOUR LAND GROWS</i>."),
        P("Build guard huts towards forests, rock, water and mountains: you will need all of them.")], width=28 * mm)]
    s += SEC("3.2 Game step 2 - building materials", "Woodcutter", "Forester", "Sawmill", "Quarry")
    s += [wrap("b_woodcutter.png", [
        P("Planks and stone go into every building, so these come first. Build a <b>woodcutter</b> beside a forest and a "
          "<b>forester</b> near it to plant new trees. Logs go to a <b>sawmill</b>, which turns them into planks: "
          "<i>SAWMILL FINISHED - LOGS GO HERE NOW</i>."),
        P("Build a <b>quarry</b> next to grey rock for stone. Keep an eye on the GOODS page: if planks run low, nothing "
          "else gets built.")], width=28 * mm)]
    s += SEC("3.3 Game step 3 - food", "Food", "Fisher", "Farm", "Mill", "Bakery")
    s += [wrap("b_farm.png", [
        P("Miners will not work without food. A <b>fisher</b> by the water is the quickest start. A <b>farm</b> sows "
          "fields of grain around it (leave it room); a <b>mill</b> grinds the grain and a <b>bakery</b> bakes the flour "
          "into bread. Later, a <b>pig farm</b> and a <b>butcher</b> turn grain into meat as well."),
        P("Mines eat fish, bread or meat, so two kinds of food make a colony much harder to starve.")], width=28 * mm)]
    s += SEC("3.4 Game step 4 - the riches of the earth", "Geologists", "Mines", "Signs")
    s += [P("You cannot see what is inside a mountain. Build a flag on or beside a mountain on your land, join it to "
            f"the roads, put the cursor on it and press {K('G')}. A geologist (who needs a hammer) walks out and digs "
            "around, leaving a sign wherever he looks: coal, iron, gold, stone or nothing. Two can be out at once."),
          pics([("geologist.jpg", "A geologist on his way."), ("mountain.jpg", "Signs on a mountain, and a mine.")]),
          P("Build the matching mine on the signs. A mine needs a 2\u00d72 patch of mountain with room for its flag below, "
            "a miner with a pick, and a steady supply of food: <i>MINE FINISHED - SEND IT FISH OR BREAD</i>.")]
    s += SEC("3.5 Game step 5 - making tools and weapons", "Toolmaker", "Weaponsmith", "Smelter")
    s += [wrap("b_smelter.png", [
        P("A <b>smelter</b> turns iron ore and coal into iron bars. A <b>toolmaker</b> uses iron bars and planks to make "
          "the tools new workers need, and staffs for footmen. A <b>weaponsmith</b> uses iron bars and coal to make "
          "swords, shields and helms."),
        P("Set the TOOLS page so the toolmaker makes what is short first (4.5), and build a <b>storehouse</b> when the "
          "store starts to fill.")], width=28 * mm)]
    s += SEC("3.6 Game step 6 - attack", "Attacking", "Training ground")
    s += [P("Build a <b>training ground</b> so you can train soldiers better than militia (chapter 5), and towers near the "
            "rival's border. When you are ready, put the cursor on a rival guard hut and press "
            f"{K('A')}. Choose how many soldiers to send and press fire. Take the rival's HQ and the game is yours.")]

    # 4. The economy
    s += CH("4. The economy", "Economy")
    s += SEC("4.1 The economic system", "Production chains", "Goods")
    s += [P("Every good comes from somewhere and goes somewhere. A finished good is carried to the nearest building that "
            "needs it, or back to the HQ's store. In these charts, cream boxes are goods, white boxes places and "
            "buildings, and dark boxes where the goods end up; each arrow is labelled with the building doing the work.")]
    wood, food, metal, tools = charts()
    s += [KeepTogether([P("Wood and stone", "sub", index=("Logs", "Planks", "Stone")), wood]),
          KeepTogether([P("Food", "sub", index=("Fish", "Grain", "Flour", "Bread", "Pigs", "Meat")), food]),
          KeepTogether([P("Mining and metal", "sub", index=("Coal", "Iron ore", "Gold ore", "Iron bars", "Gold bars")),
                        P("Every mine needs food. Smelters need coal as well as ore."), metal]),
          KeepTogether([P("Tools and weapons", "sub", index=("Swords", "Shields", "Helms", "Staffs")),
                        P("The toolmaker uses iron bars and planks; the weaponsmith iron bars and coal."), tools])]
    s += SEC("4.2 The buildings", "Buildings")
    s += [P("Cost is in planks (P) and stone (S); the tool is what the building's worker needs.")]
    blds = [
        ("b_woodcutter.png", "Woodcutter", "2P 0S \u00b7 axe", "Fells nearby trees for logs."),
        ("b_forester.png", "Forester", "2P 0S \u00b7 shovel", "Plants saplings that grow into trees."),
        ("b_sawmill.png", "Sawmill", "3P 2S \u00b7 saw", "Logs into planks."),
        ("b_quarry.png", "Quarry", "2P 0S \u00b7 pick", "Cuts stone from nearby rock."),
        ("b_fisher.png", "Fisher", "2P 0S \u00b7 rod", "Catches fish; build it near water."),
        ("b_farm.png", "Farm", "3P 1S \u00b7 scythe", "Sows fields around it and harvests grain."),
        ("b_mill.png", "Mill", "3P 2S", "Grain into flour."),
        ("b_bakery.png", "Bakery", "2P 2S", "Flour into bread."),
        ("b_pig_farm.png", "Pig farm", "3P 1S", "Grain into pigs."),
        ("b_butcher.png", "Butcher", "2P 1S \u00b7 cleaver", "Pigs into meat."),
        ("b_mine.png", "Coal mine", "3P 0S \u00b7 pick", "Digs coal a geologist found. Needs food."),
        ("b_iron_mine.png", "Iron mine", "3P 0S \u00b7 pick", "Digs iron ore. Needs food."),
        ("b_gold_mine.png", "Gold mine", "3P 0S \u00b7 pick", "Digs gold ore. Needs food."),
        ("b_stone_mine.png", "Stone mine", "3P 0S \u00b7 pick", "Digs stone from any mountain. Needs food."),
        ("b_smelter.png", "Smelter", "3P 3S \u00b7 pliers", "Iron ore + coal into iron bars."),
        ("b_gold_smelter.png", "Gold smelter", "3P 3S \u00b7 pliers", "Gold ore + coal into gold bars."),
        ("b_toolmaker.png", "Toolmaker", "3P 2S \u00b7 hammer", "Iron bar + plank into tools and staffs."),
        ("b_weaponsmith.png", "Weaponsmith", "3P 3S \u00b7 pliers", "Iron bar + coal into swords, shields, helms."),
        ("b_storehouse.png", "Storehouse", "4P 3S", "Room for 20 more of every good."),
        ("b_training_ground.png", "Training ground", "3P 3S", "Trains footmen and better soldiers."),
        ("b_guard_hut.png", "Guard hut", "2P 1S", "Holds 3 soldiers; claims the land around it."),
        ("b_tower.png", "Tower", "3P 3S", "Holds 6 soldiers; claims a wide area."),
    ]
    half = TEXT_W / 2
    cells = []
    for f, name, cost, what in blds:
        txt = Paragraph(idx(name) + f"<b>{name.upper()}</b><br/><font color='#b3121b'>{cost}</font><br/>{what}", ST["cell"])
        cells.append([Image(os.path.join(IMG, f), width=15 * mm, height=15 * mm), txt])
    rows = [cells[i] + cells[i + 1] for i in range(0, len(cells), 2)]
    t = Table(rows, colWidths=[17 * mm, half - 17 * mm, 17 * mm, half - 17 * mm])
    t.setStyle(TableStyle([("VALIGN", (0, 0), (-1, -1), "TOP"),
                           ("LINEBELOW", (0, 0), (-1, -1), 0.35, colors.HexColor("#bdb7a6")),
                           ("TOPPADDING", (0, 0), (-1, -1), 3), ("BOTTOMPADDING", (0, 0), (-1, -1), 3)]))
    s += [t]
    s += SEC("4.3 The pages", "Pages")
    s += [P(f"{K('TAB')} opens the pages and pauses the game; {K('TAB')} again moves to the next page and {K('ESC')} goes "
            "back to the map. The line at the bottom of each page lists its keys."),
          pics([("page_goods.png", "GOODS: everything in store, and the store limit." + idx("GOODS page")),
                ("page_jobs.jpg", "JOBS: people and buildings, counted." + idx("JOBS page")),
                ("page_tools.png", "TOOLS: what the toolmaker makes next." + idx("TOOLS page")),
                ("page_military.jpg", "MILITARY: soldiers by rank, and training." + idx("MILITARY page"))])]
    s += SEC("4.4 The storehouses", "Storehouse")
    s += [P("The HQ holds up to 40 of each good. When a good reaches the limit, buildings that make it stop and wait. "
            "Each storehouse (4 planks, 3 stone) raises the limit by 20 for every good: "
            "<i>STOREHOUSE FINISHED - ROOM FOR 20 MORE OF EVERYTHING</i>.")]
    s += SEC("4.5 Tools", "Tools", "Priority")
    s += [P("A new worker takes the right tool from the store before starting. With no tool, the building waits."),
          table(["Tool", "Used by"], [["Axe", "Woodcutters"], ["Saw", "Sawmills"], ["Shovel", "Foresters"],
                                      ["Pick", "Quarries and all mines"], ["Fish rod", "Fishers"], ["Scythe", "Farms"],
                                      ["Cleaver", "Butchers"], ["Pliers", "Smelters and the weaponsmith"],
                                      ["Hammer", "Toolmakers and geologists"], ["Staff", "Footmen in training"]],
                [0.3, 0.7]),
          P("On the TOOLS page, left and right set each tool's priority from P1 (made first) to P4, or OFF; "
            f"{K('&lt;')} {K('&gt;')} order an exact number.")]

    # 5. Rules of combat
    s += CH("5. Rules of combat", "Combat")
    s += SEC("5.1 Soldiers and ranks", "Soldiers", "Ranks")
    s += [P("Each soldier is a settler given equipment. Better soldiers are stronger and have a chance to hit harder."),
          table(["Rank", "Needs", "Strength", "Made"], [
              ["Militia" + idx("Militia"), "A spare tool", "10", "At once, at the HQ"],
              ["Footman" + idx("Footman"), "A staff", "25", "Training ground"],
              ["Man-at-arms" + idx("Man-at-arms"), "A sword", "50", "Training ground"],
              ["Knight" + idx("Knight"), "A sword and a shield", "75", "Training ground"],
              ["Paladin" + idx("Paladin"), "Sword, shield and helm", "100", "Training ground"]],
                [0.2, 0.36, 0.14, 0.3]),
          P("Until you have a training ground, only militia can be made. A training ground trains one soldier at a time "
            "(<i>A SOLDIER HAS FINISHED TRAINING</i>). On the MILITARY page, left and right set each rank's priority and "
            f"{K('&lt;')} {K('&gt;')} how many to make." + idx("Training ground"))]
    s += SEC("5.2 Guard huts and towers", "Garrison", "Tower")
    s += [P("A finished guard hut takes 3 soldiers from the HQ, a tower 6. New soldiers go first to the emptiest building, "
            "and among equals to the one nearest the rival. The panel shows how many of yours are inside, for example "
            "<i>TOWER (3 PALADINS)</i>; it never tells you how many the rival has.")]
    s += SEC("5.3 Attacking", "Attacking", "Fighting")
    s += steps([f"Put the cursor on a rival guard hut, tower or HQ and press {K('A')}.",
                f"Up and down choose how many soldiers to send; fire sends them, {K('ESC')} cancels. They come from your "
                "military buildings nearest the target.",
                "Your soldiers gather near the building. One steps forward, a defender comes out, and they fight blow by "
                "blow. The loser falls.",
                "If the building runs out of defenders, your remaining attackers move in and it becomes yours: "
                "<i>YOU HAVE TAKEN ONE OF THE RIVAL'S MILITARY BUILDINGS</i>."])
    s += [pics([("attack_go.jpg", "Your soldiers on their way."), ("attack_lost.jpg", "One fight at a time at the flag.")])]
    s += SEC("5.4 Defending", "Defending", "Reinforcements")
    s += [P("When the rival attacks, the panel warns <i>THE RIVAL IS ATTACKING ONE OF YOUR BUILDINGS!</i> Your defenders "
            "come out one at a time to meet each attacker, and reinforcements walk in from your other military buildings. "
            "Keep strong soldiers in the buildings nearest the rival."),
          pic("defend.jpg", width=TEXT_W * 0.6, caption="Defending a tower.")]
    s += SEC("5.5 Losing land", "Burning", "Ruins", "Land")
    s += [P("When a military building changes hands, the land around it changes too. Ordinary buildings left on the other "
            "side's land burn down, leaving ruins that clear away after a while: <i>YOUR BUILDINGS ON THE LAND YOU LOST HAVE "
            "BURNT DOWN</i>. Military buildings never burn; they must be captured. Land cut off from the rest of a side's "
            "land is lost as well."),
          pic("ruins.jpg", width=TEXT_W * 0.6, caption="Ruins on land that changed hands.")]
    s += SEC("5.6 Gold and morale", "Morale", "Gold bars")
    s += [P("Every gold bar in your store raises your soldiers' morale by one point, up to 50. Morale helps in every "
            "fight, so a gold mine and gold smelter are worth the trouble before a war.")]

    # 6. To continue
    s += CH("6. To continue...")
    s += SEC("6.1 The whole-world map", "Whole-world map", "Minimap")
    s += [wrap("minimap.jpg", [
        P(f"Press {K('M')} to see the whole world. The box shows the part the main view is showing. Move the box with the "
          f"cursor keys, then press fire, {K('ESC')} or {K('M')} to jump there."),
        P("Blue land is yours and red the rival's; mountains, water and forests show in their own colours.")],
        width=60 * mm)]
    s += SEC("6.2 Messages", "Messages")
    s += [P("The second line of the panel tells you what has just happened. Some you will see often:"),
          table(["Message", "Meaning"], [
              ["SITE PLACED - HQ IS SENDING MATERIALS", "A building site is waiting for its planks and stone."],
              ["ONLY 6 BUILDING SITES AT A TIME", "Wait for a site to finish first."],
              ["NEED 2X2 CLEAR GRASS + ROOM FOR A FLAG", "The building does not fit here."],
              ["YOU CAN ONLY BUILD INSIDE YOUR BORDER", "Claim more land with a guard hut or tower."],
              ["CAN'T BUILD A ROAD THERE", "Water, rock, trees or a building is in the way."],
              ["NO SETTLERS FREE AT THE HQ - WAIT A WHILE", "New settlers arrive over time."],
              ["NO HAMMER FOR A GEOLOGIST - THE TOOLMAKER MAKES THEM", "Make hammers on the TOOLS page."],
              ["THE GEOLOGIST FOUND GOLD!", "A gold mine can go on the sign."],
              ["A KNIGHT HAS MOVED IN - YOUR LAND GROWS", "A guard hut or tower is manned."],
              ["THE RIVAL IS ATTACKING ONE OF YOUR BUILDINGS!", "Your defenders are coming out."],
              ["THE RIVAL HAS TAKEN ONE OF YOUR MILITARY BUILDINGS", "You have lost a hut or tower, and its land."],
              ["YOU HAVE TAKEN THE RIVAL'S HQ - YOU WIN!", "The game is won."]], [0.55, 0.45])]
    s += SEC("6.3 Sound", "Sound")
    s += [P(f"{K('S')} steps through music and effects, effects only, and silence: <i>SOUND: EFFECTS ONLY (MUSIC OFF)</i>. "
            "The same choice is on the menu.")]

    # 7. Hints
    s += CH("7. Hints", "Hints")
    s += SEC("7.1 The most important rules: be observant...")
    s += bullets(["Build roads short and give them flags. A long road with one carrier is a slow road.",
                  "Never let planks run out. Two woodcutters, a forester and a sawmill early on will save you later.",
                  "Food first, then mines. A mine with no food does nothing.",
                  "Watch the GOODS page. A good stuck at its limit means you need a storehouse or more users for it.",
                  "Check the TOOLS page before building a new kind of building, or its worker will wait.",
                  "Keep a reserve of soldiers in the HQ, and your best ones near the border.",
                  "Gold is morale. A small gold supply before a war is worth a lot."])
    s += SEC("7.2 The behaviour of your opponents", "Rival")
    s += [P("The rival builds its own economy, expands with guard huts and towers, builds a training ground once it has "
            "about six buildings, and attacks roughly every 30 seconds when it thinks it can win. It cannot see how many "
            "soldiers you have, any more than you can see its."),
          table(["Level", "Rival", "Morale bonus", "Its soldiers"], [
              ["Easy", "Tim 'Nice but Dim'", "+0", "Mostly low ranks, slow to train"],
              ["Normal", "King Sugar", "+10", "A fair mix"],
              ["Hard", "Queen Caramel", "+30", "Higher ranks, quick to train"]], [0.14, 0.3, 0.18, 0.38])]
    s += SEC("7.3 Hints and tips: professions")
    s += [table(["Who", "Hint"], [
        ["Woodcutter", "Needs trees within reach. Pair each with a forester."],
        ["Fisher", "Needs water close by; a lake shore is ideal."],
        ["Farmer", "Needs open grass around the farm for fields."],
        ["Miner", "Eats fish, bread or meat. Two food chains keep mines working."],
        ["Toolmaker", "Planks and iron bars; set priorities so tools come in the order you need."],
        ["Soldier", "Strength comes from rank; morale comes from gold."]], [0.22, 0.78])]
    s += SEC("7.4 The end of the game", "Winning", "Losing")
    s += [P("Take the rival's headquarters and you have won: <i>YOU HAVE TAKEN THE RIVAL'S HQ - YOU WIN!</i> If the rival "
            "takes yours, the game is lost. Victory and defeat screens are coming in a later version."),
          pics([("player_end.jpg", "Victory."), ("king_end.jpg", "Defeat, with the rival who beat you.")])]

    # 8. Annexes
    s += CH("8. Annexes")
    s += SEC("8.1 If you have a problem...", "Problems")
    s += [table(["Problem", "What to do"], [
        ["The border turns red while loading.", "A file could not be read. Check the disc is in drive A and try again."],
        ["A message says the game needs a CPC 6128.", "The machine has no extra 64K of memory."],
        ["NOT ENOUGH SPACE when saving.", "Put in another formatted disc and press fire, or save over an old slot."],
        ["A save shows - OLD -.", "It was made by another version of the game and cannot be loaded."],
        ["On an emulator the screen stays black.", "Set the emulator to a plain CPC 6128 (not a Plus) with AMSDOS, then "
                                                    "type RUN\"COLONIST yourself."],
        ["Saving says DISC ERROR.", "The disc may be write-protected, or the emulator may not allow writing to the "
                                    "disc image."]], [0.4, 0.6])]
    s += SEC("8.2 Quick reference")
    s += [table(["Key", "", "Key", ""], [
        ["B", "Build", "M", "Whole-world map"], ["F", "Flag", "S", "Sound"], ["R", "Road", "TAB", "Pages"],
        ["D", "Demolish", "ESC", "Cancel / pause and save"], ["G", "Geologist", "Fire", "Confirm"],
        ["A", "Attack", "Cursor", "Move"]], [0.12, 0.38, 0.12, 0.38])]

    # index
    index = SimpleIndex(dot=" . ", headers=True)
    s += [NextPageTemplate("iodd"), PageBreak(), Paragraph("Index", ST["ch"]), index]
    return s, index


def charts():
    manual_charts.TEXT_W = 481
    ds = manual_charts.charts()
    k = TEXT_W / 481
    for d in ds:
        d.scale(k, k)
        d.width *= k
        d.height *= k
    return ds


def main():
    make_art()
    doc = Doc(OUT)
    s, index = story()
    doc.multiBuild([NextPageTemplate("cover")] + s, canvasmaker=index.getCanvasMaker())
    print(OUT)


if __name__ == "__main__":
    main()
