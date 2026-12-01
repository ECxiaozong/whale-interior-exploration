shader_type canvas_item;
render_mode unshaded;

// @uniform head_mask — 躯干设 0；致命头部独立材质设 1
uniform float head_mask : hint_range(0.0, 1.0) = 0.0;
// @uniform aura — 魂火、躯干透明度变化与头部描边的强度
uniform float aura : hint_range(0.0, 1.0) = 0.86;
// @uniform clock_seconds — 外部时钟（秒），负值跟随 TIME
uniform float clock_seconds = -1.0;

varying vec4 item_tint;

void vertex() {
	item_tint = COLOR;
}

bool in_bounds(ivec2 q, ivec2 dims) {
	return !any(lessThan(q, ivec2(0))) && !any(greaterThanEqual(q, dims));
}

void fragment() {
	ivec2 idims = textureSize(TEXTURE, 0);
	vec2 dims = vec2(idims);
	vec2 p = clamp(floor(UV * dims), vec2(0.0), dims - 1.0);
	float t = clock_seconds < 0.0 ? TIME : clock_seconds;
	float body = 1.0 - head_mask;
	float wave = sin(p.x * 0.145 - t * 3.0 + sin(p.y * 0.09));
	ivec2 q = ivec2(p) + ivec2(0, int(round(wave * aura * body)));
	vec4 src = in_bounds(q, idims) ? texelFetch(TEXTURE, q, 0) : vec4(0.0);
	float a_r = in_bounds(q + ivec2(1, 0), idims) ? texelFetch(TEXTURE, q + ivec2(1, 0), 0).a : 0.0;
	float a_l = in_bounds(q - ivec2(1, 0), idims) ? texelFetch(TEXTURE, q - ivec2(1, 0), 0).a : 0.0;
	float a_d = in_bounds(q + ivec2(0, 1), idims) ? texelFetch(TEXTURE, q + ivec2(0, 1), 0).a : 0.0;
	float a_u = in_bounds(q - ivec2(0, 1), idims) ? texelFetch(TEXTURE, q - ivec2(0, 1), 0).a : 0.0;
	float halo = max(max(a_r, a_l), max(a_d, a_u));
	float flame = 0.5 + 0.5 * sin(p.x * 0.32 + p.y * 0.18 - t * 3.0);
	vec3 glow = mix(vec3(0.28, 0.86, 0.88), vec3(1.0, 0.88, 0.67), head_mask);
	if (src.a > 0.0) {
		src.rgb = mix(src.rgb, glow, aura * (0.16 + 0.23 * flame + 0.14 * head_mask));
		src.a *= 1.0 - aura * body * (0.30 + 0.33 * flame);
	} else {
		src = vec4(glow, halo * aura * mix(0.20 + 0.65 * flame, 1.0, head_mask));
	}
	COLOR = src * item_tint;
}
