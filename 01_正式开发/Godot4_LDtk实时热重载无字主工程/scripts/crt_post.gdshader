shader_type canvas_item;
render_mode unshaded;

// 《动物井》实测纵向电子束 CRT 后处理（锁死在 288 源像素行上，零摩尔纹、横向无栅格）
uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_nearest;
// 0.0 = 关闭，0.35 = 柔和推荐，0.65 = 复古浓郁
uniform float intensity : hint_range(0.0, 1.0) = 0.35;
// 瞬态微信号抖动（大脑揭示 / 鲸魂逼近时短触发）
uniform float glitch : hint_range(0.0, 1.0) = 0.0;
uniform bool aero_daylight = false;
// 逻辑源画面高度（32x18 格 * 16px = 288 行）
uniform float source_rows : hint_range(120.0, 576.0) = 288.0;
// 轻度增益与饱和度（对标 Animal Well colorGainSaturation，宝石感色彩）
uniform float color_gain : hint_range(0.8, 1.3) = 1.04;
uniform float color_saturation : hint_range(0.8, 1.3) = 1.12;

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 px = SCREEN_PIXEL_SIZE;
	if (aero_daylight) {
		vec3 base = texture(screen_texture, uv).rgb;
		vec3 gleam = vec3(0.0);
		for (int x = -1; x <= 1; x++) {
			for (int y = -1; y <= 1; y++) {
				vec2 tap = uv + vec2(float(x), float(y)) * px * 2.0;
				gleam += max(texture(screen_texture, clamp(tap, vec2(0.0), vec2(1.0))).rgb - 0.72, 0.0);
			}
		}
		float rim = smoothstep(0.14, 0.48, length((uv - 0.5) * vec2(1.0, 0.78)));
		vec3 glass = gleam * vec3(0.52, 0.83, 1.0) / 9.0 + rim * vec3(0.019, 0.037, 0.050);
		COLOR = vec4(clamp(base + glass * intensity, 0.0, 1.0), 1.0);
	} else if (intensity <= 0.001 && glitch <= 0.001) {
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

		// 2. 《动物井》风格柔和磷光泛光（阈值 0.44 让发光青苔、灯笼、瀑布高光与水波熔出柔和光晕）
		float src_step_y = 1.0 / max(source_rows, 1.0);
		float src_step_x = src_step_y * (px.x / max(px.y, 0.00001));
		vec2 bstep = vec2(src_step_x, src_step_y) * 1.15;
		vec3 b_acc = vec3(0.0);
		for (int bi = -2; bi <= 2; bi++) {
			for (int bj = -2; bj <= 2; bj++) {
				vec3 s = texture(screen_texture, clamp(sample_uv + vec2(float(bi), float(bj)) * bstep, vec2(0.0), vec2(1.0))).rgb;
				float s_max = max(s.r, max(s.g, s.b));
				float s_min = min(s.r, min(s.g, s.b));
				float sat_w = clamp((s_max - s_min) * 1.45 + smoothstep(0.60, 0.96, s_max) * 0.55, 0.0, 1.0);
				b_acc += max(s - vec3(0.44), vec3(0.0)) * sat_w;
			}
		}
		col += (b_acc * 0.022) * clamp(intensity / 0.35, 0.0, 1.35);

		// 3. Animal Well 实测纵向电子束剖面（在 2x 576p 上呈现细腻复古扫描线熔融感，零摩尔纹）
		float px_per_row = 1.0 / max(px.y * source_rows, 0.0001);
		float is_2x = step(px_per_row, 2.5);
		float row_phase = fract(uv.y * source_rows + is_2x * 0.25);
		float edge_dist = abs(row_phase - 0.5) * 2.0;
		float beam_profile = 1.0 - 0.54 * smoothstep(0.10, 0.92, edge_dist);
		float scan_amount = intensity * mix(0.56, 0.42, is_2x);
		col *= mix(1.0, beam_profile, scan_amount) * (1.0 + 0.16 * scan_amount);

		// 4. 温和饱和度与增益（宝石感色彩，不发灰）
		float luma = dot(col, vec3(0.299, 0.587, 0.114));
		float sat = mix(1.0, color_saturation, intensity);
		float gain = mix(1.0, color_gain, intensity);
		col = mix(vec3(luma), col, sat) * gain;

		// 5. 柔和边角暗角（保护左上 HUD 橘子与心形图标明亮清晰）
		float vig = 1.0 - smoothstep(0.92, 2.35, dist2) * (0.26 * intensity);
		col *= vig;

		COLOR = vec4(clamp(col, 0.0, 1.0), 1.0);
	}

	// 288 行洞腔在量化前保留深蓝暗部。关闭扫描线时也保留，标题和鲸背沿用独立色调。
	if (!aero_daylight && source_rows == 288.0) {
		float peak = max(COLOR.r, max(COLOR.g, COLOR.b));
		COLOR.rgb += vec3(0.009, 0.014, 0.034) * (1.0 - smoothstep(0.0, 0.070, peak));
	}
}
