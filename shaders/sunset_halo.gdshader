shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;

uniform vec3 core_color : source_color = vec3(1.0, 0.94, 0.74);
uniform vec3 halo_color : source_color = vec3(1.0, 0.54, 0.24);
uniform float intensity : hint_range(0.0, 3.0) = 1.45;
uniform float disc_radius : hint_range(0.05, 0.35) = 0.14;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	// Soft warm sun disc + wide dreamy 1999 VHS atmospheric halation ring
	float disc = smoothstep(disc_radius + 0.045, disc_radius - 0.025, r);
	float inner_halo = exp(-r * 3.4) * 0.75;
	float outer_halo = exp(-r * 1.85) * 0.36;
	float edge_fade = smoothstep(1.0, 0.55, r);

	vec3 col = core_color * disc * 1.45 + mix(core_color, halo_color, clamp(r * 1.3, 0.0, 1.0)) * (inner_halo + outer_halo);
	float alpha = clamp((disc + inner_halo + outer_halo) * edge_fade, 0.0, 1.0);
	ALBEDO = col * intensity;
	ALPHA = alpha;
}
