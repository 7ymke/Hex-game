shader_type canvas_item;
// Miękkie cienie chmur płynące po mapie - kładzione na kafelki, pod pionki.
uniform sampler2D noise : repeat_enable, filter_linear_mipmap;
uniform vec2 speed = vec2(0.0045, 0.0022);
uniform float strength = 0.26;

void fragment() {
	float a = texture(noise, UV * 1.3 + TIME * speed).r;
	float b = texture(noise, UV * 2.7 - TIME * speed * 0.6 + vec2(0.37, 0.11)).r;
	float cloud = smoothstep(0.52, 0.74, a * 0.7 + b * 0.3);
	COLOR = vec4(0.05, 0.08, 0.16, cloud * strength);
}
