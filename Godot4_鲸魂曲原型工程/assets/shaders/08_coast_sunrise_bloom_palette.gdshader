shader_type canvas_item;
render_mode unshaded;

// @uniform dawn — 从原始深海到晨曦色板的过渡进度
uniform float dawn : hint_range(0.0, 1.0) = 0.80;
// @uniform sun_x — 旭日相对横坐标
uniform float sun_x : hint_range(0.0, 1.0) = 0.66;

varying vec4 item_tint;

void vertex() {
	item_tint = COLOR;
}

void fragment() {
	vec2 dims = vec2(textureSize(TEXTURE, 0));
	vec2 p = clamp(floor(UV * dims), vec2(0.0), dims - 1.0);
	vec4 src = texelFetch(TEXTURE, ivec2(p), 0);
	vec2 uv = (p + 0.5) / dims;
	float luma = dot(src.rgb, vec3(0.299, 0.587, 0.114));
	vec3 warm = mix(vec3(0.19, 0.13, 0.22), vec3(1.0, 0.78, 0.46), smoothstep(0.02, 0.86, luma));
	vec2 delta = (uv - vec2(sun_x, 0.37)) * vec2(dims.x / dims.y, 1.0);
	float radius = length(delta);
	float sky = 1.0 - smoothstep(0.53, 0.9, uv.y);
	float glow = (0.53 * exp(-radius * 4.2) + 0.32 * float(radius < 0.065)) * sky;
	vec3 morning = warm * 0.73 + src.rgb * 0.27 + vec3(1.0, 0.66, 0.25) * glow;
	src.rgb = mix(src.rgb, morning, smoothstep(0.0, 1.0, dawn));
	COLOR = src * item_tint;
}
