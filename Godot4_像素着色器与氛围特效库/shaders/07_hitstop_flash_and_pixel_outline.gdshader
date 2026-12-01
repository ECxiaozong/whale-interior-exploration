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

vec4 bounded_texel(sampler2D image_tex, ivec2 q, ivec2 dims) {
	if (any(lessThan(q, ivec2(0))) || any(greaterThanEqual(q, dims))) {
		return vec4(0.0);
	}
	return texelFetch(image_tex, q, 0);
}

float neighbor_alpha(sampler2D image_tex, ivec2 q, ivec2 dims) {
	float horizontal = max(bounded_texel(image_tex, q + ivec2(1, 0), dims).a,
			bounded_texel(image_tex, q - ivec2(1, 0), dims).a);
	float vertical = max(bounded_texel(image_tex, q + ivec2(0, 1), dims).a,
			bounded_texel(image_tex, q - ivec2(0, 1), dims).a);
	return max(horizontal, vertical);
}

void fragment() {
	vec2 dims = vec2(textureSize(TEXTURE, 0));
	vec2 p = clamp(floor(UV * dims), vec2(0.0), dims - 1.0);
	vec4 src = texelFetch(TEXTURE, ivec2(p), 0);
	float t = clock_seconds < 0.0 ? TIME : clock_seconds;
	if (src.a > 0.0 && flash_mode > 0) {
		src.rgb = flash_mode == 1 ? vec3(1.0) : (flash_mode == 2 ? vec3(0.79, 1.0, 1.0) : vec3(1.0, 0.22, 0.25));
	} else if (src.a == 0.0) {
		float halo = neighbor_alpha(TEXTURE, ivec2(p), ivec2(dims));
		src = vec4(1.0, 0.84, 0.48, halo * outline * (0.75 + 0.25 * sin(t * 3.0)));
	}
	COLOR = src * item_tint;
}
