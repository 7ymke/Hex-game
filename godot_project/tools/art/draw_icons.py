"""Rysowane ikony surowców, pieniędzy i prestiżu (kreskówkowe: gruby kontur,
płaskie cienie, światło z lewej u góry).
Użycie: python draw_icons.py KATALOG_PROJEKTU [KATALOG_WYNIKU]
(wymaga pillow i Chromium/Chrome; ścieżka do programu w zmiennej CHROMIUM)

Każda ikona to funkcja składająca SVG 128x128. Najpierw rysowana jest gruba,
ciemna sylwetka wszystkich kształtów, na niej same kształty z cieńszą kreską -
stąd jednolity kontur na zewnątrz i lżejsze linie w środku."""
import base64
import math
import os
import subprocess
import sys
import tempfile

from PIL import Image

INK = "#2b1709"
OUTER, INNER = 9, 3.2
SIZE = 192
_parts = []   # (ścieżka, kolor, [(ścieżka, kolor)], grubość kreski)


def shape(d, fill, shades=(), line=INNER):
    _parts.append((d, fill, list(shades), line))


def poly(pts):
    return "M" + "L".join("%.1f %.1f" % p for p in pts) + "Z"


def ellipse(cx, cy, rx, ry=None):
    ry = ry or rx
    return "M%.1f %.1fA%.1f %.1f 0 1 0 %.1f %.1fA%.1f %.1f 0 1 0 %.1f %.1fZ" % (
        cx - rx, cy, rx, ry, cx + rx, cy, rx, ry, cx - rx, cy)


def mix(a, b, t):
    a, b = ([int(c[i:i + 2], 16) for i in (1, 3, 5)] for c in (a, b))
    return "#" + "".join("%02x" % round(x + (y - x) * t) for x, y in zip(a, b))


def svg():
    out = []
    for d, _, _, _ in _parts:
        out.append('<path d="%s" fill="%s" stroke="%s" stroke-width="%s"/>' % (d, INK, INK, OUTER))
    for i, (d, fill, shades, line) in enumerate(_parts):
        out.append('<clipPath id="c%d"><path d="%s"/></clipPath><path d="%s" fill="%s"/><g clip-path="url(#c%d)">' % (i, d, d, fill, i))
        for shade in shades:
            out.append(shade if shade.startswith("<") else "")
        out.append("</g>")
        if line:
            out.append('<path d="%s" fill="none" stroke="%s" stroke-width="%s"/>' % (d, INK, line))
    _parts.clear()
    return '<svg xmlns="http://www.w3.org/2000/svg" viewBox="-3 -3 134 134" stroke-linejoin="round" stroke-linecap="round">%s</svg>' % "".join(out)


def f(d, color, opacity=1.0):
    return '<path d="%s" fill="%s" opacity="%s"/>' % (d, color, opacity)


def s(d, color, width, opacity=1.0):
    return '<path d="%s" fill="none" stroke="%s" stroke-width="%s" opacity="%s"/>' % (d, color, width, opacity)


def rock(pts, dark, light, top=.5, shift=(-3, -5)):
    """Bryła z płaskim wierzchem i ściankami jaśniejszymi od strony światła."""
    cx = sum(p[0] for p in pts) / len(pts) + shift[0]
    cy = sum(p[1] for p in pts) / len(pts) + shift[1]
    inner = [(cx + (x - cx) * top, cy + (y - cy) * top) for x, y in pts]
    shades = []
    for i in range(len(pts)):
        j = (i + 1) % len(pts)
        nx, ny = pts[j][1] - pts[i][1], pts[i][0] - pts[j][0]
        n = math.hypot(nx, ny)
        lit = (nx * -.55 + ny * -.83) / n * .5 + .5
        c = mix(dark, light, lit * .8)
        shades += [f(poly([pts[i], pts[j], inner[j], inner[i]]), c), s(poly([pts[i], pts[j], inner[j], inner[i]]), c, .8)]
    shades.append(f(poly(inner), light))
    shade_line = "M%.1f %.1fL%.1f %.1fL%.1f %.1f" % (*inner[-1], *inner[0], *inner[1])
    shades.append(s(shade_line, mix(light, "#ffffff", .55), 2.4))
    shape(poly(pts), dark, shades)


def ingot(x, y, base, light, dark):
    w, h, dx, dy, t = 57, 30, 12, 14, 6
    front = [(x, y), (x + w, y), (x + w - t, y - h), (x + t, y - h)]
    top = [front[3], front[2], (x + w - t + dx - 3, y - h - dy), (x + t + dx + 3, y - h - dy)]
    side = [front[1], (x + w + dx - 2, y - dy), top[2], front[2]]
    shape(poly(side), dark)
    shape(poly(front), base, [
        f(poly([(x, y), (x + w, y), (x + w - 2, y - 9), (x + 2, y - 9)]), mix(base, dark, .55)),
        f(poly([(x + 14, y), (x + 23, y), (x + 33, y - h), (x + 24, y - h)]), light, .75),
        f(poly([(x + 27, y), (x + 30, y), (x + 40, y - h), (x + 37, y - h)]), light, .75)])
    shape(poly(top), light, [s("M%.1f %.1fL%.1f %.1f" % (top[3][0] + 5, top[3][1] + 5, top[2][0] - 14, top[2][1] + 5), "#ffffff", 3, .75)])


def sparkle(x, y, r):
    q = r * .22
    return poly([(x, y - r), (x + q, y - q), (x + r, y), (x + q, y + q), (x, y + r), (x - q, y + q), (x - r, y), (x - q, y - q)])


def wood():
    dx, dy, r = 37, -22, 21
    ux, uy = dx / math.hypot(dx, dy), dy / math.hypot(dx, dy)
    for cx, cy in ((24, 101), (67, 101), (45.5, 64)):
        a, b = (cx - uy * r * -1, cy + ux * r * -1), (cx + uy * r * -1, cy - ux * r * -1)
        body = "M%.1f %.1fL%.1f %.1fA%d %d 0 0 1 %.1f %.1fL%.1f %.1fZ" % (*a, a[0] + dx, a[1] + dy, r, r, b[0] + dx, b[1] + dy, *b)
        def along(k, t0, t1):
            px, py = cx + uy * r * k, cy - ux * r * k
            return "M%.1f %.1fL%.1f %.1f" % (px + dx * t0, py + dy * t0, px + dx * t1, py + dy * t1)
        # k: -1 = dolna krawędź kłody, 1 = górna
        shape(body, "#9a5a2c", [
            s(along(-.75, 0, 1.6), "#6d3a1a", 15),
            s(along(.72, 0, 1.6), "#c07a3f", 9),
            s(along(.25, .5, .75), "#6d3a1a", 2.6), s(along(-.1, .62, 1.05), "#6d3a1a", 2.6),
            s(along(.5, .85, 1.1), "#7c451f", 2.4)])
        shape(ellipse(cx, cy, r), "#f0c585", [
            f(ellipse(cx + 3, cy + 4, r + 2), "#dfa663", .55),
            s(ellipse(cx, cy, r * .66), "#b87a3f", 2.6), s(ellipse(cx - .5, cy, r * .33), "#b87a3f", 2.6),
            s("M%.1f %.1fA%d %d 0 0 1 %.1f %.1f" % (cx - 15.5, cy - 4, 16, 16, cx - 3, cy - 15.7), "#fff0cc", 3)])


def ear(x, y, angle, n=5):
    """Kłos: ziarna parami od dołu do góry i jedno na czubku."""
    ca, sa = math.cos(angle), math.sin(angle)
    def P(u, v):   # u w bok, v w górę kłosa
        return x + u * ca + v * sa, y + u * sa - v * ca
    def grain(u, v, tilt):
        ct, st = math.cos(tilt), math.sin(tilt)
        q = [P(u + a * ct + b * st, v - a * st + b * ct) for a, b in ((0, 0), (-7.5, 6), (-6, 15), (0, 20), (6, 15), (7.5, 6))]
        d = "M%.1f %.1fC%.1f %.1f %.1f %.1f %.1f %.1fC%.1f %.1f %.1f %.1f %.1f %.1fZ" % (*q[0], *q[1], *q[2], *q[3], *q[4], *q[5], *q[0])
        hi = [P(u + a * ct + b * st, v - a * st + b * ct) for a, b in ((-1.5, 6), (-1.5, 13))]
        shape(d, "#f6bd32", [s("M%.1f %.1fL%.1f %.1f" % (*hi[0], *hi[1]), "#ffe78f", 3.4)], 2.6)
    a, b = P(0, -34), P(0, 10)
    shape(poly([(a[0] - 2, a[1]), (a[0] + 2, a[1]), (b[0] + 2, b[1]), (b[0] - 2, b[1])]), "#d99a26", (), 1)
    grain(0, n * 9 + 2, 0)
    for k in reversed(range(n)):
        grain(-3, k * 9, -.62)
        grain(3, k * 9, .62)


def food():
    ear(37, 60, -.42, 4)
    ear(91, 60, .42, 4)
    ear(64, 57, 0, 4)
    loaf = "M8 90C8 66 34 57 64 57C94 57 120 66 120 90C120 108 106 118 64 118C22 118 8 108 8 90Z"
    shades = [f("M0 98C20 112 100 114 128 92L128 128L0 128Z", "#a9551f"),
              f("M14 84C18 68 42 62 64 62C84 62 102 66 110 76C92 70 78 69 62 70C40 71 24 76 14 84Z", "#f5b863")]
    for x in (36, 63, 90):
        cut = "M%d 71C%d 74 %d 88 %d 99C%d 98 %d 80 %d 71Z" % (x + 7, x - 6, x - 9, x - 7, x + 7, x + 11, x + 7)
        shades += [f(cut, "#ffe2a6"), s(cut, "#a9551f", 2.2)]
    shape(loaf, "#dd8b38", shades)


def copper():
    c = ("#e2743a", "#ffb27d", "#a3441c")
    ingot(1, 118, *c)
    ingot(58, 118, *c)
    ingot(29, 81, *c)


def coal():
    rock([(34, 38), (58, 12), (90, 18), (106, 46), (94, 78), (50, 82), (30, 62)], "#2a2d3a", "#6d7690")
    rock([(6, 86), (22, 62), (48, 62), (64, 84), (56, 112), (24, 116)], "#262934", "#626b86")
    rock([(60, 92), (78, 66), (106, 66), (122, 90), (110, 116), (72, 116)], "#2c2f3d", "#757f9b")


def crystal(x, y, angle, w, h, light, mid, dark):
    ca, sa = math.cos(angle), math.sin(angle)
    P = lambda u, v: (x + u * ca + v * sa, y + u * sa - v * ca)
    out = [P(-w, 0), P(-w, h - w * 1.1), P(-w * .15, h), P(w, h - w * 1.3), P(w, 0)]
    ridge, foot = P(-w * .05, h - w * 1.9), P(-w * .05, 0)
    shape(poly(out), mid, [
        f(poly([P(-w, 0), P(-w, h - w * 1.1), ridge, foot]), light),
        f(poly([foot, ridge, P(w, h - w * 1.3), P(w, 0)]), dark),
        f(poly([P(-w, h - w * 1.1), P(-w * .15, h), ridge]), "#ffffff"),
        f(poly([ridge, P(-w * .15, h), P(w, h - w * 1.3)]), mid),
        s("M%.1f %.1fL%.1f %.1f" % (*P(-w * .55, h * .2), *P(-w * .55, h - w * 2.1)), "#ffffff", 3, .8)])


def nickel():
    c = ("#d5efe6", "#a4cfc4", "#5f9a94")
    crystal(38, 88, -.5, 13, 60, *c)
    crystal(92, 88, .55, 13, 56, *c)
    crystal(65, 90, .03, 18, 86, *c)
    rock([(8, 100), (24, 80), (48, 86), (66, 78), (88, 84), (106, 78), (121, 98), (112, 118), (18, 118)], "#4d4a4c", "#9a9490", .55, (-2, -3))


def gas():
    flame = "M66 3C70 30 107 46 107 82C107 107 88 123 64 123C40 123 21 107 21 83C21 65 33 56 36 39C43 46 48 52 50 60C56 42 52 22 66 3Z"
    shape(flame, "#2c7be5", [
        f("M66 3C70 30 107 46 107 82C107 107 88 123 64 123C84 112 94 98 92 80C90 56 66 40 66 3Z", "#1b55b8"),
        s("M29 84C29 70 37 62 40 52", "#7cc0ff", 4.5),
        f("M67 42C70 60 91 68 91 91C91 108 79 118 64 118C48 118 37 108 37 93C37 80 46 75 49 66C54 71 57 75 58 80C62 68 60 56 67 42Z", "#4fc0ff"),
        f("M64 72C68 84 79 90 79 102C79 112 72 118 64 118C55 118 49 112 49 103C49 92 60 86 64 72Z", "#c9f4ff"),
        f(ellipse(64, 109, 8, 8), "#ffffff")])


def oil():
    top, bot, rx, ry = 27, 105, 40, 14
    body = "M%d %dL%d %dA%d %d 0 0 0 %d %dL%d %dZ" % (64 - rx, top, 64 - rx, bot, rx, ry, 64 + rx, bot, 64 + rx, top)
    arc = lambda y: "M%d %dA%d %d 0 0 0 %d %d" % (64 - rx, y, rx, ry, 64 + rx, y)
    shades = [f("M82 0H128V128H82Z", "#a32a1f"), f("M97 0H128V128H97Z", "#7c1d17"),
              f("M31 0H41V128H31Z", "#ff9a78"), f("M44 0H47V128H44Z", "#ff9a78")]
    for y in (55, 82):
        shades += [s(arc(y), INK, 9), s(arc(y), "#e8604a", 4)]
    shape(body, "#d8412f", shades)
    shape(ellipse(64, top, rx, ry), "#f0705a", [f(ellipse(64, top + 2, rx - 7, ry - 4), "#8d231b")])
    goo = ("M33 27C36 17 92 17 95 27C97 34 92 37 90 40L90 60C90 68 79 68 79 60L79 50C79 44 72 44 72 50L72 78"
           "C72 87 58 87 58 78L58 54C58 47 50 47 50 53C50 60 40 60 40 52L40 38C36 35 32 33 33 27Z")
    shape(goo, "#262233", [s("M42 27C50 22 72 21 82 24", "#8b86ad", 4), s("M63 52L63 76", "#6a6590", 4), s("M84 44L84 58", "#6a6590", 3.4)], 2.4)


def coin(cx, cy, rx, ry, h):
    side = "M%.1f %.1fL%.1f %.1fA%.1f %.1f 0 0 0 %.1f %.1fL%.1f %.1fZ" % (cx - rx, cy, cx - rx, cy + h, rx, ry, cx + rx, cy + h, cx + rx, cy)
    shape(side, "#e09a1c", [f("M%.1f 0H128V128H%.1fZ" % (cx + rx * .35, cx + rx * .35), "#b26c0f"),
                            f("M%.1f 0H%.1fV128H%.1fZ" % (cx - rx * .75, cx - rx * .5, cx - rx * .75), "#ffd968")])
    shape(ellipse(cx, cy, rx, ry), "#ffd048", [s(ellipse(cx, cy, rx * .72, ry * .68), "#d98f17", 2.6)])


def money():
    for i in range(5):
        coin(36, 98 - i * 14, 33, 13, 12)
    cx, cy, r = 80, 80, 38
    shape(ellipse(cx + 5, cy + 3, r), "#b26c0f")
    shape(ellipse(cx, cy, r), "#ffc93c", [
        f("M%d %dA38 38 0 0 1 %d %dL%d %dZ" % (cx + 28, cy - 28, cx - 28, cy + 28, cx + 40, cy + 60), "#f0a822"),
        s(ellipse(cx, cy, r - 8.5), "#c97f12", 3),
        s("M%d %dA32 32 0 0 1 %d %d" % (cx - 34, cy - 2, cx - 4, cy - 34), "#fff3b5", 4),
        '<text x="%d" y="%d" text-anchor="middle" font-family="P" font-size="35" fill="#8a4d08">zł</text>' % (cx, cy + 12)])


def prestige():
    cx, cy, R, r = 64, 69, 63, 30
    pt = lambda k, q: (cx + q * math.sin(k * math.pi / 5), cy - q * math.cos(k * math.pi / 5))
    v = [pt(k, R if k % 2 == 0 else r) for k in range(10)]
    shades = []
    for k in range(10):
        a, b = v[k], v[(k + 1) % 10]
        nx, ny = (a[0] + b[0]) / 2 - cx, (a[1] + b[1]) / 2 - cy
        # Każde ramię: jaśniejsza ścianka od światła, ciemniejsza po drugiej stronie.
        lit = ((b[1] - a[1]) * -.55 + (a[0] - b[0]) * -.83) / math.hypot(b[0] - a[0], b[1] - a[1]) * .5 + .5
        c = mix("#d9850f", "#ffe06a", lit)
        shades += [f(poly([a, b, (cx, cy)]), c), s(poly([a, b, (cx, cy)]), c, .8)]
    p = v[9]
    shades.append(s("M%.1f %.1fL%.1f %.1f" % (v[0][0] - 2, v[0][1] + 17, p[0] + 5, p[1] + 1), "#fffbe0", 4.5))
    shape(poly(v), "#ffc53a", shades)


ICONS = (wood, food, copper, coal, gas, nickel, oil, money, prestige)

if __name__ == "__main__":
    project = os.path.abspath(sys.argv[1])
    out = os.path.abspath(sys.argv[2]) if len(sys.argv) > 2 else project + "/assets/icons"
    font = base64.b64encode(open(project + "/assets/fonts/PaytoneOne-Regular.ttf", "rb").read()).decode()
    for icon in ICONS:
        icon()
        with tempfile.TemporaryDirectory() as tmp:
            with open(tmp + "/icon.html", "w", encoding="utf-8") as page:
                page.write("<!DOCTYPE html><meta charset=utf-8><style>@font-face{font-family:P;src:url(data:font/ttf;base64,%s)}"
                           "*{margin:0}body{overflow:hidden}svg{width:%dpx;height:%dpx;display:block}</style>%s" % (font, SIZE, SIZE, svg()))
            subprocess.run([os.environ.get("CHROMIUM", "chromium"), "--headless", "--disable-background-networking", "--no-sandbox", "--user-data-dir=" + tmp,
                            "--default-background-color=00000000", "--force-device-scale-factor=1", "--window-size=600,600",
                            "--screenshot=%s/icon.png" % tmp, "file://%s/icon.html" % tmp],
                           check=True, stderr=subprocess.DEVNULL)
            # Okno bywa niższe niż --window-size, stąd zapas i przycięcie.
            Image.open(tmp + "/icon.png").crop((0, 0, SIZE, SIZE)).save("%s/%s.png" % (out, icon.__name__), optimize=True)
