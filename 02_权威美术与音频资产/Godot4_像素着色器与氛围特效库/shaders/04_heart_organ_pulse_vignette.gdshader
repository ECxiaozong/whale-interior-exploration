shader_type canvas_item;
render_mode unshaded;

// @uniform pressure — 心肌位移与暗角压力
uniform float pressure : hint_range(0.0, 1.0) = 0.84;
// @uniform clock_seconds — 外部时钟（秒）；接音轨时传播放位置
uniform float clock_seconds = -1.0;

varying vec4 item_tint;

void vertex() {
	item_tint = COLOR;
}

void fragment() {
	vec2 dims = vec2(textureSize(TEXTURE, 0));
	vec2 p = clamp(floor(UV * dims), vec2(0.0), dims - 1.0);
	vec4 src = texelFetch(TEXTURE, ivec2(p), 0);
	float t = clock_seconds < 0.0 ? TIME : clock_seconds;
	float phase = fract(t * (96.0 / 60.0));
	float lub = (phase / 0.060) * exp(1.0 - phase / 0.060);
	float delay = max(phase - 0.26, 0.0);
	float dub = (delay / 0.045) * exp(1.0 - delay / 0.045);
	float beat = lub + 0.68 * dub;
	vec2 center = ((p + 0.5) / dims - 0.5) * 2.0;
	// 严禁拉扯全屏像素造成画面抽搐；仅在核心心脏区于视口最外沿呈现柔和暖光呼吸。
	float rim = smoothstep(0.66, 1.38, length(center));
	float glow = rim * pressure * (0.14 + 0.34 * min(beat, 1.15));
	src.rgb += vec3(0.24, 0.055, 0.075) * glow;
	COLOR = src * item_tint;
}
