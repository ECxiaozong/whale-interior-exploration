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
	float edge = smoothstep(0.18, 1.24, length(center));
	vec2 offset = round(center * edge * beat * pressure * 2.6);
	src = texelFetch(TEXTURE, ivec2(clamp(p + offset, vec2(0.0), dims - 1.0)), 0);
	float veil = edge * pressure * (0.30 + 0.48 * beat);
	src.rgb *= 1.0 - veil * vec3(0.28, 0.92, 0.82);
	src.rgb += vec3(0.34, 0.026, 0.055) * veil;
	COLOR = src * item_tint;
}
