shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled;

uniform vec3 beam_color : source_color = vec3(1.0, 0.86, 0.46);
uniform float beam_alpha : hint_range(0.0, 1.0) = 0.28;

void fragment() {
	// CylinderMesh UV.y runs 0.0 (narrow lantern end) -> 1.0 (wide outer end)
	float along = clamp(UV.y, 0.0, 1.0);
	// Softly fade in right outside the lantern, then dissolve smoothly to 0.0 at far tip!
	float len_fade = smoothstep(0.0, 0.08, along) * pow(1.0 - along, 1.85);
	// Fresnel edge softness so cylinder silhouette never looks hard or boxy!
	float fres = abs(dot(normalize(NORMAL), normalize(VIEW)));
	float edge_soft = pow(clamp(fres, 0.0, 1.0), 1.65);

	float a = len_fade * edge_soft * beam_alpha;
	ALBEDO = beam_color * a * 1.45;
	ALPHA = clamp(a, 0.0, 1.0);
}
