shader_type canvas_item;

uniform sampler2D screen_texture : hint_screen_texture, filter_nearest;
uniform float intensity : hint_range(0.0, 1.0) = 0.0;

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void fragment() {
	vec2 uv = SCREEN_UV;
	if (intensity <= 0.001) {
		COLOR = texture(screen_texture, uv);
	} else {
		float t = floor(TIME * 20.0);

		// 1. Coarse & fine macroblock UV displacement (Datamosh compression tear)
		vec2 coarse_cell = floor(uv * vec2(22.0, 18.0));
		vec2 fine_cell = floor(uv * vec2(56.0, 44.0));
		float r_coarse = hash12(coarse_cell + vec2(t, t * 0.7));
		float r_fine = hash12(fine_cell + vec2(t * 1.3, t * 0.4));

		vec2 displaced_uv = uv;
		if (r_coarse < intensity * 0.85) {
			float shift_x = (hash12(coarse_cell + t * 2.1) - 0.5) * 0.24 * intensity;
			float shift_y = (hash12(coarse_cell + t * 3.7) - 0.5) * 0.10 * intensity;
			displaced_uv = fract(uv + vec2(shift_x, shift_y));
		}
		if (r_fine < intensity * 0.55) {
			displaced_uv.x = fract(displaced_uv.x + (r_fine - 0.5) * 0.14 * intensity);
		}

		// 2. Heavy RGB chromatic tear
		float rgb_off = (0.015 + 0.045 * intensity) * intensity;
		vec3 col;
		col.r = texture(screen_texture, fract(displaced_uv + vec2(rgb_off, 0.0))).r;
		col.g = texture(screen_texture, displaced_uv).g;
		col.b = texture(screen_texture, fract(displaced_uv - vec2(rgb_off, 0.0))).b;

		// 3. Signature acid-green horizontal & magenta/green vertical glitch bands (matching reference MOV!)
		float h_band = step(0.38, uv.y) * step(uv.y, 0.52);
		float v_band_purple = step(0.36, uv.x) * step(uv.x, 0.48);
		float v_band_green1 = step(0.24, uv.x) * step(uv.x, 0.30);
		float v_band_green2 = step(0.58, uv.x) * step(uv.x, 0.65);

		float band_flicker = step(0.32, hash12(vec2(t, 9.1)));
		if (intensity > 0.28 && h_band > 0.5 && band_flicker > 0.5) {
			col = mix(col, vec3(0.05, 0.92, 0.12), intensity * 0.78);
		}
		if (intensity > 0.52 && v_band_purple > 0.5) {
			vec3 mag = mix(vec3(0.72, 0.02, 0.82), vec3(0.95, 0.05, 0.65), r_fine);
			col = mix(col, mag, (intensity - 0.35) * 1.15);
		}
		if (intensity > 0.62 && (v_band_green1 > 0.5 || v_band_green2 > 0.5)) {
			col = mix(col, vec3(0.06, 0.85, 0.14), (intensity - 0.45) * 1.1);
		}

		// 4. Digital compression sparkle blocks at peak corruption
		if (intensity > 0.45 && r_fine > (1.0 - intensity * 0.28)) {
			float pick = hash12(fine_cell + vec2(t * 5.0, 1.7));
			if (pick < 0.33) {
				col = vec3(0.08, 1.0, 0.22);
			} else if (pick < 0.66) {
				col = vec3(0.95, 0.08, 0.85);
			} else {
				col = vec3(0.06, 0.06, 0.08);
			}
		}

		// Slight scanline crunch
		float scan = sin(uv.y * 1080.0 * 3.14159) * 0.5 + 0.5;
		col *= 1.0 - 0.18 * intensity * (1.0 - scan);

		COLOR = vec4(col, 1.0);
	}
}
