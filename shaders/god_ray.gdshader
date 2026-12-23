shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;

uniform vec3 ray_color : source_color = vec3(0.95, 0.80, 0.52);
uniform float ray_alpha : hint_range(0.0, 0.5) = 0.085;
uniform float blind_stripes : hint_range(0.0, 20.0) = 8.0;

void fragment() {
	// Soft tapered diagonal sunbeam shaft widening gracefully from window blinds down onto desk/floor!
	float dist_edge = abs(UV.x - 0.5) * 2.0;
	float beam_w = mix(0.58, 0.94, UV.y);
	float side_fade = pow(clamp(1.0 - dist_edge / beam_w, 0.0, 1.0), 2.1);
	float len_fade = smoothstep(0.0, 0.18, UV.y) * pow(clamp(1.0 - UV.y, 0.0, 1.0), 1.8);

	// Distinct Venetian-blind light bands + slow drifting dust shimmer
	float slats = 0.35 + 0.65 * pow(0.5 + 0.5 * sin(UV.x * blind_stripes * 3.14159), 1.6);
	float dust = 0.86 + 0.14 * sin(UV.y * 16.0 - TIME * 0.48 + UV.x * 12.0);

	float a = clamp(len_fade * side_fade * slats * dust * ray_alpha, 0.0, 0.24);
	// Premultiply ALBEDO by alpha for true smoky translucent additive god-rays in OpenGL GL Compatibility!
	ALBEDO = ray_color * a;
	ALPHA = a;
}
