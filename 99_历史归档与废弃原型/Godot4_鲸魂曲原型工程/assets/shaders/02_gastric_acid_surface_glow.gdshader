shader_type canvas_item;
render_mode unshaded;

// @uniform surface_y — 液面的相对高度，自顶向下
uniform float surface_y : hint_range(0.1, 0.9) = 0.60;
// @uniform strength — 液体、毒雾和气泡的混合强度
uniform float strength : hint_range(0.0, 1.0) = 0.83;
// @uniform clock_seconds — 外部时钟（秒），负值跟随 TIME
uniform float clock_seconds = -1.0;

varying vec4 item_tint;

void vertex() {
	item_tint = COLOR;
}

void fragment() {
	vec2 dims = vec2(textureSize(TEXTURE, 0));
	vec2 p = clamp(floor(UV * dims), vec2(0.0), dims - 1.0);
	vec4 src = texelFetch(TEXTURE, ivec2(p), 0);
	float t = clock_seconds < 0.0 ? TIME : clock_seconds;
	float crest = floor(dims.y * surface_y + 2.4 * sin(p.x * 0.065 + t * 1.6) + sin(p.x * 0.11 - t));
	float depth = p.y - crest;
	float plume = (0.5 + 0.5 * sin(p.x * 0.12 + t)) * exp(-abs(depth + 4.0) / 7.0);
	float cell = floor(p.x / 17.0);
	float seed = mod(cell * 37.0 + cell * cell * 3.0, 89.0);
	vec2 bubble = vec2(mod(p.x, 17.0) - (3.0 + mod(seed, 11.0)), depth + mod(t * 9.0 + seed, 28.0));
	float rim = float(abs(length(bubble) - (1.0 + mod(cell, 2.0))) < 0.72);
	vec3 acid = mix(src.rgb, vec3(0.065, 0.32, 0.16) + src.rgb * 0.34, step(0.0, depth) * 0.82);
	acid += vec3(0.44, 0.82, 0.24) * (0.78 * float(abs(depth) <= 1.0) + 0.22 * plume + 0.62 * rim);
	src.rgb = mix(src.rgb, acid, strength);
	COLOR = src * item_tint;
}
