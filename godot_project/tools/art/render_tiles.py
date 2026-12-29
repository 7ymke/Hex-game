"""Użycie: python render_tiles.py KATALOG_WYJŚCIOWY [regex] [i/n]  (wymaga `pip install bpy`)"""
import os
import re
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import hexlib
import tiles

CELL_W, CELL_H, CENTER_Y, PX_PER_UNIT = 272, 300, 196, 128

out = sys.argv[1]
pattern = re.compile(sys.argv[2] if len(sys.argv) > 2 else ".")
part, parts = (int(x) for x in (sys.argv[3] if len(sys.argv) > 3 else "0/1").split("/"))
os.makedirs(out, exist_ok=True)
sc = hexlib.setup(samples=40, threads=max(1, (os.cpu_count() or 4) // parts))
hexlib.camera(CELL_W, CELL_H, PX_PER_UNIT, CENTER_Y)
names = [n for n in tiles.catalogue() if pattern.search(n)]
for i, n in enumerate(names):
    if i % parts != part:
        continue
    season, fn, overlay = tiles.catalogue()[n]
    hexlib.clear()
    hexlib.set_season(season)
    fn()
    if overlay:
        tiles.catcher()
    sc.render.filepath = os.path.join(out, n + ".png")
    hexlib.bpy.ops.render.render(write_still=True)
print("GOTOWE", part, len(names))
