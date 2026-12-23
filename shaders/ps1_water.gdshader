shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, specular_schlick_ggx;

uniform sampler2D caustics_tex : source_color, filter_nearest, repeat_enable;
uniform vec3 shallow_color : source_color = vec3(0.02, 0.54, 0.76);
uniform vec3 deep_color : source_color = vec3(0.01, 0.24, 0.62);
uniform float uv_scale = 0.24;
uniform float alpha_base = 0.72;
uniform float sparkle_density = 4.2;
uniform float sparkle_intensity = 2.6;
uniform float wave_amp = 0.026;
uniform float freeze_time : hint_range(-1.0, 99999.0) = -1.0;

varying vec3 world_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

// Sharp retro PS1/Dreamcast 4-point star glint across deep turquoise water!
float star_sparkle(vec2 uv, float t, float scale) {
	vec2 gv = uv * scale;
	vec2 id = floor(gv);
	vec2 f = fract(gv) - 0.5;
	float h = hash21(id);
	if (h < 0.74) return 0.0;
	float phase = hash21(id + 19.3) * 6.2831;
	float speed = 2.6 + hash21(id + 7.1) * 3.8;
	float twinkle = pow(max(0.0, sin(t * speed + phase)), 7.0);
	vec2 jitter = (vec2(hash21(id + 3.7), hash21(id + 11.9)) - 0.5) * 0.44;
	vec2 d = abs(f - jitter);
	float cross_h = smoothstep(0.055, 0.0, d.y) * smoothstep(0.28, 0.0, d.x);
	float cross_v = smoothstep(0.055, 0.0, d.x) * smoothstep(0.28, 0.0, d.y);
	float core = smoothstep(0.10, 0.0, length(d));
	return max(max(cross_h, cross_v), core) * twinkle;
}

void vertex() {
	float t = (freeze_time >= 0.0) ? freeze_time : TIME;
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float w = sin(wp.x * 0.85 + t * 1.5) * cos(wp.z * 0.75 + t * 1.25);
	VERTEX.y += w * wave_amp;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float t = (freeze_time >= 0.0) ? freeze_time : TIME;
	vec2 uv1 = world_pos.xz * uv_scale + vec2(t * 0.020, t * 0.014);
	vec2 uv2 = world_pos.xz * (uv_scale * 1.42) + vec2(-t * 0.016, t * 0.019);
	vec3 c1 = texture(caustics_tex, uv1).rgb;
	vec3 c2 = texture(caustics_tex, uv2).rgb;
	float caust = clamp((c1.r + c2.g) * 0.52, 0.0, 1.0);

	// Rich saturated jewel-tone turquoise water — NEVER milky blown-out white!
	float fresnel = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	vec3 col = mix(shallow_color, deep_color, clamp(fresnel * 0.72 + (1.0 - caust) * 0.30, 0.0, 1.0));
	col += vec3(0.08, 0.24, 0.30) * smoothstep(0.42, 0.90, caust);

	// Dense twinkling white diamond sparkles popping sharply against deep turquoise!
	float sp1 = star_sparkle(world_pos.xz, t, sparkle_density);
	float sp2 = star_sparkle(world_pos.xz + vec2(3.7, -5.1), t * 1.19, sparkle_density * 1.7);
	float sp = clamp((sp1 + sp2) * sparkle_intensity, 0.0, 2.8);

	ALBEDO = col;
	EMISSION = vec3(0.01, 0.09, 0.14) * caust + vec3(0.96, 0.99, 1.0) * sp;
	ROUGHNESS = 0.28;
	SPECULAR = 0.35;
	ALPHA = clamp(alpha_base + fresnel * 0.20 + sp * 0.28, 0.0, 0.97);
}
