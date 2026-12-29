"""Tekstury paneli interfejsu (9-slice): drewno i pergamin.
Użycie: python make_ui.py KATALOG_PROJEKTU
Środek każdej tekstury jest bezszwowy, więc StyleBoxTexture może go kafelkować."""
import os
import sys

import numpy as np
from PIL import Image

out = sys.argv[1] + "/assets/ui"
os.makedirs(out, exist_ok=True)
M, C = 28, 256
N = C + 2 * M


def c(h):
    return np.array([int(h[i:i + 2], 16) for i in (0, 2, 4)], float)


def periodic_noise(w, h, fx, fy, seed, octaves=4):
    """Szum okresowy: suma sinusów o całkowitej liczbie okresów na kafelek."""
    rng = np.random.default_rng(seed)
    y, x = np.mgrid[0:h, 0:w]
    z = np.zeros((h, w))
    for o in range(octaves):
        for _ in range(10):
            kx = rng.integers(0, max(1, fx * 2 ** o) + 1)
            ky = rng.integers(1, max(1, fy * 2 ** o) + 1) * rng.choice((-1, 1))
            z += np.sin(2 * np.pi * (kx * x / w + ky * y / h) + rng.random() * 7) / 2 ** o
    return (z - z.mean()) / z.std()


def rounded(n, inset, r):
    """Odległość ze znakiem do zaokrąglonego kwadratu (ujemna w środku)."""
    y, x = np.mgrid[0:n, 0:n] + .5
    h = n / 2 - inset
    qx, qy = abs(x - n / 2) - h + r, abs(y - n / 2) - h + r
    return np.hypot(np.maximum(qx, 0), np.maximum(qy, 0)) + np.minimum(np.maximum(qx, qy), 0) - r


def over(img, col, a):
    a = np.clip(a, 0, 1)[..., None]
    return img * (1 - a) + col * a


def wood(base, dark, light, seed, planks=2):
    g = periodic_noise(C, C, 1, 26, seed)
    fine = periodic_noise(C, C, 3, 90, seed + 1, 2)
    y = np.mgrid[0:C, 0:C][0]
    img = np.broadcast_to(c(base), (C, C, 3)).copy()
    img = over(img, c(dark), np.clip(g, 0, 2) * .22 + np.clip(fine, 0, 2) * .10)
    img = over(img, c(light), np.clip(-g, 0, 2) * .13)
    if planks:
        p = C // planks
        tone = np.array([.0, .10, .04, .13])[(y // p) % 4]
        img = over(img, c(dark), tone)
        img = over(img, c(dark) * .55, np.exp(-((y % p) / 1.3) ** 2) * .85)
        img = over(img, c(light), np.exp(-(((y % p) - 3) / 1.2) ** 2) * .28)
    return np.tile(img, (3, 3, 1))[C - M:2 * C + M, C - M:2 * C + M]


def frame(center, alpha_shape, rings):
    img = center.copy()
    for d, col, a in rings:
        img = over(img, c(col), a(d))
    out_a = np.clip(.5 - alpha_shape, 0, 1)
    return np.dstack([np.clip(img, 0, 255), out_a * 255]).astype("uint8")


y, x = np.mgrid[0:N, 0:N] / N
light_dir = np.clip((1 - (x + y)), -1, 1)       # światło z lewej-góry
outer = rounded(N, 1, 17)


def band(lo, hi):
    return lambda d: np.clip(d - lo + .5, 0, 1) * np.clip(hi - d + .5, 0, 1)


def panel(center, rim, rim_hi, rim_lo, gold, name, inner_shadow=.42):
    d = -outer
    rings = [
        (d, "120a05", lambda d: np.exp(-np.maximum(d - 11, 0) / 9) * inner_shadow),
        (d, rim, band(0, 10)),
        (d, rim_hi, lambda d: band(3, 5)(d) * np.clip(light_dir + .35, 0, 1) * .9),
        (d, rim_lo, lambda d: band(7, 10)(d) * np.clip(.35 - light_dir, 0, 1) * .8),
        (d, "1b0f07", band(0, 3)),
        (d, gold, lambda d: band(10, 11.6)(d) * .9),
        (d, "1b0f07", lambda d: band(11.6, 13)(d) * .55),
    ]
    Image.fromarray(frame(center, outer, rings)).save("%s/%s.png" % (out, name), optimize=True)


panel(wood("553722", "2c1a0e", "8a6038", 3), "7a4e2b", "c08a52", "3a2212", "d8a748", "panel_wood")
panel(wood("402817", "1f1209", "6d4826", 9), "5f3b20", "a06f40", "2a180c", "d8a748", "panel_wood_dark")

paper = np.broadcast_to(c("f0dcb4"), (C, C, 3)).copy()
paper = over(paper, c("c89f62"), np.clip(periodic_noise(C, C, 3, 3, 5), 0, 2) * .13)
paper = over(paper, c("fff6df"), np.clip(periodic_noise(C, C, 4, 4, 6), 0, 2) * .16)
paper = over(paper, c("a87c45"), np.clip(periodic_noise(C, C, 40, 40, 7, 2) - 1.4, 0, 2) * .16)
paper = np.tile(paper, (3, 3, 1))[C - M:2 * C + M, C - M:2 * C + M]
panel(paper, "7a4e2b", "c08a52", "3a2212", "8d5f2f", "panel_paper", .20)

# Deski bez ramki - górny pasek (listwa na dole) i panel boczny (z lewej).
W = 256
bar = wood("4a2f1c", "24150b", "7c5430", 21, 2)[M:M + C, M:M + C]
side = wood("4a2f1c", "24150b", "7c5430", 33, 2)[M:M + C, M:M + C].transpose(1, 0, 2)
EDGE = [("6a4326", 1.), ("a87242", 1.), ("7a4e2b", 1.), ("7a4e2b", 1.), ("4a2c16", 1.), ("d8a748", 1.), ("120a05", 1.), ("120a05", 1.)]
for k, (col, a) in enumerate(EDGE):
    bar[W - 8 + k] = c(col)
    side[:, 7 - k] = c(col)
for name, img in (("wood_bar", bar), ("wood_side", side)):
    Image.fromarray(np.clip(img, 0, 255).astype("uint8")).save("%s/%s.png" % (out, name), optimize=True)


def button(name, base, n=(48, 48), r=12.):
    """Przycisk 9-slice: ciemny obrys, światło u góry, gruba dolna krawędź
    ("klocek"); wersja _down jest wciśnięta. Rysowane 4x większe i zmniejszane."""
    k = 4
    w, h = n[0] * k, n[1] * k
    yy, xx = np.mgrid[0:h, 0:w] + .5

    def sd(x0, y0, x1, y1, rad):
        hx, hy = (x1 - x0) / 2, (y1 - y0) / 2
        qx, qy = abs(xx / k - (x0 + x1) / 2) - hx + rad, abs(yy / k - (y0 + y1) / 2) - hy + rad
        return (np.hypot(np.maximum(qx, 0), np.maximum(qy, 0)) + np.minimum(np.maximum(qx, qy), 0) - rad) * k

    b = c(base)
    for state, top, lip in (("", 0, 6), ("_down", 3, 3)):
        full = sd(.5, top + .5, n[0] - .5, n[1] - .5, r)
        body = sd(2.5, top + 2.5, n[0] - 2.5, n[1] - 2.5, r - 2)
        face = sd(2.5, top + 2.5, n[0] - 2.5, n[1] - 1.5 - lip, r - 2)
        t = np.clip((yy / k - top) / (n[1] - top - lip), 0, 1)
        img = np.broadcast_to(c("1b0f07"), (h, w, 3)).copy()
        img = over(img, b * .56, .5 - body)
        grad = (b * 1.10)[None, None] * (1 - t[..., None]) + (b * .90)[None, None] * t[..., None]
        if state:
            grad = grad * .88
        img = over(img, np.clip(grad, 0, 255), .5 - face)
        rim = np.clip(.5 - face, 0, 1) * np.clip(face + 1.5 * k, 0, 1)
        img = over(img, np.array([255., 246, 220]), rim * np.clip(1 - t * 2.2, 0, 1) * (.15 if state else .55))
        png = np.dstack([np.clip(img, 0, 255), np.clip(.5 - full, 0, 1) * 255]).astype("uint8")
        Image.fromarray(png).resize(n, Image.LANCZOS).save("%s/%s%s.png" % (out, name, state), optimize=True)


for name, base in (("button_wood", "9a673a"), ("button_green", "79b13c"), ("button_red", "d9503a"), ("button_gold", "f0b93a"), ("button_paper", "dcb981")):
    button(name, base)
for name, base in (("round_wood", "9a673a"), ("round_red", "d9503a"), ("round_gold", "f0b93a")):
    button(name, base, (44, 46), 20.)
