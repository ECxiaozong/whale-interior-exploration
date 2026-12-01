shader_type canvas_item;
render_mode unshaded;
uniform sampler2D scene_color : hint_screen_texture, repeat_disable, filter_nearest;
uniform float depth = 68.0;

void fragment() {
	vec2 reflected = SCREEN_UV;
	reflected.y -= 2.0 * UV.y * depth * SCREEN_PIXEL_SIZE.y;
	float row = floor(UV.y * depth);
	reflected.x += round(sin(row * 0.34 + TIME * 2.2)) * SCREEN_PIXEL_SIZE.x;
	vec3 dream = texture(scene_color, reflected).rgb;
	vec3 tint = mix(vec3(0.008, 0.018, 0.055), dream * vec3(0.71, 0.72, 1.05), 0.83);
	if (row < 1.0) { tint = vec3(0.59, 0.82, 0.91); }
	COLOR = vec4(tint, 1.0);
}

