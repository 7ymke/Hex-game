"""Kafelki mapy. Każda funkcja buduje scenę 3D jednego kafelka/nakładki."""
from hexlib import *


def parcels(cuts, angle, crops, h=0.018):
    """Dzieli heks na równoległe działki (charakterystyczne dla polskiej wsi)."""
    nx, ny = math.cos(angle), math.sin(angle)
    edges = [-2.0] + list(cuts) + [2.0]
    inner = hexpoly(TILE_R - 0.055)
    for i, crop in enumerate(crops):
        p = clip(clip(inner, nx, ny, edges[i + 1] - 0.012), -nx, -ny, -edges[i] - 0.012)
        if len(p) < 3 or crop is None:
            continue
        striped = crop.startswith("crop")
        prism(p, -0.01, h + (0.012 if crop in ("crop_a", "crop_b") else 0.0),
              mat(crop, stripes=(-angle if striped else None), noise=0.12), 0.006)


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


def field(v):
    s = hexlib_season()
    slab("grass")
    rng = random.Random(100 + v)
    if v == 0:
        parcels([-.45, -.05, .4], 0.25, ["crop_a", "crop_d", "crop_c", "crop_b"])
        for i in range(4):
            tree(.52 + i * .03, .52 - i * .28, .85, i)
    elif v == 1:
        parcels([-.2, .35], 1.2, ["crop_b", "crop_a", "grass2"])
        for i, p in enumerate(((-.1, .62), (.12, .64), (.36, .56), (.6, .3))):
            tree(*p, .95, i + 5)
    elif v == 2:
        parcels([.05], 2.2, ["crop_a", "grass2"])
        for x, y in ((.35, -.2), (.52, .05), (.16, -.45), (-.1, -.6), (.42, -.45)):
            cyl(x, y, .03, .055, .055, .075, mat("hay", nscale=22), 12, bevel=.006)
    elif v == 3:
        parcels([-.3, .3], 0.0, ["crop_d", "grass2", "crop_d"])
        for ix in range(3):
            for iy in range(4):
                tree(.38 + ix * .16 - (iy % 2) * .03, .42 - iy * .24, .62, ix * 7 + iy, "leaf2")
    elif v == 4:
        parcels([-.35, .15], 2.6, ["crop_c", "crop_a", "crop_d"])
        pond(.36, -.34, .2, .14, 4)
        bush(.6, -.2, 1, 3)
        bush(.17, -.55, 1.1, 4)
        tree(.62, -.1, .8, 8)
    elif v == 5:
        parcels([-.35, .2], 0.5, ["crop_b", "crop_c", "crop_a"])
        road([(-.86, -.12), (-.3, -.08), (.2, -.3), (.62, -.55)])
        for i, p in enumerate(((.3, -.12), (.48, -.24), (-.6, -.3))):
            tree(*p, .8, i + 20)
    elif v == 6:
        parcels([.3], 1.9, ["grass2", "crop_a"])
        for i, p in enumerate(scatter(rng, 9, .15, lambda x, y: x > .25 and y < .35)):
            (pine if i % 3 else tree)(*p, .85, i + 30)
    elif v == 7:
        parcels([-.5, -.2, .1, .42], 1.0, ["crop_a", "crop_c", "crop_b", "crop_d", "crop_a"])
        for i, p in enumerate(((.7, .1), (.66, -.12))):
            bush(*p, 1.2, i)
    elif v == 8:
        parcels([-.1], 0.8, ["grass", "grass2"])
        for a, b in (((.05, .5), (.7, .28)), ((.7, .28), (.6, -.45)), ((.6, -.45), (-.05, -.6))):
            n = 5
            for i in range(n + 1):
                x, y = a[0] + (b[0] - a[0]) * i / n, a[1] + (b[1] - a[1]) * i / n
                box(x, y, 0, .018, .018, .08, mat("wood"))
            beam((*a, .055), (*b, .055), .014, mat("wood"))
        if s != "winter":
            for i, (x, y) in enumerate(((.3, .2), (.42, -.1), (.2, -.3), (.48, -.32), (.05, -.45))):
                blob(x, y, .05, .045, mat("sheep", noise=.05), .8, .1, i)
                blob(x - .045, y - .01, .062, .02, mat("dark"), 1, .0, i)
    elif v == 9:
        parcels([-.25, .25], 1.57, ["crop_d", "crop_a", "crop_b"])
        for i in range(5):
            cyl(.75 - i * .14, -.44 - (i % 2) * .02, 0, .02, .02, .06, mat("trunk", snow=False), 6)
            blob(.75 - i * .14, -.44 - (i % 2) * .02, .17, .06, mat("leaf", noise=.2), 2.0, .1, i)


def forest(density):
    """density: 2 = pełny las, 1 = przerzedzony, 0 = wyrąb."""
    slab("grass2")
    rng = random.Random(7)
    n = {2: 44, 1: 18, 0: 5}[density]
    pts = scatter(rng, 44, .155, lambda x, y: x * x + (y + .05) ** 2 > .035)
    keep = set(rng.sample(range(len(pts)), min(n, len(pts))))
    for i, p in enumerate(pts):
        if i in keep:
            if i % 4 == 0:
                tree(*p, rng.uniform(1.0, 1.25), i)
            else:
                pine(*p, rng.uniform(.95, 1.3), i)
        elif i % 2 == 0:
            cyl(*p, 0, .03, .026, .045, mat("wood", snow=False), 8)
    if density < 2:
        for i, (x, y) in enumerate(((.35, -.35), (.42, -.42)) if density else ((.35, -.35), (.42, -.42), (-.4, -.3), (.1, .4))):
            beam((x - .14, y, .04 + .0 * i), (x + .14, y + .05, .04), .055, mat("wood"))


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


def mountain(v):
    slab("stone2", "stone2")
    rng = random.Random(v)
    for x, y, r, h in (((-.2, .2, .5, .75), (.35, .12, .4, .55), (0, -.3, .38, .36), (-.55, -.05, .28, .3)) if v == 0 else ((.15, .2, .52, .8), (-.4, .12, .38, .5), (.4, -.28, .33, .35))):
        o = cyl(x, y, -.01, r, .02, h, mat("stone", noise=.2), 9, rng.random() * 3)
        cyl(x, y, h * .66, r * .36, 0, h * .36, mat("white", noise=.03), 9, rng.random())
    for i, p in enumerate(((-.5, -.42), (-.3, -.55), (.62, -.05), (.1, -.62))):
        pine(*p, .8, i)


def water():
    prism(hexpoly(), -SLAB, -.05, mat("water2", rough=.15, noise=.1, snow=False), .02)
    for i in range(5):
        y = .5 - i * .25
        x = (-.2, .25, -.35, .1, -.1)[i]
        box(x, y, -.05, .3, .02, .008, mat("white", snow=False))


def unknown():
    slab("stone", "stone2")


# --- parki narodowe (każdy rodzaj krajobrazu ma własny kafelek) ---------------

def peak(x, y, r, h, seed, snow=True, rock="stone"):
    rng = random.Random(seed)
    cyl(x, y, -.01, r, .02, h, mat(rock, noise=.22), 8, rng.random() * 3)
    cyl(x - r * .45, y - r * .3, -.01, r * .55, .02, h * .55, mat(rock, noise=.22), 7, rng.random() * 3)
    if snow:
        cyl(x, y, h * .64, r * .385, 0, h * .37, mat("white", noise=.03), 8, rng.random() * 3)


def park(kind):
    winter = hexlib_season() == "winter"
    rng = random.Random(sum(map(ord, kind)))
    if kind == "peak":  # Tatry, Karkonosze, Babia Góra
        slab("grass2", "stone2")
        for i, (x, y, r, h) in enumerate(((-.28, .3, .44, .82), (.26, .34, .46, .98), (.6, .02, .26, .45), (-.64, .02, .24, .4))):
            peak(x, y, r, h, i)
        pond(.05, -.32, .2, .11, 4)
        for i, p in enumerate(scatter(rng, 15, .14, lambda x, y: y < -.12 and ((x - .05) / .3) ** 2 + ((y + .32) / .2) ** 2 > 1)):
            pine(*p, .85, i)
    elif kind == "hills":  # Bieszczady, Gorce, Beskid Niski, Góry Świętokrzyskie
        slab("grass2")
        for i, (x, y, r) in enumerate(((-.36, .3, .4), (.32, .34, .44), (.02, .06, .34), (.58, -.02, .26))):
            blob(x, y, -.05, r, mat("grass", noise=.2), .85, .05, i, 3, True)
        for i, p in enumerate(scatter(rng, 26, .13, lambda x, y: y < .12 and y < .3 - abs(x - .02) or y < -.2)):
            (tree if i % 3 else pine)(*p, .95, i)
    elif kind == "rocks":  # Góry Stołowe, Ojców, Pieniny - ostańce skalne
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
        sea = clip(hexpoly(), 0, -1, -.4)
        prism(sea, 0, .012, mat("ice" if winter else "water", rough=.15, noise=.08, snow=False))
        for i in range(4):
            box((-.3, .02, .3, .1)[i], (.46, .6, .5, .74)[i], .012, .2, .018, .006, mat("white", snow=False))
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
            box(-.2 + i * .08, .368, .08, .03, .006, .05, mat("slate", snow=False))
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
            box(lx * .026, .327, .16, .01, .006, .24, mat("slate", snow=False))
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
            box(-.12 + i * .08, .317, .14, .045, .008, .06, mat("slate", snow=False))
        for i in range(3):
            cyl(-.13 + i * .13, .35, .25, .035, 0, .1, mat("copper_green"), 6)
        tower(0, .46, .12, .5, "wall", "copper_green", .28, 8)

    # Charakterystyczna budowla ma dominować nad miastem - powiększamy ją.
    grow(before, 0, .34, 1.45)
    if name == "gdansk":
        prism(clip(hexpoly(TILE_R - .03), 0, 1, -.5), .0, .014, mat("ice" if hexlib_season() == "winter" else "water", rough=.12, noise=.06, snow=False))
        for bx, by in ((-.25, -.64), (.22, -.7)):
            box(bx, by, .01, .17, .06, .035, mat("wood2"))
            beam((bx, by, .04), (bx, by, .2), .012, mat("wood"))
            add([(bx, by, .07), (bx + .08, by, .07), (bx, by, .19)], [(0, 1, 2)][:1], mat("white", snow=False))


def catcher():
    o = prism(hexpoly(), -.02, 0.0, mat("white", snow=False))
    o.is_shadow_catcher = True


def catalogue():
    """nazwa -> (sezon, funkcja budująca, czy to nakładka)."""
    c = {}
    for s in SEASONS:
        for v in range(10):
            c["field%d_%s" % (v, s)] = (s, lambda v=v: field(v), False)
        for d in range(3):
            c["forest%d_%s" % (d, s)] = (s, lambda d=d: forest(d), False)
        for v in range(3):
            c["protected%d_%s" % (v, s)] = (s, lambda v=v: protected(v), False)
        for n in ("wroclaw", "szczecin", "warszawa", "krakow", "gdansk", "poznan"):
            c["city_%s_%s" % (n, s)] = (s, lambda n=n: city(n), False)
        for v in range(3):
            for ok in (0, 1):
                c["farm%d_%s_%s" % (v, "ok" if ok else "bad", s)] = (s, lambda v=v, ok=ok: farm(v, ok), True)
    for s in ("summer", "winter"):
        for k in ("gas", "coal", "nickel", "copper", "oil", "factory"):
            for ok in (0, 1):
                c["ind_%s_%s_%s" % (k, "ok" if ok else "bad", s)] = (s, lambda k=k, ok=ok: industry(k, ok), True)
        c["mountain0_%s" % s] = (s, lambda: mountain(0), False)
        c["water0_%s" % s] = (s, lambda: water(), False)
        c["unknown0_%s" % s] = (s, lambda: unknown(), False)
    for s in SEASONS:
        for k in ("peak", "hills", "rocks", "wetland", "dunes", "lake"):
            c["park_%s_%s" % (k, s)] = (s, lambda k=k: park(k), False)
    for s in ("summer", "winter"):
        for k in ("power_coal", "power_hydro", "power_wind", "port", "salt"):
            for ok in (0, 1):
                c["ind_%s_%s_%s" % (k, "ok" if ok else "bad", s)] = (s, lambda k=k, ok=ok: industry(k, ok), True)
        for k in ("castle", "church", "town", "monument", "mine_heritage"):
            c["mark_%s_%s" % (k, s)] = (s, lambda k=k: landmark(k), True)
    return c
