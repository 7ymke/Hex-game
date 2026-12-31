"""Generator data/map_data.json, assets/map/lakes.png i relief.png - mapa Polski z prawdziwej
geografii.

Użycie: python generate_map.py countries-10m.json KATALOG_PROJEKTU
(countries-10m.json: pakiet npm `world-atlas`, dane Natural Earth, domena
publiczna; potrzebne numpy, scipy i Pillow)

Format map_data.json: `hexes` (patrz HexData.from_dict i
MapData._attach_building), `rivers` (przebieg rzek w pikselach mapy),
`macroregions` (makroregion każdego mezoregionu) i `sea` (pola tuż za brzegiem
Bałtyku - od ich strony rysuje się plaża).

Zasady:
1. Siatka i lista pól są stałe (tools/grid.py), więc stare zapisy gry pasują
   do nowej mapy. Pole należy do mapy, jeśli przynajmniej połowa leży na lądzie
   w granicach Polski, jeśli stoi na nim któryś z obiektów albo jest w EDGE.
2. Każdy obiekt z listy OBJECTS dostaje DOKŁADNIE JEDNO pole, a żadne pole nie
   ma dwóch obiektów. Gdy kilka obiektów leży w jednym heksie (Śląsk!),
   rozsuwa je przypisanie o najmniejszej łącznej odległości (algorytm
   węgierski), a nie kolejność na liście.
3. Każde pole wie, w jakiej krainie leży (tools/geography/regions.json, z map
   zpe.gov.pl). Nazwę dostaje od lasu, jeziora, pasma gór albo mezoregionu, a
   krajobraz (HexData.Landscape) od makroregionu.
Kopalnie wybrane z listy użytkownika, parki narodowe według
https://ppn.gov.pl/lista-parkow-narodowych (wszystkie 23)."""
import json
import math
import sys

import numpy as np
from PIL import Image
from scipy import ndimage
from scipy.optimize import linear_sum_assignment

from grid import COLUMNS, FIT_X, FIT_Y, HEX_X, HEX_Y, KM_PER_PX, ROWS, center, geo_px, hex_id
from rivers import drop_river_lakes

COL_W = 1.5 * HEX_X

# nazwa, szerokość, długość, rodzaj, teren, surowiec, budynek?
P, A, C, SEA = "protected_area", "agricultural", "city", "sea"
OBJECTS = [
    # Miasta startowe
    ("MIASTO BAZA - WROCŁAW", 51.110, 17.032, "city", C, None),
    ("MIASTO BAZA - SZCZECIN", 53.428, 14.553, "city", C, None),
    ("MIASTO BAZA - WARSZAWA", 52.230, 21.011, "city", C, None),
    ("MIASTO BAZA - KRAKÓW", 50.062, 19.937, "city", C, None),
    ("MIASTO BAZA - GDAŃSK", 54.352, 18.647, "city", C, None),
    ("MIASTO BAZA - POZNAŃ", 52.408, 16.934, "city", C, None),
    # Wszystkie 23 parki narodowe
    ("Babiogórski Park Narodowy", 49.58, 19.53, "park_peak", P, None),
    ("Białowieski Park Narodowy", 52.75, 23.87, "park_bison", P, None),
    ("Biebrzański Park Narodowy", 53.45, 22.65, "park_wetland", P, None),
    ("Bieszczadzki Park Narodowy", 49.10, 22.65, "park_hills", P, None),
    ("Park Narodowy „Bory Tucholskie”", 53.80, 17.55, "park_lake", P, None),
    ("Drawieński Park Narodowy", 53.10, 15.93, "park_forest", P, None),
    ("Gorczański Park Narodowy", 49.55, 20.15, "park_hills", P, None),
    ("Park Narodowy Gór Stołowych", 50.47, 16.35, "park_rocks", P, None),
    ("Kampinoski Park Narodowy", 52.33, 20.55, "park_forest", P, None),
    ("Karkonoski Park Narodowy", 50.77, 15.63, "park_peak", P, None),
    ("Magurski Park Narodowy", 49.52, 21.45, "park_hills", P, None),
    ("Narwiański Park Narodowy", 53.05, 22.85, "park_wetland", P, None),
    ("Ojcowski Park Narodowy", 50.22, 19.83, "park_rocks", P, None),
    ("Pieniński Park Narodowy", 49.42, 20.40, "park_rocks", P, None),
    ("Poleski Park Narodowy", 51.45, 23.15, "park_wetland", P, None),
    ("Roztoczański Park Narodowy", 50.60, 23.02, "park_forest", P, None),
    ("Słowiński Park Narodowy", 54.70, 17.30, "park_dunes", P, None),
    ("Świętokrzyski Park Narodowy", 50.88, 21.00, "park_hills", P, None),
    ("Tatrzański Park Narodowy", 49.25, 19.95, "park_peak", P, None),
    ("Park Narodowy „Ujście Warty”", 52.58, 14.72, "park_wetland", P, None),
    ("Wielkopolski Park Narodowy", 52.28, 16.80, "park_lake", P, None),
    ("Wigierski Park Narodowy", 54.08, 23.08, "park_lake", P, None),
    ("Woliński Park Narodowy", 53.93, 14.48, "park_dunes", P, None),
    # Najważniejsze kopalnie z listy użytkownika (19 z 39). Węgiel kamienny:
    # największe kopalnie PGG, Katowice, węgiel koksowy JSW i Lubelskie Zagłębie.
    ("KWK ROW (Rybnik)", 50.100, 18.545, "coal", A, "coal"),
    ("KWK Piast-Ziemowit (Bieruń)", 50.090, 19.095, "coal", A, "coal"),
    ("KWK Staszic-Wujek (Katowice)", 50.230, 19.020, "coal", A, "coal"),
    ("KWK Borynia-Zofiówka (Jastrzębie-Zdrój)", 49.955, 18.600, "coal", A, "coal"),
    ("LW Bogdanka", 51.328, 23.000, "coal", A, "coal"),
    # Węgiel brunatny - odkrywki
    ("KWB Bełchatów", 51.266, 19.330, "lignite", A, "coal"),
    ("KWB Turów (Bogatynia)", 50.948, 14.913, "lignite", A, "coal"),
    ("KWB Konin (Kleczew)", 52.370, 18.180, "lignite", A, "coal"),
    # Miedź i srebro - całe zagłębie KGHM
    ("ZG Lubin", 51.400, 16.200, "copper", A, "copper"),
    ("ZG Polkowice-Sieroszowice", 51.500, 16.010, "copper", A, "copper"),
    ("ZG Rudna (Polkowice)", 51.510, 16.250, "copper", A, "copper"),
    # Ropa i gaz
    ("KRNiGZ Dębno (złoże BMB)", 52.740, 14.690, "oil", A, "oil"),
    ("KRNiGZ Lubiatów-Międzychód-Grotów", 52.720, 15.830, "oil", A, "oil"),
    ("KRNiGZ Krosno", 49.690, 21.760, "oil", A, "oil"),
    ("Platforma Baltic Beta (złoże B3)", 55.100, 18.450, "platform", SEA, "oil"),
    ("KRNiGZ Kościan-Brońsko", 52.050, 16.550, "gas", A, "gas"),
    ("KRNiGZ Przemyśl", 49.780, 22.770, "gas", A, "gas"),
    ("KRNiGZ Sanok", 49.560, 22.200, "gas", A, "gas"),
    ("Dawna Kopalnia Niklu Szklary", 50.650, 16.830, "nickel", A, "nickel"),
    # Pozostałe źródła ropy i gazu
    ("Gazoport w Świnoujściu", 53.908, 14.293, "gas", A, "gas"),
    ("Rafineria Płock", 52.588, 19.680, "oil", A, "oil"),
    # Elektrownie
    ("Elektrownia Kozienice", 51.667, 21.467, "power_coal", A, "none"),
    ("Elektrownia Opole", 50.752, 17.880, "power_coal", A, "none"),
    ("Elektrownia Połaniec", 50.437, 21.337, "power_coal", A, "none"),
    ("Elektrownia Jaworzno", 50.206, 19.205, "power_coal", A, "none"),
    ("Elektrownia Dolna Odra", 53.207, 14.466, "power_coal", A, "none"),
    ("Elektrownia Ostrołęka", 53.101, 21.610, "power_coal", A, "none"),
    ("Elektrociepłownia Stalowa Wola", 50.550, 22.080, "power_coal", A, "none"),
    ("Elektrownia wodna Żarnowiec", 54.725, 18.083, "power_hydro", A, "none"),
    ("Elektrownia wodna Porąbka-Żar", 49.790, 19.230, "power_hydro", A, "none"),
    ("Elektrownia wodna Włocławek", 52.655, 19.130, "power_hydro", A, "none"),
    ("Elektrownia wodna Solina", 49.395, 22.452, "power_hydro", A, "none"),
    ("Farma wiatrowa Potęgowo", 54.480, 17.480, "power_wind", A, "none"),
    ("Farma wiatrowa Margonin", 52.970, 17.090, "power_wind", A, "none"),
    # Przemysł
    ("Huta miedzi Głogów", 51.685, 15.990, "factory", A, "none"),
    ("Rafineria Gdańska", 54.345, 18.725, "factory", A, "none"),
    ("Zakłady chemiczne Police", 53.567, 14.545, "factory", A, "none"),
    ("Zakłady Azotowe Puławy", 51.460, 21.970, "factory", A, "none"),
    ("Zakłady Azotowe Tarnów", 50.020, 20.990, "factory", A, "none"),
    ("Zakłady Ceramiczne w Bolesławcu", 51.263, 15.569, "factory", A, "none"),
    ("Fabryka baterii LG (Biskupice Podgórne)", 51.040, 16.900, "factory", A, "none"),
    ("Włókiennicza Łódź", 51.770, 19.460, "factory", A, "none"),
    ("Dolina Lotnicza (Rzeszów)", 50.110, 22.050, "factory", A, "none"),
    ("Port i stocznia Gdynia", 54.530, 18.550, "port", A, "none"),
    ("Kopalnia soli Wieliczka (UNESCO)", 49.983, 20.055, "salt", A, "none"),
    ("Kopalnia soli Kłodawa", 52.253, 18.915, "salt", A, "none"),
    # Zabytki - samo pole, bez budynku do naprawy
    ("Zamek w Malborku (UNESCO)", 54.040, 19.028, "castle", A, None),
    ("Zamek w Lublinie", 51.250, 22.572, "castle", A, None),
    ("Park Mużakowski (UNESCO)", 51.548, 14.723, "castle", P, None),
    ("Jasna Góra (Częstochowa)", 50.813, 19.097, "church", A, None),
    ("Kościół Pokoju w Świdnicy (UNESCO)", 50.846, 16.492, "church", A, None),
    ("Kalwaria Zebrzydowska (UNESCO)", 49.861, 19.672, "church", A, None),
    ("Katedra w Gnieźnie", 52.537, 17.597, "church", A, None),
    ("Stare Miasto w Toruniu (UNESCO)", 53.010, 18.604, "town", A, None),
    ("Stare Miasto w Zamościu (UNESCO)", 50.717, 23.252, "town", A, None),
    ("Pola Grunwaldu", 53.484, 20.124, "monument", A, None),
    ("Kopalnia srebra Tarnowskie Góry (UNESCO)", 50.426, 18.850, "mine_heritage", A, None),
    ("Stara Kopalnia w Wałbrzychu", 50.770, 16.280, "mine_heritage", A, None),
]

# Duże kompleksy leśne: nazwa, szerokość, długość, liczba pól.
FORESTS = [
    ("Bory Dolnośląskie", 51.42, 15.25, 5), ("Puszcza Notecka", 52.75, 16.10, 4), ("Bory Tucholskie", 53.60, 18.05, 4),
    ("Puszcza Augustowska", 53.88, 23.30, 3), ("Puszcza Piska", 53.62, 21.55, 4), ("Puszcza Knyszyńska", 53.25, 23.40, 3),
    ("Puszcza Białowieska", 52.68, 23.60, 2), ("Puszcza Solska", 50.45, 22.80, 3), ("Puszcza Sandomierska", 50.30, 21.95, 3),
    ("Puszcza Kozienicka", 51.50, 21.30, 2), ("Puszcza Świętokrzyska", 51.00, 20.65, 3), ("Puszcza Kampinoska", 52.35, 20.35, 1),
    ("Puszcza Biała", 52.70, 21.40, 2), ("Puszcza Mariańska", 51.95, 20.40, 2), ("Lasy Spalskie", 51.55, 20.10, 2),
    ("Bory Stobrawskie", 50.95, 17.95, 3), ("Dolina Baryczy", 51.50, 17.10, 2), ("Las Mokrzański", 51.20, 16.80, 1),
    ("Lasy Lublinieckie", 50.65, 18.60, 2), ("Puszcza Niepołomicka", 50.05, 20.35, 1), ("Bory Zielonogórskie", 51.85, 15.40, 3),
    ("Puszcza Rzepińska", 52.35, 14.95, 2), ("Puszcza Zielonka", 52.55, 17.10, 1),
    ("Puszcza Goleniowska", 53.65, 14.85, 2), ("Lasy Wałeckie", 53.35, 16.45, 3), ("Lasy Koszalińskie", 54.05, 16.50, 2),
    ("Lasy Kaszubskie", 54.30, 17.95, 3), ("Puszcza Darżlubska", 54.65, 18.25, 1),
    ("Lasy Taborskie", 53.75, 20.05, 2), ("Puszcza Romincka", 54.30, 22.55, 1), ("Puszcza Borecka", 54.10, 22.10, 2),
    ("Lasy Napiwodzko-Ramuckie", 53.50, 20.75, 3), ("Lasy Janowskie", 50.75, 22.30, 2), ("Lasy Sobiborskie", 51.48, 23.55, 1),
    ("Lasy Łukowskie", 51.92, 22.30, 2), ("Mazowiecki Park Krajobrazowy", 52.05, 21.35, 1), ("Lasy Przysuskie", 51.30, 20.70, 1),
    ("Beskid Niski", 49.45, 21.80, 2), ("Puszcza Dulowska", 50.12, 19.60, 1), ("Lasy Pszczyńskie", 49.98, 18.95, 1),
]
MOUNTAINS = [
    ("Karkonosze", 50.80, 15.45, 1), ("Góry Sowie", 50.67, 16.50, 1), ("Masyw Śnieżnika", 50.22, 16.80, 1),
    ("Góry Opawskie", 50.28, 17.45, 1), ("Beskid Śląski", 49.62, 18.95, 1), ("Beskid Żywiecki", 49.45, 19.75, 1),
    ("Beskid Wyspowy", 49.70, 20.25, 1), ("Beskid Sądecki", 49.45, 20.70, 1), ("Beskid Niski", 49.42, 21.20, 1),
    ("Góry Sanocko-Turczańskie", 49.47, 22.60, 1), ("Bieszczady", 49.22, 22.35, 1),
]
LAKES = [("Jezioro Śniardwy", 53.75, 21.73), ("Jezioro Mamry", 54.10, 21.72), ("Jezioro Jeziorak", 53.72, 19.62)]
# Pola brzegowe, które mają mniej niż połowę lądu, a były na mapie od początku.
EDGE = []

topo_path, project = sys.argv[1:3]

# --- Granica Polski ------------------------------------------------------------
topo = json.load(open(topo_path))
sc, tr = topo["transform"]["scale"], topo["transform"]["translate"]


def arc(i):
    pts, x, y = [], 0, 0
    for dx, dy in topo["arcs"][i if i >= 0 else ~i]:
        x, y = x + dx, y + dy
        pts.append((x * sc[0] + tr[0], y * sc[1] + tr[1]))
    return pts if i >= 0 else pts[::-1]


def rings_of(country):
    out = []
    for poly in ([country["arcs"]] if country["type"] == "Polygon" else country["arcs"]):
        pts = []
        for i in poly[0]:
            pts += arc(i)[1 if pts else 0:]
        out.append(np.array(pts))
    return out


countries = {g["properties"]["name"]: g for g in topo["objects"]["countries"]["geometries"]}
rings = rings_of(countries["Poland"])
coast = [r for name in ("Poland", "Germany", "Russia", "Lithuania", "Belarus", "Ukraine", "Czechia", "Slovakia") for r in rings_of(countries[name]) if (r[:, 1] > 53).any() and (r[:, 0] < 24).any()]


def inside(lon, lat, rings=rings):
    hit = np.zeros(np.shape(lon), bool)
    for r in rings:
        x, y = r[:, 0], r[:, 1]
        x2, y2 = np.roll(x, -1), np.roll(y, -1)
        for a, b, c, d in zip(x, y, x2, y2):
            if b != d:
                hit ^= ((b > lat) != (d > lat)) & (lon < (c - a) * (lat - b) / (d - b) + a)
    return hit


# --- Pola ----------------------------------------------------------------------
everything = [(q, r) for q in range(COLUMNS) for r in range(ROWS)]
where = np.array([center(*x) for x in everything])
targets = np.array([geo_px(o[1], o[2]) for o in OBJECTS])
weight = np.array([{"city": 50.0}.get(o[3], 2.5 if o[3].startswith("park") else 1.0) for o in OBJECTS])


def share_of(rings):
    """Jaka część pola leży wewnątrz granic: środek + 12 punktów."""
    offs = [(0, 0)] + [(k * HEX_X * math.cos(a), k * HEX_Y * math.sin(a)) for k in (.45, .8) for a in np.arange(6) * math.pi / 3 + (.3 if k < .5 else 0)]
    return sum(inside((where[:, 0] + ox - FIT_X[1]) / FIT_X[0], (where[:, 1] + oy - FIT_Y[1]) / FIT_Y[0], rings).astype(float) for ox, oy in offs) / len(offs)


land_share, any_land = share_of(rings), share_of(coast)
# Pole, w którym naprawdę leży obiekt, zostaje nawet z mniejszym udziałem lądu
# (wyspy i wybrzeże: Świnoujście, Gdynia).
nearest = {int(((where - t) ** 2).sum(1).argmin()) for t in targets}
keep = np.array([land_share[i] >= .5 or i in nearest or hex_id(*everything[i]) in EDGE for i in range(len(everything))])
cells, c = [x for x, k in zip(everything, keep) if k], where[keep]
wet = any_land[keep] < .2       # pełne morze: tylko dla platformy, i na odwrót
at_sea = np.array([o[4] == SEA for o in OBJECTS])
cost = ((targets[:, None] - c[None]) ** 2).sum(2) * weight[:, None] + 1e9 * (at_sea[:, None] != wet[None])
cols = linear_sum_assignment(cost)[1]

geography = json.load(open(project + "/tools/geography/regions.json"))
macro_of, landscape_of = geography["macro_of"], geography["landscape_of"]

hexes = []
for (q, r), p in zip(cells, c):
    i = hex_id(q, r)
    region = geography["hexes"][i][0]
    hexes.append({
        "id": i, "q": q, "r": r, "lat": round((p[1] - FIT_Y[1]) / FIT_Y[0], 5), "lon": round((p[0] - FIT_X[1]) / FIT_X[0], 5),
        "terrain": A, "resource": "food", "resource_level": 100.0, "label_raw": region, "region": region,
        # Ostańce Jury widać z daleka, więc wystarczy jej skrawek na polu.
        "landscape": "limestone" if any(landscape_of[macro_of[m]] == "limestone" for m in geography["hexes"][i]) else landscape_of[macro_of[region]],
        "building": {"name": "Gospodarstwo rolne", "produces_resource": "food"},
    })

report = []
taken = set()
for o, k in zip(OBJECTS, cols):
    name, lat, lon, kind, terrain, res = o
    taken.add(k)
    hexes[k].update(terrain=terrain, resource=res or "none", label_raw=name, kind=kind,
                    building=None if res is None else {"name": name, "produces_resource": res})
    if terrain == SEA:
        hexes[k].update(region="Morze Bałtyckie", landscape="sea")
    report.append((np.hypot(*(np.array(geo_px(lat, lon)) - c[k])) * KM_PER_PX, name, hexes[k]["id"]))


def fill(entries, terrain, resource):
    for e in entries:
        name, lat, lon = e[:3]
        d = np.hypot(*(c - np.array(geo_px(lat, lon))).T)
        for k in [i for i in np.argsort(d) if i not in taken][:e[3] if len(e) > 3 else 1]:
            if d[k] > 2.4 * COL_W:
                continue
            taken.add(k)
            hexes[k].update(terrain=terrain, resource=resource, label_raw=name, building=None)
            if terrain == "mountain":
                hexes[k]["landscape"] = "mountain"


fill(LAKES, "water", "none")
fill(MOUNTAINS, "mountain", "none")
fill(FORESTS, "forest", "wood")
hexes.sort(key=lambda h: (h["q"], h["r"]))

# --- Kontrola ------------------------------------------------------------------
assert len({h["id"] for h in hexes}) == len(hexes)
assert sum("kind" in h for h in hexes) == len(OBJECTS), "obiekt bez własnego pola"
by = {(h["q"], h["r"]): h for h in hexes}


def neighbors(q, r):
    s = -1 if q & 1 else 0      # even-q: nieparzyste kolumny leżą wyżej
    return [n for n in ((q, r - 1), (q, r + 1), (q - 1, r + s), (q - 1, r + s + 1), (q + 1, r + s), (q + 1, r + s + 1)) if n in by]


def within(start, dist):
    seen = {start: 0}
    queue = [start]
    for x in queue:
        if seen[x] < dist:
            for n in neighbors(*x):
                if n not in seen and by[n]["terrain"] != "water":
                    seen[n] = seen[x] + 1
                    queue.append(n)
    return seen


land = [k for k, h in by.items() if h["terrain"] != "water"]
assert len(within(land[0], 999)) == len(land), "mapa rozcięta na części"



def bonus(h):
    """Co obiekt daje właścicielowi pola - patrz HexData.Bonus."""
    kind = h.get("kind", "")
    if h["terrain"] == P:
        return "park"
    if kind == "port" or h["label_raw"].startswith("Gazoport"):
        return "port"
    if kind == "castle":
        return "castle"
    return "heritage" if kind in ("church", "town", "monument", "mine_heritage") else ""


for h in hexes:
    if bonus(h):
        h["bonus"] = bonus(h)

# Pola za brzegiem Bałtyku, od których strony rysuje się plaża.
shore = {n for q, r in by for n in ((q, r - 1), (q, r + 1), (q - 1, r - (q & 1)), (q - 1, r - (q & 1) + 1), (q + 1, r - (q & 1)), (q + 1, r - (q & 1) + 1)) if n not in by}
centers = np.array([center(*n) for n in sorted(shore)])
dry = inside((centers[:, 0] - FIT_X[1]) / FIT_X[0], (centers[:, 1] - FIT_Y[1]) / FIT_Y[0], coast)
north = centers[:, 1] < geo_px(53.7, 19)[1]
sea = [list(n) for n, d, u in zip(sorted(shore), dry, north) if u and not d]

used = {h["region"] for h in hexes}
json.dump({
    "hexes": hexes, "sea": sea, "rivers": geography["rivers"],
    "macroregions": {m: a for m, a in macro_of.items() if m in used},
}, open(project + "/data/map_data.json", "w"), ensure_ascii=False, indent=1)

# --- Jeziora -------------------------------------------------------------------
# Obraz odległości od brzegu: 128 = brzeg, jaśniej = głębiej, 1 teksel = 1,5 px
# mapy, LAKE_RANGE px w każdą stronę (te same liczby w scenes/terrain_view.gd).
LAKE_STEP, LAKE_RANGE, LAKE_ORIGIN = 1.5, 12.0, -60
water = np.asarray(Image.open(project + "/tools/geography/lakes.png").convert("L")) > 127
y, x = np.mgrid[0:water.shape[0], 0:water.shape[1]] * LAKE_STEP + LAKE_ORIGIN
water = ndimage.distance_transform_edt(~water) * LAKE_STEP <= 1.6    # odrobinę większe, żeby były czytelne
for h in hexes:
    px, py = center(h["q"], h["r"])
    if h["terrain"] in (C, P, "mountain", "water", SEA):
        water &= ((x - px) / HEX_X) ** 2 + ((y - py) / HEX_Y) ** 2 > .95 ** 2       # pole ma własny model
        continue
    water &= ((x - px) / HEX_X) ** 2 + ((y - py) / HEX_Y) ** 2 > .20 ** 2           # tu staje ludzik
    if h["building"] or "kind" in h:                                              # a tu budynek
        size = .60 if "kind" in h else .44
        water &= ((x - px) / HEX_X + .28) ** 2 + ((y - py) / HEX_Y + .27) ** 2 > size ** 2
water = ndimage.binary_opening(water)
label, count = ndimage.label(water)
water &= (ndimage.sum(water, label, range(count + 1)) > 12)[label]
water = drop_river_lakes(water, geography["rivers"], LAKE_STEP, LAKE_ORIGIN)
depth = (ndimage.distance_transform_edt(water) - ndimage.distance_transform_edt(~water)) * LAKE_STEP
depth = ndimage.gaussian_filter(depth, .8)
Image.fromarray(np.clip(128 + depth / LAKE_RANGE * 127, 0, 255).astype("uint8")).save(project + "/assets/map/lakes.png")

# --- Rzeźba terenu ---------------------------------------------------------------
# Jasność zboczy przy świetle z północnego zachodu: 128 = płasko. Siła zależy od
# krajobrazu, a na granicy krain przechodzi łagodnie.
RELIEF = {"lakeland": .25, "upland": .70, "limestone": .80, "foothill": 1.0, "mountain": 1.0}
small = 4                       # jeden teksel rzeźby = 4 teksele jezior
y, x = np.mgrid[0:water.shape[0]:small, 0:water.shape[1]:small] * LAKE_STEP + LAKE_ORIGIN
rng = np.random.default_rng(1025)
height = sum(ndimage.gaussian_filter(rng.standard_normal(x.shape), s) * s ** 1.7 for s in (2.6, 4.6))
slope = ndimage.sobel(height, 0) * .75 + ndimage.sobel(height, 1) * .65
slope = np.tanh(slope / slope.std() * .75)
distance, strength = np.full(x.shape, 1e9), np.zeros(x.shape)
for h in hexes:
    px, py = center(h["q"], h["r"])
    d = ((x - px) / HEX_X) ** 2 + ((y - py) / HEX_Y) ** 2
    strength = np.where(d < distance, RELIEF.get(h["landscape"], 0.0) if h["terrain"] not in (C, "water") else 0.0, strength)
    distance = np.minimum(d, distance)
slope *= ndimage.gaussian_filter(strength, 2.0)
Image.fromarray(np.clip(128 + slope * 127, 0, 255).astype("uint8")).save(project + "/assets/map/relief.png")

print(len(hexes), "heksów;", {t: sum(h["terrain"] == t for h in hexes) for t in (A, "forest", "mountain", P, C, SEA, "water")})
report.sort(reverse=True)
print("odległość obiektu od środka jego pola: średnio %.1f km, najdalej:" % np.mean([x[0] for x in report]))
for d, n, i in report[:9]:
    print("  %5.1f km  %s (%s)" % (d, n, i))
for h in hexes:
    if h["terrain"] == C:
        near = within((h["q"], h["r"]), 5)
        counts = {}
        for k, dist in near.items():
            b = by[k]
            key = "las" if b["terrain"] == "forest" else (b["building"] or {}).get("produces_resource") if b["building"] else None
            if key and key != "none":
                counts.setdefault(key, []).append(dist)
        print(h["id"], h["label_raw"], {k: "%dx od %d" % (len(v), min(v)) for k, v in sorted(counts.items())})
