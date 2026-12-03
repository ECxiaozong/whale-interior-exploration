shader_type canvas_item;
render_mode unshaded;

// @uniform waterline — 水平镜面相对高度，自顶向下
uniform float waterline : hint_range(0.1, 0.9) = 0.59;
// @uniform ripple_px — 整行错位的最大像素幅度
uniform float ripple_px : hint_range(0.0, 6.0) = 2.0;
// @uniform reveal — 三骸揭晓瞬时色差包络
uniform float reveal : hint_range(0.0, 1.0) = 0.0;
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
	float line = floor(dims.y * waterline);
	if (p.y >= line) {
		float row = p.y - line;
		float dx = round(sin(floor(row / 2.0) * 0.49 - t * 2.1) * ripple_px);
		ivec2 q = ivec2(clamp(vec2(p.x + dx, line - 1.0 - row), vec2(0.0), dims - 1.0));
		int spread = int(round(reveal * 2.0));
		src = texelFetch(TEXTURE, q, 0);
		src.r = texelFetch(TEXTURE, ivec2(max(q.x - spread, 0), q.y), 0).r;
		src.b = texelFetch(TEXTURE, ivec2(min(q.x + spread, int(dims.x) - 1), q.y), 0).b;
		src.rgb = src.rgb * vec3(0.70, 0.78, 0.93) + vec3(0.027, 0.046, 0.10);
		float wall_fade = smoothstep(0.055, 0.14, dot(src.rgb, vec3(0.299, 0.587, 0.114)));
		src.rgb += reveal * vec3(0.12, 0.016, 0.16) + float(row == 0.0) * wall_fade * vec3(0.19, 0.31, 0.38);
	}
	COLOR = src * item_tint;
}
