shader_type canvas_item;
// Drzewa kołyszące się na wietrze ("drzewa mogą lekko reagować na wiatr").
// Wszystkie obiekty mapy to jedna lista trójkątów (scenes/terrain_props.gd);
// w kanale alfa każdego wierzchołka zapisane jest, jak daleko wiatr może go
// odchylić (część ułamkowa) i faza ruchu drzewa (część całkowita). Podstawa
// pnia ma odchylenie 0, więc drzewo gnie się, a nie przesuwa; góry i budynki
// mają 0 wszędzie. Prawdziwej przezroczystości te wierzchołki nie używają.

const float SWAY_RANGE = 64.0;   // jak w scenes/terrain_props.gd
const float PHASES = 64.0;
const float GUST_RADIUS = 60.0;

// Białe smugi wiatru lecące teraz nad mapą (ui/ambient_weather_view.gd):
// x, y = położenie w pikselach mapy, z = siła 0..1.
uniform vec3 gusts[6];
uniform float strength = 1.0;

void vertex() {
	float reach = (fract(COLOR.a) - 0.5) * SWAY_RANGE;
	float phase = floor(COLOR.a) / PHASES * TAU;
	COLOR.a = 1.0;
	if (abs(reach) > 0.01) {
		// Podmuchy wędrują po lesie falą w kierunku wiatru (w prawo i lekko w dół).
		float wave = 0.5 + 0.5 * sin(dot(VERTEX, vec2(0.019, 0.007)) - TIME * 1.5);
		wave *= 0.65 + 0.35 * sin(dot(VERTEX, vec2(-0.006, 0.011)) + TIME * 0.31);
		float push = 0.15 + 0.55 * wave;
		for (int i = 0; i < 6; i++) {
			vec2 d = VERTEX - gusts[i].xy;
			push += 0.75 * gusts[i].z * exp(-dot(d, d) / (2.0 * GUST_RADIUS * GUST_RADIUS));
		}
		// Drzewo odgina się z wiatrem i sprężyście wraca, każde w swoim rytmie.
		float bend = push * (0.62 + 0.38 * sin(TIME * 2.3 + phase)) + 0.10 * sin(TIME * 1.1 + phase * 3.0);
		VERTEX.x += reach * bend * strength;
	}
}
