shader_type canvas_item;
render_mode unshaded;

// 《动物井》风格严格 1:1 逻辑像素瀑布：离散竖向水柱、碎裂下落像素水丝与底部跳动浪花
uniform vec4 core_color : source_color = vec4(0.12, 0.42, 0.86, 0.72);
uniform vec4 foam_color : source_color = vec4(0.62, 0.96, 1.0, 0.96);
uniform float flow_speed = 4.6;
uniform float seed_phase = 0.0;
uniform vec2 rect_px = vec2(12.0, 96.0);

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void fragment() {
	// 严格锁死在真实世界像素坐标上，零平滑插值、零模糊滤镜感
	vec2 dims = max(rect_px, vec2(4.0, 16.0));
	vec2 px = floor(UV * dims);
	float nx = (px.x + 0.5) / dims.x;
	float ny = (px.y + 0.5) / dims.y;
	float cx = abs(nx - 0.5) * 2.0;

	// 每列独立下落速度与离散像素水丝节拍（类似 off_01.jpg 竖向跳动水丝）
	float col_seed = hash21(vec2(px.x + floor(seed_phase * 7.0), 3.1));
	float col_speed = flow_speed * (7.0 + col_seed * 6.0);
	float scroll_y = floor(px.y - TIME * col_speed);
	float dash_h = 3.0 + floor(col_seed * 4.0);
	float cell_y = floor(scroll_y / dash_h);
	float n_dash = hash21(vec2(px.x + floor(seed_phase * 13.0), cell_y));

	// 中轴水丝更密，两侧为稀疏离散像素水滴
	float density = mix(0.76, 0.24, smoothstep(0.15, 0.95, cx));
	float is_stream = step(1.0 - density, n_dash);
	// 偶发 1px 侧边飞沫
	float mist = step(0.92, hash21(vec2(px.x, floor(px.y - TIME * 18.0)))) * step(cx, 0.98);
	// 底部撞击水面像素浪花
	float near_bot = step(dims.y - 6.0, px.y);
	float splash = near_bot * step(0.32 + cx * 0.45, hash21(vec2(px.x, floor(TIME * 12.0) + px.y)));
	// 顶部落水口收束
	float near_top = step(px.y, 4.0) * step(0.45, hash21(vec2(px.x, floor(TIME * 8.0))));

	float visible = max(max(is_stream, mist), max(splash, near_top));
	if (visible < 0.5 || cx > 0.98) {
		discard;
	}

	float bright_pick = step(0.68, n_dash) + splash * 0.9 + step(0.88, col_seed) * 0.4;
	vec3 mid_col = mix(core_color.rgb, foam_color.rgb, 0.48);
	vec3 rgb = bright_pick > 0.85 ? foam_color.rgb : (bright_pick > 0.35 ? mid_col : core_color.rgb);
	float alpha = (bright_pick > 0.85) ? foam_color.a : ((cx < 0.55) ? core_color.a : core_color.a * 0.72);
	COLOR = vec4(rgb, alpha);
}
