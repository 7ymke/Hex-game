"""Użycie: python render_tiles.py KATALOG_WYJŚCIOWY [regex] [i/n]  (wymaga `pip install bpy`)"""
import json
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import hexlib
import tiles

# Komórka jest większa niż heks (256 px), żeby zmieściły się cienie i szczyty;
# pack.py i tak przycina każdy obrazek do zawartości.
CELL_W, CELL_H, CENTER_Y, PX_PER_UNIT = 336, 344, 216, 128

SMALL = ("pine", "leaf", "blossom", "bush", "stump", "log", "hay", "sheep", "pond", "ship", "crag")

out = sys.argv[1]
pattern = re.compile(sys.argv[2] if len(sys.argv) > 2 else ".")
part, parts = (int(x) for x in (sys.argv[3] if len(sys.argv) > 3 else "0/1").split("/"))
os.makedirs(out, exist_ok=True)
sc = hexlib.setup(samples=28, threads=max(1, (os.cpu_count() or 4) // parts))
hexlib.GROUND = False
hexlib.camera(CELL_W, CELL_H, PX_PER_UNIT, CENTER_Y)
names = [n for n in tiles.catalogue() if pattern.search(n)]
for i, n in enumerate(names):
    if i % parts != part:
        continue
    season, fn = tiles.catalogue()[n]
    hexlib.clear()
    hexlib.set_season(season)
    hexlib.PLANTED = [] if n.startswith(tiles.PLANTED_MODELS) else None
    fn()
    if hexlib.PLANTED is not None:
        with open(os.path.join(out, n + ".json"), "w") as f:
            json.dump(tiles.planted_trees(hexlib.PLANTED), f)
    # Drobiazgi zajmują sam środek komórki - reszty nie ma po co liczyć.
    small = n.startswith(SMALL)
    sc.render.use_border = small
    sc.render.border_min_x, sc.render.border_max_x = .30, .74
    sc.render.border_min_y, sc.render.border_max_y = .20, .62
    sc.render.filepath = os.path.join(out, n + ".png")
    hexlib.bpy.ops.render.render(write_still=True)
print("GOTOWE", part, len(names))
