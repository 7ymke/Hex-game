"""Pionek ludzika. Użycie: python render_props.py KATALOG [regex]
(Ikony surowców są rysowane - patrz draw_icons.py.)"""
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


def meeple():
    """Klasyczny pionek z planszówki. Biały - gra barwi go kolorem gracza."""
    pts = [(0, 1.0), (.1, .985), (.17, .93), (.195, .85), (.18, .77), (.15, .72), (.24, .68), (.42, .6), (.5, .53), (.5, .44),
           (.44, .39), (.28, .4), (.23, .38), (.25, .3), (.34, .14), (.4, .04), (.37, 0), (.14, 0), (.07, .13), (0, .17)]
    full = pts + [(-x, z) for x, z in reversed(pts[1:-1])]
    n = len(full)
    v = [(x, -.15, z) for x, z in full] + [(x, .15, z) for x, z in full]
    f = [tuple(range(n)), tuple(range(2 * n - 1, n - 1, -1))] + [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)]
    add(v, f, flat("f2efe8", .38), .02, segments=3)


ITEMS = {f.__name__: f for f in (meeple,)}
sc = hexlib.setup(samples=64, sun_energy=3.4, sky=1.0, threads=2)
for name, fn in ITEMS.items():
    if not pat.search(name):
        continue
    hexlib.clear()
    fn()
    # Zapas miejsca wokół - pack.py i tak przycina do zawartości.
    hexlib.camera(288, 288, 150, 200, math.radians(20))
    sc.render.filepath = os.path.join(out, name + ".png")
    bpy.ops.render.render(write_still=True)
