"""Poprawki rzek po obrysowaniu ich z mapy (trace_regions.py).

- `join_mouths()`: każda rzeka jest obrysowana osobno, więc dopływy raz nie
  dochodziły do głównej rzeki, a raz ją przecinały. Teraz kończą się dokładnie
  w niej, a rzeka płynąca za granicę - dopiero za krawędzią mapy.
- `drop_river_lakes()`: szersze miejsca rzek są na mapie jeziorkami i wystawały
  spod naszej rzeki jak plamy (woła to generate_map.py).

Uruchomiony wprost, ten plik poprawia gotowe dane: tools/geography/regions.json,
data/map_data.json i assets/map/lakes.png.
"""
import json
import os

import numpy as np
from PIL import Image
from scipy import ndimage

FLOWS_INTO = {
    "Warta": "Odra", "Noteć": "Warta", "Bug": "Narew", "Narew": "Wisła", "San": "Wisła", "Dunajec": "Wisła",
    "Pilica": "Wisła", "Wieprz": "Wisła", "Nysa Kłodzka": "Odra", "Bóbr": "Odra", "Nysa Łużycka": "Odra",
    "Biebrza": "Narew", "Drwęca": "Wisła", "Brda": "Wisła",
}
LEAVES_AT = {"Łyna": [1118.0, 45.0]}  # punkt za granicą, już poza polami mapy
TAIL = 150.0  # tyle pikseli od ujścia szukamy pierwszego styku z główną rzeką


def curve(points):
    """Ta sama krzywa, którą rysuje scenes/hex_map_view.gd, gęsto spróbkowana.
    Zwraca punkty i numer odcinka, na którym leży każdy z nich."""
    out, segment = [], []
    n = len(points)
    tangent = np.array([(points[min(i + 1, n - 1)] - points[max(i - 1, 0)]) / 6 for i in range(n)])
    for i in range(n - 1):
        t = np.linspace(0, 1, 16, endpoint=False)[:, None]
        a, b, c, d = points[i], points[i] + tangent[i], points[i + 1] - tangent[i + 1], points[i + 1]
        out.append((1 - t) ** 3 * a + 3 * (1 - t) ** 2 * t * b + 3 * (1 - t) * t ** 2 * c + t ** 3 * d)
        segment += [i] * len(t)
    return np.vstack(out + [points[-1:]]), np.array(segment + [n - 2])


def join_mouths(rivers):
    by_name = {r["name"]: r for r in rivers}
    # Od głównych rzek w górę: Narew musi już dochodzić do Wisły, zanim dołączy do niej Bug.
    def depth(name):
        return 0 if name not in FLOWS_INTO else 1 + depth(FLOWS_INTO[name])
    for name in sorted((n for n in FLOWS_INTO if n in by_name), key=depth):
        river, main = by_name[name], by_name[FLOWS_INTO[name]]
        points = np.array(river["points"], float).reshape(-1, 2)
        line, segment = curve(points)
        target = curve(np.array(main["points"], float).reshape(-1, 2))[0]
        gaps = np.linalg.norm(line[:, None] - target[None], axis=2)
        to_end = np.append(np.cumsum(np.linalg.norm(np.diff(line, axis=0), axis=1)[::-1])[::-1], 0)
        touching = np.nonzero((to_end < TAIL) & (gaps.min(1) < main["width"] / 2))[0]
        last = touching[0] if len(touching) else len(line) - 1
        mouth = target[gaps[last].argmin()]
        kept = points[:segment[last] + 1] if len(touching) else points
        while len(kept) > 2 and np.linalg.norm(kept[-1] - mouth) < 6:
            kept = kept[:-1]
        points = np.vstack([kept, mouth])
        print("%s -> %s: koniec przesunięty o %.0f px" % (name, main["name"], np.linalg.norm(line[-1] - mouth)))
        river["points"] = [round(float(v), 1) for p in points for v in p]
    for name, outside in LEAVES_AT.items():
        if by_name[name]["points"][-2:] != outside:
            by_name[name]["points"] += outside
    return rivers


def drop_river_lakes(water, rivers, step, origin):
    """`water`: maska jezior (teksel = `step` px mapy, pierwszy leży w `origin`)."""
    label, count = ndimage.label(water)
    touched = np.zeros(count + 1, bool)
    for river in rivers:
        line = curve(np.array(river["points"], float).reshape(-1, 2))[0]
        bed = np.zeros(water.shape, bool)
        at = np.round((line - origin) / step).astype(int)
        inside = ((at >= 0) & (at < [water.shape[1], water.shape[0]])).all(1)
        bed[at[inside, 1], at[inside, 0]] = True
        near = ndimage.distance_transform_edt(~bed) * step < river["width"] / 2 + 3
        touched[np.unique(label[near])] = True
    touched[0] = False
    print("jeziorka w korytach rzek:", touched.sum())
    return water & ~touched[label]


if __name__ == "__main__":
    here = os.path.dirname(os.path.abspath(__file__))
    regions_path, map_path = here + "/geography/regions.json", here + "/../data/map_data.json"
    regions, game_map = (json.load(open(p, encoding="utf-8")) for p in (regions_path, map_path))
    regions["rivers"] = game_map["rivers"] = join_mouths(regions["rivers"])
    json.dump(regions, open(regions_path, "w", encoding="utf-8"), ensure_ascii=False, separators=(",", ":"))
    json.dump(game_map, open(map_path, "w", encoding="utf-8"), ensure_ascii=False, indent=1)

    lakes_path = here + "/../assets/map/lakes.png"
    old = np.asarray(Image.open(lakes_path)).astype(float)
    water = drop_river_lakes(old > 128, game_map["rivers"], 1.5, -60)
    # Ta sama odległość od brzegu co w generate_map.py, ale tylko tam, gdzie coś zniknęło.
    depth = (ndimage.distance_transform_edt(water) - ndimage.distance_transform_edt(~water)) * 1.5
    new = np.clip(128 + ndimage.gaussian_filter(depth, .8) / 12.0 * 127, 0, 255)
    changed = ndimage.binary_dilation((old > 128) & ~water, iterations=10)
    Image.fromarray(np.where(changed, new, old).astype("uint8")).save(lakes_path)
