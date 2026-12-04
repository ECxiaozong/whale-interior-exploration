shader_type canvas_item;
render_mode unshaded;

// @uniform strength — 焦散与光束的混合强度
uniform float strength : hint_range(0.0, 1.0) = 0.72;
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
	vec2 uv = (p + 0.5) / dims;
	float t = clock_seconds < 0.0 ? TIME : clock_seconds;
	float column = uv.x + uv.y * 0.27 + 0.018 * sin(uv.y * 7.0 + t * 0.42);
	float beams = pow(0.5 + 0.5 * cos(column * 31.0 + t * 0.31), 8.0);
	float weave = sin(p.x * 0.064 + t * 0.67) + sin(p.y * 0.13 + p.x * 0.031 - t * 0.43);
	float lace = 1.0 - smoothstep(0.025, 0.19, abs(weave));
	// 仅在真正敞亮的洞腔/水体区域叠加柔和光束与焦散，深海暗岩（#040712，b≈0.07）与暗室完全零漏光。
	float open_mask = smoothstep(0.11, 0.28, max(src.r, max(src.g, src.b)));
	float light = beams * 0.52 * (1.0 - uv.y * 0.72) * (0.72 + 0.13 * sin(t)) * open_mask + lace * (0.03 + uv.y * 0.05) * open_mask;
	src.rgb += (1.0 - src.rgb) * vec3(0.21, 0.56, 0.60) * light * strength;
	COLOR = src * item_tint;
}
