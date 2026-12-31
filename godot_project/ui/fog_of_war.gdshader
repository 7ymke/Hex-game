shader_type canvas_item;
// Mgła wojny: ciągła, miękka warstwa chmur płynąca nad planszą. `mask`
// (rysowana przez scenes/fog_of_war_view.gd) mówi, gdzie jest zakryte
// (1 = nieodkryte), a szum strzępi krawędź i daje kłęby.
uniform sampler2D mask : filter_linear, repeat_disable;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec2 world_position;
uniform vec2 world_size;
uniform vec2 mask_position;
uniform vec2 mask_size;
uniform float lifted = 0.0;     // 0 = mgła jak w masce, 1 = rozwiała się cała
uniform vec3 light_color = vec3(0.95, 0.955, 0.96);
uniform vec3 shade_color = vec3(0.70, 0.73, 0.765);

void fragment() {
	vec2 world = world_position + UV * world_size;
	vec2 p = world / 1500.0;

	// Cztery warstwy o różnej skali i prędkości; pierwsza wygina pozostałe,
	// dzięki czemu mgła się kłębi zamiast tylko przesuwać.
	float broad = texture(noise, p * 0.45 + TIME * vec2(0.0032, 0.0014)).r;
	vec2 warp = vec2(broad - 0.5, 0.5 - broad) * 0.22;
	float billow = texture(noise, p * 1.05 + warp + TIME * vec2(-0.0046, 0.0026)).r;
	float wisp = texture(noise, p * 2.7 + warp * 1.7 + TIME * vec2(0.0088, -0.0040)).r;
	float fine = texture(noise, p * 6.1 + warp * 3.0 + TIME * vec2(-0.0120, 0.0065)).r;
	float cloud = broad * 0.41 + billow * 0.34 + wisp * 0.17 + fine * 0.08;

	vec2 mask_uv = (world - mask_position) / mask_size;
	float covered = 1.0;
	if (mask_uv.x > 0.0 && mask_uv.y > 0.0 && mask_uv.x < 1.0 && mask_uv.y < 1.0) {
		covered = texture(mask, mask_uv).r;
	}

	covered *= 1.0 - lifted;

	// Szum przesuwa granicę mgły tylko w strefie przejścia, więc środek
	// odkrytego terenu jest czysty, a nieodkryty zawsze w pełni zakryty.
	float ragged = covered + (cloud - 0.5) * 9.0 * covered * covered * (1.0 - covered);
	float density = smoothstep(0.20, 0.56, ragged);

	float light = smoothstep(0.30, 0.68, cloud);
	vec3 color = mix(shade_color, light_color, light);
	// Cieńsza mgła przy krawędzi jest jaśniejsza - prześwieca przez nią słońce.
	color = mix(light_color, color, density);
	COLOR = vec4(color, density);
}
