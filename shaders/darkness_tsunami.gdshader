shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque;

uniform float storm_intensity : hint_range(0.0, 1.0) = 0.55;
uniform float freeze_time : hint_range(-1.0, 99999.0) = -1.0;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 p) {
	float v = 0.0;
	float amp = 0.52;
	for (int i = 0; i < 4; i++) {
		v += vnoise(p) * amp;
		p = p * 2.08 + vec2(13.1, 7.7);
		amp *= 0.5;
	}
	return v;
}

void vertex() {
	float t = (freeze_time >= 0.0) ? freeze_time : TIME;
	// In Godot CylinderMesh, UV.y = 0 at TOP, UV.y = 1 at BOTTOM! Convert so h01 = 0 at sea, 1 at flame tips!
	float h01 = clamp(1.0 - UV.y, 0.0, 1.0);
	float wave1 = sin(UV.x * 28.0 + t * 2.6 - h01 * 6.0) * 0.45;
	float wave2 = cos(UV.x * 58.0 - t * 4.0 - h01 * 10.0) * 0.24;
	VERTEX += NORMAL * (wave1 + wave2) * (0.20 + h01 * 1.25);
	VERTEX.y += (vnoise(vec2(UV.x * 18.0, t * 1.9)) - 0.35) * h01 * 0.38;
}

void fragment() {
	float t = (freeze_time >= 0.0) ? freeze_time : TIME;
	float h01 = clamp(1.0 - UV.y, 0.0, 1.0);
	vec2 q_uv = floor(vec2(UV.x, h01) * vec2(192.0, 96.0)) / vec2(192.0, 96.0);

	// Upward-roaring enveloping dark flame tongues!
	vec2 f_uv1 = vec2(q_uv.x * 16.0, q_uv.y * 4.5 - t * 1.65);
	vec2 f_uv2 = vec2(q_uv.x * 30.0 + 3.1, q_uv.y * 7.5 - t * 2.35);
	float n1 = fbm(f_uv1);
	float n2 = fbm(f_uv2);
	float fire_shape = n1 * 0.62 + n2 * 0.38;

	// Tall jagged roaring flame silhouette along the upper half!
	float flame_mask = (1.0 - h01) + (fire_shape - 0.38) * 0.85;
	if (flame_mask < 0.14) {
		discard;
	}

	// Pitch-black shadow inferno core with bright licking crimson-orange & bruised-violet flame edges!
	float rim_fire = smoothstep(0.46, 0.14, flame_mask);
	float licking_veins = smoothstep(0.56, 0.86, fire_shape) * smoothstep(0.06, 0.72, h01);
	float sea_base_glow = smoothstep(0.24, 0.0, h01) * smoothstep(0.45, 0.78, fire_shape);

	vec3 void_black  = vec3(0.010, 0.005, 0.016);
	vec3 dark_violet = vec3(0.24, 0.04, 0.28);
	vec3 fire_red    = vec3(0.76, 0.10, 0.06);
	vec3 fire_orange = vec3(1.00, 0.36, 0.10);

	vec3 col = mix(void_black, dark_violet, licking_veins * 0.65);
	col = mix(col, fire_red, clamp(rim_fire * 0.92 + licking_veins * 0.45 + sea_base_glow * 0.45, 0.0, 1.0));
	col += fire_orange * pow(rim_fire, 1.8) * (0.75 + 0.55 * storm_intensity);

	ALBEDO = col;
	ALPHA = 1.0;
}
