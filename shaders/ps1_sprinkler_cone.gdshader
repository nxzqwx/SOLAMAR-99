shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, unshaded;

uniform vec3 mist_color : source_color = vec3(0.42, 0.90, 1.00);
uniform float alpha_strength = 0.52;

void fragment() {
	// UV.y = 0 at nozzle center, 1 at outer spray arc
	float radial_fade = sin(clamp(UV.y, 0.0, 1.0) * 3.14159);
	float streaks = 0.55 + 0.45 * sin(UV.x * 56.0 + TIME * 5.0) * cos(UV.y * 24.0 - TIME * 12.0);
	float sparkle = pow(max(0.0, sin(UV.x * 95.0 - TIME * 7.0) * sin(UV.y * 42.0 - TIME * 16.0)), 6.0);
	vec3 col = mix(mist_color, vec3(0.96, 0.99, 1.0), clamp(streaks * 0.45 + sparkle * 0.85, 0.0, 1.0));
	ALBEDO = col;
	ALPHA = clamp(radial_fade * (0.28 + 0.42 * streaks + 0.55 * sparkle) * alpha_strength, 0.0, 0.85);
}
