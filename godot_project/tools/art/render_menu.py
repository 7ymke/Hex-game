"""Tło ekranu głównego: diorama z tych samych kafelków, z perspektywą.
Użycie: python render_menu.py plik.png [skala] [próbki]"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import hexlib
import tiles
from hexlib import *
from tiles import pond, road

out = sys.argv[1]
scale = float(sys.argv[2]) if len(sys.argv) > 2 else 1.0
sc = hexlib.setup(samples=int(sys.argv[3]) if len(sys.argv) > 3 else 96, sun_energy=4.4, sky=.62,
                  sky_color=(.55, .7, 1.0), sun_color=(1.0, .8, .56))
sun = bpy.data.objects["Sun"]
sun.rotation_euler = Vector((.8, .28, -.62)).to_track_quat("-Z", "Y").to_euler()
hexlib.set_season("summer")


# Kafelki z własną podstawą - menu to diorama z klocków, w odróżnieniu od mapy
# gry, gdzie podłoże jest ciągłe.

def parcels(cuts, angle, crops, h=0.018):
    """Dzieli heks na równoległe działki (charakterystyczne dla polskiej wsi)."""
    nx, ny = math.cos(angle), math.sin(angle)
    edges = [-2.0] + list(cuts) + [2.0]
    inner = hexpoly(TILE_R - 0.055)
    for i, crop in enumerate(crops):
        p = clip(clip(inner, nx, ny, edges[i + 1] - 0.012), -nx, -ny, -edges[i] - 0.012)
        if len(p) < 3 or crop is None:
            continue
        striped = crop.startswith("crop")
        prism(p, -0.01, h + (0.012 if crop in ("crop_a", "crop_b") else 0.0),
              mat(crop, stripes=(-angle if striped else None), noise=0.12), 0.006)


def field(v):
    s = "summer"
    slab("grass")
    rng = random.Random(100 + v)
    if v == 0:
        parcels([-.45, -.05, .4], 0.25, ["crop_a", "crop_d", "crop_c", "crop_b"])
        for i in range(4):
            tree(.52 + i * .03, .52 - i * .28, .85, i)
    elif v == 1:
        parcels([-.2, .35], 1.2, ["crop_b", "crop_a", "grass2"])
        for i, p in enumerate(((-.1, .62), (.12, .64), (.36, .56), (.6, .3))):
            tree(*p, .95, i + 5)
    elif v == 2:
        parcels([.05], 2.2, ["crop_a", "grass2"])
        for x, y in ((.35, -.2), (.52, .05), (.16, -.45), (-.1, -.6), (.42, -.45)):
            cyl(x, y, .03, .055, .055, .075, mat("hay", nscale=22), 12, bevel=.006)
    elif v == 3:
        parcels([-.3, .3], 0.0, ["crop_d", "grass2", "crop_d"])
        for ix in range(3):
            for iy in range(4):
                tree(.38 + ix * .16 - (iy % 2) * .03, .42 - iy * .24, .62, ix * 7 + iy, "leaf2")
    elif v == 4:
        parcels([-.35, .15], 2.6, ["crop_c", "crop_a", "crop_d"])
        pond(.36, -.34, .2, .14, 4)
        bush(.6, -.2, 1, 3)
        bush(.17, -.55, 1.1, 4)
        tree(.62, -.1, .8, 8)
    elif v == 5:
        parcels([-.35, .2], 0.5, ["crop_b", "crop_c", "crop_a"])
        road([(-.86, -.12), (-.3, -.08), (.2, -.3), (.62, -.55)])
        for i, p in enumerate(((.3, -.12), (.48, -.24), (-.6, -.3))):
            tree(*p, .8, i + 20)
    elif v == 6:
        parcels([.3], 1.9, ["grass2", "crop_a"])
        for i, p in enumerate(scatter(rng, 9, .15, lambda x, y: x > .25 and y < .35)):
            (pine if i % 3 else tree)(*p, .85, i + 30)
    elif v == 7:
        parcels([-.5, -.2, .1, .42], 1.0, ["crop_a", "crop_c", "crop_b", "crop_d", "crop_a"])
        for i, p in enumerate(((.7, .1), (.66, -.12))):
            bush(*p, 1.2, i)
    elif v == 8:
        parcels([-.1], 0.8, ["grass", "grass2"])
        for a, b in (((.05, .5), (.7, .28)), ((.7, .28), (.6, -.45)), ((.6, -.45), (-.05, -.6))):
            n = 5
            for i in range(n + 1):
                x, y = a[0] + (b[0] - a[0]) * i / n, a[1] + (b[1] - a[1]) * i / n
                box(x, y, 0, .018, .018, .08, mat("wood"))
            beam((*a, .055), (*b, .055), .014, mat("wood"))
        if s != "winter":
            for i, (x, y) in enumerate(((.3, .2), (.42, -.1), (.2, -.3), (.48, -.32), (.05, -.45))):
                blob(x, y, .05, .045, mat("sheep", noise=.05), .8, .1, i)
                blob(x - .045, y - .01, .062, .02, mat("dark"), 1, .0, i)
    elif v == 9:
        parcels([-.25, .25], 1.57, ["crop_d", "crop_a", "crop_b"])
        for i in range(5):
            cyl(.75 - i * .14, -.44 - (i % 2) * .02, 0, .02, .02, .06, mat("trunk", snow=False), 6)
            blob(.75 - i * .14, -.44 - (i % 2) * .02, .17, .06, mat("leaf", noise=.2), 2.0, .1, i)


def forest(density):
    """density: 2 = pełny las, 1 = przerzedzony, 0 = wyrąb."""
    slab("grass2")
    rng = random.Random(7)
    n = {2: 44, 1: 18, 0: 5}[density]
    pts = scatter(rng, 44, .155, lambda x, y: x * x + (y + .05) ** 2 > .035)
    keep = set(rng.sample(range(len(pts)), min(n, len(pts))))
    for i, p in enumerate(pts):
        if i in keep:
            if i % 4 == 0:
                tree(*p, rng.uniform(1.0, 1.25), i)
            else:
                pine(*p, rng.uniform(.95, 1.3), i)
        elif i % 2 == 0:
            cyl(*p, 0, .03, .026, .045, mat("wood", snow=False), 8)
    if density < 2:
        for i, (x, y) in enumerate(((.35, -.35), (.42, -.42)) if density else ((.35, -.35), (.42, -.42), (-.4, -.3), (.1, .4))):
            beam((x - .14, y, .04 + .0 * i), (x + .14, y + .05, .04), .055, mat("wood"))


def mountain(v):
    slab("stone2", "stone2")
    rng = random.Random(v)
    for x, y, r, h in (((-.2, .2, .5, .75), (.35, .12, .4, .55), (0, -.3, .38, .36), (-.55, -.05, .28, .3)) if v == 0 else ((.15, .2, .52, .8), (-.4, .12, .38, .5), (.4, -.28, .33, .35))):
        o = cyl(x, y, -.01, r, .02, h, mat("stone", noise=.2), 9, rng.random() * 3)
        cyl(x, y, h * .66, r * .36, 0, h * .36, mat("white", noise=.03), 9, rng.random())
    for i, p in enumerate(((-.5, -.42), (-.3, -.55), (.62, -.05), (.1, -.62))):
        pine(*p, .8, i)


LAYOUT = {
    (2, 0): lambda: tiles.city("gdansk"), (4, 2): lambda: tiles.city("krakow"), (1, 4): lambda: tiles.city("warszawa"),
    (5, 5): lambda: tiles.city("wroclaw"), (3, 1): lambda: forest(2), (5, 1): lambda: tiles.protected(0), (0, 2): lambda: tiles.protected(1),
    (4, 4): lambda: forest(2), (6, 3): lambda: tiles.protected(1), (2, 5): lambda: forest(2), (7, 4): lambda: mountain(0), (6, 6): lambda: mountain(1),
    (7, 6): lambda: mountain(0), (4, 6): lambda: forest(2), (-1, 5): lambda: forest(2), (1, 7): lambda: mountain(1), (3, 7): lambda: mountain(0),
}
rng = random.Random(3)
for q in range(-4, 11):
    for r in range(-1, 10):
        # Linia brzegowa: na dole-lewo zostaje morze.
        if (r + q * .22 < -.1) or (q < 0 and r < 1 - q * .9) or (r == 0 and q in (0, 5)):
            continue
        x = 1.5 * q
        y = SQ3 * (r + (q % 2) * .5)
        OFFSET[0], OFFSET[1], OFFSET[2] = x, y, rng.uniform(-.03, .03)
        before = set(bpy.data.objects)
        fn = LAYOUT.get((q, r))
        if fn:
            OFFSET[0] = OFFSET[1] = OFFSET[2] = 0.0
            fn()
            bpy.context.view_layer.update()
            for o in set(bpy.data.objects) - before:
                o.matrix_world = Matrix.Translation((x, y, 0)) @ o.matrix_world
        else:
            OFFSET[0] = OFFSET[1] = OFFSET[2] = 0.0
            v = rng.randrange(10)
            field(v)
            if rng.random() < .55:
                tiles.farm(v % 3, True)
            bpy.context.view_layer.update()
            for o in set(bpy.data.objects) - before:
                o.matrix_world = Matrix.Translation((x, y, 0)) @ o.matrix_world
OFFSET[0] = OFFSET[1] = OFFSET[2] = 0.0

# Morze
FIXED["sea"] = "2a7f93"
m = mat("sea", rough=.16, noise=.1, nscale=.7, snow=False)
nt = m.node_tree
b = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
tex = nt.nodes.new("ShaderNodeTexNoise")
tex.inputs["Scale"].default_value = 3.2
tex.inputs["Detail"].default_value = 5
geo = nt.nodes.new("ShaderNodeNewGeometry")
nt.links.new(geo.outputs["Position"], tex.inputs["Vector"])
bump = nt.nodes.new("ShaderNodeBump")
bump.inputs["Strength"].default_value = .35
bump.inputs["Distance"].default_value = .12
nt.links.new(tex.outputs[0], bump.inputs["Height"])
nt.links.new(bump.outputs[0], b.inputs["Normal"])
add([(-60, -60, -.12), (70, -60, -.12), (70, 90, -.12), (-60, 90, -.12)], [(0, 1, 2, 3)], m)

# Żaglówki i pionki graczy
for x, y, s in ((-1.5, -1.3, .95), (1.3, -2.6, .9), (-3.4, -.1, .8), (5.6, -1.9, .95), (8.2, .1, .7)):
    hull = [(-.34, 0), (-.2, -.1), (.22, -.1), (.4, 0), (.22, .1), (-.2, .1)]
    prism([(x + a * s, y + c * s) for a, c in hull], -.13, .0, mat("wood2", snow=False), .01)
    beam((x, y, 0), (x, y, .75 * s), .03, mat("wood", snow=False))
    add([(x + .03, y, .1 * s), (x + .36 * s, y, .12 * s), (x + .03, y, .72 * s)], [(0, 1, 2)], mat("white", snow=False))
    add([(x - .03, y, .1 * s), (x - .28 * s, y, .14 * s), (x - .03, y, .6 * s)], [(0, 1, 2)], mat("red", snow=False))

sc.render.film_transparent = False
cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
bpy.context.collection.objects.link(cam)
sc.camera = cam
cam.data.lens = 42
cam.location = (1.0, -9.6, 6.6)
target = Vector((2.7, 2.6, 0))
cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
cam.data.dof.use_dof = True
cam.data.dof.focus_distance = (Vector((3.4, 1.6, 0)) - cam.location).length
cam.data.dof.aperture_fstop = .55
# Lekka mgiełka w głębi - świat w kolorze ciepłego nieba.
sc.world.node_tree.nodes["Background"].inputs[0].default_value = (.62, .74, .95, 1)
sc.render.resolution_x, sc.render.resolution_y = 1920, 1080
sc.render.resolution_percentage = int(100 * scale)
sc.render.filepath = out
bpy.ops.render.render(write_still=True)
