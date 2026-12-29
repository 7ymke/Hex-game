"""Składa wyrenderowane PNG w zasoby gry: atlas kafelków + ikony.
Użycie: python pack.py KATALOG_KAFELKÓW KATALOG_IKON KATALOG_PROJEKTU"""
import glob
import os
import sys

from PIL import Image

tiles_dir, props_dir, project = sys.argv[1:4]
COLS = 15
files = sorted(glob.glob(os.path.join(tiles_dir, "*.png")))
if files:
    w, h = Image.open(files[0]).size
    rows = -(-len(files) // COLS)
    atlas = Image.new("RGBA", (COLS * w, rows * h))
    lines = []
    for i, f in enumerate(files):
        atlas.paste(Image.open(f).convert("RGBA"), ((i % COLS) * w, (i // COLS) * h))
        lines.append('\t"%s": %d,' % (os.path.basename(f)[:-4], i))
    os.makedirs(project + "/assets/map", exist_ok=True)
    atlas.save(project + "/assets/map/tiles.webp", quality=90, method=5, alpha_quality=95)
    with open(project + "/ui/tile_atlas.gd", "w") as out:
        out.write('''class_name TileAtlas
extends RefCounted
## PLIK GENEROWANY przez tools/art/pack.py - nie edytować ręcznie.
## Położenie każdego kafelka/nakładki w assets/map/tiles.webp.

const COLUMNS = %d
const CELL = Vector2(%d, %d)
## Środek heksa (punkt siatki) wewnątrz komórki atlasu.
const ORIGIN = Vector2(%d, 196)
## Ile pikseli atlasu przypada na promień heksa (1 jednostka modelu 3D).
const PX_PER_RADIUS = 128.0

const INDEX = {
%s
}


static func region(tile_name: String) -> Rect2:
	var i = INDEX[tile_name]
	return Rect2(Vector2(i %% COLUMNS, i / COLUMNS) * CELL, CELL)
''' % (COLS, w, h, w // 2, "\n".join(lines)))
    print("atlas", atlas.size, len(files))

os.makedirs(project + "/assets/icons", exist_ok=True)
for f in glob.glob(os.path.join(props_dir, "*.png")):
    im = Image.open(f).convert("RGBA")
    im = im.crop(im.getbbox())
    name = os.path.basename(f)[:-4]
    if name != "meeple":
        s = max(im.size)
        sq = Image.new("RGBA", (s, s))
        sq.paste(im, ((s - im.width) // 2, (s - im.height) // 2))
        im = sq.resize((96, 96), Image.LANCZOS)
    im.save(project + "/assets/icons/%s.png" % name, optimize=True)
