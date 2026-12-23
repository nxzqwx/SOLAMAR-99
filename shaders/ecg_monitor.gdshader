shader_type spatial;
render_mode unshaded;

// Synced directly to hospital_ambience.wav heartbeat period (1.18 seconds per beat!)
uniform float beat_period = 1.18;
uniform float monitor_time = 0.0;
uniform float brightness = 1.95;

// Authentic clinical P-QRS-T cardiac waveform over phase p in [0, 1)
float ecg_wave(float p) {
	float v = 0.0;
	// P-wave (small rounded pre-bump)
	v += 0.09 * exp(-pow((p - 0.14) / 0.028, 2.0));
	// Q dip
	v -= 0.10 * exp(-pow((p - 0.225) / 0.010, 2.0));
	// R sharp tall clinical spike!
	v += 0.62 * exp(-pow((p - 0.250) / 0.012, 2.0));
	// S dip
	v -= 0.19 * exp(-pow((p - 0.278) / 0.012, 2.0));
	// T-wave (smooth recovery bump)
	v += 0.18 * exp(-pow((p - 0.44) / 0.048, 2.0));
	return v;
}

// Lower subtle cyan oxygen-saturation pulse wave
float spo2_wave(float p) {
	float d = fract(p - 0.28);
	return 0.11 * sin(d * 6.28318) * exp(-d * 2.2) + 0.05 * exp(-pow((d - 0.34) / 0.09, 2.0));
}

void fragment() {
	vec2 uv = UV;
	float t = monitor_time > 0.0 ? monitor_time : TIME;

	// Dark clinical phosphor screen glass + faint technical grid
	vec3 col = vec3(0.012, 0.045, 0.028);
	vec2 grid = abs(fract(uv * vec2(12.0, 9.0) - 0.5) - 0.5) / vec2(0.035);
	float g_line = 1.0 - min(min(grid.x, grid.y), 1.0);
	col += vec3(0.015, 0.075, 0.040) * g_line * 0.45;

	// Sweeping oscilloscope cursor across 2.5 heartbeats wide (2.95s full sweep)
	float sweep_dur = beat_period * 2.5;
	float sweep_x = fract(t / sweep_dur);
	float dist_behind = fract(sweep_x - uv.x);

	// Blank narrow erase gap immediately ahead of sweep beam, phosphor decay trail behind!
	float erase_mask = smoothstep(0.02, 0.07, 1.0 - dist_behind);
	float trail_fade = pow(clamp(1.0 - dist_behind, 0.0, 1.0), 1.35) * erase_mask;

	// Upper green ECG lead II trace (centered at y = 0.62)
	float sample_t = t - dist_behind * sweep_dur;
	float phase = fract(sample_t / beat_period);
	float y_ecg = 0.58 + ecg_wave(phase) * 0.36;
	float d_ecg = abs(uv.y - y_ecg);
	float line_ecg = smoothstep(0.036, 0.008, d_ecg) * trail_fade;
	float halo_ecg = exp(-d_ecg * 18.0) * trail_fade * 0.65;

	// Bright leading phosphor dot right at the sweep head!
	float head_d = length(vec2((uv.x - sweep_x) * 1.25, uv.y - y_ecg));
	float head_dot = smoothstep(0.048, 0.010, head_d);

	col += vec3(0.18, 1.00, 0.44) * (line_ecg * 1.45 + halo_ecg);
	col += vec3(0.82, 1.00, 0.86) * head_dot * 1.35;

	// Lower cyan SpO2 pulse trace (centered at y = 0.22)
	float y_ox = 0.22 + spo2_wave(phase) * 0.32;
	float d_ox = abs(uv.y - y_ox);
	float line_ox = smoothstep(0.030, 0.006, d_ox) * trail_fade * 0.88;
	col += vec3(0.18, 0.86, 0.96) * line_ox;

	// Rhythmic subtle heart-icon pulse box in upper-right corner (flashes right on R-peak!)
	float beat_flash = exp(-pow(fract((t / beat_period) - 0.25) * 6.5, 2.0));
	if (uv.x > 0.82 && uv.x < 0.93 && uv.y > 0.80 && uv.y < 0.91) {
		col += vec3(0.22, 0.98, 0.48) * (0.28 + 0.95 * beat_flash);
	}

	// Subtle horizontal monitor scanlines + CRT tube edge shadow
	float scan = 0.90 + 0.10 * sin(uv.y * 84.0 * 3.14159);
	vec2 c = uv * 2.0 - 1.0;
	float vig = clamp(1.0 - dot(c, c) * 0.32, 0.25, 1.0);
	col *= scan * vig * brightness;

	ALBEDO = col;
	EMISSION = col * 1.25;
}
