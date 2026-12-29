"""Ikony surowców, pionek ludzika i odznaki. Użycie: python render_props.py KATALOG [regex]"""
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import hexlib
from hexlib import *

out = sys.argv[1]
pat = re.compile(sys.argv[2] if len(sys.argv) > 2 else ".")
os.makedirs(out, exist_ok=True)


def flat(c, rough=.5, metal=0.0, emit=0.0):
    FIXED["_" + c] = c
    return mat("_" + c, rough=rough, metal=metal, noise=.06, snow=False, emit=emit)


def ingot(x, y, z, c, rot=0.0, metal=.55):
    a, b = .30, .15
    lo = [rot2(px * a, py * b, rot) for px, py in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    hi = [rot2(px * a * .82, py * b * .66, rot) for px, py in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    v = [(x + p[0], y + p[1], z) for p in lo] + [(x + p[0], y + p[1], z + .2) for p in hi]
    add(v, [(3, 2, 1, 0), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)], flat(c, .3, metal), .025, segments=3)


def log(x, y, z, l=.95, r=.17, rot=0.25):
    p = Matrix.Translation((x, y, z)) @ Matrix.Rotation(rot, 4, "Z") @ Matrix.Rotation(math.pi / 2, 4, "X")
    o = cyl(0, 0, -l / 2, r, r, l, flat("7a4a28", .9), 14, bevel=.015)
    o.matrix_world = p
    for rr, c, d in ((r * .86, "e9c088", .012), (r * .55, "c99558", .016), (r * .42, "e9c088", .02)):
        o = cyl(0, 0, 0, rr, rr, .01, flat(c, .9), 14)
        o.matrix_world = p @ Matrix.Translation((0, 0, l / 2 + d - .008))


def wood():
    log(-.2, 0, .17)
    log(.2, 0, .17)
    log(0, 0, .48)


def food():
    for i in range(9):
        a = (i - 4) * .13
        top = (math.sin(a) * .95, .03 * (i % 3), .15 + math.cos(a) * .78)
        beam((math.sin(a) * -.2, 0, -.25), top, .035, flat("d9a53a", .8))
        d = Vector(top).normalized()
        for k in range(5):
            for s in (-1, 1):
                c = Vector(top) + Vector((math.sin(a), 0, math.cos(a))) * (k * .085 - .12) + Vector((math.cos(a) * s * .055, -.02, -math.sin(a) * s * .055))
                o = blob(0, 0, 0, .055, flat("f0bd3e", .6), 1.7, .02, k, 2, True)
                o.matrix_world = Matrix.Translation(c) @ Matrix.Rotation(a + s * .35, 4, "Y")
    o = cyl(0, 0, -.045, .17, .17, .11, flat("c8452f", .6), 16, bevel=.01)
    o.location.z = .06


def copper():
    ingot(-.2, .18, 0, "d9773f", .15)
    ingot(.28, -.1, 0, "e08a4d", .15)
    ingot(.02, .06, .2, "ec9c5c", .15)


def nickel():
    ingot(-.2, .18, 0, "9db8a8", .15)
    ingot(.28, -.1, 0, "b3cabb", .15)
    ingot(.02, .06, .2, "cfe0d4", .15)


def coal():
    for i, (x, y, z, r) in enumerate(((-.3, .05, .2, .27), (.28, .1, .22, .29), (.02, -.2, .18, .25), (0, .12, .5, .25))):
        blob(x, y, z, r, flat(("2b2c33", "383a43", "23242a", "444754")[i], .35), .9, .2, i * 3 + 1, 1)


def gas():
    prof = [(.02, 0), (.24, .06), (.36, .2), (.38, .34), (.31, .52), (.19, .7), (.09, .88), (.02, 1.02)]
    o = lathe(0, 0, 0, prof, flat("3f9be0", .3, 0, .35), 24)
    o.scale = (1, .6, 1)
    o = lathe(0, 0, 0, [(r * .62, h * .62 + .05) for r, h in prof], flat("9adcff", .3, 0, .7), 24)
    o.scale = (1, .6, 1)
    o.location = (.02, -.16, 0)
    o = lathe(0, 0, 0, [(r * .3, h * .32 + .07) for r, h in prof], flat("f4fdff", .3, 0, 1.0), 20)
    o.scale = (1, .6, 1)
    o.location = (.02, -.25, 0)
    for s, h in ((-1, .55), (1, .45)):
        o = lathe(0, 0, 0, [(r * .5, hh * h) for r, hh in prof], flat("3f9be0", .3, 0, .35), 20)
        o.location = (s * .3, .02, .12)
        o.scale = (1, .6, 1)


def oil():
    m, m2 = flat("2f3a4a", .35, .2), flat("46566c", .3, .3)
    cyl(0, 0, 0, .36, .36, .86, m, 28, bevel=.02, smooth=False)
    for z in (.0, .27, .54, .82):
        cyl(0, 0, z, .385, .385, .05, m2, 28, bevel=.012)
    cyl(.14, .06, .86, .06, .06, .03, m2, 12)
    d = [(.005, .24), (.05, .17), (.09, .08), (.1, 0), (.08, -.07), (.03, -.1), (.005, -.105)]
    o = lathe(0, 0, 0, d[::-1], flat("f2b632", .3), 20)
    o.scale = (1.2, .3, 1.2)
    o.location = (0, -.385, .42)


def coin_disc(x, y, z, r=.36, h=.1):
    cyl(x, y, z, r, r, h, flat("eab02c", .3, .55), 28, bevel=.02)
    cyl(x, y, z + h - .01, r * .76, r * .76, .02, flat("f9d25a", .3, .45), 28)


def money():
    for i in range(4):
        coin_disc(-.17 + .02 * (i % 2), .1, i * .11)
    for i in range(2):
        coin_disc(.3 - .03 * i, -.18, i * .11)


def star(r0=.52, r1=.23, d=.16, c="f7bf32"):
    v = []
    for i in range(10):
        r = r0 if i % 2 == 0 else r1
        a = math.pi / 2 + i * math.pi / 5
        v.append((r * math.cos(a), 0, .5 + r * math.sin(a)))
    v += [(0, -d, .5), (0, d, .5)]
    f = [(i, (i + 1) % 10, 10) for i in range(10)] + [((i + 1) % 10, i, 11) for i in range(10)]
    add(v, f, flat(c, .3, .0, .25), .012)


def prestige():
    star()


def meeple():
    """Klasyczny pionek z planszówki. Biały - gra barwi go kolorem gracza."""
    pts = [(0, 1.0), (.1, .985), (.17, .93), (.195, .85), (.18, .77), (.15, .72), (.24, .68), (.42, .6), (.5, .53), (.5, .44),
           (.44, .39), (.28, .4), (.23, .38), (.25, .3), (.34, .14), (.4, .04), (.37, 0), (.14, 0), (.07, .13), (0, .17)]
    full = pts + [(-x, z) for x, z in reversed(pts[1:-1])]
    n = len(full)
    v = [(x, -.15, z) for x, z in full] + [(x, .15, z) for x, z in full]
    f = [tuple(range(n)), tuple(range(2 * n - 1, n - 1, -1))] + [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)]
    add(v, f, flat("f2efe8", .38), .02, segments=3)


ITEMS = {f.__name__: f for f in (wood, food, copper, nickel, coal, gas, oil, money, prestige, meeple)}
sc = hexlib.setup(samples=64, sun_energy=3.4, sky=1.0, threads=2)
for name, fn in ITEMS.items():
    if not pat.search(name):
        continue
    hexlib.clear()
    fn()
    # Zapas miejsca wokół - pack.py i tak przycina do zawartości.
    elev = 20 if name == "meeple" else (8 if name in ("food", "gas", "prestige") else 32)
    hexlib.camera(288, 288, 150, 200, math.radians(elev))
    sc.render.filepath = os.path.join(out, name + ".png")
    bpy.ops.render.render(write_still=True)
