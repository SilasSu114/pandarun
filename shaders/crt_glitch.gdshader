shader_type canvas_item;

uniform sampler2D screen_texture : hint_screen_texture, filter_linear_mipmap;
uniform bool enabled = true;
uniform float scanline_strength : hint_range(0.0, 0.4) = 0.10;
uniform float vignette_strength : hint_range(0.0, 0.8) = 0.22;
uniform float glitch_amount : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec2 uv = SCREEN_UV;
	if (!enabled && glitch_amount <= 0.001) {
		COLOR = texture(screen_texture, uv);
	} else {
		float offset = glitch_amount * 0.012 * sin(TIME * 90.0 + uv.y * 40.0);
		vec3 col;
		col.r = texture(screen_texture, uv + vec2(offset, 0.0)).r;
		col.g = texture(screen_texture, uv).g;
		col.b = texture(screen_texture, uv - vec2(offset, 0.0)).b;

		if (enabled) {
			float scan = sin(uv.y * 1080.0 * 3.14159) * 0.5 + 0.5;
			col *= 1.0 - scanline_strength * (1.0 - scan);
			vec2 centered = uv - vec2(0.5);
			float vig = 1.0 - dot(centered, centered) * vignette_strength * 2.5;
			col *= clamp(vig, 0.55, 1.0);
		}
		COLOR = vec4(col, 1.0);
	}
}
