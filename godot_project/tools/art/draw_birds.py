"""Ptaki przelatujące nad mapą: assets/map/birds.png.
Użycie: python draw_birds.py KATALOG_PROJEKTU  (wymaga Pillow)

Każdy gatunek to jeden wiersz: tułów widziany z góry (dziobem w prawo) i jedno
skrzydło (nasada po lewej, przednia krawędź u góry). Składa je i macha nimi
scenes/bird_view.gd."""
import sys

from PIL import Image, ImageDraw

K = 4                      # rysowane większe i zmniejszane - gładkie krawędzie
BODY, WING, ROW = 96, 96, 48
SPECIES = {                # tułów, dziób i nogi, skrzydło, lotki, końcówka
    "stork": ("f6f3ea", "d8452c", "f6f3ea", "23242a", "23242a"),
    "goose": ("b9aea0", "d98a3c", "cdc4b8", "5a5048", "3c3630"),
    "gull": ("fbfbf8", "e8b53a", "c9d0d6", "dfe4e8", "2b2d33"),
    "rook": ("26262c", "4a4a52", "2c2c34", "1d1d22", "1d1d22"),
}


def scaled(points, x, y):
    return [((x + a) * K, (y + b) * K) for a, b in points]


def body(d, y, kind, main, beak):
    c = y + ROW / 2
    neck = {"stork": 30, "goose": 26, "gull": 12, "rook": 12}[kind]
    if kind == "stork":    # długie nogi wystają za ogon
        d.line(scaled([(2, -2), (26, -1)], 0, c), fill="#" + beak, width=2 * K)
        d.line(scaled([(2, 2), (26, 1)], 0, c), fill="#" + beak, width=2 * K)
    d.polygon(scaled([(14, -7), (30, -4), (30, 4), (14, 7), (17, 0)], 0, c), fill="#" + main)      # ogon
    d.ellipse([22 * K, (c - 7) * K, 62 * K, (c + 7) * K], fill="#" + main)
    d.polygon(scaled([(54, -4), (58 + neck, -2.2), (58 + neck, 2.2), (54, 4)], 0, c), fill="#" + main)
    head = 58 + neck
    d.ellipse([(head - 5) * K, (c - 4) * K, (head + 4) * K, (c + 4) * K], fill="#" + main)
    length = 11 if kind == "stork" else 6
    d.polygon(scaled([(head + 3, -1.8), (head + 3 + length, 0), (head + 3, 1.8)], 0, c), fill="#" + beak)


def wing(d, y, kind, main, flight, tip):
    top = [(0, 10), (30, 4), (60, 6), (94, 18)]
    bottom = [(88, 25), (66, 30), (34, 38), (0, 40)]
    if kind == "gull":     # wąskie, wygięte
        top, bottom = [(0, 12), (34, 4), (62, 9), (95, 26)], [(84, 25), (60, 24), (34, 26), (0, 34)]
    d.polygon(scaled(top + bottom, BODY, y), fill="#" + flight)
    split = [((a[0] + b[0]) / 2, a[1] * .45 + b[1] * .55) for a, b in zip(top, bottom[::-1])]
    d.polygon(scaled(top + split[::-1], BODY, y), fill="#" + main)
    d.polygon(scaled([(64, 6 if kind != "gull" else 9.5), top[3], bottom[0], (66, 30 if kind != "gull" else 24.5)], BODY, y), fill="#" + tip)


sheet = Image.new("RGBA", ((BODY + WING) * K, ROW * len(SPECIES) * K), (0, 0, 0, 0))
draw = ImageDraw.Draw(sheet)
for row, (name, (main, beak, cover, flight, tip)) in enumerate(SPECIES.items()):
    body(draw, row * ROW, name, main, beak)
    wing(draw, row * ROW, name, cover, flight, tip)
small = sheet.resize((BODY + WING, ROW * len(SPECIES)), Image.LANCZOS)
small.save(sys.argv[1] + "/assets/map/birds.png", optimize=True)
