shader_type canvas_item;
render_mode blend_premul_alpha;
// Światło nad mapą: miękkie cienie płynących chmur i delikatne promienie
// słońca, które wpadają w kilku miejscach między nimi. Jedna warstwa robi oba
// naraz: alfa przyciemnia to, co pod spodem, a kolor dodaje do niego światło.
// Leży na kafelkach, a pod mgłą wojny, podpisami i pionkami.
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform sampler2D terrain : filter_linear, repeat_disable;  // 1 = teren gry, 0 = plansza za granicą
uniform vec2 size;              // rozmiar warstwy w pikselach mapy
uniform vec2 sun_position;      // względem lewego górnego rogu warstwy
uniform vec2 sun_direction;     // dokąd świeci (długość 1)
uniform vec3 ray_color = vec3(1.0, 0.86, 0.53);
uniform float ray_strength = 0.26;
uniform float ray_haze = 0.35;  // jaka część światła przysłania to, co pod nim
uniform vec2 cloud_speed = vec2(0.0045, 0.0022);
uniform float shadow_strength = 0.26;

void fragment() {
	float a = texture(noise, UV * 1.3 + TIME * cloud_speed).r;
	float b = texture(noise, UV * 2.7 - TIME * cloud_speed * 0.6 + vec2(0.37, 0.11)).r;
	float cloud = smoothstep(0.52, 0.74, a * 0.7 + b * 0.3);
	// Prześwit w chmurach: promienie są tylko tam, więc jest ich kilka miejsc na
	// całą mapę i wędrują razem z cieniami.
	float gap = 1.0 - smoothstep(0.30, 0.48, a);

	// Promienie rozchodzą się wachlarzem od słońca daleko za rogiem planszy:
	// `across` to kierunek od słońca, `along` odległość. Ten sam szum, bardzo
	// rozciągnięty wzdłuż `along`, układa się w długie snopy; dwa zestawy
	// przesuwają się w przeciwne strony, więc światło powoli się przelewa.
	vec2 from_sun = UV * size - sun_position;
	float along = dot(from_sun, sun_direction);
	float across = dot(from_sun, vec2(-sun_direction.y, sun_direction.x)) / along;
	float shafts = texture(noise, vec2(across * 10.0 + TIME * 0.0060, along / 3000.0 - TIME * 0.0060)).r;
	float threads = texture(noise, vec2(across * 31.0 - TIME * 0.0100, along / 4200.0 + 0.43)).r;
	float ray = smoothstep(0.42, 0.66, shafts) * mix(0.40, 1.0, smoothstep(0.32, 0.64, threads)) * gap * ray_strength;

	// Na jasnym papierze planszy to samo światło byłoby dużo mocniejsze.
	float on_terrain = texture(terrain, UV).r;
	ray *= mix(0.30, 1.0, on_terrain);
	float shade = cloud * shadow_strength * mix(0.55, 1.0, on_terrain);
	COLOR = vec4(vec3(0.05, 0.08, 0.16) * shade + ray_color * ray, 1.0 - (1.0 - shade) * (1.0 - ray * ray_haze));
}
