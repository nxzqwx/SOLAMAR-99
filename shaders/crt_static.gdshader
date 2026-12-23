shader_type spatial;
render_mode unshaded, cull_disabled;

uniform float static_intensity : hint_range(0.0, 2.0) = 1.35;
uniform float flicker_boost : hint_range(0.0, 2.0) = 1.0;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void fragment() {
	vec2 uv = UV;
	// Stepped 24fps analog static grid (144x108 chunky CRT snow!)
	float t_step = floor(TIME * 24.0);
	vec2 px = floor(uv * vec2(144.0, 108.0));

	// Horizontal sync jitter bands
	float jitter = sin(uv.y * 42.0 + TIME * 19.0) * step(0.92, hash12(vec2(floor(uv.y * 28.0), t_step)));
	px.x += floor(jitter * 14.0);

	float n1 = hash12(px + vec2(t_step * 17.3, t_step * 9.1));
	float n2 = hash12(floor(px * 0.5) + vec2(t_step * 5.7, t_step * 23.4));
	float snow = mix(n1, n2, 0.35);

	// Classic rolling dark 60Hz VHS hum bar
	float roll = fract(uv.y - TIME * 0.32);
	float hum_bar = 1.0 - 0.32 * smoothstep(0.0, 0.08, roll) * (1.0 - smoothstep(0.08, 0.22, roll));

	// Subtle CRT scanlines + edge vignette on curved glass tube
	float scan = 0.84 + 0.16 * sin(uv.y * 108.0 * 3.14159);
	vec2 c = uv * 2.0 - 1.0;
	float vig = clamp(1.0 - dot(c, c) * 0.38, 0.12, 1.0);

	// Occasional ghostly horizontal white flare
	float flare = step(0.965, hash12(vec2(floor(uv.y * 16.0), t_step * 1.3))) * 0.55;

	float lum = clamp((snow * 0.88 + 0.12 + flare) * hum_bar * scan * vig, 0.0, 1.4);
	// Cold icy blue-white 1990s CRT phosphor cast
	vec3 col = vec3(lum * 0.82, lum * 0.94, lum * 1.12) * static_intensity * flicker_boost;

	ALBEDO = col;
	EMISSION = col * 1.45;
}
