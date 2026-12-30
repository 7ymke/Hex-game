shader_type canvas_item;
// Podłoże całej mapy jako jedna ciągła warstwa ("Czy możesz zrobić aby tereny
// się łączyły (tak jak w civ 6)"). Każdy piksel sam sprawdza, jakie tereny ma
// w pobliżu, i miesza je z poszarpaną szumem granicą; pola uprawne to jedna
// szachownica działek biegnąca przez granice heksów.
//
// Jednostki: `u` = położenie na mapie, gdzie promień heksa = 1 (rozciągnięcie
// siatki GEO_SCALE_X/Y zdjęte). Funkcje warp() i village() mają swoje
// odpowiedniki w scenes/terrain_props.gd - drzewa muszą stać dokładnie tam,
// gdzie shader rysuje las i miedze, więc zmiana tu wymaga zmiany tam.

uniform sampler2D cells : filter_nearest, repeat_disable;     // teren i widoczność pól
uniform sampler2D randoms : filter_nearest, repeat_enable;    // 64x64 liczb losowych
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform sampler2D lakes : filter_linear, repeat_disable;      // odległość od brzegu jezior
uniform sampler2D relief : filter_linear, repeat_disable;     // oświetlenie zboczy, 0.5 = płasko
uniform vec2 lakes_origin;    // piksele mapy (jeziora i rzeźba terenu)
uniform vec2 lakes_size;
uniform float lakes_range;
uniform vec2 world_position;
uniform vec2 world_size;
uniform vec2 hex_scale;       // promień heksa w pikselach mapy (x, y)
uniform vec3 unexplored_color : source_color;
uniform vec3 seen_tint;
uniform vec3 fire_tint;
uniform float winter = 0.0;

uniform vec3 crops[6] : source_color;
uniform vec3 grass_color : source_color;
uniform vec3 meadow_color : source_color;
uniform vec3 forest_color : source_color;
uniform vec3 rock_color : source_color;
uniform vec3 sand_color : source_color;
uniform vec3 path_color : source_color;
uniform vec3 cobble_color : source_color;
uniform vec3 water_color : source_color;
uniform vec3 deep_water_color : source_color;

const float SQRT3 = 1.7320508;
const int CELL_MARGIN = 2;
const float VILLAGE = 2.1;

// Numery terenów - te same co w scenes/terrain_view.gd.
const int NONE = 0;
const int FIELDS = 1;
const int FOREST = 2;
const int ROCK = 3;
const int WATER = 4;
const int CITY = 5;
const int MEADOW = 6;
const int SAND = 7;
const int MARSH = 8;

const int COAST = 1;     // HexData.Landscape
const vec2 SUN_DIRECTION = vec2(0.552, 0.834);    // jak w scenes/hex_map_view.gd

varying vec2 map_u;

void vertex() {
	map_u = (world_position + UV * world_size) / hex_scale;
}

vec4 random_at(ivec2 cell) {
	return texelFetch(randoms, cell & ivec2(63), 0);
}

vec2 warp(vec2 u) {
	return u + 0.13 * vec2(sin(u.y * 2.9 + 1.3 * sin(u.x * 1.7)), sin(u.x * 3.3 + 1.1 * sin(u.y * 2.1 + 0.6)))
		+ 0.045 * vec2(sin(u.y * 8.3 + u.x * 2.0), sin(u.x * 9.1 - u.y * 3.0));
}

ivec2 axial_at(vec2 u) {
	vec2 a = vec2(2.0 / 3.0 * u.x, -u.x / 3.0 + SQRT3 / 3.0 * u.y);
	vec3 c = vec3(a.x, -a.x - a.y, a.y);
	vec3 r = floor(c + 0.5);
	vec3 d = abs(r - c);
	if (d.x > d.y && d.x > d.z) {
		r.x = -r.y - r.z;
	} else if (d.y <= d.z) {
		r.z = -r.x - r.y;
	}
	return ivec2(int(r.x), int(r.z));
}

vec2 center_of(ivec2 axial) {
	return vec2(1.5 * float(axial.x), SQRT3 * (float(axial.y) + float(axial.x) * 0.5));
}

// r = teren / 16, g = widoczność (0 nieodkryte, 0.5 widziane, 1 zajęte),
// b = pożar, a = krajobraz / 16; poza mapą a = 1 oznacza morze
vec4 cell_at(ivec2 axial) {
	ivec2 offset = ivec2(axial.x, axial.y + ((axial.x + (axial.x & 1)) >> 1)) + ivec2(CELL_MARGIN);
	ivec2 size = textureSize(cells, 0);
	if (offset.x < 0 || offset.y < 0 || offset.x >= size.x || offset.y >= size.y) {
		return vec4(0.0);
	}
	return texelFetch(cells, offset, 0);
}

ivec2 neighbor(int i) {
	if (i == 0) return ivec2(1, 0);
	if (i == 1) return ivec2(0, 1);
	if (i == 2) return ivec2(-1, 1);
	if (i == 3) return ivec2(-1, 0);
	if (i == 4) return ivec2(0, -1);
	return ivec2(1, -1);
}

// Najbliższa "wieś": skupisko działek o wspólnym kierunku orki.
// x, y = jej komórka, z = odległość od granicy z sąsiednią wsią.
vec3 village(vec2 u) {
	ivec2 base = ivec2(floor(u / VILLAGE));
	float best = 1e9;
	vec2 best_site = vec2(0.0);
	ivec2 best_cell = base;
	vec2 sites[9];
	int k = 0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			ivec2 cell = base + ivec2(x, y);
			vec2 site = (vec2(cell) + 0.1 + 0.8 * random_at(cell).rg) * VILLAGE;
			sites[k] = site;
			k++;
			float d = dot(u - site, u - site);
			if (d < best) {
				best = d;
				best_site = site;
				best_cell = cell;
			}
		}
	}
	float edge = 1e9;
	for (int i = 0; i < 9; i++) {
		vec2 between = sites[i] - best_site;
		float l = length(between);
		if (l > 0.001) {
			edge = min(edge, dot(0.5 * (sites[i] + best_site) - u, between / l));
		}
	}
	return vec3(vec2(best_cell), edge);
}

float strip_start(ivec2 village_cell, int strip) {
	return float(strip) + 0.30 * random_at(village_cell + ivec2(strip, 17)).r;
}

vec3 fields(vec2 u, float n, float fine, float px) {
	vec2 bent = u + 0.05 * vec2(sin(u.y * 3.1), sin(u.x * 2.7));
	vec3 v = village(bent);
	ivec2 cell = ivec2(v.xy);
	vec4 r = random_at(cell);
	float angle = r.b * 3.14159;
	vec2 dir = vec2(cos(angle), sin(angle));
	float across = dot(bent, dir);
	float along = dot(bent, vec2(-dir.y, dir.x));

	// Pasy działek o różnej szerokości, każdy podzielony wzdłuż w innym miejscu.
	float width = 0.40 + 0.24 * r.a;
	float s = across / width;
	int strip = int(floor(s));
	if (s < strip_start(cell, strip)) {
		strip--;
	}
	float low = strip_start(cell, strip);
	float high = strip_start(cell, strip + 1);
	float strip_edge = min(s - low, high - s) * width;

	vec4 sr = random_at(cell * 7 + ivec2(strip, 31));
	float len = 1.15 + 0.9 * sr.g;
	float t = along / len + sr.r * 5.0;
	int piece = int(floor(t));
	float piece_edge = min(fract(t), 1.0 - fract(t)) * len;
	vec4 pr = random_at(cell * 5 + ivec2(strip * 3 + 11, piece * 7 + 5));

	int crop = int(pr.r * 5.99);
	if (r.a > 0.78) crop = 5;  // cała wieś to pastwisko
	vec3 color = crops[crop];
	color *= 0.93 + 0.14 * pr.g;
	color *= 0.90 + 0.20 * n;

	// Rzędy uprawy - znikają, kiedy mapa jest tak oddalona, że by migotały.
	float freq = 62.0;
	float visible = 1.0 - smoothstep(0.25, 0.75, px * freq / 3.14159);
	if (crop < 5) {
		float row = sin(((pr.b > 0.82) ? along : across) * freq + 1.5 * n);
		color *= 1.0 + mix(0.13, 0.05, winter) * row * visible;
	} else {
		color *= 0.94 + 0.12 * fine;
	}

	// Miedza między działkami, lekko oświetlona od północnego zachodu.
	float inner = min(strip_edge, piece_edge);
	float balk = 1.0 - smoothstep(0.012, 0.012 + max(px * 1.3, 0.014), inner);
	color = mix(color, grass_color * mix(0.80, 0.93, winter), balk * mix(0.75, 0.6, winter));
	float shade = 1.0 - smoothstep(0.0, 0.07, inner);
	color *= 1.0 - mix(0.10, 0.04, winter) * shade;

	// Polna droga między wsiami.
	float road = 1.0 - smoothstep(0.028, 0.028 + max(px * 1.5, 0.012), v.z);
	float verge = 1.0 - smoothstep(0.05, 0.085 + px, v.z);
	color = mix(color, grass_color * (mix(0.82, 0.94, winter) + 0.2 * fine), verge);
	color = mix(color, path_color * (0.88 + 0.2 * n), road * step(0.35, r.g) * 0.8);
	return color;
}

vec3 cobbles(vec2 u, float n, float px) {
	vec2 g = u * vec2(17.0, 21.0);
	g.x += 0.5 * mod(floor(g.y), 2.0);
	vec2 f = abs(fract(g) - 0.5);
	float gap = smoothstep(0.36, 0.5, max(f.x, f.y));
	vec4 r = random_at(ivec2(floor(g)));
	float fade = 1.0 - smoothstep(0.25, 0.7, px * 21.0);
	return cobble_color * (0.90 + 0.16 * n) * (1.0 + fade * ((r.r - 0.5) * 0.14 - gap * 0.20));
}

vec3 ground(int terrain, vec2 u, float n, float fine, float grit, float px) {
	if (terrain == FIELDS) {
		return fields(u, n, fine, px);
	}
	if (terrain == FOREST) {
		return forest_color * (0.70 + 0.35 * n + 0.28 * fine);
	}
	if (terrain == ROCK) {
		vec3 stone = rock_color * (0.62 + 0.45 * n + 0.32 * grit);
		return mix(meadow_color * (0.75 + 0.3 * fine), stone, smoothstep(0.34, 0.56, n * 0.6 + fine * 0.5));
	}
	if (terrain == CITY) {
		return cobbles(u, n, px);
	}
	if (terrain == SAND) {
		float ripple = sin((u.y * 0.8 + u.x * 0.3 + n * 0.35) * 46.0) * (1.0 - smoothstep(0.02, 0.06, px));
		return sand_color * (0.86 + 0.2 * n + 0.035 * ripple);
	}
	if (terrain == MARSH) {
		vec3 wet = mix(meadow_color * 0.86, water_color * 0.72, 0.35);
		return mix(meadow_color, wet, smoothstep(0.42, 0.60, n * 0.5 + fine * 0.5)) * (0.84 + 0.26 * fine);
	}
	return meadow_color * (0.80 + 0.22 * n + 0.20 * fine);
}

// Odległość punktu `d` (względem środka pola) od krawędzi z sąsiadem i.
float edge_distance(vec2 d, int i) {
	ivec2 to = neighbor(i);
	return 0.8660254 - dot(d, center_of(to)) / SQRT3;
}

void fragment() {
	vec2 u = map_u;
	float px = max(fwidth(u.x), fwidth(u.y));

	// 1. Dokładna siatka: widoczność, pożar i cienka linia pola.
	ivec2 here = axial_at(u);
	vec2 here_center = center_of(here);
	vec4 here_cell = cell_at(here);
	float explored = step(0.25, here_cell.g);
	float inside = step(0.03, here_cell.r);
	float grid_edge = 1e9;         // do najbliższej krawędzi pola
	float explored_edge = 1e9;     // do najbliższego odkrytego pola
	float inside_edge = 1e9;       // do najbliższego pola w ogóle
	float annexed = step(0.75, here_cell.g);
	float fire = here_cell.b;
	float tint_weight = 1.0;
	// Wewnątrz odkrytego pola sąsiedzi liczą się tylko tuż przy krawędzi, więc
	// większość pikseli nie czyta ich wcale.
	float reach = (explored > 0.5) ? 0.05 : 0.60;
	if (explored > 0.5 && int(here_cell.a * 15.9375 + 0.5) == COAST) {
		reach = 0.50;
	}
	float sea_edge = 1e9;          // do Bałtyku
	for (int i = 0; i < 6; i++) {
		float e = edge_distance(u - here_center, i);
		grid_edge = min(grid_edge, e);
		if (e > reach) {
			continue;
		}
		vec4 c = cell_at(here + neighbor(i));
		if (c.r > 0.03) {
			inside_edge = min(inside_edge, e);
		} else if (c.a > 0.95) {
			sea_edge = min(sea_edge, e);
		}
		if (c.g > 0.25) {
			explored_edge = min(explored_edge, e);
			float w = 1.0 - smoothstep(0.0, 0.05, e);
			annexed += w * step(0.75, c.g);
			fire += w * c.b;
			tint_weight += w;
		}
	}
	if (explored > 0.5) {
		explored_edge = 0.0;
		annexed /= tint_weight;
		fire /= tint_weight;
	} else {
		annexed = (here_cell.a > 0.95 && inside < 0.5) ? 1.0 : 0.0;    // morza nie przyciemniamy
	}
	if (inside > 0.5) {
		inside_edge = 0.0;
	}

	float n = clamp((texture(noise, u * 0.045).r - 0.5) * 1.5 + 0.5, 0.0, 1.0);
	float fine = clamp((texture(noise, u * 0.21 + 0.37).r - 0.5) * 1.5 + 0.5, 0.0, 1.0);
	float alpha = 1.0 - smoothstep(0.10, 0.30, inside_edge + (fine - 0.5) * 0.18);
	bool hidden = explored_edge > 0.55;
	float grit = texture(noise, u * 0.83 + 0.11).r;
	vec3 color = unexplored_color;

	if (!hidden) {
		// 2. Powyginana siatka: jakie tereny są w pobliżu. Nieodkryte pola nie
		// biorą udziału, więc niczego nie zdradzają - w ich stronę teren sąsiada
		// po prostu ciągnie się dalej i ginie we mgle.
		vec2 bent = warp(u) + (vec2(fine, grit) - 0.5) * 0.16;
		ivec2 home = axial_at(bent);
		vec2 home_center = center_of(home);
		float edges[7];
		int kinds[7];
		vec4 home_cell = cell_at(home);
		bool known = home_cell.g > 0.25;
		kinds[6] = known ? int(home_cell.r * 15.9375 + 0.5) : NONE;
		edges[6] = 0.0;
		float nearest = known ? 0.0 : 1e9;
		for (int i = 0; i < 6; i++) {
			kinds[i] = NONE;
			edges[i] = edge_distance(bent - home_center, i);
			if (known && edges[i] > 0.20) {
				continue;
			}
			vec4 c = cell_at(home + neighbor(i));
			kinds[i] = (c.g > 0.25) ? int(c.r * 15.9375 + 0.5) : NONE;
			if (kinds[i] != NONE) {
				nearest = min(nearest, edges[i]);
			}
		}
		float weights[9];
		for (int t = 0; t < 9; t++) {
			weights[t] = 0.0;
		}
		for (int i = 0; i < 7; i++) {
			if (kinds[i] != NONE) {
				weights[kinds[i]] += 1.0 - smoothstep(0.0, 0.20, edges[i] - nearest);
			}
		}
		float total = 0.0001;
		for (int t = 1; t < 9; t++) {
			total += weights[t];
		}
		color = vec3(0.0);
		float sum = 0.0;
		float water = weights[WATER] / total;
		for (int t = 1; t < 9; t++) {
			if (weights[t] > 0.0 && t != WATER) {
				// Szum rozstrzyga, który teren wygrywa - granica jest nieregularna,
				// ale nadal czytelna, zamiast rozmytej mieszanki dwóch kolorów.
				float w = weights[t] / total;
				w = pow(w * (0.75 + 0.5 * ((t & 1) == 1 ? grit : 1.0 - grit)), 3.0);
				color += ground(t, u, n, fine, grit, px) * w;
				sum += w;
			}
		}
		color = (sum > 0.0) ? color / sum : sand_color;
		// Małe jezioro wśród pól: zamiast plaży ma stromy, trawiasty brzeg.
		float pond = 0.0;
		float bank_shade = 0.0;
		float bank_light = 0.0;

		// 3. Woda. Jeziora i morze liczą to samo co pola wodne: jak daleko w głąb
		// wody leży piksel. Jeziora i rzeźbę terenu (zbocza zwrócone do słońca
		// jaśniejsze, przeciwne ciemniejsze) widać tylko na odkrytym polu.
		if (explored > 0.5) {
			vec2 place = (u * hex_scale - lakes_origin) / lakes_size;
			color *= 1.0 + (textureLod(relief, place, 0.0).r - 0.50196) * 0.8;
			float from_shore = (textureLod(lakes, place, 0.0).r - 0.50196) * 2.0 * lakes_range;
			pond = (1.0 - smoothstep(0.0, 0.3, water)) * smoothstep(0.27, 0.45, sea_edge);
			// Lustro wody leży niżej niż pole: skarpa od strony słońca rzuca na
			// nie cień, a przeciwna jest oświetlona.
			vec2 sunward = place - SUN_DIRECTION * 2.6 / lakes_size;
			float behind = (textureLod(lakes, sunward, 0.0).r - 0.50196) * 2.0 * lakes_range;
			bank_shade = pond * (1.0 - smoothstep(-0.8, 1.2, behind));
			bank_light = pond * smoothstep(-0.6, 1.0, behind);
			water = max(water, clamp(0.43 + from_shore * 0.05, 0.0, 1.0));
			// Plaża nad Bałtykiem: wydmowa trawa -> piasek -> fale.
			float beach = sea_edge + (fine - 0.5) * 0.20 + (grit - 0.5) * 0.06;
			color = mix(color, sand_color * (0.93 + 0.14 * n), 1.0 - smoothstep(0.17, 0.27, beach));
			water = max(water, clamp(0.40 - 1.1 * (sea_edge - 0.02), 0.0, 1.0));
		} else if (here_cell.a > 0.95 && inside < 0.5) {
			color = sand_color;
			water = max(water, clamp(0.42 + 1.1 * explored_edge, 0.0, 0.62));
		}

		// Brzeg: łąka -> mokry piasek (albo skarpa) -> płycizna -> głębia.
		if (water > 0.0) {
			float shore = water + (fine - 0.5) * 0.16;
			vec3 slope = meadow_color * (0.50 + 0.42 * bank_light) * (0.85 + 0.3 * grit);
			color = mix(color, mix(sand_color * 0.95, slope, pond), smoothstep(mix(0.22, 0.30, pond), mix(0.36, 0.39, pond), shore));
			float depth = smoothstep(mix(0.46, 0.40, pond), mix(0.96, 0.80, pond), shore);
			// Pole morskie jest wycinkiem tego samego Bałtyku co plansza.
			if (here_cell.a > 0.45) {
				depth *= 0.45;
			}
			vec3 wave_color = mix(water_color, deep_water_color, depth);
			float swell = textureLod(noise, u * 0.30 + TIME * vec2(0.006, 0.003), 0.0).r * textureLod(noise, u * 0.41 - TIME * vec2(0.004, 0.007), 0.0).r;
			wave_color += (1.0 - winter) * smoothstep(0.30, 0.42, swell) * 0.13;
			wave_color += winter * (fine - 0.5) * 0.10;
			float foam = smoothstep(0.42, 0.455, shore) * (1.0 - smoothstep(0.455, 0.53, shore));
			wave_color = mix(wave_color, vec3(0.95, 0.98, 1.0), foam * (1.0 - pond) * (0.55 + 0.15 * sin(TIME * 0.9 + n * 9.0) * (1.0 - winter)));
			wave_color *= 1.0 - 0.42 * bank_shade;
			color = mix(color, wave_color, smoothstep(0.415, 0.44, shore));
		}

		// 4. Cienka linia siatki, żeby pola dalej dało się policzyć.
		float line = 1.0 - smoothstep(0.006, 0.006 + max(px * 1.2, 0.008), grid_edge);
		color = mix(color, color * 0.62, line * 0.55 * explored);

		color *= mix(seen_tint, vec3(1.0), annexed);
		color *= mix(vec3(1.0), fire_tint, clamp(fire, 0.0, 1.0));

		// Morze przy brzegu nie jest tajemnicą: widać je na planszy.
		color = mix(color, unexplored_color, (here_cell.a > 0.95 && inside < 0.5) ? 0.0 : smoothstep(0.05, 0.55, explored_edge));
	}
	COLOR = vec4(color, alpha);
}
