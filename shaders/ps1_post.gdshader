shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, filter_nearest;
// Authentic PS1 / 1999 VHS internal resolution! (Chunky retro pixels — NOT modern sharp HD!)
uniform vec2 ps1_resolution = vec2(384.0, 288.0);
uniform float dither_strength : hint_range(0.0, 1.0) = 0.55;
uniform float color_levels : hint_range(8.0, 64.0) = 24.0;
uniform float dread_level : hint_range(0.0, 1.0) = 0.0;
uniform float scanline_strength : hint_range(0.0, 0.35) = 0.12;
uniform float vhs_bleed : hint_range(0.0, 6.0) = 1.65;
uniform float dream_bloom : hint_range(0.0, 0.65) = 0.24;
uniform float tape_grain : hint_range(0.0, 0.20) = 0.042;
// Trippy CRT TV static warp transition (0.0 = off, 1.0 = full surreal vortex & whiteout!)
uniform float warp_level : hint_range(0.0, 1.0) = 0.0;
// Groggy waking-up eyelids in Hospital ICU (0.0 = closed black, 1.0 = fully open)
uniform float eyelid_open : hint_range(0.0, 1.0) = 1.0;
// Secret Sun-Scan Time-Freeze eerie desaturated surreal filter (0.0 = normal, 1.0 = frozen reality!)
uniform float time_freeze : hint_range(0.0, 1.0) = 0.0;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float bayer4(vec2 p) {
	int x = int(mod(p.x, 4.0));
	int y = int(mod(p.y, 4.0));
	int idx = x + y * 4;
	float m[16] = float[16](
		0.0,  8.0,  2.0, 10.0,
		12.0, 4.0, 14.0, 6.0,
		3.0, 11.0,  1.0, 9.0,
		15.0, 7.0, 13.0, 5.0
	);
	return (m[idx] / 16.0) - 0.5;
}

vec3 sample_ps1(vec2 uv) {
	vec2 snapped = (floor(uv * ps1_resolution) + 0.5) / ps1_resolution;
	return texture(screen_tex, clamp(snapped, vec2(0.001), vec2(0.999))).rgb;
}

void fragment() {
	vec2 uv = SCREEN_UV;

	// Subtle CRT lens barrel curvature (authentic 4:3 TV feel)
	vec2 c_uv = uv * 2.0 - 1.0;
	vec2 curve_off = c_uv * dot(c_uv, c_uv) * (0.018 + dread_level * 0.014 + warp_level * 0.14);
	uv = (c_uv + curve_off) * 0.5 + 0.5;

	// Trippy VHS TV Static Tunnel Warp when interacting with Backrooms CRT TV!
	if (warp_level > 0.001) {
		vec2 d = uv - vec2(0.5);
		float r = length(d);
		float ang = atan(d.y, d.x);
		float swirl = warp_level * warp_level * (2.6 * exp(-r * 1.4) + 0.85 * sin(TIME * 11.0 + r * 14.0));
		float pull = 1.0 - warp_level * 0.42 * (1.0 - r * 0.5);
		vec2 wd = vec2(cos(ang + swirl), sin(ang + swirl)) * r * pull;
		uv = vec2(0.5) + wd;
		uv.x += sin(uv.y * 55.0 + TIME * 34.0) * warp_level * 0.045;
	}

	// VHS horizontal tracking wobble (gentle dreamy drift outside -> uneasy tear/jitter under dread!)
	float wobble = sin(uv.y * 18.0 + TIME * 1.4) * 0.00045;
	if (dread_level > 0.18 || warp_level > 0.01) {
		float tear_band = smoothstep(0.90 - warp_level * 0.35, 1.0, sin(uv.y * 9.0 - TIME * (4.2 + warp_level * 12.0) + sin(TIME * 1.7) * 4.0));
		wobble += tear_band * (max(dread_level - 0.18, 0.0) * 0.0085 + warp_level * 0.06) * sin(uv.y * 240.0 + TIME * 50.0);
	}
	vec2 p_uv = vec2(uv.x + wobble, uv.y);

	// 1. TRUE CHUNKY PS1 PIXELATION + VHS HORIZONTAL CHROMA BLEED!
	vec2 px_step = vec2(1.0 / ps1_resolution.x, 1.0 / ps1_resolution.y);
	float bleed_px = (vhs_bleed + dread_level * 1.4 + warp_level * 14.0) * px_step.x;
	vec3 col_c = sample_ps1(p_uv);
	float r_ch = sample_ps1(p_uv + vec2( bleed_px,  warp_level * 0.015)).r;
	float b_ch = sample_ps1(p_uv + vec2(-bleed_px, -warp_level * 0.015)).b;
	vec3 col = vec3(mix(col_c.r, r_ch, 0.55 + warp_level * 0.42), col_c.g, mix(col_c.b, b_ch, 0.55 + warp_level * 0.42));

	// 2. DREAMY 1999 VHS HALATION / SOFT TAPE BLOOM (makes sunny island feel nostalgic & hypnotic!)
	vec3 glow = vec3(0.0);
	glow += sample_ps1(p_uv + vec2( px_step.x * 2.2,  0.0));
	glow += sample_ps1(p_uv + vec2(-px_step.x * 2.2,  0.0));
	glow += sample_ps1(p_uv + vec2( 0.0,  px_step.y * 2.2));
	glow += sample_ps1(p_uv + vec2( 0.0, -px_step.y * 2.2));
	glow += sample_ps1(p_uv + vec2( px_step.x * 4.0,  px_step.y * 2.0));
	glow += sample_ps1(p_uv + vec2(-px_step.x * 4.0, -px_step.y * 2.0));
	glow /= 6.0;
	vec3 bright_glow = max(glow - vec3(0.42), vec3(0.0));
	col += bright_glow * (dream_bloom + 0.10 * (1.0 - dread_level) + warp_level * 0.45);

	// 3. COLOR GRADE: Nostalgic deep warm Kodak/VHS tape outside -> sickly murky dread inside -> eerie ghostly desaturation in Time-Freeze!
	vec3 tape_sunny = pow(max(col, vec3(0.0)), vec3(1.06)) * vec3(1.01, 0.99, 1.02);
	float luma = dot(col, vec3(0.299, 0.587, 0.114));
	vec3 tape_dread = mix(col, vec3(luma), 0.34 * dread_level) * vec3(0.96, 0.98, 0.80);
	col = mix(tape_sunny, tape_dread, dread_level);

	if (time_freeze > 0.001) {
		float f_luma = dot(col, vec3(0.299, 0.587, 0.114));
		// Stark surreal silver-cyan desaturation + eerie high-contrast analog pause shimmer!
		vec3 frozen_col = vec3(f_luma * 0.86, f_luma * 0.95, f_luma * 1.06);
		frozen_col = (frozen_col - 0.5) * 1.24 + 0.48;
		float pause_bar = smoothstep(0.92, 1.0, sin(p_uv.y * 28.0 + TIME * 1.1)) * 0.09;
		col = mix(col, frozen_col + vec3(pause_bar * 0.6, pause_bar * 0.9, pause_bar), time_freeze * 0.90);
	}

	// 4. AUTHENTIC PS1 15-BIT COLOR QUANTIZATION + 4x4 BAYER ORDERED DITHERING (at PS1 pixel grid!)
	vec2 ps1_px = floor(p_uv * ps1_resolution);
	float d_bayer = bayer4(ps1_px) * (dither_strength + dread_level * 0.25) / color_levels;
	col = floor((col + d_bayer) * color_levels + 0.5) / color_levels;

	// 5. ANIMATED VHS ANALOG GRAIN & SCANLINES!
	float snow = hash12(ps1_px + floor(TIME * 24.0) * 13.7);
	float grain = (snow - 0.5) * (tape_grain + dread_level * 0.055 + warp_level * 0.45);
	col += vec3(grain);

	// During CRT TV static warp: mix bursts of snowy static & surreal final hospital whiteout!
	if (warp_level > 0.001) {
		float static_mix = smoothstep(0.15, 0.85, warp_level) * 0.65;
		vec3 tv_snow = vec3(snow * 0.86, snow * 0.96, snow * 1.12);
		col = mix(col, tv_snow, static_mix);
		// Blinding surreal white/cyan hospital light flash at peak warp!
		float whiteout = smoothstep(0.76, 0.99, warp_level);
		col = mix(col, vec3(0.94, 0.98, 1.0), whiteout);
	}

	// Crisp CRT scanlines locked cleanly to the 288-line PS1 raster!
	float scan = 1.0 - (scanline_strength + dread_level * 0.06) * (0.5 + 0.5 * sin(p_uv.y * ps1_resolution.y * 3.14159));
	col *= scan;

	// Soft CRT / VHS lens vignette
	vec2 v_pos = uv - 0.5;
	float vig = 1.0 - dot(v_pos, v_pos) * (0.52 + dread_level * 1.05);
	col *= clamp(vig, 0.08, 1.0);

	// Groggy opening eyelids in Hospital ICU (smooth curved upper/lower lids!)
	if (eyelid_open < 0.999) {
		float eye_curve = 0.07 * pow((SCREEN_UV.x - 0.5) * 2.0, 2.0);
		float dist_center = abs(SCREEN_UV.y - 0.5) + eye_curve * (1.0 - eyelid_open);
		float half_gap = eyelid_open * 0.62;
		float feather = 0.06 + (1.0 - eyelid_open) * 0.08;
		float lid_mask = 1.0 - smoothstep(max(0.0, half_gap - feather), half_gap + feather, dist_center);
		col *= lid_mask * mix(0.35, 1.0, smoothstep(0.0, 0.45, eyelid_open));
	}

	// Subtle dark border outside curved CRT frame
	if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) {
		col = vec3(0.0);
	}

	COLOR = vec4(clamp(col, 0.0, 1.0), 1.0);
}
