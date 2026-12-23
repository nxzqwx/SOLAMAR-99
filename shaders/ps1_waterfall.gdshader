shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, unshaded;

uniform sampler2D caustics_tex : source_color, filter_nearest, repeat_enable;
uniform vec3 water_top : source_color = vec3(0.08, 0.42, 0.94);
uniform vec3 water_mid : source_color = vec3(0.04, 0.30, 0.88);
uniform vec3 foam_col  : source_color = vec3(0.88, 0.95, 1.00);
uniform float scroll_speed = 1.95;
uniform float freeze_time : hint_range(-1.0, 99999.0) = -1.0;

void fragment() {
	float t = (freeze_time >= 0.0) ? freeze_time : TIME;
	// NOTE: glTF flips Blender V -> in Godot UV.y = 1.0 is TOP crest, UV.y = 0.0 is BOTTOM splash!
	// ADDING + t * scroll_speed shifts the scrolling texture DOWNWARD toward UV.y = 0.0!
	vec2 uv_a = vec2(UV.x * 2.4, UV.y * 1.8 + t * scroll_speed);
	vec2 uv_b = vec2(UV.x * 4.2 + 0.37, UV.y * 2.8 + t * (scroll_speed * 1.42));
	float n1 = texture(caustics_tex, uv_a).r;
	float n2 = texture(caustics_tex, uv_b).b;
	float streaks = smoothstep(0.45, 0.86, (n1 * 0.58 + n2 * 0.54));

	// Top crest foam (UV.y near 1.0) & heavy splashing white mist base (UV.y near 0.0)!
	float top_foam = smoothstep(0.84, 1.0, UV.y) * 0.72;
	float bot_foam = smoothstep(0.28, 0.0, UV.y) * 0.95;
	float edge_foam = smoothstep(0.42, 0.50, abs(UV.x - 0.5)) * 0.48;

	vec3 base = mix(water_mid, water_top, UV.y);
	float foam = clamp(streaks * 0.65 + top_foam + bot_foam + edge_foam, 0.0, 1.0);
	ALBEDO = mix(base, foam_col, foam);
	ALPHA = clamp(0.88 + foam * 0.12, 0.0, 0.98);
}
