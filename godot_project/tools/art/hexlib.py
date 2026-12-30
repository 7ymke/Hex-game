"""Wspólna biblioteka modeli 3D dla generatora grafiki (Blender jako moduł `bpy`).

Wszystko jest modelowane w jednostkach, w których promień heksa = 1, a osie
to: X = wschód, Y = północ, Z = góra. Kamera kafelków jest ortograficzna i
nachylona o 52,5 stopnia nad horyzontem - NIE przypadkowo: siatka gry jest
spłaszczona przez HexGridUtils.GEO_SCALE_X/Y (0.890849 / 1.122525 = 0.7936),
a sin(52,5 st.) = 0.7936, więc regularny heks 3D widziany pod tym kątem
pokrywa się co do piksela z heksem rysowanym przez grę.
"""
import math
import random

import bpy  # musi być pierwszy - dopiero on udostępnia bmesh/mathutils
import bmesh
from mathutils import Matrix, Vector

SQ3 = math.sqrt(3.0)
ELEVATION = math.asin(0.890849 / 1.122525)
TILE_R = 0.985
SLAB = 0.16

SEASONS = ["spring", "summer", "autumn", "winter"]

PAL = {
    "spring": dict(
        grass="8fbf4d", grass2="6fa63c", crop_a="a9cf5a", crop_b="f2cf2f", crop_c="86603c", crop_d="7dbb4a",
        leaf="86c04a", leaf2="f0b7c8", pine="3f7a45", reed="a8b04a"),
    "summer": dict(
        grass="7ea348", grass2="648f3c", crop_a="e2b84f", crop_b="8fae48", crop_c="cf9f45", crop_d="668f3f",
        leaf="4f8f35", leaf2="6aa83c", pine="2f6b3c", reed="8f9c3c"),
    "autumn": dict(
        grass="a5a045", grass2="8b8a3a", crop_a="cfa765", crop_b="8a5c38", crop_c="b9803e", crop_d="a39a3f",
        leaf="d9772b", leaf2="c9432a", pine="3a6a3c", reed="b08a45"),
    "winter": dict(
        grass="ccd8e4", grass2="bccbd9", crop_a="d6dfe8", crop_b="b4c4d3", crop_c="c2b7a6", crop_d="c9d5e0",
        leaf="8f9aa0", leaf2="a3a9a8", pine="356452", reed="c5b994"),
}

FIXED = dict(
    earth="7a5233", earth2="5f3e26", trunk="6b4526", wall="f3e3c3", wall2="e8c990", brick="b5583c",
    roof="b4442f", roof2="963827", slate="4b5f73", copper_green="5fae97", stone="b9b0a0", stone2="8e8779",
    dark="2f3238", steel="aab4bd", steel2="7c8791", wood="9c6b3e", wood2="7a5130", road="cdb389",
    water="3b8fb0", water2="2f7a9c", ice="bfe0ee", coal="26262b", copper="d9824a", nickel="a9c2ae",
    white="f4f2ec", red="d63b2d", lamp="ffb347", gold="f2b632", cobble="c3b296", cobble2="a99879", hay="e0b850",
    ruin="8d8175", ruin2="6b6159", rust="8f5637", sand="ecd49a", sand2="c9a869", sandstone="d3b27c", limestone="ddd4bf", limestone2="bdb39c",
    kam1="e9a13b", kam2="d9694c", kam3="7fb0a8", kam4="f0d9a0", kam5="c98a9a", kam6="8fae6a",
    bison="5a3a24", sheep="f4efe4", oil="1d1f24", glass="9fd4e6", yellow="f0c020",
)

_season = "summer"
_mats = {}


def srgb(hexstr):
    out = []
    for i in (0, 2, 4):
        c = int(hexstr[i:i + 2], 16) / 255.0
        out.append(c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4)
    return (*out, 1.0)


def set_season(s):
    global _season
    _season = s


def color(name):
    return srgb(PAL[_season].get(name) or FIXED[name])


def mat(name, rough=0.85, metal=0.0, stripes=None, noise=0.16, nscale=7.0, snow=True, emit=0.0, stripe_scale=11.0):
    """Materiał z lekką zmiennością barwy; zimą powierzchnie zwrócone do góry
    dostają warstwę śniegu. `stripes` = kąt rzędów uprawy (radiany)."""
    key = (_season, name, rough, metal, stripes, noise, nscale, snow, emit, stripe_scale)
    if key in _mats:
        return _mats[key]
    m = bpy.data.materials.new("%s_%s" % (_season, name))
    m.use_nodes = True
    nt = m.node_tree
    bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metal
    base = color(name)

    def mix(fac, a, b):
        n = nt.nodes.new("ShaderNodeMix")
        n.data_type = "RGBA"
        for idx, v in ((0, fac), (6, a), (7, b)):
            if hasattr(v, "is_output"):
                nt.links.new(v, n.inputs[idx])
            else:
                n.inputs[idx].default_value = v
        return n.outputs[2]

    geo = nt.nodes.new("ShaderNodeNewGeometry")
    tex = nt.nodes.new("ShaderNodeTexNoise")
    tex.inputs["Scale"].default_value = nscale
    tex.inputs["Detail"].default_value = 3.0
    nt.links.new(geo.outputs["Position"], tex.inputs["Vector"])
    dark = tuple(c * (1.0 - noise * 1.6) for c in base[:3]) + (1.0,)
    light = tuple(min(1.0, c * (1.0 + noise)) for c in base[:3]) + (1.0,)
    ramp = nt.nodes.new("ShaderNodeMapRange")
    ramp.inputs[1].default_value, ramp.inputs[2].default_value = 0.3, 0.7
    nt.links.new(tex.outputs[0], ramp.inputs[0])
    col = mix(ramp.outputs[0], dark, light)

    if stripes is not None:
        rot = nt.nodes.new("ShaderNodeVectorRotate")
        rot.rotation_type = "Z_AXIS"
        rot.inputs["Angle"].default_value = stripes
        nt.links.new(geo.outputs["Position"], rot.inputs["Vector"])
        wave = nt.nodes.new("ShaderNodeTexWave")
        wave.inputs["Scale"].default_value = stripe_scale * 0.32
        wave.inputs["Distortion"].default_value = 0.5
        wave.inputs["Detail"].default_value = 1.0
        nt.links.new(rot.outputs[0], wave.inputs["Vector"])
        k = 0.62 if _season != "winter" else 0.72
        furrow = tuple(c * k for c in base[:3]) + (1.0,)
        col = mix(wave.outputs[1], furrow, col)
        bump = nt.nodes.new("ShaderNodeBump")
        bump.inputs["Strength"].default_value = 0.55
        bump.inputs["Distance"].default_value = 0.03
        nt.links.new(wave.outputs[1], bump.inputs["Height"])
        nt.links.new(bump.outputs[0], bsdf.inputs["Normal"])

    if _season == "winter" and snow and name not in PAL["winter"] or (_season == "winter" and name in ("pine", "leaf", "leaf2")):
        sep = nt.nodes.new("ShaderNodeSeparateXYZ")
        nt.links.new(geo.outputs["Normal"], sep.inputs[0])
        r2 = nt.nodes.new("ShaderNodeMapRange")
        r2.inputs[1].default_value, r2.inputs[2].default_value = ((0.55, 0.85) if name == "pine" else (0.4, 0.7))
        nt.links.new(sep.outputs[2], r2.inputs[0])
        col = mix(r2.outputs[0], col, srgb("dfe8f0"))

    nt.links.new(col, bsdf.inputs["Base Color"])
    if emit > 0.0:
        bsdf.inputs["Emission Color"].default_value = base
        bsdf.inputs["Emission Strength"].default_value = emit
    _mats[key] = m
    return m


def clear():
    for o in list(bpy.data.objects):
        if o.type == "MESH":
            me = o.data
            bpy.data.objects.remove(o)
            if me.users == 0:
                bpy.data.meshes.remove(me)


def add(verts, faces, material, bevel=0.0, smooth=False, segments=2):
    me = bpy.data.meshes.new("m")
    me.from_pydata([tuple(v) for v in verts], [], faces)
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if bevel > 0.0:
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bevel, segments=segments, affect="EDGES", profile=0.5)
    bm.to_mesh(me)
    bm.free()
    if smooth:
        for p in me.polygons:
            p.use_smooth = True
    me.materials.append(material)
    o = bpy.data.objects.new("o", me)
    bpy.context.collection.objects.link(o)
    if OFFSET[0] or OFFSET[1] or OFFSET[2]:
        o.location = OFFSET
    return o


OFFSET = [0.0, 0.0, 0.0]


def rot2(x, y, a):
    return x * math.cos(a) - y * math.sin(a), x * math.sin(a) + y * math.cos(a)


def prism(poly, z0, z1, material, bevel=0.0, **kw):
    n = len(poly)
    v = [(x, y, z0) for x, y in poly] + [(x, y, z1) for x, y in poly]
    f = [tuple(range(n))[::-1], tuple(range(n, 2 * n))] + [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)]
    return add(v, f, material, bevel, **kw)


def box(x, y, z, sx, sy, sz, material, rot=0.0, bevel=0.0, **kw):
    """Prostopadłościan: (x, y) środek podstawy, z = spód."""
    pts = [rot2(px * sx / 2, py * sy / 2, rot) for px, py in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    return prism([(x + a, y + b) for a, b in pts], z, z + sz, material, bevel, **kw)


def cyl(x, y, z, r0, r1, h, material, n=12, rot=0.0, bevel=0.0, smooth=False):
    v = []
    for r, zz in ((r0, z), (r1, z + h)):
        for i in range(n):
            a = rot + math.tau * i / n
            v.append((x + r * math.cos(a), y + r * math.sin(a), zz))
    if r1 <= 1e-5:
        v = v[:n] + [(x, y, z + h)]
        f = [tuple(range(n))[::-1]] + [(i, (i + 1) % n, n) for i in range(n)]
    else:
        f = [tuple(range(n))[::-1], tuple(range(n, 2 * n))] + [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)]
    return add(v, f, material, bevel, smooth)


def gable(x, y, z, sx, sy, h, material, rot=0.0, over=0.02):
    """Dach dwuspadowy, kalenica wzdłuż osi X (przed obrotem)."""
    a, b = sx / 2 + over, sy / 2 + over
    base = [(-a, -b, 0), (a, -b, 0), (a, b, 0), (-a, b, 0), (-a, 0, h), (a, 0, h)]
    v = [(x + rot2(p[0], p[1], rot)[0], y + rot2(p[0], p[1], rot)[1], z + p[2]) for p in base]
    return add(v, [(0, 1, 5, 4), (2, 3, 4, 5), (0, 4, 3), (1, 2, 5), (0, 3, 2, 1)], material)


def blob(x, y, z, r, material, squash=0.9, jitter=0.16, seed=0, sub=2, smooth=False):
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=sub, radius=r)
    rng = random.Random(seed)
    for v in bm.verts:
        v.co *= 1.0 + rng.uniform(-jitter, jitter)
        v.co.z *= squash
    me = bpy.data.meshes.new("b")
    bm.to_mesh(me)
    bm.free()
    if smooth:
        for p in me.polygons:
            p.use_smooth = True
    me.materials.append(material)
    o = bpy.data.objects.new("b", me)
    o.location = (x + OFFSET[0], y + OFFSET[1], z + OFFSET[2])
    bpy.context.collection.objects.link(o)
    return o


def beam(p0, p1, w, material):
    p0, p1 = Vector(p0), Vector(p1)
    d = p1 - p0
    q = d.to_track_quat("Z", "Y").to_matrix()
    v = []
    for t in (0, d.length):
        for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
            v.append(p0 + q @ Vector((sx * w / 2, sy * w / 2, t)))
    f = [(3, 2, 1, 0), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]
    return add(v, f, material)


def lathe(x, y, z, profile, material, n=24, smooth=True):
    v, f = [], []
    for r, h in profile:
        for i in range(n):
            a = math.tau * i / n
            v.append((x + r * math.cos(a), y + r * math.sin(a), z + h))
    for k in range(len(profile) - 1):
        for i in range(n):
            j = (i + 1) % n
            f.append((k * n + i, k * n + j, (k + 1) * n + j, (k + 1) * n + i))
    f.append(tuple(range(n))[::-1])
    f.append(tuple(range((len(profile) - 1) * n, len(profile) * n)))
    return add(v, f, material, smooth=smooth)


def hexpoly(r=TILE_R):
    return [(r * math.cos(math.radians(60 * i)), r * math.sin(math.radians(60 * i))) for i in range(6)]


def clip(poly, nx, ny, d):
    """Część wielokąta spełniająca nx*x + ny*y <= d (Sutherland-Hodgman)."""
    out = []
    for i in range(len(poly)):
        a, b = poly[i], poly[(i + 1) % len(poly)]
        da, db = nx * a[0] + ny * a[1] - d, nx * b[0] + ny * b[1] - d
        if da <= 0:
            out.append(a)
        if (da < 0 < db) or (db < 0 < da):
            t = da / (da - db)
            out.append((a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t))
    return out


# Kafelki mapy nie mają własnej podstawy: podłoże całej mapy to jedna ciągła
# warstwa (ui/terrain.gdshader), a z modeli zostają obiekty i ich cienie.
# Podstawę mają tylko samodzielne scenki (karty miast, obraz w menu).
GROUND = True


def shadow_plane():
    o = prism([(-3, -3), (3, -3), (3, 3), (-3, 3)], -.02, 0.0, mat("white", snow=False))
    o.is_shadow_catcher = True


def slab(top="grass", side="earth", **kw):
    if not GROUND:
        shadow_plane()
        return
    prism(hexpoly(TILE_R - 0.004), -SLAB, -0.05, mat(side, snow=False), 0.012)
    prism(hexpoly(), -0.06, 0.0, mat(top, **kw), 0.022, segments=3)


# --- przyroda ---------------------------------------------------------------

# Gdy to lista, drzewa i krzewy nie są modelowane, tylko zapisywane: (rodzaj, x,
# y, wielkość). Tak powstają parki i miasta - gra sama stawia w nich drzewa
# (TileAtlas.TREES), bo tylko osobne drzewa mogą kołysać się na wietrze.
PLANTED = None

def pine(x, y, s=1.0, seed=0, z=0.0):
    if PLANTED is not None:
        PLANTED.append(("pine", x, y, s))
        return
    rng = random.Random(seed)
    a = rng.random() * 3
    cyl(x, y, z, 0.022 * s, 0.018 * s, 0.09 * s, mat("trunk", snow=False), 6)
    for i, (r, h, zz) in enumerate(((0.115, 0.17, 0.06), (0.092, 0.15, 0.15), (0.066, 0.14, 0.235))):
        cyl(x, y, z + zz * s, r * s, 0.0, h * s, mat("pine", noise=0.2), 7, a + i)


def tree(x, y, s=1.0, seed=0, kind="leaf", z=0.0):
    if PLANTED is not None:
        PLANTED.append(("leaf" if kind == "leaf" else "blossom", x, y, s))
        return
    rng = random.Random(seed)
    cyl(x, y, z, 0.022 * s, 0.016 * s, 0.12 * s, mat("trunk", snow=False), 6)
    m = mat(kind, noise=0.2, nscale=12)
    blob(x, y, z + 0.18 * s, 0.105 * s, m, 0.95, 0.12, seed)
    blob(x + rng.uniform(-.05, .05) * s, y + rng.uniform(-.05, .03) * s, z + 0.25 * s, 0.07 * s, m, 0.95, 0.12, seed + 1)


def bush(x, y, s=1.0, seed=0, kind="leaf"):
    if PLANTED is not None:
        PLANTED.append(("bush", x, y, s))
        return
    blob(x, y, 0.03 * s, 0.06 * s, mat(kind, noise=0.2, nscale=12), 0.8, 0.14, seed)


def massif(r, h, seed, rock="stone", low="grass2", snowline=.6, rough=1.0):
    """Góra jako pofałdowana powierzchnia. U podstawy przechodzi w pełną
    przezroczystość, więc stapia się z każdym podłożem i z sąsiednią górą."""
    from mathutils import noise as mnoise
    n, ext = 96, r * 1.35
    rng = random.Random(seed)
    off = Vector((rng.uniform(-50, 50), rng.uniform(-50, 50), rng.uniform(-50, 50)))
    ridges = [rng.uniform(0, math.tau) for _ in range(5)]
    v, f = [], []
    for j in range(n + 1):
        for i in range(n + 1):
            x, y = (i / n * 2 - 1) * ext, (j / n * 2 - 1) * ext
            p = Vector((x, y, 0)) * (2.6 / r * .5) + off
            wx, wy = x + .10 * r * mnoise.noise(p * 1.7), y + .10 * r * mnoise.noise(p * 1.7 + Vector((9, 4, 0)))
            d, a = math.hypot(wx, wy) / r, math.atan2(wy, wx)
            reach = .80 + .14 * mnoise.noise(Vector((math.cos(a), math.sin(a), 0)) * 1.4 + off)
            ridge = max(math.cos(a - k) ** 25 if math.cos(a - k) > 0 else 0 for k in ridges)
            k = max(0.0, 1 - d / (reach + .28 * ridge))
            folds = 1 - abs(mnoise.noise(p * 2.3)) * 2
            z = k ** (1.0 + .55 * rough) * (.92 + .20 * ridge * min(1, d * 3)) + folds * .17 * rough * k * min(1, d * 4)
            z += mnoise.noise(p * 6) * .06 * rough * min(1, k * 3)
            v.append((x, y, z * h - .012))
    for j in range(n):
        for i in range(n):
            a = j * (n + 1) + i
            f.append((a, a + 1, a + n + 2, a + n + 1))
    m = mat(rock, noise=.24, nscale=9, snow=False).copy()
    nt = m.node_tree
    bsdf = next(q for q in nt.nodes if q.type == "BSDF_PRINCIPLED")
    base = bsdf.inputs["Base Color"].links[0].from_socket
    geo, tex, sep = nt.nodes.new("ShaderNodeNewGeometry"), nt.nodes.new("ShaderNodeTexNoise"), nt.nodes.new("ShaderNodeSeparateXYZ")
    tex.inputs["Scale"].default_value = 11.0
    nt.links.new(geo.outputs["Position"], tex.inputs["Vector"])
    nt.links.new(geo.outputs["Position"], sep.inputs[0])

    def band(z0, z1, wobble):
        """0 poniżej z0, 1 powyżej z1, z granicą poszarpaną szumem."""
        add_, rng_ = nt.nodes.new("ShaderNodeMath"), nt.nodes.new("ShaderNodeMapRange")
        add_.operation = "MULTIPLY_ADD"
        nt.links.new(tex.outputs[0], add_.inputs[0])
        add_.inputs[1].default_value = wobble
        nt.links.new(sep.outputs[2], add_.inputs[2])
        rng_.inputs[1].default_value, rng_.inputs[2].default_value = z0 + wobble / 2, z1 + wobble / 2
        nt.links.new(add_.outputs[0], rng_.inputs[0])
        return rng_.outputs[0]

    def mix(fac, a, b):
        q = nt.nodes.new("ShaderNodeMix")
        q.data_type = "RGBA"
        nt.links.new(fac, q.inputs[0])
        for idx, val in ((6, a), (7, b)):
            if hasattr(val, "is_output"):
                nt.links.new(val, q.inputs[idx])
            else:
                q.inputs[idx].default_value = val
        return q.outputs[2]

    col = mix(band(h * .05, h * .20, h * .22), color(low), base)
    if snowline < 1.0 or _season == "winter":
        line = min(snowline, .30) if _season == "winter" else snowline
        col = mix(band(h * line, h * (line + .07), h * .34), col, srgb("eef3f7"))
    nt.links.new(col, bsdf.inputs["Base Color"])
    out = next(q for q in nt.nodes if q.type == "OUTPUT_MATERIAL")
    clear_, blend = nt.nodes.new("ShaderNodeBsdfTransparent"), nt.nodes.new("ShaderNodeMixShader")
    nt.links.new(band(.0, .11, .09), blend.inputs[0])
    nt.links.new(clear_.outputs[0], blend.inputs[1])
    nt.links.new(bsdf.outputs[0], blend.inputs[2])
    nt.links.new(blend.outputs[0], out.inputs[0])
    return add(v, f, m, smooth=True)


def scatter(rng, n, mind, accept, tries=4000, r=0.86):
    pts = []
    for _ in range(tries):
        if len(pts) >= n:
            break
        x, y = rng.uniform(-r, r), rng.uniform(-r * SQ3 / 2, r * SQ3 / 2)
        if abs(x) * SQ3 + abs(y) > r * SQ3:
            continue
        if accept(x, y) and all((x - a) ** 2 + (y - b) ** 2 > mind * mind for a, b in pts):
            pts.append((x, y))
    return sorted(pts, key=lambda p: -p[1])


# --- budowle ----------------------------------------------------------------

def pane(*place, wall="wall"):
    """Szyba. Zimą, gdy szybko robi się ciemno, w większości okien pali się
    światło (zależnie od miejsca, więc każdy obrazek wychodzi zawsze tak samo);
    w ruinach nikt nie mieszka."""
    lit = _season == "winter" and wall not in ("ruin", "ruin2") and random.Random(repr([round(p, 3) for p in place])).random() < .7
    return mat("lamp", snow=False, emit=2.2) if lit else mat("slate", snow=False)


def house(x, y, s=1.0, rot=0.0, wall="wall", roof="roof", h=0.13, sx=0.2, sy=0.15, rh=0.11, chimney=True, z=0.0):
    box(x, y, z, sx * s, sy * s, h * s, mat(wall, noise=0.06, snow=False), rot)
    gable(x, y, z + h * s, sx * s, sy * s, rh * s, mat(roof, noise=0.12, nscale=20), rot, 0.018 * s)
    if chimney:
        cx, cy = rot2(sx * 0.28 * s, sy * 0.18 * s, rot)
        box(x + cx, y + cy, z + (h + 0.03) * s, 0.03 * s, 0.03 * s, 0.1 * s, mat("brick"), rot)
    dx, dy = rot2(0, -sy / 2 * s - 0.002, rot)
    box(x + dx, y + dy, z, 0.035 * s, 0.008 * s, 0.07 * s, mat("wood2", snow=False), rot)
    for k in (-0.3, 0.3):
        wx, wy = rot2(k * sx * s, -sy / 2 * s - 0.002, rot)
        box(x + wx, y + wy, z + 0.05 * s, 0.03 * s, 0.008 * s, 0.035 * s, pane(x, y, k, wall=wall), rot)


def tenement(x, y, w, h, wall, roof="roof", d=0.13, rot=0.0):
    """Kamienica: wąska, wysoka, szczytem do frontu, z rzędami okien."""
    box(x, y, 0, w, d, h, mat(wall, noise=0.05, snow=False), rot)
    gable(x, y, h, d, w, w * 0.75, mat(roof, noise=0.1, nscale=20), rot + math.pi / 2, 0.008)
    fx, fy = rot2(0, -d / 2 - 0.003, rot)
    for lvl in range(max(1, int(h / 0.075))):
        for k in (-0.25, 0.25):
            wx, wy = rot2(k * w, -d / 2 - 0.003, rot)
            box(x + wx, y + wy, 0.035 + lvl * 0.07, w * 0.2, 0.006, 0.035, pane(x, y, k, lvl), rot)


def tower(x, y, s, h, wall="brick", spire="copper_green", spire_h=0.25, n=4):
    a = math.pi / 4 if n == 4 else 0
    cyl(x, y, 0, s * 0.71 if n == 4 else s * 0.55, s * 0.71 if n == 4 else s * 0.55, h, mat(wall, noise=0.1, snow=False), n, a)
    cyl(x, y, h, s * 0.8 if n == 4 else s * 0.62, s * 0.8 if n == 4 else s * 0.62, 0.02, mat("stone"), n, a)
    cyl(x, y, h + 0.02, s * 0.66, 0.0, spire_h, mat(spire, noise=0.1), 8 if n != 4 else 4, a)
    for lvl in range(max(1, int(h / 0.12))):
        box(x, y - s / 2 - 0.002, 0.07 + lvl * 0.11, s * 0.22, 0.008, 0.05, pane(x, y, lvl) if _season == "winter" else mat("dark", snow=False))


def camera(px_w, px_h, px_per_unit, center_from_top, elevation=ELEVATION):
    sc = bpy.context.scene
    cam = bpy.data.objects.get("Cam")
    if cam is None:
        cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
        bpy.context.collection.objects.link(cam)
    sc.camera = cam
    cam.data.type = "ORTHO"
    big = max(px_w, px_h)
    cam.data.ortho_scale = big / px_per_unit
    cam.data.shift_x = 0.0
    cam.data.shift_y = (center_from_top - px_h / 2) / big
    cam.data.clip_end = 200
    d = 20
    cam.location = (0, -d * math.cos(elevation), d * math.sin(elevation))
    cam.rotation_euler = (math.pi / 2 - elevation, 0, 0)
    sc.render.resolution_x, sc.render.resolution_y = px_w, px_h
    sc.render.resolution_percentage = 100


def setup(samples=48, sun_energy=3.5, sky=0.8, sky_color=(0.62, 0.76, 1.0), sun_color=(1.0, 0.93, 0.8), threads=0):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    _mats.clear()
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.samples = samples
    sc.cycles.use_denoising = True
    sc.cycles.max_bounces = 4
    if threads:
        sc.render.threads_mode = "FIXED"
        sc.render.threads = threads
    sc.render.film_transparent = True
    sc.render.image_settings.file_format = "PNG"
    sc.render.image_settings.color_mode = "RGBA"
    sc.view_settings.view_transform = "Standard"
    sc.render.use_persistent_data = False
    w = bpy.data.worlds.new("W")
    sc.world = w
    w.use_nodes = True
    bg = next((n for n in w.node_tree.nodes if n.type == "BACKGROUND"), None)
    bg.inputs[0].default_value = (*sky_color, 1)
    bg.inputs[1].default_value = sky
    sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", "SUN"))
    sun.data.energy = sun_energy
    sun.data.angle = math.radians(5)
    sun.data.color = sun_color
    # Światło z lewej-góry ekranu (północny zachód), jak w całym UI.
    sun.rotation_euler = Vector((0.62, -0.42, -1.0)).to_track_quat("-Z", "Y").to_euler()
    bpy.context.collection.objects.link(sun)
    return sc
