shader_type sky;

uniform sampler2D day_sky_tex : source_color, filter_linear;
uniform float sunset_t : hint_range(0.0, 1.0) = 0.0;
uniform vec3 sun_dir = vec3(0.18, 0.34, 0.92);
uniform float sun_alive : hint_range(0.0, 1.0) = 1.0;
uniform float sun_flash : hint_range(0.0, 2.5) = 0.0;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void sky() {
	vec3 dir = normalize(EYEDIR);
	vec3 sdir = normalize(sun_dir);

	float u = atan(dir.x, -dir.z) / (2.0 * PI) + 0.5;
	float v = acos(clamp(dir.y, -1.0, 1.0)) / PI;
	vec3 day_col = texture(day_sky_tex, vec2(u, v)).rgb;

	float cloud_mask = clamp((day_col.r - day_col.b * 0.55) * 1.65, 0.0, 1.0);
	float h = clamp(dir.y, 0.0, 1.0);

	// 1. REAL GOLDEN-CRIMSON SUNSET PALETTE
	vec3 sunset_zenith  = vec3(0.09, 0.11, 0.28);
	vec3 sunset_mid     = vec3(0.56, 0.22, 0.30);
	vec3 sunset_horizon = vec3(0.96, 0.42, 0.16);
	vec3 sunset_grad = mix(sunset_horizon, sunset_mid, smoothstep(0.0, 0.24, h));
	sunset_grad = mix(sunset_grad, sunset_zenith, smoothstep(0.18, 0.68, h));
	vec3 sunset_clouds = mix(vec3(0.32, 0.14, 0.22), vec3(1.0, 0.62, 0.28), smoothstep(0.55, 0.02, h));
	vec3 sunset_sky = mix(sunset_grad, sunset_clouds, cloud_mask * 0.62);

	// 2. EERIE CRIMSON-VIOLET DUSK PALETTE
	vec3 dusk_zenith  = vec3(0.022, 0.024, 0.065);
	vec3 dusk_mid     = vec3(0.14, 0.05, 0.14);
	vec3 dusk_horizon = vec3(0.46, 0.11, 0.12);
	vec3 dusk_grad = mix(dusk_horizon, dusk_mid, smoothstep(0.0, 0.22, h));
	dusk_grad = mix(dusk_grad, dusk_zenith, smoothstep(0.18, 0.65, h));
	vec3 dusk_clouds = mix(vec3(0.07, 0.035, 0.09), vec3(0.36, 0.09, 0.12), smoothstep(0.42, 0.0, h));
	vec3 dusk_sky = mix(dusk_grad, dusk_clouds, cloud_mask * 0.55);

	float to_sunset = smoothstep(0.0, 0.55, sunset_t);
	float to_dusk   = smoothstep(0.52, 1.0, sunset_t);
	vec3 col = mix(day_col, sunset_sky, to_sunset);
	col = mix(col, dusk_sky, to_dusk);

	// Real physical sun disc that sinks cleanly ALL THE WAY beneath the ocean horizon + implosion flare!
	float sun_dot = max(dot(dir, sdir), 0.0);
	float above_sea = smoothstep(-0.085, 0.032, sdir.y);
	// Razor-clean horizon mask so the ocean water slices the sinking sun disc in half as it submerges
	float sun_vis = smoothstep(-0.002, 0.006, dir.y) * sun_alive;
	float sun_disc = smoothstep(0.9970, 0.9988, sun_dot) * sun_vis;
	float sun_halo = pow(sun_dot, 16.0) * 0.78 * sun_alive * (0.18 + 0.82 * above_sea);
	float horizon_fire = pow(sun_dot, 4.0) * smoothstep(0.36, 0.0, abs(dir.y)) * (0.16 + 0.65 * to_sunset) * (0.18 + 0.82 * above_sea) * (0.20 + 0.80 * sun_alive);

	vec3 sun_core_col = mix(vec3(1.0, 0.96, 0.84), vec3(1.0, 0.44, 0.12), to_sunset);
	vec3 sun_glow_col = mix(vec3(1.0, 0.78, 0.42), vec3(0.96, 0.20, 0.09), to_sunset);
	col += sun_core_col * sun_disc * 2.3 + sun_glow_col * (sun_halo + horizon_fire * 0.55);

	// Blinding solar flash right as the submerged horizon sun implodes into darkness!
	if (sun_flash > 0.001) {
		vec3 flash_dir = normalize(vec3(sdir.x, max(sdir.y, 0.008), sdir.z));
		float fdot = max(dot(dir, flash_dir), 0.0);
		float flare_burst = pow(fdot, 6.0) * 1.6 + pow(fdot, 38.0) * 3.5;
		col += vec3(1.0, 0.94, 0.80) * flare_burst * sun_flash;
		col += vec3(0.95, 0.55, 0.35) * 0.22 * sun_flash;
	}

	if (to_dusk > 0.15 && dir.y > 0.12) {
		vec2 star_grid = floor(vec2(u * 240.0, v * 120.0));
		float rnd = hash21(star_grid);
		if (rnd > 0.992) {
			float tw = 0.55 + 0.45 * sin(TIME * 2.5 + rnd * 90.0);
			col += vec3(0.82, 0.88, 1.0) * to_dusk * smoothstep(0.12, 0.42, dir.y) * tw * 0.75;
		}
	}

	COLOR = col;
}
