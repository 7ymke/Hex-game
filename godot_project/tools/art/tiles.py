"""Kafelki mapy. Każda funkcja buduje scenę 3D jednego kafelka/nakładki."""
from hexlib import *


def road(pts, w=0.07, name="road"):
    for a, b in zip(pts, pts[1:]):
        dx, dy = b[0] - a[0], b[1] - a[1]
        l = math.hypot(dx, dy)
        nx, ny = -dy / l * w / 2, dx / l * w / 2
        prism([(a[0] + nx, a[1] + ny), (b[0] + nx, b[1] + ny), (b[0] - nx, b[1] - ny), (a[0] - nx, a[1] - ny)], 0.0, 0.034, mat(name, noise=0.1))


def pond(x, y, rx, ry, seed=1, name="water"):
    rng = random.Random(seed)
    if hexlib_season() == "winter":
        name = "ice"
    pts = [(x + rx * math.cos(a) * k, y + ry * math.sin(a) * k) for a, k in ((math.tau * i / 14, rng.uniform(.86, 1.08)) for i in range(14))]
    prism([(x + (a - x) * 1.14, y + (b - y) * 1.14) for a, b in pts], 0.0, 0.022, mat("road", noise=0.1))
    prism(pts, 0.0, 0.028, mat(name, rough=0.12, noise=0.08, nscale=9, snow=False))


def hexlib_season():
    import hexlib
    return hexlib._season


# Wielkości kolejnych wariantów drzew - także po to, żeby drzewa parków i miast
# (planted_trees) miały po podstawieniu wariantu właściwy rozmiar.
TREE_SIZES = dict(pine=(1.15, 1.35, 1.0, 1.25), leaf=(1.25, 1.05, 1.4), blossom=(.8, .7), bush=(1.3, 1.0))


def prop(kind, v):
    """Pojedyncze obiekty, z których gra sama układa lasy, miedze, sady
    i pasma gór (scenes/terrain_props.gd) - dzięki temu przechodzą przez
    granice heksów."""
    shadow_plane()
    rng = random.Random(v * 13 + 5)
    if kind == "pine":
        pine(0, 0, TREE_SIZES[kind][v], v + 3)
    elif kind == "leaf":
        tree(0, 0, TREE_SIZES[kind][v], v + 11)
    elif kind == "blossom":
        tree(0, 0, TREE_SIZES[kind][v], v + 21, "leaf2")
    elif kind == "bush":
        bush(0, 0, TREE_SIZES[kind][v], v + 4)
    elif kind == "stump":
        cyl(0, 0, 0, .035, .03, .05, mat("wood", snow=False), 8)
    elif kind == "log":
        beam((-.14, 0, .035), (.14, .05, .035), .055, mat("wood"))
        beam((-.10, -.07, .03), (.15, -.03, .03), .05, mat("wood"))
    elif kind == "hay":
        cyl(0, 0, 0, .055, .055, .075, mat("hay", nscale=22), 12, bevel=.006)
    elif kind == "pond":
        pond(0, 0, (.24, .3, .2)[v], (.16, .15, .13)[v], 4 + v)
        for i in range(6):
            a = 2.2 + i * .28
            cyl(.23 * math.cos(a), .15 * math.sin(a), 0, .009, .003, rng.uniform(.07, .12), mat("reed"), 4)
    elif kind == "peak":
        massif((.62, .58, .66, .42, .40)[v], (.92, .78, 1.05, .46, .40)[v], v + 1, snowline=(.62, .66, .58, 1.0, 1.0)[v])
    elif kind == "hill":
        massif((.50, .42)[v], (.34, .27)[v], v + 31, "grass", "grass", 1.0, .35)
    elif kind == "ridge":
        wooded_mountain(v)
    elif kind == "crag":
        crag(v)


def wooded_mountain(v):
    """Sudety i Beskidy: kopuły porośnięte lasem, najwyższe z łysym szczytem
    (hala, gołoborze). Ostre skalne "peak" zostają dla Tatr. Drzewa są częścią
    modelu, bo stoją na zboczu - osobne sprite'y wisiałyby w powietrzu."""
    r, h, bald = ((.66, .84, .52), (.62, .70, .50), (.68, .92, .56), (.50, .48, .66), (.44, .36, 1.1))[v]
    body = massif(r, h, v + 51, "stone" if v in (0, 2) else "grass", "grass2", 1.0, .75)
    verts = [q.co.copy() for q in body.data.vertices]
    n = int(round(math.sqrt(len(verts))))
    ext = r * 1.35
    top = max(q.z for q in verts)
    rng = random.Random(v + 9)
    spots = []
    for _ in range(2600):
        x, y = rng.uniform(-ext, ext) * .95, rng.uniform(-ext, ext) * .95
        z = verts[int(round((y / ext + 1) / 2 * (n - 1))) * n + int(round((x / ext + 1) / 2 * (n - 1)))].z
        if z < h * .05 or z > top * (bald + rng.uniform(-.10, .10)):
            continue
        if all((x - a) ** 2 + (y - b) ** 2 > .050 ** 2 for a, b, _ in spots):
            spots.append((x, y, z))
    for i, (x, y, z) in enumerate(spots):
        leafy = z < top * .30 and rng.random() < .40
        (tree if leafy else pine)(x, y, rng.uniform(.36, .50), i % 6, z=z - .012)


def crag(v):
    """Wapienny ostaniec Jury Krakowsko-Częstochowskiej."""
    rng = random.Random(v + 70)
    for i in range((5, 3, 4)[v]):
        x, y = rng.uniform(-.13, .13), rng.uniform(-.07, .07)
        h = rng.uniform(.10, .19) * (1.9 if i == 0 else 1)
        rr = rng.uniform(.045, .075)
        blob(x, y, h * .30, rr * 1.25, mat("limestone2", noise=.16), 1.0, .22, i + v * 9)
        blob(x + rng.uniform(-.015, .015), y, h * .75, rr, mat("limestone", noise=.14), 1.35, .24, i + v * 9 + 40)
        if i == 0:
            blob(x, y, h * 1.2, rr * .8, mat("limestone", noise=.14), 1.2, .22, v + 90)
    for i in range(4):
        bush(rng.uniform(-.2, .2), rng.uniform(-.13, -.06), rng.uniform(.6, .9), i + v)


def sheep(side, grazing, only_shadow=False):
    """Jedna owca bokiem (side: -1 patrzy w lewo, 1 w prawo). Sylwetka i cień to
    osobne obrazki, bo w skoku owca odrywa się od cienia (scenes/sheep_view.gd)."""
    dark = mat("dark", snow=False)
    wool = mat("sheep", noise=.07, nscale=26)
    for lx, ly in ((-.036, -.018), (.036, -.018), (-.030, .020), (.030, .020)):
        cyl(lx, ly, 0, .0085, .0095, .045, dark, 6)
    blob(-.022 * side, 0, .070, .046, wool, .92, .07, 1, 3)
    blob(.024 * side, .002, .073, .048, wool, .92, .07, 2, 3)
    hx, hz = (.074 * side, .036) if grazing else (.076 * side, .092)
    blob(hx, -.004, hz, .024, dark, 1.15, .03, 3, 2, True)
    blob(hx - .016 * side, -.002, hz + .018, .020, wool, .8, .06, 4)
    for ey in (-.024, .018):
        blob(hx - .010 * side, ey, hz + .006, .010, dark, .7, 0, 5, 1, True)
    if only_shadow:
        shadow = [o for o in bpy.data.objects if o.type == "MESH"]
        shadow_plane()
        for o in shadow:
            o.visible_camera = False


HEADINGS = 16      # tyle kierunków ma każdy statek (jak w scenes/ship_view.gd)


def ship(kind, heading):
    """Statek na Bałtyku widziany z jednego z HEADINGS kierunków (0 = na wschód,
    dalej przeciwnie do ruchu wskazówek zegara)."""
    shadow_plane()
    before = set(bpy.data.objects)

    def hull(length, width, height, paint, deck="wood"):
        side = [(-.5, .36), (-.44, .5), (.12, .5), (.33, .34), (.5, 0)]
        shape = side + [(x, -y) for x, y in side[-2::-1]]
        scaled = lambda k: [(x * length * (1 - (1 - k) * .4), y * width * k) for x, y in shape]
        prism(scaled(.86), -.01, height * .35, mat("red" if paint != "red" else "dark", snow=False))
        prism(scaled(1.0), height * .35, height, mat(paint, noise=.06, snow=False))
        prism(scaled(.86), height, height + .006, mat(deck, noise=.1, snow=False))

    if kind == "yacht":
        hull(.20, .07, .035, "white")
        cyl(.01, 0, .03, .004, .003, .25, mat("dark", snow=False), 5)
        white = mat("white", noise=.02, snow=False)
        add([(0, 0, .055), (-.10, .022, .06), (0, 0, .27)], [(0, 1, 2)], white)
        add([(.02, 0, .25), (.095, 0, .05), (.022, .018, .055)], [(0, 1, 2)], mat("red", snow=False))
    elif kind == "cutter":
        hull(.26, .09, .05, "copper_green")
        box(.035, 0, .05, .07, .055, .055, mat("white", noise=.03, snow=False), 0, .004)
        box(.035, 0, .105, .08, .065, .01, mat("red", snow=False))
        box(.072, 0, .078, .004, .045, .02, mat("slate", snow=False))
        cyl(-.06, 0, .05, .005, .004, .15, mat("wood2", snow=False), 5)
        beam((-.06, 0, .17), (-.125, 0, .09), .008, mat("wood2", snow=False))
        beam((-.06, 0, .19), (.12, 0, .06), .003, mat("dark", snow=False))
        box(-.09, 0, .05, .04, .05, .018, mat("wood", snow=False))
    else:
        hull(.50, .115, .055, "slate", "stone2")
        box(-.18, 0, .055, .07, .09, .09, mat("white", noise=.03, snow=False), 0, .004)
        box(-.18, 0, .145, .05, .10, .022, mat("white", noise=.03, snow=False))
        box(-.153, 0, .148, .004, .08, .012, mat("slate", snow=False))
        cyl(-.205, 0, .145, .014, .012, .055, mat("red", snow=False), 10)
        rng = random.Random(7)
        for i in range(6):
            for j in (-1, 1):
                for level in range(rng.choice((1, 2, 2))):
                    paint = rng.choice(("kam1", "kam2", "kam3", "red", "gold", "copper_green", "white"))
                    box(-.112 + i * .052, j * .022, .06 + level * .034, .048, .040, .032, mat(paint, noise=.04, snow=False))
    bpy.context.view_layer.update()
    turn = Matrix.Rotation(math.tau * heading / HEADINGS, 4, "Z")
    for o in set(bpy.data.objects) - before:
        o.matrix_world = turn @ o.matrix_world


def protected(v):
    slab("grass2")
    rng = random.Random(50 + v)
    if v == 0:
        pond(.05, -.12, .42, .26, 2)
        for i, p in enumerate(scatter(rng, 24, .15, lambda x, y: ((x - .05) / .56) ** 2 + ((y + .12) / .42) ** 2 > 1)):
            (tree if i % 3 == 0 else pine)(*p, 1.05, i)
        for i in range(10):
            a = i * .62
            cyl(.05 + .45 * math.cos(a), -.12 + .29 * math.sin(a), 0, .008, .004, .1, mat("reed"), 4)
    elif v == 1:
        for i, p in enumerate(scatter(rng, 24, .17, lambda x, y: y > .02 or abs(x) > .5)):
            (pine if i % 4 == 0 else tree)(*p, rng.uniform(1.1, 1.4), i, *(() if i % 4 == 0 else (("leaf", "leaf2")[i % 2],)))
        for i, (x, y) in enumerate(((.0, -.25), (.22, -.42), (-.24, -.45))):
            m = mat("bison", snow=False)
            blob(x, y, .085, .07, m, .85, .06, i)
            blob(x - .06, y - .01, .1, .055, m, .95, .06, i + 1)
            blob(x - .11, y - .02, .075, .032, mat("dark"), 1, .04, i)
            for lx in (-.04, .04):
                box(x + lx, y - .02, 0, .018, .018, .05, mat("dark"))
    else:
        w = "ice" if hexlib_season() == "winter" else "water"
        pts = [(-.8, .1), (-.5, .2), (-.2, .02), (.1, -.14), (.36, .02), (.6, -.08), (.78, -.25)]
        for a, b in zip(pts, pts[1:]):
            dx, dy = b[0] - a[0], b[1] - a[1]
            l = math.hypot(dx, dy)
            nx, ny = -dy / l * .085, dx / l * .085
            prism([(a[0] + nx, a[1] + ny), (b[0] + nx, b[1] + ny), (b[0] - nx, b[1] - ny), (a[0] - nx, a[1] - ny)], 0, .02, mat(w, rough=.12, noise=.06, snow=False))
        for p in pts[1:-1]:
            cyl(*p, 0, .083, .083, .0215, mat(w, rough=.12, noise=.06, snow=False), 16)
        pond(.2, -.5, .2, .11, 8)
        for i, p in enumerate(scatter(rng, 12, .2, lambda x, y: y > .36 or (y < -.3 and x < -.15))):
            tree(*p, 1.0, i)
        for i in range(34):
            x = rng.uniform(-.7, .7)
            y = rng.choice((.2, -.26, -.34)) + rng.uniform(-.05, .05)
            cyl(x, y, 0, .009, .003, rng.uniform(.07, .13), mat("reed"), 4)


# --- parki narodowe (każdy rodzaj krajobrazu ma własny kafelek) ---------------

def park(kind):
    winter = hexlib_season() == "winter"
    rng = random.Random(sum(map(ord, kind)))
    if kind == "rocks":  # Góry Stołowe, Ojców, Pieniny - ostańce skalne
        slab("grass2")
        for i, (x, y, w, h) in enumerate(((-.42, .3, .15, .5), (-.18, .38, .17, .68), (.12, .34, .14, .44), (.42, .28, .17, .6), (.62, .05, .1, .3))):
            z = 0
            for k in range(4):
                f = (1, .88, 1.02, .82)[k]
                cyl(x + rng.uniform(-.015, .015), y, z, w * f, w * f * .95, h / 4, mat("sandstone" if k % 2 == 0 else "stone", noise=.2), 8, rng.random())
                z += h / 4
        for i, p in enumerate(scatter(rng, 20, .15, lambda x, y: y < .02 or abs(x) > .7)):
            (pine if i % 2 else tree)(*p, .95, i)
    elif kind == "wetland":  # Biebrza, Narew, Polesie, Ujście Warty
        slab("grass", noise=.25)
        for i, (x, y, rx, ry) in enumerate(((-.38, .28, .3, .16), (.28, .36, .34, .15), (.02, -.04, .36, .15), (-.4, -.36, .26, .13), (.42, -.3, .3, .15))):
            pond(x, y, rx, ry, i + 11)
        for i in range(90):
            x, y = rng.uniform(-.8, .8), rng.uniform(-.65, .65)
            if abs(x) * SQ3 + abs(y) < 1.4:
                cyl(x, y, 0, .011, .003, rng.uniform(.07, .14), mat("reed"), 4)
        for i, p in enumerate(((-.7, .02), (.68, .08), (.05, .62), (.0, -.62))):
            tree(*p, .9, i)
        for i, (x, y) in enumerate(((-.05, .16), (.14, -.24))):  # bociany
            for k in (-.012, .012):
                cyl(x + k, y, 0, .005, .005, .08, mat("red", snow=False), 4)
            blob(x, y, .11, .042, mat("white", snow=False), .8, .02, i)
            blob(x + .035, y, .105, .026, mat("dark", snow=False), .7, .02, i)
            beam((x - .03, y, .12), (x - .06, y, .2), .018, mat("white", snow=False))
            beam((x - .06, y, .2), (x - .12, y, .19), .012, mat("red", snow=False))
    elif kind == "dunes":  # Słowiński, Wolin - ruchome wydmy i morze
        slab("sand", "sand2")
        pond(.02, .56, .62, .19, 6)
        for i in range(4):
            box((-.3, .02, .3, .1)[i], (.50, .60, .52, .68)[i], .028, .16, .016, .006, mat("white", snow=False))
        for i, (x, y, r) in enumerate(((-.42, .14, .3), (.05, .16, .34), (.48, .12, .27), (-.1, -.22, .3))):
            blob(x, y, -.09, r, mat("sand", noise=.1), .78, .02, i, 3, True)
        for i in range(46):
            x, y = rng.uniform(-.75, .75), rng.uniform(-.5, .25)
            if abs(x) * SQ3 + abs(y) < 1.45:
                cyl(x, y, .02, .01, .002, rng.uniform(.08, .15), mat("reed"), 4)
        for i, p in enumerate(scatter(rng, 16, .14, lambda x, y: y < -.34)):
            pine(*p, .95, i)
    elif kind == "lake":  # Wigry, Bory Tucholskie, Wielkopolski
        slab("grass2")
        pond(-.08, .04, .55, .36, 3)
        blob(-.2, .1, -.02, .1, mat("grass"), .5, .1, 1)
        pine(-.22, .12, .8, 1, .02)
        pine(-.15, .09, .7, 2, .02)
        for i, p in enumerate(scatter(rng, 30, .14, lambda x, y: ((x + .08) / .66) ** 2 + ((y - .04) / .5) ** 2 > 1)):
            (pine if i % 3 else tree)(*p, 1.0, i)
        if not winter:  # żaglówka
            blob(.18, -.04, .03, .05, mat("wood", snow=False), .5, .02, 1)
            cyl(.18, -.04, .03, .005, .005, .2, mat("dark"), 4)
            add([(.185, -.04, .06), (.27, -.04, .07), (.185, -.04, .23)], [(0, 1, 2)], mat("white", snow=False))


# --- nakładki budynków (rysowane na kafelku po aneksji) ----------------------

def grow(before, x, y, k):
    bpy.context.view_layer.update()  # bez tego matrix_world świeżych obiektów jest nieaktualne
    piv = Matrix.Translation((x, y, 0))
    for o in set(bpy.data.objects) - before:
        o.matrix_world = piv @ Matrix.Scale(k, 4) @ piv.inverted() @ o.matrix_world


def farm(v, ok):
    before = set(bpy.data.objects)
    _farm(v, ok)
    grow(before, -.4, .22, 1.3)


def industry(kind, ok):
    before = set(bpy.data.objects)
    _industry(kind, ok)
    grow(before, -.22, .14, 1.2)


def _farm(v, ok):
    x, y = -.4, .28
    if ok:
        cyl(x, y - .02, 0, .3, .3, .022, mat("road", noise=.1), 18)
        if v == 0:
            house(x - .08, y + .06, 1.25, .15)
            house(x + .17, y - .04, 1.1, -.35, "brick", "slate", .14, .24, .16, .12, False)
            cyl(x + .1, y + .2, 0, .055, .055, .26, mat("steel", metal=.3), 12)
            cyl(x + .1, y + .2, .26, .055, 0, .05, mat("steel2"), 12)
        elif v == 1:
            house(x + .12, y - .07, 1.2, -.2, "wall2", "roof2")
            cyl(x - .1, y + .1, 0, .1, .07, .32, mat("white", noise=.05, snow=False), 8)
            cyl(x - .1, y + .1, .32, .085, 0, .1, mat("roof"), 8)
            for k in range(4):
                a = .5 + k * math.pi / 2
                c = (x - .1, y + .0, .33)
                beam(c, (c[0] + .2 * math.cos(a), c[1] - .01, c[2] + .2 * math.sin(a)), .035, mat("wood", snow=False))
        else:
            house(x - .05, y + .08, 1.5, .0, "brick", "roof", .15, .3, .17, .13, False)
            house(x + .16, y - .1, 1.0, .5, "wall", "roof2")
            for k in range(3):
                cyl(x - .16 + k * .08, y - .13, .02, .035, .035, .06, mat("hay"), 10)
        for i in range(3):
            bush(x - .26 + i * .02, y - .12 + i * .12, .9, i)
    else:
        cyl(x, y - .02, 0, .27, .27, .012, mat("ruin2", noise=.2), 18)
        r = -.1 if v else .15
        box(x - .05, y + .05, 0, .26, .19, .09, mat("ruin", noise=.2), r)
        box(x - .05, y + .05, .085, .2, .13, .012, mat("dark", snow=False), r)
        for i, (a, b) in enumerate((((-.18, .0, .09), (-.1, .1, .22)), ((.06, -.02, .09), (-.02, .1, .2)), ((-.16, .14, .02), (.02, .13, .19)))):
            beam((x + a[0], y + a[1], a[2]), (x + b[0], y + b[1], b[2]), .026, mat("wood2"))
        if v == 0:
            box(x + .17, y - .06, 0, .15, .12, .06, mat("ruin", noise=.2), -.4)
        elif v == 1:
            cyl(x + .15, y + .06, 0, .085, .08, .13, mat("ruin", noise=.2), 8)
        for i in range(7):
            rng = random.Random(i + v * 10)
            box(x + rng.uniform(-.2, .24), y - rng.uniform(.08, .22), 0, .04, .03, .025, mat("ruin2"), rng.random() * 3)


def _industry(kind, ok):
    x, y = -.22, .26
    m_wall = "ruin" if not ok else "brick"
    if kind not in ("lignite", "platform"):
        cyl(x, y - .02, 0, .43, .43, .02, mat("cobble" if ok else "ruin2", noise=.12), 20)
    metal = "steel" if ok else "rust"
    metal2 = "steel2" if ok else "ruin2"

    def headframe(hx, hy, h):
        for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
            beam((hx + sx * .09, hy + sy * .07, 0), (hx + sx * .03, hy + sy * .025, h), .026, mat(metal2))
        for z in (.15, .3):
            k = 1 - z / h * .66
            beam((hx - .09 * k, hy - .07 * k, z), (hx + .09 * k, hy - .07 * k, z), .018, mat(metal2))
        beam((hx + .24, hy - .02, 0), (hx, hy, h), .026, mat(metal2))
        for k in (-.035, .035):
            o = cyl(0, 0, -.01, .065, .065, .02, mat("red" if ok else "rust"), 16)
            o.matrix_world = Matrix.Translation((hx + k + OFFSET[0], hy + OFFSET[1], h + .04 + OFFSET[2])) @ Matrix.Rotation(math.pi / 2, 4, "X")

    def heap(hx, hy, r, name):
        cyl(hx, hy, .01, r, r * .12, r * .8, mat(name, noise=.3, nscale=30), 9)

    def chimney(cx, cy, h, r=.038):
        n = 5
        for i in range(n):
            nm = ("red" if i % 2 == 0 else "white") if ok else ("rust" if i % 2 == 0 else "ruin")
            hh = h if ok else h * .62
            cyl(cx, cy, hh * i / n, r * (1 - .08 * i), r * (1 - .08 * (i + 1)), hh / n, mat(nm, snow=False), 12)

    if kind == "power_coal":
        for i, (cx, cy) in enumerate(((x - .2, y + .12), (x + .07, y + .2))):
            broken = not ok and i == 0
            prof = [(.155, 0), (.13, .1), (.108, .22), (.1, .32), (.112, .43), (.12, .46), (.1, .46), (.09, .34)]
            lathe(cx, cy, 0, prof[:3] + [(.09, .23)] if broken else prof, mat("stone" if ok else "ruin", noise=.1, snow=False), 24)
            if ok:
                for k in range(5):
                    blob(cx + .05 * k + .02, cy + .02, .5 + .085 * k, .07 + .017 * k, mat("white", noise=.03, snow=False), .85, .06, k + i * 7, 2, True)
        box(x + .02, y - .1, 0, .34, .14, .17, mat(m_wall if not ok else "wall2", noise=.08, snow=False))
        box(x - .1, y - .08, .17, .1, .1, .08, mat("slate" if ok else "ruin2"))
        chimney(x + .3, y + .06, .66, .03)
        heap(x - .27, y - .16, .09, "coal")
    elif kind == "lignite":  # odkrywka: tarasy schodzące do czarnego pokładu
        # Dziury w ziemi nie widać na przezroczystym obrazku, więc wyrobisko ma
        # niski wał, a stopnie w środku schodzą z powrotem do poziomu pola.
        steps = [(.47, 0.0, "earth"), (.42, .085, "earth"), (.385, .085, "sand2"), (.36, .06, "sand2"), (.30, .058, "earth"),
                 (.275, .036, "earth"), (.215, .034, "earth2"), (.19, .014, "coal"), (.0, .012, "coal")]
        for (r0, z0, _), (r1, z1, nm) in zip(steps, steps[1:]):
            n = 40
            wob = [1 + .035 * math.sin(3 * a + 1) + .03 * math.sin(5 * a) for a in (math.tau * i / n for i in range(n))]
            ring_ = [(x + r * wob[i] * math.cos(math.tau * i / n), y - .02 + .82 * r * wob[i] * math.sin(math.tau * i / n), z) for r, z in ((r0, z0), (r1, z1)) for i in range(n)]
            add(ring_, [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)], mat(nm if ok else ("ruin2" if nm != "coal" else "coal"), noise=.26, nscale=16, snow=nm != "coal"))
        # Koparka kołowa: wysięgnik z kołem czerpakowym, przeciwwaga, gąsienice.
        body, frame = ("yellow", "white") if ok else ("rust", "ruin")
        ex, ey = x - .03, y + .02
        for k in (-.055, .055):
            box(ex, ey + k, .02, .17, .035, .035, mat("dark", snow=False))
        box(ex, ey, .055, .12, .11, .07, mat(body, snow=False))
        box(ex + .02, ey, .125, .06, .07, .05, mat(frame, snow=False))
        mast = (ex + .01, ey, .36)
        beam((ex - .03, ey, .12), mast, .022, mat(body, snow=False))
        beam((ex + .05, ey, .12), mast, .018, mat(body, snow=False))
        wheel = (ex + .30, ey - .10, .13 if ok else .07)
        tail = (ex - .24, ey + .07, .17)
        for k in (-.018, .018):
            beam((ex + .02, ey + k, .13), (wheel[0], wheel[1] + k, wheel[2]), .02, mat(body, snow=False))
            beam((ex, ey + k, .13), (tail[0], tail[1] + k, tail[2]), .02, mat(body, snow=False))
        if ok:
            beam(mast, wheel, .008, mat("steel2", snow=False))
            beam(mast, tail, .008, mat("steel2", snow=False))
        box(*tail, .06, .07, .05, mat(frame, snow=False))
        o = cyl(0, 0, -.018, .078, .078, .036, mat("steel2" if ok else "rust", snow=False), 18)
        o.matrix_world = Matrix.Translation((wheel[0] + OFFSET[0], wheel[1] + OFFSET[1], wheel[2] + OFFSET[2])) @ Matrix.Rotation(math.pi / 2, 4, "X")
        for k in range(9):
            a = math.tau * k / 9
            box(wheel[0] + .085 * math.cos(a), wheel[1], wheel[2] - .012 + .085 * math.sin(a), .03, .045, .026, mat("red" if ok else "rust", snow=False))
        # Taśmociąg na zewnątrz i chłodnie elektrowni za wyrobiskiem.
        beam((x - .05, y - .10, .05), (x - .36, y - .27, .13), .022, mat("steel" if ok else "rust"))
        for i, cx in enumerate((x - .22, x + .02)):
            prof = [(.095, 0), (.08, .07), (.066, .15), (.062, .21), (.07, .29), (.062, .29), (.055, .2)]
            lathe(cx, y + .43, 0, prof if ok or i else prof[:3] + [(.055, .14)], mat("stone" if ok else "ruin", noise=.1, snow=False), 20)
            for k in range(4 if ok else 0):
                blob(cx + .035 * k + .01, y + .44, .33 + .06 * k, .045 + .012 * k, mat("white", noise=.03, snow=False), .85, .06, k + i * 7, 2, True)
    elif kind == "platform":  # platforma wiertnicza na Bałtyku
        foam = mat("white", noise=.05, snow=False)
        legs = [(x + sx * .21, y + sy * .15) for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
        deck = .24 if ok else .20
        for lx, ly in legs:
            cyl(lx, ly, .0, .058, .05, .006, foam, 14)
            cyl(lx, ly, 0, .026, .026, deck + .16, mat("steel" if ok else "rust", snow=False), 10)
        for (ax, ay), (bx, by) in zip(legs, legs[1:] + legs[:1]):
            beam((ax, ay, .04), (bx, by, deck), .014, mat(metal2, snow=False))
            beam((bx, by, .04), (ax, ay, deck), .014, mat(metal2, snow=False))
        box(x, y, deck, .52, .38, .045, mat("yellow" if ok else "rust"), 0, .004)
        box(x, y, deck + .045, .48, .34, .02, mat("steel2" if ok else "ruin2"))
        top = deck + .065
        box(x - .15, y + .08, top, .15, .13, .13, mat("white" if ok else "ruin"))
        box(x - .15, y + .015, top + .05, .11, .006, .04, mat("glass" if ok else "dark", rough=.2, snow=False))
        cyl(x - .16, y + .07, top + .13, .085, .085, .014, mat("copper_green" if ok else "ruin2"), 8)
        for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
            beam((x + .07 + sx * .075, y + .04 + sy * .075, top), (x + .07 + sx * .018, y + .04 + sy * .018, top + (.46 if ok else .24)), .018, mat("red" if ok else "rust"))
        for z in (.1, .2, .3) if ok else (.1,):
            k = .075 - .057 * z / .46
            for sy in (-1, 1):
                beam((x + .07 - k, y + .04 + sy * k, top + z), (x + .07 + k, y + .04 + sy * k, top + z), .012, mat("white" if ok else "rust", snow=False))
        if ok:
            box(x + .07, y + .04, top + .46, .05, .05, .03, mat("white"))
            beam((x + .22, y - .1, top), (x + .22, y - .1, top + .16), .02, mat("steel"))  # żuraw
            beam((x + .22, y - .1, top + .16), (x + .37, y - .17, top + .28), .014, mat("yellow"))
            beam((x + .24, y + .14, top), (x + .38, y + .2, top + .2), .014, mat("steel"))  # pochodnia
            blob(x + .39, y + .205, top + .235, .032, mat("copper", emit=2.0, snow=False), 1.5, .1, 3)
        for i in range(4):
            cyl(x - .12 + i * .065, y - .12, top, .024, .024, .06, mat(("oil", "water2", "oil", "red")[i] if ok else "rust", rough=.4), 12)
    elif kind == "power_hydro":
        w = "ice" if hexlib_season() == "winter" else "water"
        prism([(x - .4, y + .06), (x + .4, y + .06), (x + .34, y + .28), (x - .34, y + .28)], 0, .2, mat(w, rough=.12, noise=.06, snow=False))
        prism([(x - .3, y - .32), (x + .3, y - .32), (x + .32, y - .04), (x - .32, y - .04)], .01, .035, mat(w, rough=.12, noise=.06, snow=False))
        box(x, y + .02, 0, .86, .09, .26, mat("stone" if ok else "ruin", noise=.1, snow=False), 0, .006)
        for i in range(6):
            bx = x - .35 + i * .14
            box(bx, y - .04, 0, .035, .06, .29, mat("stone2" if ok else "ruin2"))
            if i in (1, 3) and ok:
                box(bx + .07, y - .035, .03, .09, .03, .18, mat("white", noise=.03, snow=False))
        house(x + .3, y - .16, 1.0, 0, "wall" if ok else "ruin", "roof" if ok else "ruin2", chimney=False)
        for k in (-.02, .03):
            beam((x - .32 + k, y - .2, 0), (x - .3, y - .2, .34), .016, mat(metal2))
        beam((x - .38, y - .2, .27), (x - .22, y - .2, .27), .014, mat(metal2))
    elif kind == "power_wind":
        for i, (tx, ty, h) in enumerate(((x - .24, y + .02, .62), (x + .05, y + .2, .78), (x + .28, y - .06, .58))):
            broken = not ok and i != 1
            cyl(tx, ty, 0, .024, .013, h * (.45 if broken else 1), mat("white" if ok else "ruin", noise=.04, snow=False), 10)
            if broken:
                beam((tx + .04, ty - .06, .02), (tx + .3, ty - .1, .02), .02, mat("ruin"))
                continue
            hub = (tx, ty - .03, h)
            blob(*hub, .028, mat("steel"), 1, 0, 0, 2, True)
            for k in range(3 if ok else 2):
                a = .4 + i * .7 + k * math.tau / 3
                e = (hub[0] + .27 * math.cos(a), hub[1] - .01, hub[2] + .27 * math.sin(a))
                m1 = tuple(hub[j] * .3 + e[j] * .7 for j in range(3))
                beam(hub, m1, .034, mat("white" if ok else "ruin", noise=.03, snow=False))
                beam(m1, e, .018, mat("red" if ok else "rust", snow=False))
        box(x - .02, y - .2, .02, .13, .09, .07, mat("steel" if ok else "ruin2"))
    elif kind == "port":
        w = "ice" if hexlib_season() == "winter" else "water"
        prism([(x - .36, y - .32), (x + .36, y - .32), (x + .41, y - .08), (x - .41, y - .08)], .01, .03, mat(w, rough=.12, noise=.06, snow=False))
        for sx in (-.12, .16):  # suwnica
            for sy in (0, .16):
                beam((x + sx, y + sy, 0), (x + sx * .8, y + sy, .48 if ok else .3), .028, mat("yellow" if ok else "rust"))
        if ok:
            box(x + .02, y + .08, .48, .46, .06, .05, mat("yellow"))
            beam((x + .1, y + .08, .48), (x + .1, y + .08, .3), .01, mat("dark"))
        prism([(x - .3, y - .24), (x + .2, y - .24), (x + .3, y - .19), (x + .2, y - .14), (x - .3, y - .14)], .03, .11, mat("red" if ok else "rust", snow=False))
        box(x - .22, y - .19, .11, .09, .07, .1, mat("white" if ok else "ruin", snow=False))
        for i in range(4):
            box(x - .06 + (i % 2) * .1, y - .19, .11 + (i // 2) * .045, .09, .07, .042, mat(("copper", "water2", "yellow", "kam6")[i] if ok else "ruin2", snow=False))
        house(x - .25, y + .16, 1.5, 0, m_wall, "slate" if ok else "ruin2", chimney=False)
    elif kind == "salt":
        headframe(x - .12, y + .08, .5 if ok else .4)
        house(x + .18, y + .14, 1.4, 0, "wall2" if ok else "ruin", "roof" if ok else "ruin2")
        for hx, hy, r in ((.2, -.14, .13), (.02, -.21, .1), (-.26, -.1, .08)):
            heap(x + hx, y + hy, r, "white" if ok else "ruin")
    elif kind == "gas":
        for sx, sy, r in ((-.17, .08, .15), (.13, .12, .15), (-.02, -.13, .11)):
            for a in range(4):
                cyl(x + sx + r * .7 * math.cos(a * 1.57 + .78), y + sy + r * .7 * math.sin(a * 1.57 + .78), 0, .012, .012, r, mat(metal2), 6)
            blob(x + sx, y + sy, r * 1.15, r, mat("white" if ok else "rust", rough=.35, noise=.04 if ok else .3), 1, 0, 0, 3, True)
            cyl(x + sx, y + sy, r * 1.12, r * 1.015, r * 1.015, .02, mat("water" if ok else "ruin2", snow=False), 24)
        beam((x - .36, y - .2, .06), (x + .36, y - .24, .06), .035, mat("yellow" if ok else "rust"))
    elif kind in ("coal", "nickel"):
        headframe(x - .1, y + .06, .5 if ok else .4)
        house(x + .2, y + .12, 1.3, 0, m_wall, "slate" if ok else "ruin2", .16, .24, .16, .08, False)
        ore = "coal" if kind == "coal" else "nickel"
        heap(x + .2, y - .15, .13, ore)
        heap(x + .04, y - .22, .09, ore)
        heap(x - .27, y - .1, .08, ore)
    elif kind == "copper":
        house(x - .05, y + .02, 1.7, 0, m_wall, "slate" if ok else "ruin2", .14, .32, .17, .07, False)
        chimney(x - .22, y + .18, .62)
        chimney(x + .1, y + .2, .72)
        if ok:
            for i in range(3):
                box(x + .24 + (i % 2) * .02, y - .12 + (i // 2) * .0, .02 + i * .035, .13, .06, .035, mat("copper", rough=.3, metal=.6), .1 * i)
        else:
            heap(x + .22, y - .12, .1, "rust")
    elif kind == "oil":
        for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
            beam((x - .08 + sx * .12, y + .06 + sy * .1, 0), (x - .08 + sx * .025, y + .06 + sy * .02, .62 if ok else .42), .024, mat(metal2))
        for z in (.12, .26, .4):
            k = 1 - z / .62 * .8
            for sy in (-1, 1):
                beam((x - .08 - .12 * k, y + .06 + sy * .1 * k, z), (x - .08 + .12 * k, y + .06 + sy * .1 * k, z), .016, mat(metal2))
        if ok:
            box(x - .08, y + .06, .62, .08, .08, .04, mat("red"))
        for i, (bx, by) in enumerate(((.2, .05), (.29, .02), (.24, -.08), (.12, -.18))):
            cyl(x + bx, y + by, .02, .042, .042, .11, mat(("oil", "red", "oil", "water2")[i] if ok else "rust", rough=.4), 12, bevel=.004)
    else:  # factory
        for i in range(3):
            bx = x - .2 + i * .17
            box(bx, y, 0, .17, .26, .16, mat(m_wall, snow=False))
            v = [(bx - .085, y - .13, .16), (bx + .085, y - .13, .16), (bx + .085, y + .13, .16), (bx - .085, y + .13, .16), (bx - .085, y - .13, .26), (bx - .085, y + .13, .26)]
            add(v, [(0, 1, 4), (3, 5, 2), (1, 2, 5, 4), (0, 4, 5, 3), (0, 3, 2, 1)], mat("slate" if ok else "ruin2"))
        chimney(x + .29, y + .12, .55)
        if ok:
            for i in range(3):
                box(x - .2 + i * .17, y - .133, .05, .09, .008, .06, mat("glass", rough=.2, snow=False))


# --- zabytki (nakładki bez wersji zniszczonej) --------------------------------

def landmark(kind):
    before = set(bpy.data.objects)
    x, y = -.22, .26
    if kind == "mine_heritage":
        _industry("salt", 1)
    else:
        cyl(x, y - .02, 0, .43, .43, .02, mat("cobble" if kind != "monument" else "grass", noise=.12), 20)
    if kind == "castle":
        box(x, y + .1, 0, .44, .16, .24, mat("brick", noise=.1, snow=False))
        gable(x, y + .1, .24, .44, .16, .12, mat("roof"))
        for i in range(4):
            box(x - .15 + i * .1, y + .018, .1, .035, .008, .08, mat("dark", snow=False))
        tower(x - .25, y + .08, .13, .42, "brick", "roof", .2)
        tower(x + .25, y + .12, .11, .34, "brick", "roof", .16)
        tower(x + .06, y + .2, .12, .56, "brick", "roof2", .16)
        for x0, y0, x1 in ((-.3, -.2, -.08), (.08, -.2, .3)):
            box(x + (x0 + x1) / 2, y + y0, 0, x1 - x0, .05, .13, mat("brick", snow=False))
            for k in range(3):
                box(x + x0 + .04 + k * .07, y + y0, .13, .03, .05, .03, mat("brick"))
        for tx in (-.31, -.07, .07, .31):
            cyl(x + tx, y - .2, 0, .042, .042, .19, mat("brick", snow=False), 10)
            cyl(x + tx, y - .2, .19, .052, 0, .08, mat("roof"), 10)
    elif kind == "church":
        house(x + .08, y + .06, 1.9, 0, "wall", "copper_green", .15, .22, .14, .1, False)
        tower(x - .18, y + .06, .16, .5, "wall", "copper_green", .3)
        cyl(x - .18, y + .06, .8, .008, .008, .09, mat("gold", metal=.4, snow=False), 6)
        beam((x - .205, y + .06, .86), (x - .155, y + .06, .86), .012, mat("gold", metal=.4, snow=False))
        for i in range(5):
            tree(x - .3 + i * .15, y - .24, .7, i)
    elif kind == "town":
        cols = ["kam1", "kam3", "kam2", "kam4", "kam5", "kam6"]
        for i in range(6):
            tenement(x - .3 + i * .12, y + .2, .115, .2 + .05 * (i % 3), cols[i])
        for i in range(2):
            tenement(x - .34, y + .02 - i * .13, .115, .17, cols[i + 3])
            tenement(x + .34, y + .02 - i * .13, .115, .17, cols[i])
        box(x, y - .04, 0, .2, .16, .2, mat("brick", snow=False))
        gable(x, y - .04, .2, .2, .16, .08, mat("roof"))
        tower(x, y - .02, .1, .44, "brick", "copper_green", .14)
    elif kind == "monument":
        for r, z in ((.24, 0), (.18, .04), (.12, .08)):
            cyl(x, y, z, r, r, .045, mat("stone"), 8)
        box(x, y, .12, .09, .08, .46, mat("stone", noise=.1), .2, .004)
        for i, (sx, sy) in enumerate(((-.3, .06), (-.24, -.16), (.24, -.17), (.31, .05))):
            cyl(x + sx, y + sy, 0, .009, .009, .36, mat("wood", snow=False), 6)
            o = [(x + sx, y + sy, .35), (x + sx + .15, y + sy, .33), (x + sx + .15, y + sy, .24), (x + sx, y + sy, .23)]
            add(o, [(0, 1, 2, 3)], mat("red" if i % 2 else "white", snow=False))
    grow(before, -.22, .14, 1.15)


# --- miasta -------------------------------------------------------------------

def city(name):
    start = set(bpy.data.objects)
    slab("cobble", "earth", noise=.1, nscale=16)
    kams = ["kam1", "kam2", "kam3", "kam4", "kam5", "kam6"]
    rng = random.Random(sum(map(ord, name)))

    def row(x0, x1, y, h0=.16, h1=.26, w=.1, roof="roof"):
        x = x0
        while x < x1:
            tenement(x, y, w * .96, rng.uniform(h0, h1), rng.choice(kams), roof if rng.random() < .75 else "roof2")
            x += w
    # Zabudowa z tyłu i po bokach; środek (rynek) zostaje wolny dla ludzika.
    row(-.42, .45, .68, .14, .22)
    row(-.72, -.4, .3, .15, .24)
    row(.5, .8, .3, .15, .24)
    row(-.8, -.55, -.02, .12, .2)
    row(.62, .85, -.02, .12, .2)
    row(-.62, -.35, -.36, .1, .15)
    row(.42, .68, -.36, .1, .15)
    for i, p in enumerate(((-.36, -.62), (-.18, -.68), (.2, -.68), (.38, -.6), (.72, -.3), (-.74, -.3))):
        tree(*p, .75, i)

    if name == "gdansk":
        for o in set(bpy.data.objects) - start:  # drzewa ustąpią miejsca Motławie
            if o.type == "MESH" and o.data.materials[0].name.endswith(("leaf", "trunk")):
                bpy.data.objects.remove(o)
    before = set(bpy.data.objects)

    if name == "wroclaw":  # katedra na Ostrowie Tumskim: dwie smukłe wieże
        house(0, .42, 1.6, 0, "brick", "roof2", .17, .26, .16, .12, False)
        tower(-.15, .3, .12, .42, "brick", "copper_green", .3)
        tower(.15, .3, .12, .42, "brick", "copper_green", .3)
    elif name == "szczecin":  # Zamek Książąt Pomorskich
        box(0, .44, 0, .5, .14, .22, mat("white", noise=.04, snow=False))
        gable(0, .44, .22, .5, .14, .07, mat("copper_green"))
        for i in range(6):
            cyl(-.22 + i * .088, .37, .22, .02, 0, .06, mat("white"), 4, .78)
            box(-.2 + i * .08, .368, .08, .03, .006, .05, pane(i, .368))
        tower(-.24, .36, .13, .4, "white", "copper_green", .2)
        tower(.26, .4, .1, .3, "white", "copper_green", .16)
    elif name == "warszawa":  # Pałac Kultury i Nauki
        w = "wall2"
        box(0, .42, 0, .46, .24, .12, mat(w, noise=.05, snow=False), 0, .004)
        for sx in (-.2, .2):
            box(sx, .4, 0, .09, .12, .22, mat(w, noise=.05, snow=False), 0, .004)
        box(0, .42, .12, .2, .18, .3, mat(w, noise=.05, snow=False), 0, .004)
        box(0, .42, .42, .13, .12, .14, mat(w, noise=.05, snow=False), 0, .004)
        box(0, .42, .56, .08, .08, .07, mat("stone"), 0, .004)
        cyl(0, .42, .63, .035, 0, .2, mat("gold", rough=.35, metal=.5, snow=False), 8)
        for lx in range(-3, 4):
            box(lx * .026, .327, .16, .01, .006, .24, pane(lx, .327))
    elif name == "krakow":  # Kościół Mariacki: dwie nierówne wieże
        house(0, .44, 1.6, 0, "brick", "roof2", .17, .24, .16, .13, False)
        tower(-.13, .3, .13, .5, "brick", "slate", .26)
        cyl(-.13, .3, .57, .06, .06, .02, mat("gold", rough=.3, metal=.6, snow=False), 8)
        tower(.13, .3, .12, .38, "brick", "slate", .13)
    elif name == "gdansk":  # Żuraw nad Motławą
        for sx in (-.1, .1):
            cyl(sx, .36, 0, .085, .08, .3, mat("brick", noise=.1, snow=False), 12)
        box(0, .36, .12, .16, .16, .36, mat("wood2", noise=.2, snow=False))
        box(0, .3, .36, .2, .24, .14, mat("wood2", noise=.2, snow=False))
        gable(0, .3, .5, .24, .2, .13, mat("roof2"), math.pi / 2)
        tower(.34, .46, .13, .42, "brick", "copper_green", .3)
    elif name == "poznan":  # renesansowy ratusz z wieżą i koziołkami
        box(0, .42, 0, .34, .2, .25, mat("wall", noise=.05, snow=False))
        for i in range(4):
            box(-.12 + i * .08, .317, .03, .045, .008, .07, mat("brick", snow=False))
            box(-.12 + i * .08, .317, .14, .045, .008, .06, pane(i, .317))
        for i in range(3):
            cyl(-.13 + i * .13, .35, .25, .035, 0, .1, mat("copper_green"), 6)
        tower(0, .46, .12, .5, "wall", "copper_green", .28, 8)

    # Charakterystyczna budowla ma dominować nad miastem - powiększamy ją.
    grow(before, 0, .34, 1.45)
    if name == "gdansk":
        pond(0, -.68, .62, .15, 9)
        for bx, by in ((-.25, -.64), (.22, -.7)):
            box(bx, by, .02, .17, .06, .035, mat("wood2"))
            beam((bx, by, .04), (bx, by, .2), .012, mat("wood"))
            add([(bx, by, .07), (bx + .08, by, .07), (bx, by, .19)], [(0, 1, 2)][:1], mat("white", snow=False))


def with_ground(fn):
    import hexlib
    hexlib.GROUND = True
    fn()
    hexlib.GROUND = False


CITIES = ("wroclaw", "szczecin", "warszawa", "krakow", "gdansk", "poznan")
PLANTED_MODELS = ("protected", "park_", "city_")
PROPS = dict(pine=4, leaf=3, blossom=2, bush=2, stump=1, log=1, hay=1, pond=3, hill=2, ridge=5, crag=3)


def planted_trees(planted):
    """Drzewa zapisane przez hexlib.PLANTED jako [sprite, x, y, skala] w układzie
    gry (y w dół). Wariant dobierany po kolei, skala wyrównuje jego wielkość."""
    out = []
    for i, (kind, x, y, s) in enumerate(planted):
        v = (i * 7 + 3) % len(TREE_SIZES[kind])
        out.append(["%s%d" % (kind, v), round(x, 3), round(-y, 3), round(s / TREE_SIZES[kind][v], 3)])
    return out


def catalogue():
    """nazwa -> (sezon, funkcja budująca)."""
    c = {}
    for s in SEASONS:
        for kind, count in PROPS.items():
            for v in range(count):
                c["%s%d_%s" % (kind, v, s)] = (s, lambda kind=kind, v=v: prop(kind, v))
        for v in range(3):
            c["protected%d_%s" % (v, s)] = (s, lambda v=v: protected(v))
        for k in ("rocks", "wetland", "dunes", "lake"):
            c["park_%s_%s" % (k, s)] = (s, lambda k=k: park(k))
        for n in CITIES:
            c["city_%s_%s" % (n, s)] = (s, lambda n=n: city(n))
        for v in range(3):
            for ok in (0, 1):
                c["farm%d_%s_%s" % (v, "ok" if ok else "bad", s)] = (s, lambda v=v, ok=ok: (shadow_plane(), farm(v, ok)))
    for s in ("summer", "winter"):
        for v in range(5):
            c["peak%d_%s" % (v, s)] = (s, lambda v=v: prop("peak", v))
        for k in ("gas", "coal", "lignite", "platform", "nickel", "copper", "oil", "factory", "power_coal", "power_hydro", "power_wind", "port", "salt"):
            for ok in (0, 1):
                c["ind_%s_%s_%s" % (k, "ok" if ok else "bad", s)] = (s, lambda k=k, ok=ok: (shadow_plane(), industry(k, ok)))
        for k in ("castle", "church", "town", "monument", "mine_heritage"):
            c["mark_%s_%s" % (k, s)] = (s, lambda k=k: (shadow_plane(), landmark(k)))
    for side, sign in (("left", -1), ("right", 1)):
        c["sheep_stand_" + side] = ("summer", lambda sign=sign: sheep(sign, False))
        c["sheep_graze_" + side] = ("summer", lambda sign=sign: sheep(sign, True))
    c["sheep_shadow"] = ("summer", lambda: sheep(1, False, True))
    for kind in ("yacht", "cutter", "cargo"):
        for i in range(HEADINGS):
            c["ship_%s_%d" % (kind, i)] = ("summer", lambda kind=kind, i=i: ship(kind, i))
    for n in CITIES:  # karty miast na ekranie startowym - z własną podstawą
        c["card_%s" % n] = ("summer", lambda n=n: with_ground(lambda: city(n)))
    return c
