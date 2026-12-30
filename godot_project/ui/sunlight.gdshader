shader_type canvas_item;
render_mode blend_premul_alpha;
// Światło nad mapą: miękkie cienie płynących chmur i promienie słońca, które
// wpadają między nimi. Jedna warstwa robi oba naraz: alfa przyciemnia to, co
// pod spodem, a kolor dodaje do niego światło. Leży na mgle wojny, ale pod
// podpisami i pionkami; nad mgłą promienie są słabsze, a cieni nie ma.
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform sampler2D mask : filter_linear, repeat_disable;     // mgła wojny, 1 = zakryte
uniform vec2 position;          // warstwa w pikselach mapy
uniform vec2 size;
uniform vec2 mask_position;
uniform vec2 mask_size;
uniform vec2 sun_position;
uniform vec2 sun_direction;     // dokąd świeci (długość 1)
uniform vec3 ray_color = vec3(1.0, 0.86, 0.52);
uniform float ray_strength = 0.34;
uniform float ray_haze = 0.30;  // jak mocno snop przysłania to, co pod nim
uniform vec4 ray_on_fog = vec4(1.0, 0.97, 0.89, 0.42);    // nad chmurami: jaśniejszy, słabszy
uniform vec2 cloud_speed = vec2(0.0045, 0.0022);
uniform float shadow_strength = 0.26;

void fragment() {
	float a = texture(noise, UV * 1.3 + TIME * cloud_speed).r;
	float b = texture(noise, UV * 2.7 - TIME * cloud_speed * 0.6 + vec2(0.37, 0.11)).r;
	float cloud = smoothstep(0.52, 0.74, a * 0.7 + b * 0.3);

	// Promienie rozchodzą się wachlarzem od słońca daleko za rogiem planszy:
	// `across` to kierunek od słońca, `along` odległość. Ten sam szum, bardzo
	// rozciągnięty wzdłuż `along`, układa się w długie snopy; dwa zestawy
	// przesuwają się w przeciwne strony, więc światło powoli się przelewa.
	vec2 point = position + UV * size;
	vec2 from_sun = point - sun_position;
	float along = dot(from_sun, sun_direction);
	float across = dot(from_sun, vec2(-sun_direction.y, sun_direction.x)) / along;
	float shafts = texture(noise, vec2(across * 10.0 + TIME * 0.0060, along / 3000.0 - TIME * 0.0060)).r;
	float threads = texture(noise, vec2(across * 31.0 - TIME * 0.0100, along / 4200.0 + 0.43)).r;
	float ray = smoothstep(0.47, 0.62, shafts) * mix(0.30, 1.0, smoothstep(0.36, 0.60, threads)) * (1.0 - 0.5 * cloud);

	float covered = smoothstep(0.25, 0.75, texture(mask, (point - mask_position) / mask_size).r);
	float shade = cloud * shadow_strength * (1.0 - covered);
	// Chmury są jasne i gładkie, więc ostry snop wyglądałby na nich jak deszcz.
	ray = mix(ray, smoothstep(0.42, 0.76, shafts) * ray_on_fog.a, covered);
	vec3 light = mix(ray_color, ray_on_fog.rgb, covered);
	// Na krańcach warstwy promienie gasną, żeby na chmurach nie było widać jej brzegu.
	vec2 edge = min(UV, 1.0 - UV);
	ray *= smoothstep(0.0, 0.08, min(edge.x, edge.y));
	float haze = ray * ray_haze;
	COLOR = vec4(vec3(0.05, 0.08, 0.16) * shade + light * ray * ray_strength, 1.0 - (1.0 - shade) * (1.0 - haze));
}
