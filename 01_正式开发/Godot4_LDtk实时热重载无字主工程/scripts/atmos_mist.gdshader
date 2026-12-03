shader_type canvas_item;
render_mode unshaded;

// 《动物井》式低频双噪声空气薄雾（克制不糊墙，随每幕 fog_color 染色）
uniform vec4 fog_color : source_color = vec4(0.16, 0.42, 0.52, 1.0);
uniform float strength : hint_range(0.0, 0.35) = 0.12;
uniform float speed : hint_range(0.0, 2.0) = 1.0;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void fragment() {
	vec2 uv = UV;
	float t = TIME * speed;
	float n1 = vnoise(uv * vec2(5.5, 3.2) + vec2(t * 0.055, -t * 0.012));
	float n2 = vnoise(uv * vec2(11.0, 6.5) + vec2(-t * 0.085, t * 0.022));
	float cloud = smoothstep(0.36, 0.80, n1 * 0.65 + n2 * 0.35);
	// 偏重中下层与水线附近，保留上部通透感
	float height_mask = mix(0.45, 1.0, smoothstep(0.10, 0.88, uv.y));
	float a = cloud * height_mask * strength;
	COLOR = vec4(fog_color.rgb, a);
}
