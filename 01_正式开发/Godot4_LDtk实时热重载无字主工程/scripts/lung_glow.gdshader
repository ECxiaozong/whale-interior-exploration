shader_type canvas_item;
render_mode unshaded;

// 远景保留树冠与肺泡的明暗层次，压低细碎高光，让角色和可踩轮廓最亮。
varying vec2 room_position;
void vertex() {
	room_position = (MODEL_MATRIX * vec4(VERTEX,0.0,1.0)).xy;
}
void fragment() {
	vec3 c = COLOR.rgb;
	float luma = dot(c,vec3(0.30,0.55,0.15));
	float level = floor(luma * 18.0 + 0.5) / 18.0;
	c += (level - luma) * 0.32;
	c = mix(vec3(0.075,0.047,0.112),c,0.90);
	float phase = TIME * 1.26 - room_position.x * 0.016 + room_position.y * 0.009;
	float bright = smoothstep(0.36, 0.83, c.r + c.g * 0.29);
	COLOR.rgb = c * (1.0 + bright * 0.11 * sin(phase));
}
