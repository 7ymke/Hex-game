"""Siatka mapy wspólna dla generatorów: te same liczby co
HexGridUtils (promień heksa, spłaszczenie) w grze.

Położenie siatki względem Polski dobrano raz, tak żeby obiekty trafiały jak
najbliżej środków pól, i od tamtej pory jest STAŁE: nazwy pól (H18...) zapisane
są w grach użytkowników, w scripts/player_setup.gd i w testach."""
import math

SIZE, GX, GY = 40.0, 1.122525, 0.890849
HEX_X, HEX_Y = SIZE * GX, SIZE * GY                  # promień heksa w px
COLUMNS, ROWS = 28, 30
# Długość/szerokość geograficzna -> piksele mapy: (mnożnik, przesunięcie).
# Stosunek mnożników = cos 52 st., więc odległości są prawdziwe w obu kierunkach.
FIT_X, FIT_Y = (171.70799, -2454.42542), (-278.9, 15262.35021)
KM_PER_PX = 111.2 / 278.9


def center(q, r):
    return q * 1.5 * HEX_X, (r - (q + (q & 1)) // 2 + q / 2) * math.sqrt(3) * HEX_Y


def geo_px(lat, lon):
    return FIT_X[0] * lon + FIT_X[1], FIT_Y[0] * lat + FIT_Y[1]


def hex_id(q, r):
    return (chr(65 + q) if q < 26 else "A" + chr(39 + q)) + str(r + 1)
