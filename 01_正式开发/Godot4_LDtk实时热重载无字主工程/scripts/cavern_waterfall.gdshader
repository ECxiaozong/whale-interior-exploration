shader_type canvas_item;
render_mode unshaded;

// 程序化鲸腔活水帘 / 胃酸垂瀑（多层正弦流体条纹 + 边缘裁剪 + 底部撞击水花）
uniform vec4 core_color : source_color = vec4(0.18, 0.62, 0.78, 0.42);
uniform vec4 foam_color : source_color = vec4(0.74, 0.98, 1.0, 0.78);
uniform float flow_speed = 4.6;
uniform float seed_phase = 0.0;

void fragment() {
	float t = TIME * flow_speed + seed_phase;
	// 像素化采样坐标，保持锐利复古像素感
	vec2 q = floor(UV * vec2(14.0, 64.0)) / vec2(14.0, 64.0);
	float cx = abs(q.x - 0.5) * 2.0;

	// 多层正弦叠加产生自然下落水丝与边缘有机抖动
	float wobble = 0.14 * sin(q.y * 14.0 - t * 1.2) + 0.08 * cos(q.y * 27.0 - t * 1.9);
	float edge = smoothstep(0.92 + wobble, 0.42 + wobble, cx);
	if (edge <= 0.02) {
		discard;
	}

	float s1 = 0.5 + 0.5 * sin(q.x * 26.0 + sin(q.y * 9.0 - t) * 1.4 - t * 0.35);
	float s2 = 0.5 + 0.5 * sin(q.x * 42.0 - q.y * 18.0 + t * 1.7);
	float streak = smoothstep(0.32, 0.86, s1 * 0.65 + s2 * 0.35);

	// 顶部柔出 + 底部撞击水面/岩石的明亮浪花带
	float top_fade = smoothstep(0.0, 0.12, q.y);
	float splash_zone = smoothstep(0.84, 0.98, q.y);
	float splash_noise = 0.5 + 0.5 * sin(q.x * 38.0 + t * 2.8) * cos(q.y * 40.0 - t * 2.1);
	float foam = clamp(streak * 0.55 + splash_zone * (0.55 + 0.45 * splash_noise), 0.0, 1.0);

	vec3 rgb = mix(core_color.rgb, foam_color.rgb, foam);
	float alpha = edge * top_fade * mix(core_color.a, foam_color.a, foam * 0.75);
	COLOR = vec4(rgb, clamp(alpha, 0.0, 0.88));
}
