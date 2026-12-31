"""Odczytuje z map szkolnych prawdziwą geografię Polski: krainy, jeziora, rzeki.

Użycie: python trace_regions.py MEZOREGIONY.png MAKROREGIONY.png KATALOG_PROJEKTU
Obie mapy pochodzą ze strony https://zpe.gov.pl/a/geograficzne-regiony-polski/DNzkO3hMa
(Wydawnictwo Edukacyjne Wiking, CC BY-SA 3.0; pliki o szerokości 1600 px).
Potrzebne: numpy, scipy, Pillow.

Wynik (czyta go tools/generate_map.py, więc obrazy nie są potrzebne do
wygenerowania mapy):
  tools/geography/regions.json - mezoregion każdego pola siatki, przynależność
                                 mezoregionów i przebieg rzek (dł./szer. geogr.)
  tools/geography/lakes.png    - obrys jezior w pikselach mapy gry

Jak to działa:
1. PROJECTION i TO_MACRO przeliczają długość/szerokość geograficzną na piksele
   obu map. Dopasowane do granic państwa z Natural Earth, błąd ok. 0,2 px.
2. Obszar mezoregionu "rozlewa się" ze swojego napisu (tools/geography/
   krainy.txt), a czerwone linie granic są barierą nie do przejścia. Zwykłe
   wypełnianie kolorem nie działa, bo litery i rzeki tną obszary na kawałki.
3. Rzeka to najtańsza droga po niebieskich pikselach między podanymi punktami;
   luki pod napisami i liniami granic przeskakuje w linii prostej."""
import heapq
import json
import re
import sys

import numpy as np
from PIL import Image
from scipy import ndimage, sparse
from scipy.sparse.csgraph import dijkstra
from scipy.spatial import cKDTree

from grid import COLUMNS, FIT_X, FIT_Y, HEX_X, HEX_Y, ROWS, center, hex_id
from rivers import join_mouths

mezo_path, macro_path, project = sys.argv[1:4]
OUT = project + "/tools/geography/"

# Odwzorowanie stożkowe mapy mezoregionów i przesunięcie między mapami.
PROJECTION = (0.7830655579527548, 18.96171844012974, 774.7727028182413, -9934.433228408618, 10700.597563999221, 236.10971018765952, -0.4292139779181096)
TO_MACRO = np.array([[0.9854956596, 0.0], [0.0, 0.9849529863], [12.8205117696, 12.9874254536]])


def on_mezo(lon, lat):
    n, l0, x0, y0, a, b, c = PROJECTION
    angle, d = np.radians(n * (np.asarray(lon, float) - l0)), np.asarray(lat, float) - 52
    rho = a - b * d - c * d * d
    return x0 + rho * np.sin(angle), y0 + rho * np.cos(angle)


def on_macro(lon, lat):
    x, y = on_mezo(lon, lat)
    return x * TO_MACRO[0, 0] + TO_MACRO[2, 0], y * TO_MACRO[1, 1] + TO_MACRO[2, 1]


mezo = np.asarray(Image.open(mezo_path).convert("RGB")).astype(float)
macro = np.asarray(Image.open(macro_path).convert("RGB")).astype(float)


def is_river(a):
    return (abs(a[..., 0] - 151) < 22) & (a[..., 1] > 205) & (a[..., 2] > 238)


def is_lake(a):
    return (a[..., 0] > 215) & (a[..., 0] < 240) & (a[..., 1] > 238) & (a[..., 2] > 246)


# --- Krainy --------------------------------------------------------------------
seeds, macro_of, landscape_of, current = [], {}, {}, None
for line in open(OUT + "krainy.txt"):
    line = line.strip()
    if line.startswith("["):
        current, landscape = line[1:-1].split(" | ")
        landscape_of[current] = landscape
    elif line and line[0] != "#":
        name, x, y = re.match(r"(.+) (\d+) (\d+)$", line).groups()
        seeds.append((name, int(x), int(y)))
        macro_of[name] = current

r, g, b = (mezo[..., i] for i in range(3))
back = [ndimage.median_filter(q, size=11) for q in (r, g, b)]
red = np.clip((back[1] - g) / np.maximum(back[1], 60), 0, 1) * (r >= back[0] * .86) * (b <= back[2] + 45)
red = np.maximum(red, (r > 185) & (g < 70) & (b < 90) & (back[1] > 75))
red[(r < 150) & (g < 150) & (b < 150)] = 0
cost = .1 + 80 * red ** 1.2
cost[(r < 110) & (g < 110) & (b < 110)] = 2.5                              # litery
cost[(b > 120) & (r < 60) & (g < 110)] = 60                                # gruba granatowa granica
cost[(r > 215) & (g > 90) & (g < 165) & (b > 170) & (b < 230)] = 60        # granica państwa
H, W = cost.shape
C, D, owner, queue = cost.tolist(), [[1e9] * W for _ in range(H)], [[-1] * W for _ in range(H)], []
for i, (_, x, y) in enumerate(seeds):
    D[y][x], owner[y][x] = 0, i
    queue.append((0.0, y, x))
heapq.heapify(queue)
while queue:
    d, y, x = heapq.heappop(queue)
    if d > D[y][x]:
        continue
    for v, u in ((y, x + 1), (y + 1, x), (y, x - 1), (y - 1, x)):
        if 95 <= v < 1470 and 75 <= u < 1555:
            e = d + (C[v][u] + C[y][x]) * .5
            if e < D[v][u]:
                D[v][u], owner[v][u] = e, owner[y][x]
                heapq.heappush(queue, (e, v, u))
owner = np.array(owner)
sea = (abs(r - 245) < 4) & (abs(g - 252) < 4) & (b > 250)

rng = np.random.default_rng(1)
angle, radius = rng.random(260) * 2 * np.pi, np.sqrt(rng.random(260)) * .92
regions = {}
for q in range(COLUMNS):
    for row in range(ROWS):
        cx, cy = center(q, row)
        x, y = on_mezo((cx + radius * np.cos(angle) * HEX_X - FIT_X[1]) / FIT_X[0], (cy + radius * np.sin(angle) * HEX_Y - FIT_Y[1]) / FIT_Y[0])
        x, y = np.clip(x.round().astype(int), 0, W - 1), np.clip(y.round().astype(int), 0, H - 1)
        inside = owner[y, x][~sea[y, x] & (owner[y, x] >= 0)]
        if len(inside):
            count = np.bincount(inside, minlength=len(seeds))
            regions[hex_id(q, row)] = [seeds[i][0] for i in np.argsort(-count)[:3] if count[i] > 12]
print(len(seeds), "mezoregionów,", len(landscape_of), "makroregionów")

# --- Jeziora: suma obu map, bo napisy zasłaniają je w innych miejscach ---------
STEP, X0, Y0, X1, Y1 = 1.5, -60, -60, 1920, 1770
gx, gy = np.meshgrid(np.arange(X0, X1, STEP), np.arange(Y0, Y1, STEP))
lon, lat = (gx - FIT_X[1]) / FIT_X[0], (gy - FIT_Y[1]) / FIT_Y[0]
lakes = np.zeros(gx.shape)
for image, place in ((mezo, on_mezo), (macro, on_macro)):
    x, y = place(lon, lat)
    lakes = np.maximum(lakes, ndimage.map_coordinates(ndimage.gaussian_filter(is_lake(image).astype(float), .45), [y, x], order=1))
lakes = ndimage.binary_closing(lakes > .34)
label, count = ndimage.label(lakes, np.ones((3, 3)))
area = ndimage.sum(lakes, label, range(count + 1)) * STEP ** 2
# Drobne kreski to linie i litery, a największa plama to Zalew Szczeciński.
lakes &= ((area > 9) & (area < 3000))[label]
Image.fromarray((lakes * 255).astype("uint8")).convert("1").save(OUT + "lakes.png")
print("jezior:", ((area > 9) & (area < 3000)).sum())

# --- Rzeki ---------------------------------------------------------------------
RIVERS = {
    "Wisła": (7.0, [(18.87, 49.70), (18.95, 49.95), (19.93, 50.05), (21.75, 50.67), (21.93, 51.42), (21.04, 52.24), (19.68, 52.53), (18.6, 53.0), (18.17, 53.15), (18.73, 53.49), (18.95, 54.33)]),
    "Odra": (6.0, [(18.33, 49.93), (17.92, 50.67), (17.03, 51.11), (16.08, 51.67), (15.55, 52.05), (14.56, 52.35), (14.64, 52.58), (14.13, 52.85), (14.45, 53.25), (14.6, 53.6)]),
    "Warta": (5.0, [(19.4, 50.5), (19.12, 50.81), (18.72, 51.6), (18.25, 52.21), (16.95, 52.41), (15.9, 52.6), (15.24, 52.73), (14.64, 52.58)]),
    "Bug": (5.0, [(24.05, 50.65), (23.57, 51.54), (23.63, 52.07), (23.2, 52.28), (22.65, 52.4), (22.3, 52.63), (22.0, 52.68), (21.46, 52.59), (21.07, 52.51)]),
    "Narew": (5.0, [(23.7, 52.95), (22.85, 53.05), (22.07, 53.18), (21.58, 53.08), (21.07, 52.51), (20.7, 52.44)]),
    "San": (4.5, [(22.45, 49.35), (22.2, 49.57), (22.23, 49.81), (22.78, 49.78), (22.68, 50.05), (22.05, 50.57), (21.84, 50.73)]),
    "Noteć": (4.0, [(17.95, 52.75), (17.6, 53.13), (16.56, 52.9), (15.41, 52.74)]),
    "Dunajec": (3.5, [(20.05, 49.47), (20.7, 49.62), (20.9, 50.02), (20.73, 50.24)]),
    "Pilica": (3.5, [(19.8, 50.75), (20.02, 51.53), (21.28, 51.86)]),
    "Wieprz": (3.5, [(23.1, 50.55), (23.17, 50.98), (22.6, 51.5), (21.83, 51.54)]),
    "Nysa Kłodzka": (3.5, [(16.65, 50.25), (16.65, 50.44), (17.33, 50.47), (17.66, 50.8)]),
    "Bóbr": (3.5, [(15.85, 50.85), (15.56, 51.27), (15.3, 51.6), (15.07, 52.04)]),
    "Nysa Łużycka": (3.5, [(14.97, 50.98), (14.72, 51.55), (14.75, 52.05)]),
    "Biebrza": (3.0, [(23.4, 53.65), (22.65, 53.45), (22.47, 53.22)]),
    "Drwęca": (3.0, [(19.85, 53.65), (19.4, 53.25), (18.7, 53.0)]),
    "Brda": (3.0, [(17.35, 53.9), (17.9, 53.6), (18.12, 53.13)]),
    "Łyna": (3.0, [(20.45, 53.65), (20.8, 54.33)]),
}
H, W = macro.shape[:2]
yy, xx = np.mgrid[0:H, 0:W].astype(float)
from_mezo = ndimage.map_coordinates((is_river(mezo) | is_lake(mezo)).astype(float), [(yy - TO_MACRO[2, 1]) / TO_MACRO[1, 1], (xx - TO_MACRO[2, 0]) / TO_MACRO[0, 0]], order=1)
wide = is_river(macro)
water = wide | is_lake(macro) | (from_mezo > .4)
cost = np.where(water, 1 - .5 * ndimage.gaussian_filter(wide.astype(float), 1.2), 12.0)
nearest = cKDTree(np.argwhere(water))


def cheapest(a, b, pad=45):
    y0, y1 = max(0, min(a[0], b[0]) - pad), max(a[0], b[0]) + pad
    x0, x1 = max(0, min(a[1], b[1]) - pad), max(a[1], b[1]) + pad
    c = cost[y0:y1, x0:x1]
    h, w = c.shape
    index = np.arange(h * w).reshape(h, w)
    rows, columns, values = [], [], []
    for dy, dx in ((0, 1), (1, 0), (1, 1), (1, -1)):
        s, t = np.s_[0:h - dy, max(0, -dx):w - max(0, dx)], np.s_[dy:h, max(0, dx):w + min(0, dx)]
        rows.append(index[s].ravel())
        columns.append(index[t].ravel())
        values.append(((c[s] + c[t]) / 2 * np.hypot(dy, dx)).ravel())
    graph = sparse.csr_matrix((np.concatenate(values), (np.concatenate(rows), np.concatenate(columns))), (h * w, h * w))
    start, k = (a[0] - y0) * w + a[1] - x0, (b[0] - y0) * w + b[1] - x0
    previous = dijkstra(graph, False, start, return_predecessors=True)[1]
    path = []
    while k != start:
        path.append((k // w + y0, k % w + x0))
        k = previous[k]
    return [a] + path[::-1]


def simplify(p, tolerance):
    """Douglas-Peucker: mniej punktów, ten sam kształt."""
    if len(p) < 3:
        return p
    a, d = p[0], p[-1] - p[0]
    off = abs(d[0] * (p[:, 1] - a[1]) - d[1] * (p[:, 0] - a[0])) / max(np.hypot(*d), 1e-9)
    k = int(off.argmax())
    return np.array([p[0], p[-1]]) if off[k] < tolerance else np.vstack([simplify(p[:k + 1], tolerance)[:-1], simplify(p[k:], tolerance)])


# Piksele mapy makroregionów -> piksele mapy gry (odwrócenie odwzorowania siatką).
x, y = on_macro(lon, lat)
known = cKDTree(np.stack([y.ravel(), x.ravel()], 1))
rivers = []
for name, (width, points) in RIVERS.items():
    stops = []
    for p in points:
        x, y = on_macro(*p)
        d, i = nearest.query((y, x))
        stops.append(tuple(nearest.data[i].astype(int)) if d < 6 else (int(y), int(x)))
    path = [stops[0]]
    for a, c in zip(stops, stops[1:]):
        path += cheapest(a, c)[1:]
    path = ndimage.gaussian_filter1d(np.array(path, float), 2.0, axis=0, mode="nearest")
    d, i = known.query(path, k=4)
    w = 1 / (d + 1e-6)
    game = np.stack([(gx.ravel()[i] * w).sum(1), (gy.ravel()[i] * w).sum(1)], 1) / w.sum(1)[:, None]
    game = simplify(ndimage.gaussian_filter1d(game, 1.5, axis=0, mode="nearest"), .8)
    rivers.append({"name": name, "width": width, "points": [round(v, 1) for p in game for v in p]})
    print("%s %d" % (name, len(game)), end=", ")
json.dump({"hexes": regions, "macro_of": macro_of, "landscape_of": landscape_of, "rivers": join_mouths(rivers)},
          open(OUT + "regions.json", "w"), ensure_ascii=False, separators=(",", ":"))
