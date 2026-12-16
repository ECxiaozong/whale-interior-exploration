shader_type canvas_item;
render_mode unshaded;
uniform bool solid_wall = false;
varying vec2 map_pixel;

void vertex() {
	map_pixel = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

// 海青与紫灰交错的釉砖。保留原图集的砌缝、缺口及湿润高光。
vec3 masonry(vec2 edge, float phase, float value) {
	vec3 stone = mix(vec3(0.125, 0.272, 0.359), vec3(0.151, 0.222, 0.355), phase);
	stone *= 0.54 + smoothstep(0.015, 0.34, value) * 0.79;
	stone += vec3(0.19, 0.31, 0.38) * smoothstep(0.33, 0.78, value);
	if (edge.y == 1.0) stone += vec3(0.075, 0.135, 0.158);
	if (edge.x == 1.0) stone += vec3(0.04, 0.08, 0.105);
	if (edge.y >= 14.0 || edge.x == 15.0) stone *= 0.66;
	if (edge.y == 0.0 || edge.x == 0.0) stone *= 0.49;
	return stone;
}

// 两层沿同一列对齐的鲸肋长廊；凿痕每格一道，四格一组。
vec3 gallery(vec2 p, vec2 edge, float phase) {
	vec2 bay = mod(p, 128.0);
	float x = abs(bay.x - 63.5);
	float y = bay.y;
	float arch = floor(length(vec2(x, min(y - 77.0, 0.0))));
	vec3 stone = mix(vec3(0.052, 0.109, 0.169), vec3(0.063, 0.102, 0.173), phase);
	// 逆光从肋窗背后散开，后景深度随拱肩、石柱变化。
	float shaft = max(0.0, 1.0 - abs(mod(p.x + y * 0.31, 128.0) - 76.0) / 38.0);
	stone += vec3(0.014, 0.055, 0.07) * (floor(shaft * 7.0) / 7.0);
	if (arch == 44.0 || arch == 40.0) stone *= 0.68;
	if (arch > 48.0) stone *= 0.57;
	if (arch == 48.0 || arch == 55.0) stone += vec3(0.045, 0.08, 0.095);
	if (arch == 47.0 || arch == 54.0) stone *= 0.46;
	if (y >= 72.0 && y < 80.0 && x > 43.0) {
		stone *= (y == 72.0 || y == 76.0) ? 1.65 : 0.75;
	}
	if (y > 78.0 && x > 46.0 && x < 60.0 && mod(floor(x), 4.0) == 1.0) {
		stone += vec3(0.025, 0.046, 0.061);
	}
	// 每个拱顶有一枚对称的双弧贝壳，亮度远低于闸门指示灯。
	float crest = floor(length(vec2(x, y - 59.0)));
	float petal = floor(length(vec2(x - 17.0, y - 42.0)));
	if (crest <= 17.0 && petal <= 17.0) {
		stone *= 0.62;
		if (crest == 17.0 || petal == 17.0 || crest == 14.0 || petal == 14.0) {
			stone += vec3(0.039, 0.087, 0.11);
		}
	}
	if (edge.x == 0.0 || edge.y == 0.0) stone *= 0.79;
	if (mod(p.x, 64.0) == 0.0) stone *= 0.65;
	if (mod(p.x, 64.0) <= 1.0 && edge.y <= 1.0) stone += vec3(0.047, 0.080, 0.09);
	return stone;
}

void fragment() {
	vec2 pixel = floor(map_pixel);
	vec2 edge = mod(pixel, 16.0);
	float phase = mod(dot(floor(pixel / 16.0), vec2(1.0)), 2.0);
	float value = dot(texture(TEXTURE, UV).rgb, vec3(0.21, 0.72, 0.07));
	vec3 face = solid_wall ? masonry(edge, phase, value) : gallery(pixel, edge, phase);
	COLOR = vec4(face, COLOR.a);
}
