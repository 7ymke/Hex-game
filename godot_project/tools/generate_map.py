"""Generator data/map_data.json - mapa Polski od nowa, z prawdziwej geografii.

Użycie: python generate_map.py countries-10m.json KATALOG_PROJEKTU
(countries-10m.json: pakiet npm `world-atlas`, dane Natural Earth, domena
publiczna; potrzebne numpy i scipy)

Plik wynikowy ma ten sam format co dotychczas (patrz HexData.from_dict i
MapData._attach_building), z dwoma nowymi, opcjonalnymi polami: `bonus`
(co pole daje właścicielowi, patrz HexData.Bonus) i `kind` - rodzaj
obiektu, od którego zależy wygląd kafelka.

Zasady:
1. Heks należy do mapy, jeśli przynajmniej połowa leży na lądzie w granicach
   Polski albo jeśli stoi na nim któryś z obiektów.
2. Każdy obiekt z listy OBJECTS dostaje DOKŁADNIE JEDNO pole, a żadne pole nie
   ma dwóch obiektów. Gdy kilka obiektów leży w jednym heksie (Śląsk!),
   rozsuwa je przypisanie o najmniejszej łącznej odległości (algorytm
   węgierski), a nie kolejność na liście.
3. Przesunięcie całej siatki jest dobrane tak, żeby obiekty trafiały jak
   najbliżej środków pól.
Zmiana listy = uruchom ponownie, potem tools/art/make_backdrop.py (plansza),
a wypisane na końcu stałe przepisz do scripts/player_setup.gd i
scenes/hex_map_view.gd."""
import json
import math
import sys

import numpy as np
from scipy.optimize import linear_sum_assignment

# Rozstaw siatki w pikselach świata gry (GameBalance.HEX_SIZE, HexGridUtils).
SIZE, GX, GY = 40.0, 1.122525, 0.890849
COL_W, ROW_H = SIZE * 1.5 * GX, SIZE * math.sqrt(3) * GY
# Odwzorowanie: ile pikseli na stopień długości/szerokości geograficznej
# (stosunek = cos 52 st., więc odległości są prawdziwe w obu kierunkach).
PX_LAT = 278.9
PX_LON = PX_LAT * math.cos(math.radians(52.0))
KM_PER_PX = 111.2 / PX_LAT

# nazwa, szerokość, długość, rodzaj, teren, surowiec, budynek?
P, A, C = "protected_area", "agricultural", "city"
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
    ("Park Narodowy Bory Tucholskie", 53.80, 17.55, "park_lake", P, None),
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
    ("Park Narodowy Ujście Warty", 52.58, 14.72, "park_wetland", P, None),
    ("Wielkopolski Park Narodowy", 52.28, 16.80, "park_lake", P, None),
    ("Wigierski Park Narodowy", 54.08, 23.08, "park_lake", P, None),
    ("Woliński Park Narodowy", 53.93, 14.48, "park_dunes", P, None),
    # Elektrownie. Produkują surowiec tylko te, przy których jest kopalnia
    # odkrywkowa (jeden kompleks górniczo-energetyczny).
    ("Kopalnia i elektrownia Bełchatów", 51.266, 19.330, "power_coal", A, "coal"),
    ("Kopalnia i elektrownia Turów", 50.948, 14.913, "power_coal", A, "coal"),
    ("Elektrownia Pątnów (Konin)", 52.303, 18.236, "power_coal", A, "none"),
    ("Elektrownia Kozienice", 51.667, 21.467, "power_coal", A, "none"),
    ("Elektrownia Opole", 50.752, 17.880, "power_coal", A, "none"),
    ("Elektrownia Połaniec", 50.437, 21.337, "power_coal", A, "none"),
    ("Elektrownia Rybnik", 50.137, 18.523, "power_coal", A, "none"),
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
    # Surowce strategiczne
    ("Gazoport w Świnoujściu", 53.908, 14.293, "gas", A, "gas"),
    ("Kopalnia gazu Odolanów", 51.570, 17.670, "gas", A, "gas"),
    ("Złoże gazu Przemyśl", 49.780, 22.770, "gas", A, "gas"),
    ("Kopalnia miedzi Lubin (KGHM)", 51.400, 16.200, "copper", A, "copper"),
    ("Huta miedzi Głogów (KGHM)", 51.685, 15.990, "copper", A, "copper"),
    ("Górnośląskie kopalnie węgla (Katowice)", 50.260, 19.020, "coal", A, "coal"),
    ("Kopalnia węgla Bogdanka", 51.328, 23.000, "coal", A, "coal"),
    ("Stara Kopalnia w Wałbrzychu", 50.770, 16.280, "coal", A, "coal"),
    ("Kopalnia niklu w Szklarach", 50.650, 16.830, "nickel", A, "nickel"),
    ("Kopalnia ropy Dębno (BMB)", 52.740, 14.690, "oil", A, "oil"),
    ("Kopalnia ropy Bóbrka", 49.620, 21.700, "oil", A, "oil"),
    ("Rafineria Płock", 52.588, 19.680, "oil", A, "oil"),
    ("Rafineria Gdańska", 54.345, 18.725, "oil", A, "oil"),
    # Przemysł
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
    ("Karkonosze", 50.80, 15.45, 1), ("Góry Sowie", 50.67, 16.50, 1), ("Masyw Śnieżnika", 50.22, 16.80, 2),
    ("Beskid Śląski", 49.65, 18.95, 2), ("Beskid Żywiecki", 49.50, 19.25, 1), ("Beskid Sądecki", 49.42, 20.75, 2),
    ("Podhale", 49.40, 20.05, 1), ("Bieszczady", 49.22, 22.35, 2),
]
LAKES = [("Jezioro Śniardwy", 53.75, 21.73), ("Jezioro Mamry", 54.10, 21.72), ("Jezioro Jeziorak", 53.72, 19.62)]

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


poland = next(g for g in topo["objects"]["countries"]["geometries"] if g["properties"]["name"] == "Poland")
rings = []
for poly in ([poland["arcs"]] if poland["type"] == "Polygon" else poland["arcs"]):
    pts = []
    for i in poly[0]:
        pts += arc(i)[1 if pts else 0:]
    rings.append(np.array(pts))


def inside(lon, lat):
    hit = np.zeros(np.shape(lon), bool)
    for r in rings:
        x, y = r[:, 0], r[:, 1]
        x2, y2 = np.roll(x, -1), np.roll(y, -1)
        for a, b, c, d in zip(x, y, x2, y2):
            if b != d:
                hit ^= ((b > lat) != (d > lat)) & (lon < (c - a) * (lat - b) / (d - b) + a)
    return hit


# --- Siatka --------------------------------------------------------------------
# Piksele "geograficzne" (bez przesunięcia siatki); y rośnie na południe.
def geo_px(lat, lon):
    return np.array([(lon - 14.0) * PX_LON, (55.0 - lat) * PX_LAT])


def center(q, r):
    axial = r - (q + (q & 1)) // 2
    return np.array([q * COL_W, (axial + q / 2) * ROW_H])


def grid(shift):
    """Heksy (q, r) leżące w Polsce dla danego przesunięcia siatki."""
    cells = [(q, r) for q in range(-1, 29) for r in range(-2, 32)]
    c = np.array([center(*x) for x in cells]) + shift
    # Udział lądu: środek + 12 punktów wewnątrz heksa.
    offs = [(0, 0)] + [(k * SIZE * GX * math.cos(a), k * SIZE * GY * math.sin(a)) for k in (.45, .8) for a in np.arange(6) * math.pi / 3 + (.3 if k < .5 else 0)]
    share = sum(inside((c[:, 0] + ox) / PX_LON + 14.0, 55.0 - (c[:, 1] + oy) / PX_LAT).astype(float) for ox, oy in offs) / len(offs)
    # Pole, w którym naprawdę leży obiekt, zostaje nawet z mniejszym udziałem
    # lądu (wyspy i wybrzeże: Świnoujście, Gdynia).
    nearest = {int(((c - t) ** 2).sum(1).argmin()) for t in targets}
    keep = (share >= .5) | np.array([i in nearest for i in range(len(cells))])
    return [x for x, k in zip(cells, keep) if k], c[keep]


targets = np.array([geo_px(o[1], o[2]) for o in OBJECTS])
weight = np.array([{"city": 8.0}.get(o[3], 2.5 if o[3].startswith("park") else 1.0) for o in OBJECTS])


def assign(c):
    cost = ((targets[:, None] - c[None]) ** 2).sum(2) * weight[:, None]
    rows, cols = linear_sum_assignment(cost)
    return cols, cost[rows, cols].sum()


best = None
for sx in np.arange(0, 1, .25):
    for sy in np.arange(0, 1, .25):
        shift = np.array([sx * COL_W, sy * ROW_H])
        cells, c = grid(shift)
        cols, total = assign(c)
        if best is None or total < best[0]:
            best = (total, shift, cells, c, cols)
_, shift, cells, c, cols = best

# Kolumna A = pierwsza na zachodzie, wiersz 1 = pierwszy na północy. Kolumny
# przesuwamy o parzystą liczbę, żeby nie zmienić układu "even-q".
q0 = min(q for q, r in cells)
q0 -= q0 % 2
r0 = min(r for q, r in cells)
shift = shift + center(q0, r0)
cells = [(q - q0, r - r0) for q, r in cells]


def hex_id(q, r):
    return (chr(65 + q) if q < 26 else "A" + chr(39 + q)) + str(r + 1)


hexes = []
for (q, r), p in zip(cells, c):
    hexes.append({
        "id": hex_id(q, r), "q": q, "r": r, "lat": round(55.0 - p[1] / PX_LAT, 5), "lon": round(p[0] / PX_LON + 14.0, 5),
        "terrain": A, "resource": "food", "resource_level": 100.0, "label_raw": "Obszar rolniczy",
        "building": {"name": "Gospodarstwo rolne", "produces_resource": "food"},
    })

report = []
taken = set()
for o, k in zip(OBJECTS, cols):
    name, lat, lon, kind, terrain, res = o
    taken.add(k)
    hexes[k].update(terrain=terrain, resource=res or "none", label_raw=name, kind=kind,
                    building=None if res is None else {"name": name, "produces_resource": res})
    report.append((np.hypot(*(geo_px(lat, lon) - c[k])) * KM_PER_PX, name, hexes[k]["id"]))


def fill(entries, terrain, resource):
    for e in entries:
        name, lat, lon = e[:3]
        d = np.hypot(*(c - geo_px(lat, lon)).T)
        for k in [i for i in np.argsort(d) if i not in taken][:e[3] if len(e) > 3 else 1]:
            if d[k] > 2.4 * COL_W:
                continue
            taken.add(k)
            hexes[k].update(terrain=terrain, resource=resource, label_raw=name, building=None)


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

json.dump({"hexes": hexes}, open(project + "/data/map_data.json", "w"), ensure_ascii=False, indent=1)
print(len(hexes), "heksów;", {t: sum(h["terrain"] == t for h in hexes) for t in (A, "forest", "mountain", P, C, "water")})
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
print("GEO_FIT_X = Vector3(%.5f, 0.0, %.5f)" % (PX_LON, -14.0 * PX_LON - shift[0]))
print("GEO_FIT_Y = Vector3(0.0, %.5f, %.5f)" % (-PX_LAT, 55.0 * PX_LAT - shift[1]))
