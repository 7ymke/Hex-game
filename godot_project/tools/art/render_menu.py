"""Tło ekranu głównego: diorama z tych samych kafelków, z perspektywą.
Użycie: python render_menu.py plik.png [skala] [próbki]"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import hexlib
import tiles
from hexlib import *

out = sys.argv[1]
scale = float(sys.argv[2]) if len(sys.argv) > 2 else 1.0
sc = hexlib.setup(samples=int(sys.argv[3]) if len(sys.argv) > 3 else 96, sun_energy=4.4, sky=.62,
                  sky_color=(.55, .7, 1.0), sun_color=(1.0, .8, .56))
sun = bpy.data.objects["Sun"]
sun.rotation_euler = Vector((.8, .28, -.62)).to_track_quat("-Z", "Y").to_euler()
hexlib.set_season("summer")

LAYOUT = {
    (2, 0): lambda: tiles.city("gdansk"), (4, 2): lambda: tiles.city("krakow"), (1, 4): lambda: tiles.city("warszawa"),
    (5, 5): lambda: tiles.city("wroclaw"), (3, 1): lambda: tiles.forest(2), (5, 1): lambda: tiles.protected(0), (0, 2): lambda: tiles.protected(1),
    (4, 4): lambda: tiles.forest(2), (6, 3): lambda: tiles.protected(1), (2, 5): lambda: tiles.forest(2), (7, 4): lambda: tiles.mountain(0), (6, 6): lambda: tiles.mountain(1),
    (7, 6): lambda: tiles.mountain(0), (4, 6): lambda: tiles.forest(2), (-1, 5): lambda: tiles.forest(2), (1, 7): lambda: tiles.mountain(1), (3, 7): lambda: tiles.mountain(0),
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
            tiles.field(v)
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
