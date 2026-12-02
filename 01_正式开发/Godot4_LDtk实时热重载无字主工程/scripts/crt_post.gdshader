shader_type canvas_item;
render_mode unshaded;

// 《动物井》风可选 CRT 显像管后处理着色器（克制、锐利、不伤眼）
uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_nearest;
// 0.0 = 关闭，0.45 = 轻柔推荐，0.85 = 复古浓郁
uniform float intensity : hint_range(0.0, 1.0) = 0.45;
// 瞬态微信号抖动（大脑揭示 / 鲸魂逼近时短触发）
uniform float glitch : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 px = SCREEN_PIXEL_SIZE;
	if (intensity <= 0.001 && glitch <= 0.001) {
		COLOR = texture(screen_texture, uv);
	} else {
		// 1. 瞬态微信号抖动（平时为 0，不影响阅读）
		float jitter = 0.0;
		if (glitch > 0.001) {
			float band = floor(uv.y * 96.0);
			float n = fract(sin(band * 127.1 + floor(TIME * 24.0) * 311.7) * 43758.5453);
			jitter = (n - 0.5) * 0.008 * glitch * step(0.72, n);
		}
		vec2 sample_uv = vec2(clamp(uv.x + jitter, 0.0, 1.0), uv.y);

		// 2. 极轻 RGB 色散（保持像素锐利，仅边缘柔和荧光感）
		float chroma = px.x * (0.45 + 0.55 * intensity) * intensity + px.x * 2.5 * glitch;
		vec3 base_col = texture(screen_texture, sample_uv).rgb;
		float r = texture(screen_texture, vec2(clamp(sample_uv.x + chroma, 0.0, 1.0), sample_uv.y)).r;
		float b = texture(screen_texture, vec2(clamp(sample_uv.x - chroma, 0.0, 1.0), sample_uv.y)).b;
		vec3 col = mix(base_col, vec3(r, base_col.g, b), 0.52 * intensity + 0.48 * glitch);

		// 3. 轻度荧光泛光（仅提取高亮度像素，如微光、橘子、紫烛、水光）
		vec3 halo = vec3(0.0);
		vec2 off = px * 2.0;
		halo += texture(screen_texture, sample_uv + vec2(off.x, 0.0)).rgb;
		halo += texture(screen_texture, sample_uv - vec2(off.x, 0.0)).rgb;
		halo += texture(screen_texture, sample_uv + vec2(0.0, off.y)).rgb;
		halo += texture(screen_texture, sample_uv - vec2(0.0, off.y)).rgb;
		halo *= 0.25;
		float lum = dot(halo, vec3(0.299, 0.587, 0.114));
		vec3 bloom = max(halo - vec3(0.46), vec3(0.0)) * smoothstep(0.38, 0.85, lum);
		col += bloom * (0.34 * intensity);

		// 4. 像素行对齐的克制扫描线（每 2 物理像素 1 道浅纹，对标 2x 整数倍画面）
		float row = floor(uv.y / px.y);
		float scan = 1.0 - (0.095 * intensity) * mod(floor(row * 0.5), 2.0);
		col *= scan;

		// 5. 柔和四角暗角（压暗边角，聚焦体腔中心与主角）
		vec2 centered = (uv - 0.5) * 2.0;
		float dist2 = dot(centered, centered);
		float vig = 1.0 - smoothstep(0.55, 1.95, dist2) * (0.30 * intensity);
		col *= vig;

		// 6. 极轻微阴影暖冷分离（暗部偏深海青、亮部保真）
		col = mix(col, col * vec3(0.96, 1.01, 1.05), 0.14 * intensity);

		COLOR = vec4(clamp(col, 0.0, 1.0), 1.0);
	}
}
