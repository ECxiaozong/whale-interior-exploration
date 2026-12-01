shader_type canvas_item;
render_mode unshaded;

// @uniform wind — 风向向量；零向量停风
uniform vec2 wind = vec2(1.0, 0.0);
// @uniform strength — 风带亮度与背景整像素折射幅度
uniform float strength : hint_range(0.0, 1.0) = 0.78;
// @uniform clock_seconds — 外部时钟（秒），负值跟随 TIME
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
	if (length(wind) > 0.0001) {
		vec2 axis = normalize(wind);
		vec2 normal = vec2(-axis.y, axis.x);
		float along = dot(p, axis);
		float across = dot(p, normal) + 3.0 * sin(along * 0.036 - t * 1.6);
		float lane = floor(across / 18.0);
		float phase = mod(along - t * 34.0 + lane * 19.0, 74.0);
		float ribbon = float(mod(across, 18.0) < 1.45) * (1.0 - smoothstep(3.0, 46.0, phase));
		float mote = float(mod(across, 18.0) < 2.5 && phase < 3.0);
		vec2 offset = round(normal * sin(along * 0.044 - t * 2.0) * 1.7 * strength);
		src = texelFetch(TEXTURE, ivec2(clamp(p + offset, vec2(0.0), dims - 1.0)), 0);
		src.rgb += vec3(0.48, 0.83, 0.78) * (ribbon * 0.55 + mote * 0.36) * strength;
	}
	COLOR = src * item_tint;
}
