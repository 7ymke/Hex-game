"""Składa wyrenderowane PNG w zasoby gry: atlas kafelków + pionek.
Użycie: python pack.py KATALOG_KAFELKÓW KATALOG_PIONKA KATALOG_PROJEKTU"""
import glob
import os
import sys

from PIL import Image

tiles_dir, props_dir, project = sys.argv[1:4]
CENTER = (168, 216)   # środek heksa w wyrenderowanej komórce (render_tiles.py)
WIDTH, GAP = 4096, 4
sprites = []
for f in sorted(glob.glob(os.path.join(tiles_dir, "*.png"))):
    im = Image.open(f).convert("RGBA")
    # Ledwie widoczna poświata cienia powiększałaby wycinek drzewa sześć razy,
    # a tysiące drzew rysują się wtedy zauważalnie wolniej. Wygaszamy ją płynnie.
    im.putalpha(im.getchannel("A").point(lambda a: 0 if a <= 12 else min(a, (a - 12) * 4)))
    box = im.getchannel("A").getbbox()
    sprites.append((os.path.basename(f)[:-4], im.crop(box), box))
if sprites:
    # Układanie na półkach: od najwyższych, więc półki są prawie pełne.
    x = y = shelf = 0
    lines = {}
    places = []
    for name, im, box in sorted(sprites, key=lambda s: (-s[1].height, s[0])):
        if x + im.width > WIDTH:
            x, y, shelf = 0, y + shelf + GAP, 0
        shelf = max(shelf, im.height)
        places.append((im, x, y))
        lines[name] = '\t"%s": [%d, %d, %d, %d, %d, %d],' % (name, x, y, im.width, im.height, CENTER[0] - box[0], CENTER[1] - box[1])
        x += im.width + GAP
    atlas = Image.new("RGBA", (WIDTH, y + shelf))
    for im, px, py in places:
        atlas.paste(im, (px, py))
    os.makedirs(project + "/assets/map", exist_ok=True)
    atlas.save(project + "/assets/map/tiles.webp", quality=90, method=5, alpha_quality=95)
    with open(project + "/ui/tile_atlas.gd", "w") as out:
        out.write('''class_name TileAtlas
extends RefCounted
## PLIK GENEROWANY przez tools/art/pack.py - nie edytować ręcznie.
## Położenie każdego obrazka w assets/map/tiles.webp.

## Ile pikseli atlasu przypada na promień heksa (1 jednostka modelu 3D).
const PX_PER_RADIUS = 128.0

## nazwa -> [x, y, szerokość, wysokość, środek heksa względem wycinka (x, y)]
const INDEX = {
%s
}


static func has(tile_name: String) -> bool:
	return INDEX.has(tile_name)


static func region(tile_name: String) -> Rect2:
	var i = INDEX[tile_name]
	return Rect2(i[0], i[1], i[2], i[3])


static func origin(tile_name: String) -> Vector2:
	var i = INDEX[tile_name]
	return Vector2(i[4], i[5])
''' % "\n".join(lines[n] for n in sorted(lines)))
    print("atlas", atlas.size, len(sprites))

os.makedirs(project + "/assets/icons", exist_ok=True)
for f in glob.glob(os.path.join(props_dir, "*.png")):
    im = Image.open(f).convert("RGBA")
    im = im.crop(im.getbbox())
    name = os.path.basename(f)[:-4]
    im.save(project + "/assets/icons/%s.png" % name, optimize=True)
