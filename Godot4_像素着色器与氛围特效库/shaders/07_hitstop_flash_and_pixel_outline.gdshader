shader_type canvas_item;
render_mode unshaded;

// @uniform flash_mode — 0 常态、1 纯白、2 青白、3 受伤红
uniform int flash_mode : hint_range(0, 3) = 0;
// @uniform outline — 四邻域 1px 互动描边的强度
uniform float outline : hint_range(0.0, 1.0) = 0.88;
// @uniform clock_seconds — 外部时钟（秒），用于描边呼吸
uniform float clock_seconds = -1.0;

varying vec4 item_tint;

void vertex() {
	item_tint = COLOR;
}

bool in_bounds(ivec2 q, ivec2 dims) {
	return !any(lessThan(q, ivec2(0))) && !any(greaterThanEqual(q, dims));
}

void fragment() {
	ivec2 idims = textureSize(TEXTURE, 0);
	vec2 dims = vec2(idims);
	vec2 p = clamp(floor(UV * dims), vec2(0.0), dims - 1.0);
	ivec2 q = ivec2(p);
	vec4 src = texelFetch(TEXTURE, q, 0);
	float t = clock_seconds < 0.0 ? TIME : clock_seconds;
	if (src.a > 0.0 && flash_mode > 0) {
		src.rgb = flash_mode == 1 ? vec3(1.0) : (flash_mode == 2 ? vec3(0.79, 1.0, 1.0) : vec3(1.0, 0.22, 0.25));
	} else if (src.a == 0.0) {
		float a_r = in_bounds(q + ivec2(1, 0), idims) ? texelFetch(TEXTURE, q + ivec2(1, 0), 0).a : 0.0;
		float a_l = in_bounds(q - ivec2(1, 0), idims) ? texelFetch(TEXTURE, q - ivec2(1, 0), 0).a : 0.0;
		float a_d = in_bounds(q + ivec2(0, 1), idims) ? texelFetch(TEXTURE, q + ivec2(0, 1), 0).a : 0.0;
		float a_u = in_bounds(q - ivec2(0, 1), idims) ? texelFetch(TEXTURE, q - ivec2(0, 1), 0).a : 0.0;
		float halo = max(max(a_r, a_l), max(a_d, a_u));
		src = vec4(1.0, 0.84, 0.48, halo * outline * (0.75 + 0.25 * sin(t * 3.0)));
	}
	COLOR = src * item_tint;
}
