"""The Colonists - map editor (a window on the PC).

  py tools\\map_editor.py          (opens map 1, or the map number given)

Paint the 64 x 64 map with the mouse, place both HQs, and save it into
maps/ ("Save to the game"); the next build puts every map on the disc and
the menu's MAP option steps through them. See tools/maplib.py for the files.

Mouse: left paints (or fills, or places an HQ), right picks up the terrain
under it, the wheel changes the brush size. Keys: F fill, Ctrl+Z undo,
1-6 the paints, F1 help (map_editor_help.txt)."""
import os
import sys
import tkinter as tk
from tkinter import messagebox, simpledialog

from PIL import Image, ImageDraw, ImageTk

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import gen  # noqa: E402
import maplib as L  # noqa: E402
import cpcdsk  # noqa: E402

N = L.N
CELL = 12                      # cell size at 100%: the whole map fits the view
VIEW = 64 * CELL               # the map view's size (pixels)
PAL = [gen.CPC_RGB[c] for c in gen.PALETTE]
PAINTS = [("G", "Grass (mixed)", gen.GRASS), ("F", "Forest", gen.TREE_T), ("R", "Rock (quarry)", gen.STONE),
          ("W", "Water", gen.WATER), ("M", "Mountain", gen.MOUNTAIN_T), ("P", "High peak", gen.MOUNTAIN2_T)]
DEP_COL = {1: "#141414", 2: "#d0602a", 3: "#ffd700", 4: "#c8c8c8"}
BLUE, RED = "#2050ff", "#e62e1e"
# the editor's own version (Help -> About, the title bar): raise it whenever
# MapEditor.exe is rebuilt with changes. 1.0 the first; 1.1 the Help menu
EDITOR_VERSION = "1.1"
# the help text: packed into MapEditor.exe (make_editor_exe.ps1 --add-data),
# or beside this script
HELP_FILE = os.path.join(getattr(sys, "_MEIPASS", HERE), "map_editor_help.txt")


def tile_image(t, size=CELL):
    g = gen.TILES[t]
    im = Image.new("RGB", (8, 16))
    im.putdata([PAL[c] for row in g for c in row])
    return im.resize((16, 16), Image.NEAREST).resize((size, size), Image.LANCZOS)


class Editor:
    def __init__(self, root, number):
        self.root = root
        self.tiles = {t: tile_image(t) for t in range(16)}
        self.paint = "F"
        self.brush = 3
        self.mode = "paint"            # paint, fill, hq, rival_hq
        self.show_dep = tk.BooleanVar(value=True)
        self.show_land = tk.BooleanVar(value=True)
        self.show_grid = tk.BooleanVar(value=False)
        self.undo = []
        self.dirty = False
        self.cell = CELL
        self.zoom_tiles = {}
        self.m = None
        self.number = None
        self.build_ui()
        if number is None:
            self.refresh()              # the start screen: nothing open yet
        else:
            self.open_number(number)

    # ------------------------------------------------------------------ ui
    def build_ui(self):
        r = self.root
        r.configure(bg="#f3f3f3")
        bar = tk.Menu(r)
        fm = tk.Menu(bar, tearoff=0)
        fm.add_command(label="New...", command=self.new_dialog, accelerator="Ctrl+N")
        fm.add_command(label="Open...", command=self.open_dialog, accelerator="Ctrl+O")
        fm.add_command(label="Save to the game", command=self.save, accelerator="Ctrl+S")
        fm.add_separator()
        fm.add_command(label="Open from a disc image (.dsk)...", command=self.open_dsk)
        fm.add_command(label="Save to a disc image (.dsk)...", command=self.save_dsk)
        fm.add_separator()
        fm.add_command(label="Quit", command=self.quit)
        bar.add_cascade(label="File", menu=fm)
        mm = tk.Menu(bar, tearoff=0)
        mm.add_command(label="Re-roll deposits", command=self.reroll)
        mm.add_command(label="Undo", command=self.do_undo, accelerator="Ctrl+Z")
        bar.add_cascade(label="Map", menu=mm)
        vm = tk.Menu(bar, tearoff=0)
        vm.add_checkbutton(label="Deposits (coal, iron, gold, granite)", variable=self.show_dep, command=self.redraw_overlay)
        vm.add_checkbutton(label="Start land (both HQs)", variable=self.show_land, command=self.redraw_overlay)
        vm.add_checkbutton(label="Grid", variable=self.show_grid, command=self.redraw_overlay)
        vm.add_separator()
        vm.add_command(label="Zoom in", command=lambda: self.zoom_step(1), accelerator="+")
        vm.add_command(label="Zoom out", command=lambda: self.zoom_step(-1), accelerator="-")
        vm.add_command(label="Whole map", command=self.whole_map, accelerator="0")
        bar.add_cascade(label="View", menu=vm)
        hm = tk.Menu(bar, tearoff=0)
        hm.add_command(label="Map editor help", command=self.show_help, accelerator="F1")
        hm.add_separator()
        hm.add_command(label=f"About (version {EDITOR_VERSION})", command=self.about)
        bar.add_cascade(label="Help", menu=hm)
        r.config(menu=bar)

        left = tk.Frame(r, bg="#f3f3f3", width=200)
        left.grid(row=0, column=0, sticky="ns", padx=(8, 4), pady=8)
        tk.Label(left, text="PAINT", font=("Segoe UI", 10, "bold"), bg="#f3f3f3", fg="#3c3c3c").pack(anchor="w")
        self.paint_btns = {}
        self.icons = {}
        for i, (key, name, t) in enumerate(PAINTS):
            self.icons[key] = ImageTk.PhotoImage(tile_image(t, 26))
            b = tk.Radiobutton(left, text=f"  {name}", image=self.icons[key], compound="left", indicatoron=False,
                               value=key, width=180, anchor="w", relief="flat", bg="#f3f3f3", selectcolor="#cce4f7",
                               command=lambda k=key: self.set_paint(k))
            b.pack(anchor="w", pady=1)
            self.paint_btns[key] = b
        tk.Label(left, text="BRUSH", font=("Segoe UI", 10, "bold"), bg="#f3f3f3", fg="#3c3c3c").pack(anchor="w", pady=(10, 0))
        bf = tk.Frame(left, bg="#f3f3f3")
        bf.pack(anchor="w")
        self.size_btns = {}
        for s in (1, 3, 5, 9):
            b = tk.Button(bf, text=str(s), width=3, command=lambda s=s: self.set_brush(s))
            b.pack(side="left", padx=2)
            self.size_btns[s] = b
        self.fill_btn = tk.Button(left, text="◆  Fill area  (F)", anchor="w", width=20, command=self.toggle_fill)
        self.fill_btn.pack(anchor="w", pady=(6, 0))
        tk.Label(left, text="PLACE", font=("Segoe UI", 10, "bold"), bg="#f3f3f3", fg="#3c3c3c").pack(anchor="w", pady=(10, 0))
        self.hq_btn = tk.Button(left, text="  Your HQ", bg="#f3f3f3", anchor="w", width=20,
                                command=lambda: self.set_mode("hq"), fg=BLUE)
        self.hq_btn.pack(anchor="w", pady=1)
        self.rhq_btn = tk.Button(left, text="  Rival HQ", bg="#f3f3f3", anchor="w", width=20,
                                 command=lambda: self.set_mode("rival_hq"), fg=RED)
        self.rhq_btn.pack(anchor="w", pady=1)
        tk.Label(left, text="SHOW", font=("Segoe UI", 10, "bold"), bg="#f3f3f3", fg="#3c3c3c").pack(anchor="w", pady=(10, 0))
        for text, var in (("Deposits (coal, iron, gold, granite)", self.show_dep), ("Start land (both HQs)", self.show_land),
                          ("Grid", self.show_grid)):
            tk.Checkbutton(left, text=text, variable=var, bg="#f3f3f3", command=self.redraw_overlay).pack(anchor="w")

        view = tk.Frame(r, bg="#f3f3f3")
        view.grid(row=0, column=1, padx=4, pady=8, sticky="nsew")
        view.rowconfigure(0, weight=1)
        view.columnconfigure(0, weight=1)
        r.rowconfigure(0, weight=1)
        r.columnconfigure(1, weight=1)
        self.canvas = tk.Canvas(view, width=VIEW, height=VIEW, bg="black", highlightthickness=1,
                                highlightbackground="#888", scrollregion=(0, 0, VIEW, VIEW))
        self.canvas.grid(row=0, column=0, sticky="nsew")
        self.canvas.bind("<Configure>", self.on_view_resized)
        self.hbar = tk.Scrollbar(view, orient="horizontal", command=self.canvas.xview)
        self.vbar = tk.Scrollbar(view, orient="vertical", command=self.canvas.yview)
        self.canvas.configure(xscrollcommand=self.hbar.set, yscrollcommand=self.vbar.set)
        self.hbar.grid(row=1, column=0, sticky="we")
        self.vbar.grid(row=0, column=1, sticky="ns")
        self.canvas.bind("<Control-MouseWheel>", self.on_zoom_wheel)
        self.canvas.bind("<ButtonPress-2>", lambda e: self.canvas.scan_mark(e.x, e.y))
        self.canvas.bind("<B2-Motion>", lambda e: self.canvas.scan_dragto(e.x, e.y, gain=1))
        self.canvas.bind("<Button-1>", self.on_down)
        self.canvas.bind("<B1-Motion>", self.on_drag)
        self.canvas.bind("<ButtonRelease-1>", self.on_up)
        self.canvas.bind("<Button-3>", self.on_pick)
        self.canvas.bind("<Motion>", self.on_move)
        self.canvas.bind("<MouseWheel>", self.on_wheel)

        right = tk.Frame(r, bg="#f3f3f3", width=270)
        right.grid(row=0, column=2, sticky="ns", padx=(4, 8), pady=8)
        tk.Label(right, text="MENU PICTURE", font=("Segoe UI", 10, "bold"), bg="#f3f3f3", fg="#3c3c3c").pack(anchor="w")
        self.mini = tk.Label(right, bg="black")
        self.mini.pack(anchor="w", pady=(2, 10))
        tk.Label(right, text="CHECKS", font=("Segoe UI", 10, "bold"), bg="#f3f3f3", fg="#3c3c3c").pack(anchor="w")
        self.checks = tk.Frame(right, bg="#f3f3f3")
        self.checks.pack(anchor="w", fill="x")
        tk.Label(right, text="MAP", font=("Segoe UI", 10, "bold"), bg="#f3f3f3", fg="#3c3c3c").pack(anchor="w", pady=(12, 0))
        f = tk.Frame(right, bg="#f3f3f3")
        f.pack(anchor="w")
        tk.Label(f, text="Number", bg="#f3f3f3", fg="#5a5a5a").grid(row=0, column=0, sticky="w")
        self.num_var = tk.StringVar()
        tk.Entry(f, textvariable=self.num_var, width=8).grid(row=0, column=1, sticky="w", pady=2)
        tk.Label(f, text="Name", bg="#f3f3f3", fg="#5a5a5a").grid(row=1, column=0, sticky="w")
        self.name_var = tk.StringVar()
        tk.Entry(f, textvariable=self.name_var, width=20).grid(row=1, column=1, sticky="w", pady=2)
        tk.Button(right, text="Re-roll deposits", width=30, command=self.reroll).pack(anchor="w", pady=(10, 4))
        tk.Button(right, text="Save to the game", width=30, bg="#0078d7", fg="white", font=("Segoe UI", 10, "bold"),
                  command=self.save).pack(anchor="w")

        self.status = tk.Label(r, text="", anchor="w", bg="#e6e6e6", fg="#323232", font=("Segoe UI", 9))
        self.status.grid(row=1, column=0, columnspan=3, sticky="we")

        r.bind("<Control-z>", lambda e: self.do_undo())
        r.bind("<Control-s>", lambda e: self.save())
        r.bind("<Control-n>", lambda e: self.new_dialog())
        r.bind("<Control-o>", lambda e: self.open_dialog())
        r.bind("<KeyPress-f>", lambda e: self.toggle_fill())
        for k in ("plus", "equal", "KP_Add"):
            r.bind(f"<KeyPress-{k}>", lambda e: self.zoom_step(1))
        for k in ("minus", "KP_Subtract"):
            r.bind(f"<KeyPress-{k}>", lambda e: self.zoom_step(-1))
        r.bind("<KeyPress-0>", lambda e: self.whole_map())
        r.bind("<F1>", lambda e: self.show_help())
        for i, (key, _, _) in enumerate(PAINTS):
            r.bind(str(i + 1), lambda e, k=key: self.set_paint(k))
        r.protocol("WM_DELETE_WINDOW", self.quit)

    # ------------------------------------------------------------- state
    def load_map(self, m, number):
        self.m = {"name": m["name"], "cells": [list(row) for row in m["cells"]], "hq": list(m["hq"]),
                  "rival_hq": list(m["rival_hq"]), "deposits": [row[:] for row in L.deposits_of(m)],
                  "seed": m.get("seed", 1)}
        self.number = number
        self.num_var.set("%04d" % number)
        self.name_var.set(self.m["name"])
        self.undo = []
        self.dirty = False
        self.set_paint(self.paint)
        self.set_brush(self.brush)
        self.cell = self.fit_cell()     # (opens showing the whole map, at the window's size)
        self.fitting = True
        self.refresh()

    def open_number(self, number):
        if os.path.exists(L.path_of(number)):
            self.load_map(L.load(number), number)
        else:
            if number == 1:
                L.export_map1()
                self.load_map(L.load(1), 1)
            else:
                self.load_map(L.blank(), number)

    def as_map(self):
        return {"name": self.m["name"], "cells": ["".join(r) for r in self.m["cells"]], "hq": self.m["hq"],
                "rival_hq": self.m["rival_hq"], "deposits": self.m["deposits"], "seed": self.m["seed"]}

    def snapshot(self):
        if self.m is None:
            return
        self.undo.append(([r[:] for r in self.m["cells"]], self.m["hq"][:], self.m["rival_hq"][:],
                          [r[:] for r in self.m["deposits"]]))
        self.undo = self.undo[-50:]

    def do_undo(self):
        if self.m is None:
            return
        if not self.undo:
            return
        cells, hq, rhq, dep = self.undo.pop()
        self.m["cells"], self.m["hq"], self.m["rival_hq"], self.m["deposits"] = cells, hq, rhq, dep
        self.dirty = True
        self.refresh()

    # ----------------------------------------------------------- drawing
    def refresh(self):
        """Finish the map (shores, foothills) and draw it all."""
        if self.m is None:
            return self.show_start()
        t = L.final_tiles(self.as_map())
        c = self.cell
        tiles = self.tiles_at(c)
        img = Image.new("RGB", (N * c, N * c))
        for y in range(N):
            for x in range(N):
                v = t[y][x]
                if v == gen.GRASS:                       # (the game's scatter, as it will look)
                    k = (x * 31 + y * 17 + (x * y) % 7) % 10
                    v = gen.GRASS if k < 9 else gen.MEADOW
                img.paste(tiles[v], (x * c, y * c))
        self.map_img = ImageTk.PhotoImage(img)
        self.canvas.delete("all")
        self.canvas.configure(bg="black", scrollregion=(0, 0, N * c, N * c))
        self.canvas.create_image(0, 0, image=self.map_img, anchor="nw", tags="map")
        self.canvas.tag_lower("map")
        # the menu's picture
        pic = Image.new("RGB", (N, N))
        pic.putdata([PAL[L.MINI_INK[t[y][x]]] for y in range(N) for x in range(N)])
        d = ImageDraw.Draw(pic)
        for (hx, hy), col in ((self.m["hq"], (40, 90, 255)), (self.m["rival_hq"], (230, 40, 30))):
            d.rectangle((hx, hy, hx + 2, hy + 2), fill=col)
        self.mini_img = ImageTk.PhotoImage(pic.resize((192, 192), Image.NEAREST))
        self.mini.configure(image=self.mini_img, width=192, height=192)
        self.redraw_overlay()
        self.update_checks()
        self.update_title()

    def redraw_overlay(self):
        if self.m is None:
            return
        c = self.canvas
        C = self.cell
        c.delete("ov")
        if self.show_grid.get():
            for i in range(0, N + 1, 4):
                c.create_line(i * C, 0, i * C, N * C, fill="#2a2a2a", tags="ov")
                c.create_line(0, i * C, N * C, i * C, fill="#2a2a2a", tags="ov")
        if self.show_dep.get():
            dep = self.m["deposits"]
            t = L.final_tiles(self.as_map())
            for y in range(N):
                for x in range(N):
                    v = dep[y][x]
                    if v and t[y][x] in (gen.MOUNTAIN_T, gen.MOUNTAIN2_T):
                        cx, cy = x * C + C // 2, y * C + C // 2
                        rad = max(2, C // 4)              # (half a cell across, whatever the zoom)
                        rim = "white" if C >= 16 else ""
                        c.create_oval(cx - rad, cy - rad, cx + rad, cy + rad, fill=DEP_COL[v], outline=rim,
                                      width=max(1, C // 24), tags="ov")
        for key, col in (("hq", BLUE), ("rival_hq", RED)):
            hx, hy = self.m[key]
            if self.show_land.get():
                cx, cy = (hx + 1) * C, (hy + 1) * C
                rad = 9 * C
                c.create_oval(cx - rad, cy - rad, cx + rad, cy + rad, outline=col, width=2, tags="ov")
            c.create_rectangle(hx * C, hy * C, (hx + 2) * C, (hy + 2) * C, fill=col, outline="black",
                               tags="ov")
            c.create_text(hx * C + C, hy * C + C, text="HQ", fill="white", font=("Segoe UI", 8, "bold"),
                          tags="ov")
        c.tag_raise("cursor")

    def update_checks(self):
        if self.m is None:
            return
        for w in self.checks.winfo_children():
            w.destroy()
        for ok, text in L.checks(self.as_map()):
            row = tk.Frame(self.checks, bg="#f3f3f3")
            row.pack(anchor="w")
            tk.Label(row, text="✓" if ok else "!", fg="#148c3c" if ok else "#c87800", bg="#f3f3f3",
                     font=("Segoe UI Symbol", 10, "bold"), width=2).pack(side="left")
            tk.Label(row, text=text, bg="#f3f3f3", font=("Segoe UI", 9)).pack(side="left")

    def show_start(self):
        """No map open: three ways to start, in the middle of the view."""
        c = self.canvas
        c.delete("all")
        w, h = self.view_size()
        c.configure(scrollregion=(0, 0, w, h), bg="#1b2a1b")
        c.xview_moveto(0)
        c.yview_moveto(0)
        c.create_text(w // 2, h // 2 - 110, text="The Colonists \u2013 Map Editor", fill="#f2c230",
                      font=("Segoe UI", 20, "bold"))
        c.create_text(w // 2, h // 2 - 70, text="Start a new map, or open one to edit", fill="#d8d8d8",
                      font=("Segoe UI", 11))
        for i, (label, cmd) in enumerate((("New map...", self.new_dialog),
                                          ("Open a map from the game's maps folder...", self.open_dialog),
                                          ("Open a map from a disc image (.dsk)...", self.open_dsk))):
            b = tk.Button(c, text=label, width=40, font=("Segoe UI", 10), command=cmd,
                          bg="#0078d7" if i == 0 else "white", fg="white" if i == 0 else "black")
            c.create_window(w // 2, h // 2 - 20 + i * 44, window=b)
        self.mini.configure(image="", width=26, height=12)
        for wdg in self.checks.winfo_children():
            wdg.destroy()
        self.num_var.set("")
        self.name_var.set("")
        self.status.configure(text="  No map open.")
        self.update_title()

    def update_title(self):
        if self.m is None:
            self.root.title(f"The Colonists \u2013 Map Editor V{EDITOR_VERSION}")
            return
        self.root.title(f"The Colonists – Map Editor V{EDITOR_VERSION} – MAP {self.number:04d}"
                        + (" (not saved)" if self.dirty else ""))

    # ------------------------------------------------------------- tools
    def set_paint(self, k):
        self.paint = k
        if self.mode != "fill":
            self.mode = "paint"
        for key, b in self.paint_btns.items():
            b.configure(relief="solid" if key == k else "flat", bg="#cce4f7" if key == k else "#f3f3f3")
        self.update_tool_buttons()

    def set_brush(self, s):
        self.brush = s
        for k, b in self.size_btns.items():
            b.configure(bg="#cce4f7" if k == s else "white")

    def toggle_fill(self):
        self.mode = "paint" if self.mode == "fill" else "fill"
        self.update_tool_buttons()

    def set_mode(self, mode):
        self.mode = mode
        self.update_tool_buttons()

    def update_tool_buttons(self):
        self.fill_btn.configure(bg="#cce4f7" if self.mode == "fill" else "white")
        self.hq_btn.configure(bg="#cce4f7" if self.mode == "hq" else "#f3f3f3")
        self.rhq_btn.configure(bg="#cce4f7" if self.mode == "rival_hq" else "#f3f3f3")

    def cell_at(self, e):
        x = int(self.canvas.canvasx(e.x)) // self.cell
        y = int(self.canvas.canvasy(e.y)) // self.cell
        return (x, y) if 0 <= x < N and 0 <= y < N else (None, None)

    def paint_at(self, x, y):
        if self.m is None:
            return
        k = self.paint
        h = self.brush // 2
        changed = False
        for yy in range(y - h, y + h + 1):
            for xx in range(x - h, x + h + 1):
                if 0 <= xx < N and 0 <= yy < N and self.m["cells"][yy][xx] != k:
                    self.m["cells"][yy][xx] = k
                    if k not in "MP":
                        self.m["deposits"][yy][xx] = 0
                    changed = True
                    self.canvas.create_image(xx * self.cell, yy * self.cell, image=self.icon_small(k), anchor="nw",
                                             tags="stroke")
        return changed

    def icon_small(self, k):
        key = (k, self.cell)
        if not hasattr(self, "_small"):
            self._small = {}
        if key not in self._small:
            t = [t for kk, _, t in PAINTS if kk == k][0]
            self._small[key] = ImageTk.PhotoImage(tile_image(t, self.cell))
        return self._small[key]

    def tiles_at(self, size):
        if size not in self.zoom_tiles:
            self.zoom_tiles[size] = {t: tile_image(t, size) for t in range(16)}
        return self.zoom_tiles[size]

    # ------------------------------------------------------------- zoom
    def view_size(self):
        self.canvas.update_idletasks()
        return max(64, self.canvas.winfo_width() - 2), max(64, self.canvas.winfo_height() - 2)

    def fit_cell(self):
        """The cell size that shows the whole map in the view as it is now."""
        w, h = self.view_size()
        return max(4, min(w, h) // N)

    def zooms(self):
        """100%, 133%, 200%, 267%, 400% of the whole-map size."""
        fit = self.fit_cell()
        return sorted({fit, fit * 4 // 3, fit * 2, fit * 8 // 3, fit * 4})

    def set_zoom(self, cell, around=None, force=False):
        """Cell size -> redraw; keep the map point under the mouse (or the
        view's middle) where it was."""
        old = self.cell
        if cell == old and not force:
            return
        w, h = self.view_size()
        if around is None:
            around = (w // 2, h // 2)
        mx = (self.canvas.canvasx(around[0])) / old
        my = (self.canvas.canvasy(around[1])) / old
        self.cell = cell
        self.fitting = cell == self.fit_cell()
        size = N * cell
        self.canvas.configure(scrollregion=(0, 0, size, size))
        self.refresh()
        self.canvas.xview_moveto(max(0.0, (mx * cell - around[0]) / size) if size > w else 0)
        self.canvas.yview_moveto(max(0.0, (my * cell - around[1]) / size) if size > h else 0)
        self.status.configure(text=f"  Zoom {cell * 100 // self.fit_cell()}%   \u00b7   Ctrl+wheel or + / - to "
                                   f"zoom, 0 for the whole map, middle button drag or the scroll bars to move around")

    def zoom_step(self, d, around=None):
        z = self.zooms()
        i = min(range(len(z)), key=lambda k: abs(z[k] - self.cell))
        i = max(0, min(len(z) - 1, i + d))
        self.set_zoom(z[i], around)

    def whole_map(self):
        self.set_zoom(self.fit_cell(), force=True)

    def on_view_resized(self, e):
        """The window was resized: if the whole map was showing, fit it again
        (once the resizing settles)."""
        if getattr(self, "_fit_job", None):
            self.root.after_cancel(self._fit_job)
        if getattr(self, "fitting", True):
            self._fit_job = self.root.after(200, self.whole_map)

    def on_zoom_wheel(self, e):
        self.zoom_step(1 if e.delta > 0 else -1, (e.x, e.y))

    def fill_at(self, x, y):
        if self.m is None:
            return
        cells = self.m["cells"]
        old = cells[y][x]
        new = self.paint
        if old == new:
            return False
        todo = [(x, y)]
        while todo:
            cx, cy = todo.pop()
            if 0 <= cx < N and 0 <= cy < N and cells[cy][cx] == old:
                cells[cy][cx] = new
                if new not in "MP":
                    self.m["deposits"][cy][cx] = 0
                todo += [(cx + 1, cy), (cx - 1, cy), (cx, cy + 1), (cx, cy - 1)]
        return True

    def on_down(self, e):
        if self.m is None:
            return
        x, y = self.cell_at(e)
        if x is None:
            return
        self.snapshot()
        if self.mode in ("hq", "rival_hq"):
            self.m[self.mode] = [min(max(x, 0), N - 2), min(max(y, 0), N - 3)]
            self.mode = "paint"
            self.update_tool_buttons()
            self.dirty = True
            self.refresh()
        elif self.mode == "fill":
            if self.fill_at(x, y):
                self.dirty = True
                self.refresh()
            else:
                self.undo.pop()
        else:
            self.painted = self.paint_at(x, y)

    def on_drag(self, e):
        if self.m is None:
            return
        if self.mode != "paint":
            return
        x, y = self.cell_at(e)
        if x is not None and self.paint_at(x, y):
            self.painted = True
        self.on_move(e)

    def on_up(self, e):
        if self.m is None:
            return
        if self.mode == "paint":
            self.canvas.delete("stroke")
            if getattr(self, "painted", False):
                self.dirty = True
                self.refresh()
            elif self.undo:
                self.undo.pop()
            self.painted = False

    def on_pick(self, e):
        if self.m is None:
            return
        x, y = self.cell_at(e)
        if x is not None:
            self.set_paint(self.m["cells"][y][x])

    def on_wheel(self, e):
        sizes = [1, 3, 5, 9]
        i = sizes.index(self.brush)
        i = min(i + 1, 3) if e.delta > 0 else max(i - 1, 0)
        self.set_brush(sizes[i])
        self.on_move(e)

    def on_move(self, e):
        if self.m is None:
            return
        x, y = self.cell_at(e)
        self.canvas.delete("cursor")
        if x is None:
            return
        h = 0 if self.mode != "paint" else self.brush // 2
        self.canvas.create_rectangle((x - h) * self.cell, (y - h) * self.cell, (x + h + 1) * self.cell, (y + h + 1) * self.cell,
                                     outline="yellow", width=2, tags="cursor")
        t = L.final_tiles(self.as_map())[y][x] if False else None
        names = {k: n for k, n, _ in PAINTS}
        mode = {"paint": "paint", "fill": "fill area", "hq": "place your HQ", "rival_hq": "place the rival's HQ"}[self.mode]
        self.status.configure(text=f"  x {x}  y {y}   {names[self.m['cells'][y][x]].upper()}   ·   "
                                   f"left: {mode}   right: pick up   wheel: brush size   F: fill area   "
                                   f"Ctrl+Z: undo   ·   grass paints a random mix of grass and meadow")

    # ------------------------------------------------------------- files
    def reroll(self):
        if self.m is None:
            return
        self.snapshot()
        self.m["seed"] = (self.m["seed"] * 1103515245 + 12345) % 100000
        self.m["deposits"] = L.roll_deposits(["".join(r) for r in self.m["cells"]], self.m["seed"])
        self.dirty = True
        self.refresh()

    def save(self):
        if self.m is None:
            return
        try:
            n = int(self.num_var.get())
            assert 1 <= n <= 99
        except (ValueError, AssertionError):
            messagebox.showerror("Save", "The map number must be 1 to 99.")
            return
        have = L.numbers()
        if n not in have and n != (max(have) + 1 if have else 1):
            messagebox.showerror("Save", f"Maps must be numbered without gaps: the next new map is "
                                         f"{(max(have) + 1 if have else 1):04d}.")
            return
        if n in have and n != self.number and not messagebox.askyesno("Save", f"Replace map {n:04d}?"):
            return
        self.m["name"] = self.name_var.get().upper()[:16] or "MAP %d" % n
        self.name_var.set(self.m["name"])
        L.save(n, self.as_map())
        self.number = n
        self.dirty = False
        self.update_title()
        self.status.configure(text=f"  Saved maps/map{n:04d}.json - build the game to put it on the disc.")

    def ask_discard(self):
        return self.m is None or not self.dirty or messagebox.askyesno("Map editor", "Discard the changes to this map?")

    def new_dialog(self):
        if not self.ask_discard():
            return
        d = tk.Toplevel(self.root)
        d.title("New map")
        d.transient(self.root)
        d.grab_set()
        kind = tk.StringVar(value="generated")
        seed = tk.StringVar(value=str(__import__("random").randint(1, 99999)))
        tk.Radiobutton(d, text="Generated", variable=kind, value="generated", font=("Segoe UI", 10, "bold")).grid(
            row=0, column=0, columnspan=3, sticky="w", padx=14, pady=(12, 0))
        tk.Label(d, text="Lakes, forests, rock and a mountain range, ready to edit", fg="#5a5a5a").grid(
            row=1, column=0, columnspan=3, sticky="w", padx=36)
        tk.Label(d, text="Seed", fg="#5a5a5a").grid(row=2, column=0, sticky="e", padx=(36, 4), pady=6)
        tk.Entry(d, textvariable=seed, width=10).grid(row=2, column=1, sticky="w")
        tk.Button(d, text="Another", command=lambda: seed.set(str(__import__("random").randint(1, 99999)))).grid(
            row=2, column=2, sticky="w", padx=6)
        tk.Radiobutton(d, text="Blank", variable=kind, value="blank", font=("Segoe UI", 10, "bold")).grid(
            row=3, column=0, columnspan=3, sticky="w", padx=14, pady=(8, 0))
        tk.Label(d, text="Plain grass everywhere: paint it all yourself", fg="#5a5a5a").grid(
            row=4, column=0, columnspan=3, sticky="w", padx=36)

        def create():
            nxt = (max(L.numbers()) + 1) if L.numbers() else 1
            if kind.get() == "blank":
                m = L.blank()
            else:
                try:
                    m = L.generate(int(seed.get()))
                except ValueError:
                    m = L.generate(1)
            m["name"] = "MAP %d" % nxt
            d.destroy()
            self.load_map(m, nxt)
            self.dirty = True
            self.update_title()
        bf = tk.Frame(d)
        bf.grid(row=5, column=0, columnspan=3, sticky="e", padx=12, pady=12)
        tk.Button(bf, text="Cancel", width=10, command=d.destroy).pack(side="left", padx=4)
        tk.Button(bf, text="Create", width=10, bg="#0078d7", fg="white", command=create).pack(side="left")

    def open_dialog(self):
        if not self.ask_discard():
            return
        have = L.numbers()
        if not have:
            messagebox.showinfo("Open", "There are no maps saved yet.")
            return
        names = {n: L.load(n).get("name", "") for n in have}
        text = "\n".join(f"{n:04d}  {names[n]}" for n in have)
        n = simpledialog.askinteger("Open", f"Maps:\n{text}\n\nOpen which number?", parent=self.root,
                                    minvalue=1, maxvalue=99)
        if n in have:
            self.open_number(n)

    # ------------------------------------------------------ disc images
    def pick_dsk(self, title):
        from tkinter import filedialog
        start = os.path.dirname(getattr(self, "dsk_path", "") or os.path.join(L.ROOT, "build", "game.dsk"))
        return filedialog.askopenfilename(parent=self.root, title=title, initialdir=start,
                                          filetypes=[("CPC disc images", "*.dsk"), ("All files", "*.*")])

    def open_dsk(self):
        if not self.ask_discard():
            return
        path = self.pick_dsk("Open a map from a disc image")
        if not path:
            return
        try:
            d = cpcdsk.Disk.open(path)
            have = L.disc_maps(d)
        except Exception as e:
            messagebox.showerror("Open", f"Could not read that disc image:\n{e}")
            return
        if not have:
            messagebox.showinfo("Open", "There are no maps (MAPnnnn.BIN) on that disc.")
            return
        names = {n: d.read("MAP%04d.BIN" % n)[4:20].decode("ascii", "replace").rstrip() for n in have}
        text = "\n".join(f"{n:04d}  {names[n]}" for n in have)
        n = simpledialog.askinteger("Open", f"Maps on {os.path.basename(path)}:\n{text}\n\nOpen which number?",
                                    parent=self.root, minvalue=1, maxvalue=99, initialvalue=have[0])
        if n not in have:
            return
        self.dsk_path = path
        self.load_map(L.unpack(d.read("MAP%04d.BIN" % n)), n)
        self.status.configure(text=f"  Opened MAP{n:04d}.BIN from {os.path.basename(path)}")

    def save_dsk(self):
        if self.m is None:
            return
        path = self.pick_dsk("Save the map to a disc image")
        if not path:
            return
        try:
            d = cpcdsk.Disk.open(path)
        except Exception as e:
            messagebox.showerror("Save", f"Could not read that disc image:\n{e}")
            return
        have = L.disc_maps(d)
        nxt = (max(have) + 1) if have else 1
        text = "\n".join(f"{n:04d}" for n in have) or "(none yet)"
        n = simpledialog.askinteger("Save", f"Maps already on {os.path.basename(path)}:\n{text}\n\n"
                                            f"Save as which number? ({nxt:04d} adds a new one)",
                                    parent=self.root, minvalue=1, maxvalue=99, initialvalue=nxt)
        if n is None:
            return
        if n not in have and n != nxt:
            messagebox.showerror("Save", f"Maps must be numbered without gaps: use {nxt:04d} for a new one.")
            return
        if n in have and not messagebox.askyesno("Save", f"Replace MAP{n:04d}.BIN on that disc?"):
            return
        self.m["name"] = self.name_var.get().upper()[:16] or "MAP %d" % n
        self.name_var.set(self.m["name"])
        try:
            d.write("MAP%04d.BIN" % n, L.pack(self.as_map()), load=L.MAP_STAGE)
            d.save()
        except Exception as e:
            messagebox.showerror("Save", f"Could not save to that disc image:\n{e}")
            return
        self.dsk_path = path
        self.dirty = False
        self.update_title()
        self.status.configure(text=f"  Saved MAP{n:04d}.BIN to {os.path.basename(path)} "
                                   f"({d.free_k()}K left on it). The menu's MAP option finds it.")

    # -------------------------------------------------------------- help
    def show_help(self):
        """Help → Map editor help (F1): map_editor_help.txt (packed into
        MapEditor.exe) with its sections listed on the left."""
        if getattr(self, "help_win", None) and self.help_win.winfo_exists():
            self.help_win.deiconify()
            self.help_win.lift()
            return
        try:
            with open(HELP_FILE, encoding="utf-8") as f:
                lines = f.read().splitlines()
        except OSError:
            messagebox.showerror("Help", "The help file (map_editor_help.txt) is missing.")
            return
        import tkinter.font as tkfont
        w = self.help_win = tk.Toplevel(self.root)
        w.title(f"The Colonists – Map Editor V{EDITOR_VERSION} – Help")
        sw, sh = w.winfo_screenwidth(), w.winfo_screenheight()
        w.geometry(f"{sw * 6 // 10}x{sh * 3 // 4}+{sw // 5}+{sh // 10}")
        w.configure(bg="#f3f3f3")
        w.columnconfigure(1, weight=1)
        w.rowconfigure(0, weight=1)
        toc = tk.Listbox(w, width=28, activestyle="none", font=("Segoe UI", 9), relief="flat",
                         bg="#f3f3f3", selectbackground="#cce4f7", selectforeground="black",
                         highlightthickness=0, exportselection=False)
        toc.grid(row=0, column=0, sticky="ns", padx=(8, 4), pady=8)
        text = tk.Text(w, wrap="word", font=("Segoe UI", 10), relief="flat", padx=16, pady=10,
                       spacing1=1, spacing3=3, cursor="arrow")
        sb = tk.Scrollbar(w, orient="vertical", command=text.yview)
        text.configure(yscrollcommand=sb.set)
        text.grid(row=0, column=1, sticky="nsew", pady=8)
        sb.grid(row=0, column=2, sticky="ns", pady=8, padx=(0, 8))
        text.tag_configure("title", font=("Segoe UI", 16, "bold"), foreground="#1b2a1b", spacing3=8)
        text.tag_configure("head", font=("Segoe UI", 12, "bold"), foreground="#0063b1", spacing1=14, spacing3=4)
        text.tag_configure("item", lmargin1=18, lmargin2=34)
        # a table ("  key    what it does"): two columns, the key in bold
        import re
        table = [re.split(r"\s{2,}", ln.strip(), 1) for ln in lines
                 if ln.startswith("  ") and "•" not in ln and re.search(r"\S\s{2,}\S", ln.strip())]
        bold = tkfont.Font(family="Segoe UI", size=10, weight="bold")
        col = 18 + max((bold.measure(k) for k, *_ in table), default=100) + bold.measure("   ")
        text.tag_configure("keys", tabs=(col,), lmargin1=18, lmargin2=col)
        text.tag_configure("key", font=bold)
        marks = []
        first = True
        for line in lines:
            if line.startswith("# "):
                name = line[2:].strip()
                mark = "sec%d" % len(marks)
                text.mark_set(mark, "end-1c")
                text.mark_gravity(mark, "left")
                text.insert("end", name + "\n", "title" if first else "head")
                marks.append((name, mark))
                first = False
            elif line.startswith("  ") and "•" not in line and re.search(r"\S\s{2,}\S", line.strip()):
                k, d = re.split(r"\s{2,}", line.strip(), 1)
                text.insert("end", k, ("keys", "key"))
                text.insert("end", "\t" + d + "\n", "keys")
            elif line.startswith("  "):
                text.insert("end", line.strip() + "\n", "item")
            else:
                text.insert("end", line + "\n")
        text.configure(state="disabled")
        for name, _ in marks:
            toc.insert("end", "  " + name)

        def go(_e=None):
            sel = toc.curselection()
            if sel:
                text.see("end")
                text.see(marks[sel[0]][1])
        toc.bind("<<ListboxSelect>>", go)
        w.bind("<Escape>", lambda e: w.destroy())

    def about(self):
        ver = ""
        try:
            with open(os.path.join(L.ROOT, "version.txt")) as f:
                ver = "V" + f.read().strip()
            with open(os.path.join(L.ROOT, "build_number.txt")) as f:
                ver += ".%02d" % int(f.read().strip())
        except (OSError, ValueError):
            pass
        messagebox.showinfo("About", f"The Colonists – Map Editor\nVersion {EDITOR_VERSION}\n\n"
                                     "Makes the maps for The Colonists, a strategy game for the Amstrad CPC 6128."
                                     + (f"\n\nGame in this folder: {ver}" if ver else "")
                                     + "\n\nPress F1 for help.")

    def quit(self):
        if self.ask_discard():
            self.root.destroy()


def main():
    number = int(sys.argv[1]) if len(sys.argv) > 1 else None     # (none: the start screen)
    try:                                   # draw at true size on scaled displays
        import ctypes
        ctypes.windll.shcore.SetProcessDpiAwareness(1)
    except Exception:
        pass
    root = tk.Tk()
    Editor(root, number)
    root.update_idletasks()
    # its size is set once (so changing text can't stretch it); after that it
    # can be resized or maximised and the map view grows with it
    w, h = root.winfo_width(), root.winfo_height()
    root.geometry(f"{w}x{h}")
    root.minsize(w - VIEW // 2, h - VIEW // 2)     # (the map view at least half size)
    root.mainloop()


if __name__ == "__main__":
    main()
