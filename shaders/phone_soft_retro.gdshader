shader_type canvas_item;

// Subtle retro 1999 VHS softening for the 3D Handheld Nokia overlay:
// Keeps every SMS word effortlessly legible while blending naturally with the 384x288 PS1 world!
uniform vec2 phone_res = vec2(620.0, 465.0);
uniform float chroma_bleed : hint_range(0.0, 3.0) = 0.85;
uniform float scanline_amt : hint_range(0.0, 0.20) = 0.06;
uniform float grain_amt : hint_range(0.0, 0.08) = 0.022;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

bool is_bg(vec4 c) {
	return (c.a < 0.05) || (max(c.r, max(c.g, c.b)) < 0.012);
}

void fragment() {
	vec2 px = vec2(1.0) / phone_res;
	vec2 q_uv = (floor(UV * phone_res) + 0.5) / phone_res;

	vec4 c0 = texture(TEXTURE, q_uv);
	if (is_bg(c0)) {
		discard;
	}
	// Gentle 5-tap micro-softening (excluding transparent background pixels so edges stay razor-clean!)
	vec4 cL = texture(TEXTURE, q_uv + vec2(-px.x * 0.65, 0.0));
	vec4 cR = texture(TEXTURE, q_uv + vec2( px.x * 0.65, 0.0));
	vec4 cU = texture(TEXTURE, q_uv + vec2(0.0, -px.y * 0.65));
	vec4 cD = texture(TEXTURE, q_uv + vec2(0.0,  px.y * 0.65));
	float w0 = 0.54;
	float wL = is_bg(cL) ? 0.0 : 0.115;
	float wR = is_bg(cR) ? 0.0 : 0.115;
	float wU = is_bg(cU) ? 0.0 : 0.115;
	float wD = is_bg(cD) ? 0.0 : 0.115;
	vec3 col = (c0.rgb * w0 + cL.rgb * wL + cR.rgb * wR + cU.rgb * wU + cD.rgb * wD) / (w0 + wL + wR + wU + wD);

	// Subtle horizontal VHS chroma bleed matching the rest of the screen
	vec4 cR_ch = texture(TEXTURE, q_uv + vec2( px.x * chroma_bleed, 0.0));
	vec4 cB_ch = texture(TEXTURE, q_uv + vec2(-px.x * chroma_bleed, 0.0));
	if (!is_bg(cR_ch)) col.r = mix(col.r, cR_ch.r, 0.30);
	if (!is_bg(cB_ch)) col.b = mix(col.b, cB_ch.b, 0.30);

	// Faint CRT scanline & warm tape grain
	float scan = 1.0 - scanline_amt * (0.5 + 0.5 * sin(q_uv.y * phone_res.y * 3.14159));
	float n = (hash12(floor(q_uv * phone_res) + floor(TIME * 20.0) * 7.3) - 0.5) * grain_amt;
	col = col * scan + vec3(n);

	COLOR = vec4(clamp(col, 0.0, 1.0), 1.0);
}
