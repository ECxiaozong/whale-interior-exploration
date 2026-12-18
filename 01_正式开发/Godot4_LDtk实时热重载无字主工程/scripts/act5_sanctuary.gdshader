shader_type canvas_item;
render_mode unshaded;

uniform sampler2D plate : filter_nearest, repeat_disable;
uniform float axis;
uniform float plate_height;
varying vec2 room_px;

void vertex() {
	room_px = VERTEX;
}

void fragment() {
	// 原始贴图的水线贴合镜轴。高拱廊使用双界长图的上半幅。
	vec2 p = floor(room_px);
	float y = p.y - axis + plate_height;
	float x = mod(p.x, 512.0);
	vec3 src = texelFetch(plate, ivec2(vec2(x, max(0.0, y))), 0).rgb;
	float h = y / plate_height;
	float nave = 1.0 - smoothstep(0.0, 169.0, abs(x - 256.0));
	float sky = smoothstep(0.64, 0.84, src.r) * (1.0 - smoothstep(0.85, 0.90, src.r));
	float edge = smoothstep(0.84, 0.94, src.r);
	float veil = smoothstep(0.65, 1.0, h);
	float value = smoothstep(0.31, 0.95, src.r);
	vec3 stone = mix(vec3(0.043, 0.061, 0.14), vec3(0.25, 0.30, 0.48), value);
	stone += vec3(0.12, 0.082, 0.045) * edge;
	float halo = (plate_height > 200.0 ? 0.63 : 1.0) * nave * (1.0 - smoothstep(0.015, 0.37, abs(h - 0.65)));
	vec3 light = mix(vec3(0.37, 0.52, 0.73), vec3(1.0, 0.83, 0.59), halo);
	vec3 col = mix(stone, light, sky * (0.21 + 0.53 * halo));
	col += vec3(0.19, 0.12, 0.045) * nave * edge;
	// 柱间透进冷白天光，窄缝里是金色。与墙面和交互物分层。
	float u = x - 0.38 * (y - plate_height * 0.55) + 0.8 * sin(TIME * 0.25);
	float shafts = pow(0.5 + 0.5 * cos(u * 0.048 + 1.39), 6.0);
	float thin = pow(0.5 + 0.5 * cos(u * 0.26 + 0.86), 7.0);
	float rays = shafts * (0.14 + 0.085 * thin) * (1.0 - veil);
	col += vec3(1.0, 0.87, 0.60) * rays;
	col *= (0.78 + 0.22 * nave) * (1.0 - 0.47 * veil);
	col += vec3(0.22, 0.18, 0.12) * nave * veil * value;
	// 让水中倒映的光在远景内消失，保留原镜轴的玫红危险边。
	float pool = exp(-abs(x - 256.0) * 0.024) * smoothstep(0.71, 0.86, h) * (1.0 - smoothstep(0.88, 1.0, h));
	float ripple = sin(floor(y) * 9.7 + floor(x * 0.1) * 0.4 + TIME * 0.94);
	col += vec3(0.95, 0.71, 0.45) * pool * (0.17 + 0.22 * step(0.76, ripple));
	col = mix(vec3(0.045, 0.056, 0.11), col, smoothstep(-20.0, 12.0, y));
	COLOR = vec4(col, 1.0);
}
