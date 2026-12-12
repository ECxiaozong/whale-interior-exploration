shader_type canvas_item;
render_mode unshaded;

// 屏幕空间水下正弦折射 + 深度衰减 + 蓝眼泪扰动微光（不碰镜面水）
uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_nearest;
uniform float depth_offset = 0.0;
uniform float pool_height_px = 48.0;
uniform float biolum_energy : hint_range(0.0, 1.0) = 0.0;
uniform vec4 tint_top : source_color = vec4(0.06, 0.30, 0.50, 0.42);
uniform vec4 tint_deep : source_color = vec4(0.02, 0.11, 0.24, 0.68);
uniform vec4 tear_color : source_color = vec4(0.18, 0.92, 1.0, 1.0);
uniform float is_acid = 0.0;
uniform bool aero_daylight = false;
uniform bool aero_mirror = false;

// 屏幕采样以场景像素为单位。相邻深浅水柱使用同一相位与深度标尺。
varying float room_x;
void vertex() {
	room_x = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).x;
}

void fragment() {
	float dy = floor(UV.y * pool_height_px) + depth_offset;
	float x = floor(room_x);
	float t = TIME;
	vec2 px = SCREEN_PIXEL_SIZE / max(vec2(0.00001), vec2(abs(dFdx(room_x)), abs(dFdy(UV.y)) * pool_height_px));
	float depth_t = 1.0 - exp(-dy / 31.0);
	float ripple = sin(dy * 1.38 + t * 2.4 + x * 0.058) + 0.45 * sin(dy * 0.71 - t * 1.6);
	vec2 bend = vec2(sin(x * 0.085 + dy * 0.22 + t * 2.5), cos(x * 0.058 + dy * 0.15 - t * 1.8));
	vec2 refr_uv = SCREEN_UV + px * round(bend * vec2(3.4, 1.6) * depth_t);
	vec3 bg = texture(screen_tex, refr_uv).rgb;
	vec2 mirror = SCREEN_UV + px * vec2(round(ripple * (1.0 + depth_t*4.0 + biolum_energy)), -2.0 * dy);
	vec3 sky = texture(screen_tex, mirror).rgb;
	float band = mix(0.48, 1.0, mod(dy,2.0));
	float fade = exp(-dy * 0.048) * band * step(0.0, mirror.y);
	vec4 water_tint = mix(tint_top, tint_deep, depth_t);
	float caustic_s = sin(x * 0.097 + t * 1.9 + dy*0.12) * cos(x * 0.053 - t*1.3 + dy*0.08);
	float caustic = smoothstep(0.62, 0.95, caustic_s) * (1.0 - depth_t * 0.65);
	vec3 col = mix(bg * (1.0 - 0.58 * depth_t), water_tint.rgb, water_tint.a * 0.74);
	col += sky * mix(vec3(0.52,0.73,0.96),vec3(0.44,0.62,0.24),is_acid) * fade;
	col += tear_color.rgb * (caustic * (0.065 + 0.16 * biolum_energy) + 0.10 * biolum_energy * (1.0 - depth_t));
	if (is_acid > 0.5) {
		float froth = sin(x*0.22 + t + ripple) * cos(x*0.055 - t*1.2);
		col *= mix(vec3(0.87,0.96,0.71),vec3(0.27,0.56,0.48),depth_t);
		col += vec3(0.39,0.55,0.09) * exp(-dy*0.24) * (0.59 + 0.35*froth);
		col += vec3(0.30,0.35,0.06) * step(0.78, froth) * exp(-dy*0.086);
	} else {
		float shafts = sin(x*0.055 + dy*0.026 + t*0.65) * cos(x*0.093 + dy*0.041 - t*0.43);
		col += vec3(0.015,0.086,0.12) * (0.28 + 0.72*smoothstep(0.2,0.92,shafts)) * (1.0-exp(-dy*0.04));
		col += vec3(0.03,0.16,0.21) * exp(-dy*0.27) * (0.7 + 0.25*ripple);
	}
	if (aero_daylight) {
		float reflectivity = (aero_mirror ? 0.83 : 0.28) * (1.0 - UV.y * 0.28);
		col = mix(bg, sky, reflectivity);
		water_tint = mix(tint_top, tint_deep, UV.y);
		col = mix(col, water_tint.rgb, water_tint.a);
		col += tear_color.rgb * caustic * (0.08 + 0.15 * biolum_energy);
	}
	COLOR = vec4(col, 1.0);
}
