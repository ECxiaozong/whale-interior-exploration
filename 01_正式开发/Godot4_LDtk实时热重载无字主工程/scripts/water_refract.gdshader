shader_type canvas_item;
render_mode unshaded;

// 屏幕空间水下正弦折射 + 深度衰减 + 蓝眼泪扰动微光（不碰镜面水）
uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_nearest;
uniform float pool_height_px = 48.0;
uniform float biolum_energy : hint_range(0.0, 1.0) = 0.0;
uniform vec4 tint_top : source_color = vec4(0.06, 0.30, 0.50, 0.42);
uniform vec4 tint_deep : source_color = vec4(0.02, 0.11, 0.24, 0.68);
uniform vec4 tear_color : source_color = vec4(0.18, 0.92, 1.0, 1.0);
uniform float is_acid = 0.0;

void fragment() {
	float dy = UV.y * max(8.0, pool_height_px);
	float t = TIME;
	// 动物井式水下正弦横向折射：越深折射幅度越明显
	float wave_x = (dy / 2200.0) * sin(UV.x * 58.0 + dy * 0.22 + t * 2.5);
	float wave_y = (dy / 5400.0) * cos(UV.x * 34.0 + dy * 0.15 - t * 1.8);
	vec2 refr_uv = clamp(SCREEN_UV + vec2(wave_x, wave_y), vec2(0.001), vec2(0.999));
	vec3 bg = texture(screen_tex, refr_uv).rgb;

	// 越深越暗的深海衰减 + 柔和焦散波纹
	float depth_t = clamp(UV.y, 0.0, 1.0);
	float brightness = 1.0 - clamp(dy / 84.0, 0.0, 0.50);
	vec3 deep_bg = bg * brightness;

	vec4 water_tint = mix(tint_top, tint_deep, depth_t);
	float caustic_s = sin(UV.x * 32.0 + t * 1.9 + depth_t * 5.0) * cos(UV.x * 19.0 - t * 1.3 + dy * 0.08);
	float caustic = smoothstep(0.52, 0.92, caustic_s) * (1.0 - depth_t * 0.65);

	// 蓝眼泪夜光藻扰动荧光（或胃酸表面毒绿微光）
	float glow_mask = smoothstep(0.85, 0.05, depth_t) * biolum_energy;
	vec3 col = mix(deep_bg, water_tint.rgb, water_tint.a);
	col += tear_color.rgb * caustic * (0.09 + 0.24 * biolum_energy + 0.10 * is_acid);
	col += tear_color.rgb * glow_mask * (0.28 * (1.0 - 0.5 * is_acid));

	// 顶部 2px 轻微水面反光过渡，避免与弹簧波浪产生硬缝
	float top_fade = smoothstep(0.0, 0.06, depth_t);
	COLOR = vec4(col, top_fade);
}
