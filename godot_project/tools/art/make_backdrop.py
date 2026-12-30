"""Podkład mapy ("plansza"): Bałtyk i sąsiedzi w stylu dawnej mapy drukowanej.
Użycie: python make_backdrop.py countries-10m.json czcionka.ttf KATALOG_PROJEKTU
countries-10m.json: pakiet npm `world-atlas` (dane Natural Earth, domena publiczna)."""
import json
import math
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont
from scipy import ndimage

topo, font_path, project = sys.argv[1:4]
X0, Y0, X1, Y1 = -1500, -1200, 3100, 2800   # współrzędne świata gry (patrz hex_map_view.gd)
SC = 0.6
W, H = int((X1 - X0) * SC), int((Y1 - Y0) * SC)

# Dopasowanie liniowe: długość/szerokość geogr. -> piksele siatki gry.
SIZE, GX, GY, SQ3 = 40.0, 1.122525, 0.890849, math.sqrt(3)
hexes = [h for h in json.load(open(project + "/data/map_data.json"))["hexes"] if h["terrain"] != "sea"]
A, bx, by = [], [], []
for h in hexes:
    q = h["q"]
    r = h["r"] - (q + (q & 1)) // 2
    A.append((h["lon"], h["lat"], 1))
    bx.append(SIZE * 1.5 * q * GX)
    by.append(SIZE * SQ3 * (r + q / 2) * GY)
A = np.array(A)
cx = np.linalg.lstsq(A, np.array(bx), rcond=None)[0]
cy = np.linalg.lstsq(A, np.array(by), rcond=None)[0]
print("dopasowanie, średni błąd px:", np.abs(A @ cx - bx).mean(), np.abs(A @ cy - by).mean())
print("cx", cx.tolist(), "cy", cy.tolist())


def world(lon, lat):
    return cx[0] * lon + cx[1] * lat + cx[2], cy[0] * lon + cy[1] * lat + cy[2]


def px(lon, lat):
    x, y = world(lon, lat)
    return (x - X0) * SC, (y - Y0) * SC


T = json.load(open(topo))
s, t = T["transform"]["scale"], T["transform"]["translate"]
arcs = []
for a in T["arcs"]:
    x = y = 0
    pts = []
    for d in a:
        x += d[0]
        y += d[1]
        pts.append((x * s[0] + t[0], y * s[1] + t[1]))
    arcs.append(pts)


def ring(ids):
    out = []
    for i in ids:
        a = arcs[i] if i >= 0 else arcs[~i][::-1]
        out += a if not out else a[1:]
    return out


land = Image.new("L", (W, H), 0)
ld = ImageDraw.Draw(land)
borders = Image.new("L", (W, H), 0)
bd = ImageDraw.Draw(borders)
for g in T["objects"]["countries"]["geometries"]:
    polys = [g["arcs"]] if g["type"] == "Polygon" else g.get("arcs", [])
    for p in polys:
        for k, ids in enumerate(p):
            r = ring(ids)
            if max(q[0] for q in r) < 0 or min(q[0] for q in r) > 40 or max(q[1] for q in r) < 44 or min(q[1] for q in r) > 62:
                continue
            pts = [px(*q) for q in r]
            ld.polygon(pts, fill=255 if k == 0 else 0)
            bd.line(pts + [pts[0]], fill=255, width=3)

# Tuż za brzegiem z heksów (pola "sea" z mapy) ma być woda, a nie skrawki
# prawdziwego lądu, który nie zmieścił się w siatce - tam pływają statki.
data = json.load(open(project + "/data/map_data.json"))


def cell(q, row, grow):
    y = SQ3 * (row - (q + (q & 1)) // 2 + q / 2)
    return [((SIZE * (1.5 * q + math.cos(k * math.pi / 3) * grow) * GX - X0) * SC,
             (SIZE * (y + math.sin(k * math.pi / 3) * grow) * GY - Y0) * SC) for k in range(6)]


water = Image.new("L", (W, H), 0)
for q, row in data["sea"]:
    ImageDraw.Draw(water).polygon(cell(q, row, 1.15), fill=255)
water = water.filter(ImageFilter.GaussianBlur(9)).point(lambda v: 255 if v > 110 else 0).filter(ImageFilter.GaussianBlur(1))
land = Image.composite(Image.new("L", (W, H), 0), land, water)
borders = Image.composite(Image.new("L", (W, H), 0), borders, water)

rng = np.random.default_rng(4)


def noise(scale, octaves=4):
    out = np.zeros((H, W))
    for o in range(octaves):
        n = max(2, int(scale * 2 ** o))
        g = rng.random((n + 3, int(n * W / H) + 3))
        z = ndimage.zoom(g, (H / (g.shape[0] - 2), W / (g.shape[1] - 2)), order=3)[:H, :W]
        out += z / 2 ** o
    return (out - out.mean()) / out.std()


L = np.asarray(land.filter(ImageFilter.GaussianBlur(1.2))) / 255.0
is_land = L > .5
sea_d = ndimage.distance_transform_edt(~is_land)
land_d = ndimage.distance_transform_edt(is_land)
n1, n2 = noise(5), noise(60, 2)


def c(h):
    return np.array([int(h[i:i + 2], 16) for i in (0, 2, 4)], float)


def lerp(a, b, k):
    return a + (b - a) * np.clip(k, 0, 1)[..., None]


sea = lerp(np.broadcast_to(c("6fa9ad"), (H, W, 3)), c("2f6679"), sea_d / 120 + n1 * .06)
lines = np.zeros((H, W))
for i, d0 in enumerate((6, 14, 24, 37, 53, 72)):  # linie wodne wzdłuż brzegu, jak na sztychach
    lines = np.maximum(lines, np.exp(-((sea_d - d0 - n1 * .8) / 1.1) ** 2) * (.6 - i * .085))
sea = lerp(sea, c("d5e6dc"), lines)
ground = lerp(np.broadcast_to(c("d9c398"), (H, W, 3)), c("bfa474"), .4 + n1 * .28)
ground = lerp(ground, c("8f7347"), np.exp(-land_d / 7) * .55 * (sea_d == 0))
img = np.where(is_land[..., None], ground, sea)
img = lerp(img, c("6b4a2c"), np.asarray(borders.filter(ImageFilter.GaussianBlur(.7))) / 255 * .75)
img *= (1 + n2 * .018)[..., None]

im = Image.fromarray(np.clip(img, 0, 255).astype("uint8"))


def lettering(text, x, y, size, spacing, color, alpha, angle=0):
    f = ImageFont.truetype(font_path, size)
    w = sum(f.getlength(ch) + spacing for ch in text)
    lay = Image.new("L", (int(w) + 40, size * 2), 0)
    d = ImageDraw.Draw(lay)
    p = 20
    for ch in text:
        d.text((p, size * .3), ch, font=f, fill=int(255 * alpha))
        p += f.getlength(ch) + spacing
    lay = lay.rotate(angle, expand=True, resample=Image.BICUBIC)
    im.paste(Image.new("RGB", lay.size, color), (int((x - X0) * SC - lay.width / 2), int((y - Y0) * SC - lay.height / 2)), lay)


INK, SEA = (84, 56, 32), (231, 240, 230)
lettering("MORZE  BAŁTYCKIE", 610, -185, 52, 13, SEA, .85, 5)
lettering("NIEMCY", -330, 860, 58, 26, INK, .62, 78)
lettering("CZECHY", 150, 1440, 46, 22, INK, .62, -14)
lettering("SŁOWACJA", 1000, 1870, 40, 14, INK, .62, 4)
lettering("UKRAINA", 2060, 1290, 50, 20, INK, .62, -62)
lettering("BIAŁORUŚ", 2060, 480, 52, 22, INK, .62, -78)
lettering("LITWA", 1760, -60, 44, 22, INK, .62, -20)
lettering("DANIA", -560, -330, 40, 16, INK, .55, 0)
lettering("SZWECJA", 60, -950, 44, 18, INK, .55, 20)

# Cień rzucany przez drewniane kafelki na planszę + winieta do ciemnego stołu.
mask = Image.new("L", (W, H), 0)
md = ImageDraw.Draw(mask)
for x, y in zip(bx, by):
    md.regular_polygon(((x - X0) * SC, (y - Y0) * SC + 8, 27), 6, 30, fill=255)
sh = np.asarray(mask.filter(ImageFilter.GaussianBlur(14))) / 255.0
sh = sh * np.exp(-sea_d / 5)     # na Bałtyku nie ma cienia - plaża schodzi wprost do wody
arr = np.asarray(im).astype(float)
arr = lerp(arr, c("241a14"), sh * .62)
yy, xx = np.mgrid[0:H, 0:W]
v = np.hypot((xx - W / 2) / (W / 2), (yy - H / 2) / (H / 2))
arr = lerp(arr, c("16232b"), (np.maximum(abs(xx - W / 2) / (W / 2), abs(yy - H / 2) / (H / 2)) - .62) / .36)
arr = lerp(arr, c("16232b"), (v - .55) / .9)
Image.fromarray(np.clip(arr, 0, 255).astype("uint8")).save(project + "/assets/map/board.webp", quality=88, method=5)
print("board", W, H)
