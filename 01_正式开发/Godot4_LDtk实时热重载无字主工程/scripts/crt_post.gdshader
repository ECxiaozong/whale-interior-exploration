shader_type canvas_item;
render_mode unshaded;

// 《动物井》实测纵向电子束 CRT 后处理（锁死在 288 源像素行上，零摩尔纹、横向无栅格）
uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_nearest;
// 0.0 = 关闭，0.35 = 柔和推荐，0.65 = 复古浓郁
uniform float intensity : hint_range(0.0, 1.0) = 0.35;
// 瞬态微信号抖动（大脑揭示 / 鲸魂逼近时短触发）
uniform float glitch : hint_range(0.0, 1.0) = 0.0;
// 逻辑源画面高度（32x18 格 * 16px = 288 行）
uniform float source_rows : hint_range(120.0, 576.0) = 288.0;
// 轻度增益与饱和度（对标 Animal Well colorGainSaturation）
uniform float color_gain : hint_range(0.8, 1.3) = 1.04;
uniform float color_saturation : hint_range(0.8, 1.3) = 1.06;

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

		// 1. 径向边缘色散（画面中央 100% 像素锐利，仅边角微带 CRT 韵味）
		vec2 centered = (uv - 0.5) * 2.0;
		float dist2 = dot(centered, centered);
		float edge_mask = smoothstep(0.28, 1.35, dist2);
		float chroma = px.x * (0.45 + 0.55 * intensity) * intensity * edge_mask + px.x * 2.4 * glitch;
		vec3 base_col = texture(screen_texture, sample_uv).rgb;
		float r = texture(screen_texture, vec2(clamp(sample_uv.x + chroma, 0.0, 1.0), sample_uv.y)).r;
		float b = texture(screen_texture, vec2(clamp(sample_uv.x - chroma, 0.0, 1.0), sample_uv.y)).b;
		vec3 col = mix(base_col, vec3(r, base_col.g, b), clamp(0.20 * intensity * edge_mask + 0.55 * glitch, 0.0, 1.0));

		// 2. 高阈值两级荧光泛光（仅高亮光源与奇异橘子柔和晕开，绝不糊灰岩壁）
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
		float halo_lum = dot(halo, vec3(0.299, 0.587, 0.114));
		vec3 bloom = max(halo - vec3(0.70), vec3(0.0)) * smoothstep(0.66, 0.94, halo_lum);
		col += bloom * (0.24 * intensity);

		// 3. Animal Well 实测纵向电子束剖面（自动适配 2x 576p 防对称抵消 + 3x+ 1080p 多行光束，无横向栅格）
		float px_per_row = 1.0 / max(px.y * source_rows, 0.0001);
		float is_2x = step(px_per_row, 2.5);
		float row_phase = fract(uv.y * source_rows + is_2x * 0.25);
		float edge_dist = abs(row_phase - 0.5) * 2.0;
		float beam_profile = 1.0 - 0.50 * smoothstep(0.12, 0.96, edge_dist);
		float scan_amount = intensity * mix(0.48, 0.32, is_2x);
		// 轻度亮度补偿避免压暗深海暗场
		col *= mix(1.0, beam_profile, scan_amount) * (1.0 + 0.14 * scan_amount);

		// 4. 温和饱和度与增益（宝石感色彩，不发灰）
		float luma = dot(col, vec3(0.299, 0.587, 0.114));
		float sat = mix(1.0, color_saturation, intensity);
		float gain = mix(1.0, color_gain, intensity);
		col = mix(vec3(luma), col, sat) * gain;

		// 5. 宽中心暗角（四角压深至中心 0.58–0.75，聚焦体腔舞台）
		float vig = 1.0 - smoothstep(0.68, 2.05, dist2) * (0.42 * intensity);
		col *= vig;

		COLOR = vec4(clamp(col, 0.0, 1.0), 1.0);
	}
}
