"""Podkład mapy ("plansza"): Bałtyk i sąsiedzi Polski w stylu dawnej mapy
drukowanej. Leży pod chmurami i odsłania się, gdy gracz zajmuje pola przy
granicy (scenes/fog_of_war_view.gd), więc najwięcej szczegółów jest blisko niej.

Użycie: python make_backdrop.py countries-10m.json czcionka.ttf KATALOG_PROJEKTU
countries-10m.json: pakiet npm `world-atlas` (dane Natural Earth, domena
publiczna); czcionka: Playfair Display Italic (OFL)."""
import json
import math
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont
from scipy import ndimage

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)) + "/..")
from grid import HEX_X, HEX_Y, center, geo_px  # noqa: E402

topo, font_path, project = sys.argv[1:4]
X0, Y0, X1, Y1 = -900, -800, 2700, 2500     # współrzędne świata gry (patrz hex_map_view.gd)
SC = 1.0
W, H = int((X1 - X0) * SC), int((Y1 - Y0) * SC)


def country_polygons(topology):
    """Nazwa kraju -> lista wielokątów (listy pierścieni z (długość, szerokość))."""
    scale, shift = topology["transform"]["scale"], topology["transform"]["translate"]
    arcs = []
    for arc in topology["arcs"]:
        x = y = 0
        points = []
        for dx, dy in arc:
            x, y = x + dx, y + dy
            points.append((x * scale[0] + shift[0], y * scale[1] + shift[1]))
        arcs.append(points)

    def ring(ids):
        out = []
        for i in ids:
            arc = arcs[i] if i >= 0 else arcs[~i][::-1]
            out += arc if not out else arc[1:]
        return out

    result = {}
    for shape in topology["objects"]["countries"]["geometries"]:
        parts = [shape["arcs"]] if shape["type"] == "Polygon" else shape.get("arcs", [])
        result[shape["properties"]["name"]] = [[ring(ids) for ids in part] for part in parts]
    return result


def px(lon, lat):
    x, y = geo_px(lat, lon)
    return (x - X0) * SC, (y - Y0) * SC


land = Image.new("L", (W, H), 0)
ld = ImageDraw.Draw(land)
borders = Image.new("L", (W, H), 0)
bd = ImageDraw.Draw(borders)
for parts in country_polygons(json.load(open(topo))).values():
    for part in parts:
        for k, r in enumerate(part):
            if max(q[0] for q in r) < 0 or min(q[0] for q in r) > 40 or max(q[1] for q in r) < 44 or min(q[1] for q in r) > 62:
                continue
            pts = [px(*q) for q in r]
            ld.polygon(pts, fill=255 if k == 0 else 0)
            bd.line(pts + [pts[0]], fill=255, width=3)

# Tuż za brzegiem z heksów (pola "sea" z mapy) ma być woda, a nie skrawki
# prawdziwego lądu, który nie zmieścił się w siatce - tam pływają statki.
data = json.load(open(project + "/data/map_data.json"))


def cell(q, row, grow):
    x, y = center(q, row)
    return [((x + math.cos(k * math.pi / 3) * grow * HEX_X - X0) * SC,
             (y + math.sin(k * math.pi / 3) * grow * HEX_Y - Y0) * SC) for k in range(6)]


water = Image.new("L", (W, H), 0)
for q, row in data["sea"]:
    ImageDraw.Draw(water).polygon(cell(q, row, 1.15), fill=255)
water = water.filter(ImageFilter.GaussianBlur(15)).point(lambda v: 255 if v > 110 else 0).filter(ImageFilter.GaussianBlur(1.5))
nothing = Image.new("L", (W, H), 0)
land = Image.composite(nothing, land, water)
borders = Image.composite(nothing, borders, water)

# Pola samej Polski - przykrywa je teren gry.
board = Image.new("L", (W, H), 0)
for h in data["hexes"]:
    ImageDraw.Draw(board).polygon(cell(h["q"], h["r"], 1.02), fill=255)
to_board = ndimage.distance_transform_edt(np.asarray(board) == 0)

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
n1, n2, n3 = noise(6), noise(150, 2), noise(26, 3)


def c(h):
    return np.array([int(h[i:i + 2], 16) for i in (0, 2, 4)], float)


def lerp(a, b, k):
    return a + (b - a) * np.clip(k, 0, 1)[..., None]


sea = lerp(np.broadcast_to(c("6fa9ad"), (H, W, 3)), c("2f6679"), sea_d / 200 + n1 * .06)
lines = np.zeros((H, W))
for i, d0 in enumerate((9, 21, 36, 55, 79, 108)):  # linie wodne wzdłuż brzegu, jak na sztychach
    lines = np.maximum(lines, np.exp(-((sea_d - d0 - n1 * 1.2) / 1.4) ** 2) * (.6 - i * .085))
sea = lerp(sea, c("d5e6dc"), lines)
ground = lerp(np.broadcast_to(c("dfcb9c"), (H, W, 3)), c("c3ab74"), .35 + n1 * .22)
ground = lerp(ground, c("a9ad6c"), .20 + n3 * .16)             # zielonkawe plamy, jak podmalówka akwarelą
ground = lerp(ground, c("8f7347"), np.exp(-land_d / 11) * .55 * (sea_d == 0))
img = np.where(is_land[..., None], ground, sea)
img = lerp(img, c("7a4a2a"), np.asarray(borders.filter(ImageFilter.GaussianBlur(5))) / 255 * .45)   # barwny kontur granicy
img = lerp(img, c("5f3a20"), np.asarray(borders.filter(ImageFilter.GaussianBlur(.8))) / 255 * .8)
img *= (1 + n2 * .018)[..., None]
im = Image.fromarray(np.clip(img, 0, 255).astype("uint8"))

# --- Rysunek piórkiem: rzeki, góry, lasy, miasta (długość, szerokość geogr.) ----
INK, SEA, RIVER = (84, 56, 32), (231, 240, 230), (74, 128, 146)
BIG = 2                                     # rysowane 2x większe i zmniejszane, żeby było gładkie
layer = Image.new("RGBA", (W * BIG, H * BIG), (*INK, 0))
pen = ImageDraw.Draw(layer)
taken = to_board < 14                       # tu już nic nie stawiamy
in_river = np.zeros((H, W), bool)           # podpis może przeciąć rzekę, góry i drzewa nie

RIVERS = {
    # Przedłużenia rzek z mapy gry i największe rzeki sąsiadów.
    "Odra": [(18.33, 49.93), (18.28, 49.86), (18.16, 49.74), (17.9, 49.68), (17.72, 49.6), (17.55, 49.63)],
    "Nysa": [(14.93, 50.98), (14.83, 50.87), (14.97, 50.8), (15.08, 50.77), (15.2, 50.78)],
    "Bug": [(24.05, 50.65), (24.2, 50.4), (24.25, 50.25), (24.4, 50.05), (24.62, 49.95), (24.88, 49.88)],
    "Łyna": [(20.8, 54.5), (21.0, 54.45), (21.12, 54.55), (21.23, 54.6), (20.95, 54.66), (20.5, 54.71)],
    "Narew": [(23.75, 52.95), (23.95, 52.9), (24.1, 52.83), (24.35, 52.85)],
    "Łaba": [(15.54, 50.77), (15.62, 50.6), (15.85, 50.4), (15.83, 50.21), (15.77, 50.04), (15.45, 50.03), (15.2, 50.03),
             (14.85, 50.17), (14.47, 50.35), (14.13, 50.52), (14.04, 50.66), (14.2, 50.78), (14.05, 50.95), (13.74, 51.06),
             (13.47, 51.17), (13.25, 51.4), (13.0, 51.56), (12.75, 51.85), (12.4, 51.87)],
    "Wełtawa": [(14.35, 49.2), (14.2, 49.5), (14.42, 49.8), (14.42, 50.08), (14.33, 50.25), (14.47, 50.35)],
    "Szprewa": [(14.6, 51.0), (14.45, 51.18), (14.5, 51.45), (14.33, 51.76), (14.0, 51.88), (13.9, 52.05), (14.2, 52.2),
                (14.05, 52.35), (13.7, 52.4), (13.4, 52.52), (13.2, 52.53)],
    "Morawa": [(16.85, 50.2), (16.95, 49.95), (17.1, 49.75), (17.26, 49.59), (17.4, 49.3), (17.3, 49.05), (17.12, 48.85), (16.95, 48.6), (16.97, 48.17)],
    "Wag": [(19.9, 49.06), (19.6, 49.08), (19.3, 49.08), (18.92, 49.12), (18.74, 49.22), (18.45, 49.15), (18.2, 48.98), (18.04, 48.89), (17.83, 48.6), (17.8, 48.35)],
    "Dniestr": [(22.85, 49.2), (23.0, 49.35), (23.2, 49.52), (23.5, 49.5), (23.9, 49.35), (24.3, 49.22), (24.7, 49.12), (25.0, 48.95), (25.6, 48.8)],
    "Prypeć": [(23.95, 51.3), (24.3, 51.55), (24.75, 51.75), (25.2, 51.88), (25.8, 51.95), (26.3, 52.05)],
    "Styr": [(24.95, 50.05), (25.05, 50.3), (25.25, 50.55), (25.33, 50.75), (25.6, 51.0), (25.75, 51.3), (26.0, 51.8)],
    "Niemen": [(26.0, 53.5), (25.4, 53.7), (24.8, 53.65), (24.3, 53.6), (23.83, 53.68), (23.85, 53.9), (23.97, 54.02), (24.05, 54.4),
               (24.1, 54.65), (23.9, 54.9), (23.4, 55.08), (22.77, 55.08), (22.3, 55.05), (21.88, 55.09), (21.5, 55.25), (21.25, 55.3)],
    "Wilia": [(26.3, 54.9), (25.8, 54.85), (25.28, 54.69), (24.95, 54.85), (24.5, 54.95), (23.9, 54.9)],
    "Muchawiec": [(24.6, 52.2), (24.3, 52.2), (24.0, 52.15), (23.68, 52.08)],
}


def smooth(points):
    """Krzywa Catmulla-Roma przez punkty, z drobnym rzecznym wężykiem."""
    p = np.array(points)
    p = np.vstack([2 * p[0] - p[1], p, 2 * p[-1] - p[-2]])
    out = []
    for i in range(1, len(p) - 2):
        steps = max(4, int(np.hypot(*(p[i + 1] - p[i])) / 5))
        for t in np.linspace(0, 1, steps, endpoint=False):
            out.append(.5 * (2 * p[i] + (p[i + 1] - p[i - 1]) * t + (2 * p[i - 1] - 5 * p[i] + 4 * p[i + 1] - p[i + 2]) * t * t
                             + (3 * p[i] - p[i - 1] - 3 * p[i + 1] + p[i + 2]) * t ** 3))
    out = np.array(out + [p[-2]])
    along = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(out, axis=0).T))])
    side = np.gradient(out, axis=0)[:, ::-1] * (1, -1)
    side /= np.maximum(np.hypot(*side.T), 1e-6)[:, None]
    wiggle = np.sin(along / 9) * 2.0 + np.sin(along / 23 + 1) * 2.6
    fade = np.minimum(1, np.minimum(along, along[-1] - along) / 30)
    return out + side * (wiggle * fade)[:, None]


for name, course in RIVERS.items():
    line = smooth([px(*p) for p in course])
    width = 5 if name in ("Łaba", "Niemen", "Odra", "Bug", "Dniestr") else 3.6
    pen.line([tuple(p * BIG) for p in line], fill=(*RIVER, 235), width=int(width * BIG), joint="curve")
    for x, y in line.astype(int):
        if 0 <= x < W and 0 <= y < H:
            in_river[max(0, y - 7):y + 8, max(0, x - 7):x + 8] = True

# Miasta: nazwa, długość, szerokość, wielkość (2 = stolica albo wielkie miasto).
CITIES = [
    ("Berlin", 13.40, 52.52, 2), ("Drezno", 13.74, 51.05, 2), ("Cottbus", 14.33, 51.76, 1), ("Eberswalde", 13.82, 52.83, 1), ("Prenzlau", 13.86, 53.32, 1), ("Greifswald", 13.38, 54.09, 1), ("Lipsk", 12.37, 51.34, 2),
    ("Budziszyn", 14.42, 51.18, 1), ("Neubrandenburg", 13.26, 53.56, 1), ("Poczdam", 13.06, 52.40, 1),
    ("Praga", 14.42, 50.08, 2), ("Liberec", 15.06, 50.77, 1), ("Hradec Králové", 15.83, 50.21, 1), ("Ołomuniec", 17.25, 49.59, 1),
    ("Ostrawa", 18.28, 49.83, 2), ("Brno", 16.61, 49.19, 2), ("Opawa", 17.90, 49.94, 1), ("Uście nad Łabą", 14.04, 50.66, 1),
    ("Zlin", 17.67, 49.22, 1), ("Igława", 15.59, 49.40, 1),
    ("Żylina", 18.74, 49.22, 1), ("Poprad", 20.30, 49.06, 1), ("Preszów", 21.24, 49.00, 1), ("Koszyce", 21.26, 48.72, 2),
    ("Bańska Bystrzyca", 19.15, 48.74, 1), ("Trenczyn", 18.04, 48.89, 1), ("Bardiów", 21.28, 49.29, 1),
    ("Lwów", 24.03, 49.84, 2), ("Użhorod", 22.29, 48.62, 1), ("Sambor", 23.20, 49.52, 1), ("Łuck", 25.33, 50.75, 1),
    ("Kowel", 24.71, 51.22, 1), ("Stryj", 23.85, 49.26, 1), ("Tarnopol", 25.59, 49.55, 1), ("Iwano-Frankiwsk", 24.71, 48.92, 1), ("Równe", 26.25, 50.62, 1),
    ("Brześć", 23.72, 52.09, 2), ("Grodno", 23.83, 53.68, 2), ("Pińsk", 26.10, 52.12, 1), ("Wołkowysk", 24.45, 53.16, 1), ("Lida", 25.30, 53.89, 1),
    ("Kobryń", 24.36, 52.21, 1), ("Baranowicze", 26.01, 53.13, 1),
    ("Wilno", 25.28, 54.69, 2), ("Kowno", 23.90, 54.90, 2), ("Mariampol", 23.35, 54.56, 1), ("Olita", 24.05, 54.40, 1), ("Kłajpeda", 21.14, 55.71, 1), ("Szawle", 23.32, 55.93, 1),
    ("Wiedeń", 16.37, 48.21, 2), ("Bratysława", 17.11, 48.15, 2), ("Budapeszt", 19.04, 47.50, 2), ("Debreczyn", 21.63, 47.53, 1),
    ("Kluż", 23.60, 46.77, 1), ("Kiszyniów", 28.85, 47.01, 2), ("Kopenhaga", 12.45, 55.68, 2), ("Ryga", 24.11, 56.90, 2),
    ("Mińsk", 27.56, 53.90, 2), ("Winnica", 28.47, 49.23, 1), ("Żytomierz", 28.66, 50.25, 1), ("Linz", 14.29, 48.31, 1), ("Pilzno", 13.38, 49.75, 1),
    ("Hamburg", 9.99, 53.55, 2), ("Hanower", 9.73, 52.37, 1), ("Magdeburg", 11.63, 52.13, 1), ("Norymberga", 11.08, 49.45, 1), ("Monachium", 11.58, 48.14, 2),
    ("Kaliningrad", 20.51, 54.71, 2), ("Czerniachowsk", 21.81, 54.63, 1),
]


def reserve(x0, y0, x1, y1):
    taken[max(0, int(y0)):max(0, int(y1)), max(0, int(x0)):max(0, int(x1))] = True


def is_free(x0, y0, x1, y1):
    return x0 > 0 and y0 > 0 and x1 < W and y1 < H and not taken[int(y0):int(y1), int(x0):int(x1)].any()


def crosses(x0, y0, x1, y1):
    return in_river[max(0, int(y0)):int(y1), max(0, int(x0)):int(x1)].sum()


def lettering(text, x, y, size, spacing, color, alpha, angle=0):
    """Napis rozstrzelonymi literami, środkiem w punkcie (x, y) świata gry."""
    f = ImageFont.truetype(font_path, size)
    w = sum(f.getlength(ch) + spacing for ch in text)
    lay = Image.new("L", (int(w) + 40, size * 2), 0)
    d = ImageDraw.Draw(lay)
    p = 20
    for ch in text:
        d.text((p, size * .3), ch, font=f, fill=int(255 * alpha))
        p += f.getlength(ch) + spacing
    lay = lay.rotate(angle, expand=True, resample=Image.BICUBIC)
    at = (int((x - X0) * SC - lay.width / 2), int((y - Y0) * SC - lay.height / 2))
    im.paste(Image.new("RGB", lay.size, color), at, lay)
    box = np.asarray(lay.filter(ImageFilter.MaxFilter(9))) > 20
    ys, xs = np.nonzero(box)
    ys, xs = ys + at[1], xs + at[0]
    ok = (ys >= 0) & (xs >= 0) & (ys < H) & (xs < W)
    taken[ys[ok], xs[ok]] = True


# Nazwy krajów biegną wzdłuż granicy, w zasięgu kilku zajętych pól.
lettering("MORZE  BAŁTYCKIE", 610, -185, 56, 14, SEA, .85, 5)
lettering("NIEMCY", -120, 850, 56, 24, INK, .72, 84)
lettering("CZECHY", 330, 1395, 58, 34, INK, .72, -20)
lettering("SŁOWACJA", 940, 1712, 48, 14, INK, .72, 4)
lettering("UKRAINA", 1840, 1235, 58, 30, INK, .72, -64)
lettering("BIAŁORUŚ", 1800, 610, 54, 24, INK, .72, -84)
lettering("LITWA", 1560, 25, 48, 16, INK, .72, -42)
# Dalsze kraje zobaczy dopiero ten, kto odkryje całą mapę.
lettering("SZWECJA", 70, -590, 52, 26, INK, .6, 12)
lettering("DANIA", -625, -190, 34, 10, INK, .6)
lettering("ŁOTWA", 1960, -560, 50, 28, INK, .6, 6)
lettering("AUSTRIA", -20, 2010, 52, 30, INK, .6, -4)
lettering("WĘGRY", 960, 2190, 58, 40, INK, .6)
lettering("RUMUNIA", 1830, 2230, 56, 34, INK, .6, 4)
lettering("MOŁDAWIA", 2350, 2010, 34, 10, INK, .6, -58)
lettering("ROSJA", 1275, 62, 34, 14, INK, .72)

for name, lon, lat, rank in CITIES:
    x, y = px(lon, lat)
    if not (40 < x < W - 40 and 40 < y < H - 40) or to_board[int(y), int(x)] < 10:
        continue
    r = 8 if rank == 2 else 5
    font = ImageFont.truetype(font_path, (30 if rank == 2 else 22) * BIG)
    w, h = font.getlength(name) / BIG, 30 if rank == 2 else 22
    above = y - r - h * 1.4 - (24 if rank == 2 else 0)
    spots = [(x + r + 5, y - h * .75), (x - r - 5 - w, y - h * .75), (x - w / 2, y + r), (x - w / 2, above),
             (x + r, y + r * .5), (x - r - w, y + r * .5), (x + r, y - h * 1.4), (x - r - w, y - h * 1.4)]
    free = [s for s in spots if is_free(s[0], s[1] + h * .3, s[0] + w, s[1] + h * 1.2)]
    if not free:
        print("pominięte, bez miejsca na podpis:", name)
        continue
    # Miasteczko jak na starych mapach: kółko i kilka wież.
    pen.ellipse([(x - r) * BIG, (y - r) * BIG, (x + r) * BIG, (y + r) * BIG], fill=(150, 58, 40, 255), outline=(*INK, 255), width=2 * BIG)
    pen.ellipse([(x - 2) * BIG, (y - 2) * BIG, (x + 2) * BIG, (y + 2) * BIG], fill=(246, 232, 200, 255))
    if rank == 2:
        for dx, tall in ((-12, 13), (-4, 20), (5, 16), (13, 11)):
            top = y - r - 4 - tall
            pen.rectangle([(x + dx - 3.5) * BIG, (top + 5) * BIG, (x + dx + 3.5) * BIG, (y - r - 3) * BIG], fill=(240, 224, 186, 255), outline=(*INK, 255), width=BIG)
            pen.polygon([((x + dx - 5) * BIG, (top + 5) * BIG), ((x + dx) * BIG, (top - 5) * BIG), ((x + dx + 5) * BIG, (top + 5) * BIG)], fill=(160, 66, 44, 255), outline=(*INK, 255))
        reserve(x - 20, y - 42, x + 20, y - 14)
    reserve(x - r - 3, y - r - 3, x + r + 3, y + r + 3)
    at = min(free, key=lambda s: crosses(s[0], s[1] + h * .3, s[0] + w, s[1] + h * 1.2))
    pen.text((at[0] * BIG, at[1] * BIG), name, font=font, fill=(*INK, 255), stroke_width=2 * BIG, stroke_fill=(226, 209, 166, 150))
    reserve(at[0], at[1], at[0] + w, at[1] + h * 1.35)

# Pasma górskie: linie grzbietów, wielkość szczytów i jak gęsto.
RANGES = [
    ([(14.2, 50.85), (14.7, 50.83), (15.1, 50.75), (15.6, 50.72), (16.0, 50.6), (16.3, 50.4), (16.6, 50.2), (17.0, 50.1), (17.4, 50.05)], 17, 26),   # Sudety
    ([(12.6, 50.35), (13.2, 50.55), (13.7, 50.72), (14.1, 50.82)], 15, 30),                     # Rudawy
    ([(17.6, 49.35), (18.1, 49.45), (18.5, 49.5), (19.0, 49.4), (19.4, 49.45)], 14, 24),       # Beskidy zachodnie
    ([(19.5, 49.2), (19.8, 49.18), (20.1, 49.15), (20.3, 49.2)], 26, 14),                       # Tatry
    ([(18.8, 49.15), (19.1, 49.18), (19.0, 48.95), (19.4, 48.95), (19.9, 48.9)], 19, 26),      # Fatra i Niżne Tatry
    ([(20.7, 49.3), (21.2, 49.42), (21.8, 49.35), (22.3, 49.15), (22.8, 48.95), (23.4, 48.7), (24.0, 48.5), (24.6, 48.2)], 17, 26),   # Karpaty Wschodnie
    ([(18.6, 48.6), (19.0, 48.5), (19.6, 48.55), (20.2, 48.75), (20.8, 48.8)], 14, 26),        # Rudawy Słowackie
    ([(17.9, 49.0), (17.7, 48.85), (17.4, 48.65), (17.2, 48.35)], 13, 24),                      # Białe Karpaty
]
peaks = []
for ridge, size, spread in RANGES:
    line = smooth([px(*p) for p in ridge])
    for x, y in line[::3]:
        for _ in range(3):
            peaks.append((x + rng.normal(0, 14), y + rng.normal(0, spread), size * rng.uniform(.75, 1.2)))
rng.shuffle(peaks)
drawn = []
for x, y, s in peaks:
    if is_free(x - s, y - s * 1.3, x + s, y + 3) and not crosses(x - s, y - s * 1.3, x + s, y + 3):
        drawn.append((y, x, s))
        reserve(x - s * .75, y - s * 1.0, x + s * .75, y + 2)
for y, x, s in sorted(drawn):
    left, top, right = (x - s, y), (x + rng.uniform(-.15, .15) * s, y - s * 1.35), (x + s, y)
    ridge = [top, (top[0] + s * .12, y - s * .85), (top[0] - s * .06, y - s * .45), (top[0] + s * .15, y)]
    pen.polygon([(a * BIG, b * BIG) for a, b in (left, top, right)], fill=(233, 218, 178, 255))
    pen.polygon([(a * BIG, b * BIG) for a, b in ridge + [right]], fill=(176, 146, 100, 255))
    pen.line([(a * BIG, b * BIG) for a, b in (left, top, right)], fill=(*INK, 230), width=int(1.6 * BIG), joint="curve")

# Lasy: kępy małych drzewek tam, gdzie szum jest najwyższy.
wood = noise(20, 3)
trees = []
for _ in range(26000):
    x, y = rng.uniform(30, W - 30), rng.uniform(30, H - 30)
    if wood[int(y), int(x)] > .75 and is_land[int(y), int(x)] and land_d[int(y), int(x)] > 14 and is_free(x - 7, y - 16, x + 7, y + 2) and not crosses(x - 7, y - 16, x + 7, y + 2):
        trees.append((y, x, rng.uniform(.8, 1.15)))
        reserve(x - 5, y - 6, x + 5, y + 1)
for y, x, s in sorted(trees):
    pen.line([(x * BIG, (y - 5 * s) * BIG), (x * BIG, y * BIG)], fill=(*INK, 230), width=2 * BIG)
    box = [(x - 6 * s) * BIG, (y - 16 * s) * BIG, (x + 6 * s) * BIG, (y - 4 * s) * BIG]
    pen.ellipse(box, fill=(150, 156, 92, 255), outline=(*INK, 215), width=int(1.3 * BIG))
    pen.arc([box[0] + 3 * BIG, box[1] + 3 * BIG, box[2] - BIG, box[3] - BIG], -40, 90, fill=(104, 112, 62, 255), width=2 * BIG)
print("szczyty", len(drawn), "drzewa", len(trees))

drawing = layer.resize((W, H), Image.LANCZOS)
alpha = drawing.getchannel("A").point(lambda v: int(v * .86))
im.paste(drawing.convert("RGB"), (0, 0), alpha)

# Cień rzucany przez teren gry na planszę.
sh = np.asarray(board.filter(ImageFilter.GaussianBlur(20))) / 255.0
sh = np.maximum(sh, (np.asarray(board) > 0) * .8) * np.exp(-sea_d / 8)   # na Bałtyku nie ma cienia - plaża schodzi wprost do wody
arr = lerp(np.asarray(im).astype(float), c("3a2a1c"), sh * .62)
yy, xx = np.mgrid[0:H, 0:W]
# Brzeg arkusza widać, gdy cała mgła się rozwieje: przybrudzony papier, ramka z
# podwójnej linii i podziałka jak na starych mapach.
edge = np.minimum(np.minimum(xx, W - 1 - xx), np.minimum(yy, H - 1 - yy))
arr = lerp(arr, c("5a4128"), (1 - edge / 420) * .38)
MARGIN = 58
margin = lerp(np.broadcast_to(c("e2cf9f"), (H, W, 3)), c("8a6b41"), .10 + n1 * .10 + np.exp(-edge / 14) * .55)
arr = np.where((edge < MARGIN)[..., None], margin * (1 + n2 * .018)[..., None], arr)
along = np.where(np.minimum(xx, W - 1 - xx) < np.minimum(yy, H - 1 - yy), yy, xx)
ink = np.zeros((H, W))
ink[(edge >= MARGIN - 4) & (edge < MARGIN + 1)] = .9
ink[(edge >= MARGIN - 24) & (edge < MARGIN - 22)] = .8
ink[(edge >= MARGIN - 20) & (edge < MARGIN - 8) & (along // 50 % 2 == 0)] = .7
arr = lerp(arr, c("543820"), ink)
Image.fromarray(np.clip(arr, 0, 255).astype("uint8")).save(project + "/assets/map/board.webp", quality=86, method=6)
print("board", W, H, os.path.getsize(project + "/assets/map/board.webp"))
