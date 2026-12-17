shader_type canvas_item;
render_mode unshaded;

// 只在镜轴附近借用上界景物，保留下界独立的墙、机关和落脚点。
uniform sampler2D scene : hint_screen_texture, filter_nearest, repeat_disable;
uniform sampler2D terrain_cells : filter_nearest, repeat_disable;
uniform vec2 axis_in_grid;
uniform vec2 hero;
uniform float elapsed;
uniform float blocked;
uniform vec2 wave; // 翻面时的横坐标、扩散秒数
varying vec2 local_px;

void vertex() {
	local_px = VERTEX - vec2(0.0, 8.0);
}

bool wall(vec2 p) {
	ivec2 cell = ivec2(floor((axis_in_grid + p) / 16.0));
	ivec2 last = textureSize(terrain_cells, 0) - 1;
	float k = round(texelFetch(terrain_cells, clamp(cell, ivec2(0), last), 0).r * 255.0);
	return k > 0.0 && k != 5.0 && k != 8.0;
}

void fragment() {
	vec2 p = floor(local_px);
	float x = p.x;
	float y = p.y;
	float t = elapsed;
	vec2 unit = SCREEN_PIXEL_SIZE / max(fwidth(local_px), vec2(0.00001));
	bool stone = wall(p);

	float near_hero = 1.0 - smoothstep(12.0, 48.0, length(vec2(x - hero.x, hero.y)));
	float danger = stone ? 0.0 : max(blocked, near_hero);
	float front = abs(x - wave.x) - wave.y * 138.0;
	float pulse = (1.0 - smoothstep(0.0, 15.0, abs(front))) * (1.0 - smoothstep(0.16, 1.1, wave.y));
	float swell = sin(x * 0.069 + t * 1.4) + 0.55 * sin(x * 0.143 - t * 1.9);
	float crest = round(swell * 0.61 + pulse * cos(front * 0.34) * 1.5);
	float dy = y - crest;
	float rip = sin(y * 2.46 + x * 0.076 - t * 2.5 + swell)
		+ 0.56 * sin(y * 4.21 - x * 0.22 + t * 1.4)
		+ 0.28 * cos(y * 0.87 - x * 0.54 + t * 2.2);
	float moon = smoothstep(-0.5, 1.45, cos(x * 0.036 + t * 0.37) + 0.54 * sin(x * 0.084 - t * 0.53));
	float shine = smoothstep(0.99, 1.53, rip + moon * 0.61 + pulse * 0.55);
	vec3 silver = vec3(0.55, 0.91, 1.0);
	vec3 petal = vec3(1.0, 0.57, 0.79);
	vec3 glint = mix(petal, silver, moon);
	vec3 ruby = vec3(1.0, 0.12, 0.28);

	// 镜中光带分成短促的水平笔触，随深度逐渐透出彼岸。
	float reach = 1.0 - smoothstep(2.0, 19.0, max(y, 0.0));
	float shift = round(rip * (1.1 + 0.26 * max(y, 0.0)) + 2.0 * pulse);
	vec2 offset = vec2(shift, -1.0 - 3.0 * max(y, 0.0) + round(rip));
	vec3 sky = texture(scene, SCREEN_UV + unit * offset).rgb;
	vec3 color = mix(vec3(0.14, 0.16, 0.38), sky * vec3(1.04, 1.09, 1.33), 0.84);
	float alpha = 0.0;
	if (y > 0.0 && !stone) {
		color += glint * (0.08 + 0.82 * shine + 0.28 * pulse + 0.14 * moon);
		alpha = reach * (0.68 + 0.12 * rip + 0.16 * shine);
	} else if (y < 0.0 && !stone) {
		color = glint;
		alpha = (1.0 - smoothstep(0.0, 7.0, -y)) * (0.15 + 0.18 * moon + 0.27 * pulse);
	}

	// 固定的绯色细芯标出伤害位置，浮光在它两侧起伏。
	if (y == 0.0) {
		color = mix(vec3(0.86, 0.20, 0.38), petal, 0.29 + 0.22 * swell);
		alpha = 0.87;
	}
	if (stone) {
		// 墙中只留一线流光，不能把实心砖渲染成可通行的水面。
		float nacre = smoothstep(0.32, 1.6, swell + 0.48 * rip + pulse);
		color = mix(vec3(0.65, 0.20, 0.37), glint, 0.24 + nacre * 0.76);
		alpha = y == 0.0 ? 0.57 + 0.34 * nacre : (abs(y) == 1.0 ? 0.40 * nacre : 0.0);
		// 两侧均为实墙时收起墙内浮光，开放水面和临水警示保持原亮度。
		if (wall(vec2(x, -1.0)) && wall(vec2(x, 0.0))) {
			alpha *= 0.10;
		}
	} else if (dy == 0.0 || (dy == 1.0 && shine > 0.75)) {
		float bright = clamp(0.39 + 0.27 * swell + 0.26 * moon + pulse + 0.25 * rip, 0.0, 1.0);
		color = mix(color, glint + vec3(0.22), bright);
		alpha = max(alpha, 0.46 + 0.51 * bright);
	}
	// 碎银沿波峰闪现。每段只偶尔出现一颗，逐像素收放。
	float group = floor(x / 47.0);
	float phase = fract(group * 0.618 + 0.3);
	float gleam = sin(t * (1.7 + phase) + group * 4.37);
	float sx = round(12.0 + phase * 22.0 + 3.0 * sin(t + phase * 7.0));
	vec2 star = abs(vec2(mod(x, 47.0) - sx, y + 1.0));
	if (!stone && gleam > 0.66 && star.x * star.y == 0.0 && star.x + 1.4 * star.y <= 13.0 * (gleam - 0.66)) {
		color = mix(glint, vec3(1.0), 0.74);
		alpha = max(alpha, smoothstep(0.66, 0.96, gleam));
	}
	float warning = danger * (1.0 - smoothstep(0.0, 6.0, abs(y)));
	color = mix(color, ruby + vec3(0.0, 0.24, 0.16) * shine, warning);
	COLOR = vec4(color, clamp(max(alpha, warning), 0.0, 1.0));
}
