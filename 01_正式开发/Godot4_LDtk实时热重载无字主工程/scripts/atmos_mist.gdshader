shader_type canvas_item;
render_mode unshaded;

// 《动物井》式低频双噪声空气薄雾（克制不糊墙，随每幕 fog_color 染色）
uniform vec4 fog_color : source_color = vec4(0.16, 0.42, 0.52, 1.0);
uniform float strength : hint_range(0.0, 0.35) = 0.12;
uniform float speed : hint_range(0.0, 2.0) = 1.0;

uniform float sanctuary_height = 0.0;
uniform bool use_cavity = false;
uniform sampler2D cavity : filter_linear, repeat_disable;
uniform vec2 grid_offset;
uniform vec4 sun : source_color;
uniform vec4 reflected : source_color;
varying vec2 room_px;

void vertex() {
	room_px = VERTEX;
}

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
	vec3 haze = fog_color.rgb * a;
	if (use_cavity) {
		vec2 p = floor(room_px - grid_offset) + 0.5;
		vec3 field = texture(cavity, p / (vec2(textureSize(cavity, 0)) * 16.0)).rgb;
		// 斜向水光锁在世界坐标，两层错速细束随水缓慢摆动。
		float u = p.x + p.y * 0.27 + 3.0 * sin(t * 0.34 + p.y * 0.012);
		float focus = 0.5 + 0.5 * cos((u - 154.0) * 0.0231);
		float bands = vnoise(vec2(u * 0.055 + t * 0.14, t * 0.098));
		float silk = vnoise(vec2(u * 0.19 - t * 0.12, t * 0.065));
		float rays = pow(focus, 5.0) * (0.026 + 0.28 * bands * bands + 0.072 * silk * silk);
		float light = field.r * (rays + 0.009 * cloud);
		float floor_glow = field.g * field.b * (0.009 + 0.032 * cloud);
		haze *= 0.64;
		a *= 0.64;
		haze += sun.rgb * light + reflected.rgb * floor_glow;
		a += light + floor_glow;
	} else if (room_px.y < sanctuary_height) {
		// 镜厅上界的晨光穿过柱间，接近水面逐渐散开。下界只保留原有血色脉动。
		vec2 p = floor(room_px);
		float u = p.x - p.y * 0.34 + 1.5 * sin(t * 0.28 + p.y * 0.01);
		float arch = 0.5 + 0.5 * cos(u * 0.029 + 0.42);
		float slit = vnoise(vec2(u * 0.060, t * 0.08));
		float shafts = pow(arch, 5.0) * (0.025 + 0.09 * slit * slit);
		float light = shafts * (1.0 - 0.72 * p.y / sanctuary_height);
		haze += vec3(1.0, 0.91, 0.72) * light;
		a += light;
	}
	COLOR = vec4(haze / max(a, 0.0001), a);
}
