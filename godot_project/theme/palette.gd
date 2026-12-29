class_name Palette
extends RefCounted
## Color palette for the game's UI - the "wood / BTD6" visual language
## (Godot port of UI_Gry_Makieta_11.html's `:root` custom properties).
## The panels and buttons themselves are textures (tools/art/make_ui.py) and
## the map is rendered tiles (tools/art/tiles.py) - this is for everything
## drawn or tinted from code. Full replacement of the earlier "elegant atlas" palette (parchment/
## copper/brass) - see the README's "Decyzje projektowe" entry for why.
## One place to look up any color used across the theme, hex_shape
## drawing, and the map view, so the whole UI stays visually consistent
## and easy to re-tune.

const WOOD_DARK = Color(0x3B / 255.0, 0x24 / 255.0, 0x15 / 255.0)
const BORDER = Color(0x2E / 255.0, 0x1B / 255.0, 0x10 / 255.0)
const WOOD_MID = Color(0x6B / 255.0, 0x44 / 255.0, 0x26 / 255.0)
const WOOD_PANEL = Color(0x7A / 255.0, 0x4F / 255.0, 0x2C / 255.0)
const WOOD_PANEL_2 = Color(0x8C / 255.0, 0x5E / 255.0, 0x36 / 255.0)

const TAN = Color(0xE4 / 255.0, 0xBE / 255.0, 0x8D / 255.0)
const TAN_2 = Color(0xEF / 255.0, 0xD3 / 255.0, 0xA8 / 255.0)
const TAN_INK = Color(0x3B / 255.0, 0x24 / 255.0, 0x15 / 255.0)

const CREAM = Color(0xFF / 255.0, 0xF3 / 255.0, 0xDD / 255.0)
const CREAM_DIM = Color(0xE3 / 255.0, 0xCD / 255.0, 0xA8 / 255.0)

const GOLD = Color(0xF5 / 255.0, 0xC2 / 255.0, 0x42 / 255.0)
const GOLD_BRIGHT = Color(0xFF / 255.0, 0xD6 / 255.0, 0x5C / 255.0)

const GREEN = Color(0x7C / 255.0, 0xB9 / 255.0, 0x3F / 255.0)
const GREEN_DARK = Color(0x4C / 255.0, 0x7A / 255.0, 0x22 / 255.0)

const RED = Color(0xE0 / 255.0, 0x50 / 255.0, 0x3A / 255.0)
const RED_DARK = Color(0xA0 / 255.0, 0x2F / 255.0, 0x1E / 255.0)

## The selected hex's outline (hex_map_overlay.gd) - near-white, always drawn
## over a dark halo. The rendered tiles use every warm and green hue there
## is (wheat, rapeseed, meadows, red roofs...), so brightness plus the halo
## separates the marker from any terrain better than one more hue would.
const SELECTION = Color(1.0, 1.0, 0.95)

## Jaśniejszy czerwony do tekstu na ciemnym drewnie (np. koszt, na który
## gracza nie stać) - zwykły RED jest na nim za mało kontrastowy.
const RED_BRIGHT = Color(1.0, 0.56, 0.46)
