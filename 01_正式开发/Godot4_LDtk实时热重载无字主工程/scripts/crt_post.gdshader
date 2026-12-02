shader_type canvas_item;
render_mode unshaded;

// 《动物井》风可选 CRT 显像管后处理（克制、锐利、不脏墙、不伤眼）
uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_nearest;
// 0.0 = 关闭，0.35 = 柔和推荐，0.65 = 复古浓郁
uniform float intensity : hint_range(0.0, 1.0) = 0.35;
// 瞬态微信号抖动（大脑揭示 / 鲸魂逼近时短触发）
uniform float glitch : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 px = SCREEN_PIXEL_SIZE;
	if (intensity <= 0.001 && glitch <= 0.001) {
		COLOR = texture(screen_texture, uv);
	} else {
		float jitter = 0.0;
		if (glitch > 0.001) {
			float band = floor(uv.y * 96.0);
			float n = fract(sin(band * 127.1 + floor(TIME * 24.0) * 311.7) * 43758.5453);
			jitter = (n - 0.5) * 0.008 * glitch * step(0.72, n);
		}
		vec2 sample_uv = vec2(clamp(uv.x + jitter, 0.0, 1.0), uv.y);

		// 1. 径向边缘色散（画面中央 100% 像素锐利，仅边角有克制 CRT 韵味）
		vec2 centered = (uv - 0.5) * 2.0;
		float dist2 = dot(centered, centered);
		float edge_mask = smoothstep(0.25, 1.35, dist2);
		float chroma = px.x * (0.45 + 0.55 * intensity) * intensity * edge_mask + px.x * 2.4 * glitch;
		vec3 base_col = texture(screen_texture, sample_uv).rgb;
		float r = texture(screen_texture, vec2(clamp(sample_uv.x + chroma, 0.0, 1.0), sample_uv.y)).r;
		float b = texture(screen_texture, vec2(clamp(sample_uv.x - chroma, 0.0, 1.0), sample_uv.y)).b;
		vec3 col = mix(base_col, vec3(r, base_col.g, b), clamp(0.22 * intensity * edge_mask + 0.55 * glitch, 0.0, 1.0));

		// 2. 高阈值荧光泛光（仅高亮发光体柔和泛光，绝不把岩壁糊灰）
		vec2 o1 = px * 2.0;
		vec2 o2 = px * 4.0;
		vec3 halo = (
			texture(screen_texture, sample_uv + vec2(o1.x, 0.0)).rgb +
			texture(screen_texture, sample_uv - vec2(o1.x, 0.0)).rgb +
			texture(screen_texture, sample_uv + vec2(0.0, o1.y)).rgb +
			texture(screen_texture, sample_uv - vec2(0.0, o1.y)).rgb +
			texture(screen_texture, sample_uv + vec2(o2.x, o2.y)).rgb * 0.5 +
			texture(screen_texture, sample_uv - vec2(o2.x, o2.y)).rgb * 0.5 +
			texture(screen_texture, sample_uv + vec2(o2.x, -o2.y)).rgb * 0.5 +
			texture(screen_texture, sample_uv + vec2(-o2.x, o2.y)).rgb * 0.5
		) / 6.0;
		float lum = dot(halo, vec3(0.299, 0.587, 0.114));
		vec3 bloom = max(halo - vec3(0.72), vec3(0.0)) * smoothstep(0.68, 0.94, lum);
		col += bloom * (0.22 * intensity);

		// 3. 极轻扫描线（柔和档约 2%，复古档约 3.8%，耐看不伤眼）
		float row = floor(uv.y / px.y);
		float scan = 1.0 - (0.058 * intensity) * mod(floor(row * 0.5), 2.0);
		col *= scan;

		// 4. 宽中心暗角（聚焦洞腔舞台，压深四角）
		float vig = 1.0 - smoothstep(0.72, 2.05, dist2) * (0.40 * intensity);
		col *= vig;

		COLOR = vec4(clamp(col, 0.0, 1.0), 1.0);
	}
}
